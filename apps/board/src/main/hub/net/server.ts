import { randomUUID } from 'node:crypto';
import { createServer as createHttpsServer } from 'node:https';
import { createServer, type IncomingMessage, type Server, type ServerResponse } from 'node:http';
import type { AddressInfo } from 'node:net';
import type { ClientFrame, HubFrame } from '@aiclass/classroom-protocol';
import { WebSocketServer, type WebSocket } from 'ws';
import type { ProtocolValidator } from '../protocol-validator';
import type { TlsIdentity } from './identity';
import { TokenBucket } from './rate-limit';

export const WS_PATH = '/classroom/v1';
const MAX_FRAME_BYTES = 1024 * 1024;
export const MAX_UPLOAD_BYTES = 2 * 1024 * 1024;
const PING_EVERY_MS = 2000;
const DEAD_AFTER_MS = 6000;
const FRAMES_PER_SECOND = 30;
const FRAME_BURST = 60;

export class Connection {
  readonly id = randomUUID();
  readonly remote: string;
  ref: string | undefined;
  httpToken: string | undefined;
  lastSeen: number;
  private readonly socket: WebSocket;
  private readonly bucket: TokenBucket;

  constructor(socket: WebSocket, remote: string, now: number) {
    this.socket = socket;
    this.remote = remote;
    this.lastSeen = now;
    this.bucket = new TokenBucket(FRAMES_PER_SECOND, FRAME_BURST, now);
  }

  get open(): boolean {
    return this.socket.readyState === this.socket.OPEN;
  }

  send(frame: HubFrame): void {
    if (this.open) this.socket.send(JSON.stringify(frame));
  }

  close(code = 1000, reason = ''): void {
    this.socket.close(code, reason);
  }

  allow(now: number): boolean {
    return this.bucket.take(now);
  }

  ping(now: number, deadlineMs: number): void {
    if (now - this.lastSeen > deadlineMs) this.socket.terminate();
    else if (this.open) this.socket.ping();
  }
}

export type FileResult =
  { readonly bytes: Buffer; readonly mime: string; readonly cacheControl?: string } | 'unauthorized' | 'not_found';
export type UploadResult = { readonly url: string } | 'unauthorized' | 'bad_type';

export interface ServerHandlers {
  connected(connection: Connection): void;
  frame(connection: Connection, frame: ClientFrame): void;
  rejected(connection: Connection, code: 'bad_frame' | 'unsupported_version' | 'rate_limited', detail?: string): void;
  closed(connection: Connection): void;
  file(url: string, token: string | undefined): FileResult;
  upload(bytes: Buffer, token: string | undefined): UploadResult;
}

function bearer(request: IncomingMessage): string | undefined {
  return /^Bearer ([A-Za-z0-9_-]{22,64})$/.exec(request.headers.authorization ?? '')?.[1];
}

export function readBody(request: IncomingMessage, limit: number): Promise<Buffer | 'too_large'> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    let size = 0;
    request.on('data', (chunk: Buffer) => {
      size += chunk.length;
      if (size <= limit) chunks.push(chunk);
      else chunks.length = 0;
    });
    request.on('end', () => resolve(size > limit ? 'too_large' : Buffer.concat(chunks)));
    request.on('error', reject);
  });
}

export interface ListenOptions {
  readonly identity?: TlsIdentity;
  readonly port: number;
  readonly host?: string;
  readonly handlers: ServerHandlers;
  readonly validator: ProtocolValidator;
  readonly clock?: () => number;
  readonly teacherRequest?: (request: IncomingMessage, response: ServerResponse) => Promise<void>;
}

export class HubServer {
  private readonly https: Server;
  private readonly wss: WebSocketServer;
  private readonly connections = new Set<Connection>();
  private readonly heartbeat: NodeJS.Timeout;
  private readonly options: ListenOptions;
  private readonly clock: () => number;

  private constructor(https: Server, options: ListenOptions) {
    this.https = https;
    this.options = options;
    this.clock = options.clock ?? Date.now;
    this.wss = new WebSocketServer({ noServer: true, maxPayload: MAX_FRAME_BYTES, perMessageDeflate: false });
    https.on('request', (request, response) => {
      this.handleHttp(request, response).catch(() => {
        if (!response.headersSent) response.writeHead(500).end();
      });
    });
    https.on('upgrade', (request, socket, head) => {
      if (new URL(request.url ?? '/', 'https://hub').pathname !== WS_PATH) {
        socket.end('HTTP/1.1 404 Not Found\r\n\r\n');
        return;
      }
      this.wss.handleUpgrade(request, socket, head, (ws) => this.accept(ws, request));
    });
    this.heartbeat = setInterval(
      () => {
        const now = this.clock();
        const deadlineMs = options.identity === undefined ? 30_000 : DEAD_AFTER_MS;
        for (const connection of this.connections) connection.ping(now, deadlineMs);
      },
      options.identity === undefined ? 5_000 : PING_EVERY_MS,
    );
    this.heartbeat.unref();
  }

  static async listen(options: ListenOptions): Promise<HubServer> {
    const https =
      options.identity === undefined
        ? createServer()
        : createHttpsServer({ key: options.identity.key, cert: options.identity.cert, minVersion: 'TLSv1.2' });
    https.requestTimeout = 15_000;
    https.headersTimeout = 10_000;
    const tryListen = (port: number) =>
      new Promise<void>((resolve, reject) => {
        const onError = (error: Error) => {
          https.off('listening', onListening);
          reject(error);
        };
        const onListening = () => {
          https.off('error', onError);
          resolve();
        };
        https.once('error', onError);
        https.once('listening', onListening);
        https.listen(port, options.host ?? (options.identity === undefined ? '127.0.0.1' : '0.0.0.0'));
      });
    try {
      await tryListen(options.port);
    } catch (error) {
      if (options.identity === undefined || (error as NodeJS.ErrnoException).code !== 'EADDRINUSE') throw error;
      await tryListen(0);
    }
    return new HubServer(https, options);
  }

  get port(): number {
    return (this.https.address() as AddressInfo).port;
  }

  get connectionCount(): number {
    return this.connections.size;
  }

  async close(): Promise<void> {
    clearInterval(this.heartbeat);
    for (const connection of this.connections) connection.close(1001, 'hub closing');
    await new Promise<void>((resolve) => this.wss.close(() => resolve()));
    await new Promise<void>((resolve) => {
      this.https.close(() => resolve());
      this.https.closeAllConnections();
    });
  }

  private accept(ws: WebSocket, request: IncomingMessage): void {
    const { handlers, validator } = this.options;
    const connection = new Connection(ws, request.socket.remoteAddress ?? '', this.clock());
    this.connections.add(connection);
    handlers.connected(connection);
    ws.on('message', (data, isBinary) => {
      const now = this.clock();
      connection.lastSeen = now;
      if (isBinary) {
        handlers.rejected(connection, 'bad_frame', 'binary frames are not supported');
        return;
      }
      if (!connection.allow(now)) {
        handlers.rejected(connection, 'rate_limited');
        return;
      }
      const parsed = validator.parseClientFrame((data as Buffer).toString('utf8'));
      if (parsed.ok) {
        handlers.frame(connection, parsed.frame);
      } else if (parsed.reason !== 'unknown_type') {
        handlers.rejected(
          connection,
          parsed.reason === 'unsupported_version' ? 'unsupported_version' : 'bad_frame',
          parsed.detail,
        );
      }
    });
    ws.on('pong', () => {
      connection.lastSeen = this.clock();
    });
    ws.on('close', () => {
      this.connections.delete(connection);
      handlers.closed(connection);
    });
    ws.on('error', () => undefined);
  }

  private async handleHttp(request: IncomingMessage, response: ServerResponse): Promise<void> {
    const path = new URL(request.url ?? '/', 'https://hub').pathname;
    const secure = { 'x-content-type-options': 'nosniff', 'cache-control': 'no-store' };
    if (path === '/classroom/v1/teacher' && this.options.teacherRequest !== undefined) {
      await this.options.teacherRequest(request, response);
      return;
    }
    if (request.method === 'GET' && path === '/healthz') {
      response.writeHead(200, { ...secure, 'content-type': 'text/plain' }).end('ok');
      return;
    }
    if (request.method === 'GET' && path.startsWith('/files/')) {
      const result = this.options.handlers.file(path, bearer(request));
      if (result === 'unauthorized') response.writeHead(401, secure).end();
      else if (result === 'not_found') response.writeHead(404, secure).end();
      else
        response
          .writeHead(200, {
            ...secure,
            'content-type': result.mime,
            'cache-control': result.cacheControl ?? 'private, max-age=86400',
          })
          .end(result.bytes);
      return;
    }
    if (request.method === 'POST' && path === '/upload') {
      const token = bearer(request);
      const body = await readBody(request, MAX_UPLOAD_BYTES);
      if (body === 'too_large') {
        response.writeHead(413, secure).end();
        return;
      }
      const result = this.options.handlers.upload(body, token);
      if (result === 'unauthorized') response.writeHead(401, secure).end();
      else if (result === 'bad_type') response.writeHead(415, secure).end();
      else response.writeHead(201, { ...secure, 'content-type': 'application/json' }).end(JSON.stringify(result));
      return;
    }
    response.writeHead(404, secure).end();
  }
}

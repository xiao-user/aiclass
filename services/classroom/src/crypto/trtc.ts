import { createHmac } from 'node:crypto';
import { deflateSync } from 'node:zlib';
import type { TrtcConfig } from '../config.js';

function trtcBase64Url(buffer: Buffer): string {
  return buffer
    .toString('base64')
    .replace(/\+/g, '*')
    .replace(/\//g, '-')
    .replace(/=/g, '_');
}

export function generateTrtcUserSig(
  config: TrtcConfig,
  userId: string,
  nowSeconds = Math.floor(Date.now() / 1000),
): string {
  const expire = config.expireSeconds;
  const contentToSign =
    `TLS.identifier:${userId}\n` +
    `TLS.sdkappid:${config.sdkAppId}\n` +
    `TLS.time:${nowSeconds}\n` +
    `TLS.expire:${expire}\n`;
  const sig = createHmac('sha256', config.secretKey).update(contentToSign).digest('base64');
  const payload = JSON.stringify({
    'TLS.ver': '2.0',
    'TLS.identifier': userId,
    'TLS.sdkappid': config.sdkAppId,
    'TLS.expire': expire,
    'TLS.time': nowSeconds,
    'TLS.sig': sig,
  });
  return trtcBase64Url(deflateSync(Buffer.from(payload, 'utf8')));
}

export interface RtcSessionCredentials {
  readonly enabled: boolean;
  readonly sdkAppId: number;
  readonly strRoomId: string;
  readonly userId: string;
  readonly userSig: string;
  readonly role: 'anchor' | 'audience';
  readonly expiresAt: number;
}

export function issueTrtcCredentials(
  config: TrtcConfig,
  roomId: string,
  userId: string,
  role: 'anchor' | 'audience',
  nowSeconds = Math.floor(Date.now() / 1000),
): RtcSessionCredentials {
  return {
    enabled: true,
    sdkAppId: config.sdkAppId,
    strRoomId: roomId,
    userId,
    userSig: generateTrtcUserSig(config, userId, nowSeconds),
    role,
    expiresAt: (nowSeconds + config.expireSeconds) * 1000,
  };
}

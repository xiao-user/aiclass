import type { IpcMain, IpcMainInvokeEvent } from 'electron';
import { describe, expect, it } from 'vitest';
import { handleTrusted } from '../src/main/ipc';

const APP = 'app://board';
type Handler = (event: Pick<IpcMainInvokeEvent, 'senderFrame'>, ...args: unknown[]) => unknown;

function setup() {
  const handlers = new Map<string, Handler>();
  const ipcMain = { handle: (channel: string, fn: Handler) => handlers.set(channel, fn) } as unknown as Pick<
    IpcMain,
    'handle'
  >;
  let received: readonly unknown[] = [];
  handleTrusted(ipcMain, 'board:test', [APP], (args) => {
    received = args;
    return 'ok';
  });
  const invoke = (frame: unknown, ...args: unknown[]) =>
    handlers.get('board:test')!({ senderFrame: frame } as Pick<IpcMainInvokeEvent, 'senderFrame'>, ...args);
  return { invoke, received: () => received };
}

describe('handleTrusted', () => {
  it('我们页面的顶层框架能调用，参数原样交给处理函数（由它自己校验）', () => {
    const { invoke, received } = setup();
    expect(invoke({ url: 'app://board/index.html', parent: null }, 1, 'x')).toBe('ok');
    expect(received()).toEqual([1, 'x']);
  });

  it.each([
    ['别的来源', { url: 'https://evil.example/', parent: null }],
    ['子框架', { url: 'app://board/index.html', parent: {} }],
    ['框架已经没了', null],
  ])('%s：拒绝', (_name, frame) => {
    const { invoke } = setup();
    expect(() => invoke(frame)).toThrow(/拒绝/);
  });
});

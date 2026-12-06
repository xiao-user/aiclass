import { afterEach, describe, expect, it, vi } from 'vitest';

const mock = vi.hoisted(() => {
  type Listener = (event?: { preventDefault(): void }) => void;
  class Window {
    readonly options: Record<string, unknown>;
    readonly handlers = new Map<string, Listener>();
    static sequence = 0;
    readonly inputHandlers = new Map<
      string,
      (event: { preventDefault(): void }, input: { type: string; key: string }) => void
    >();
    readonly webContents = {
      on: (name: string, listener: (event: { preventDefault(): void }, input: { type: string; key: string }) => void) =>
        this.inputHandlers.set(name, listener),
      id: ++Window.sequence,
      isLoading: () => false,
      setBackgroundThrottling: vi.fn(),
    };
    readonly focus = vi.fn();
    visible = false;
    private bounds: { x: number; y: number; width: number; height: number };
    private background: string;
    constructor(options: Record<string, unknown>) {
      this.options = options;
      this.background = typeof options['backgroundColor'] === 'string' ? options['backgroundColor'] : '#000000';
      this.bounds = {
        x: Number(options['x']),
        y: Number(options['y']),
        width: Number(options['width']),
        height: Number(options['height']),
      };
    }
    once(name: string, listener: Listener) {
      this.handlers.set(name, listener);
    }
    on(name: string, listener: Listener) {
      this.handlers.set(name, listener);
    }
    getBounds() {
      return { ...this.bounds };
    }
    setBounds(bounds: typeof this.bounds) {
      this.bounds = bounds;
      this.handlers.get('resize')?.();
    }
    setBackgroundColor(color: string) {
      this.background = color;
    }
    getBackgroundColor() {
      return this.background;
    }
    isDestroyed() {
      return false;
    }
    isMinimized() {
      return false;
    }
    isVisible() {
      return this.visible;
    }
    show() {
      this.visible = true;
    }
    showInactive() {
      this.visible = true;
    }
    hide() {
      this.visible = false;
    }
    restore() {}
    setAlwaysOnTop() {}
    readonly setContentProtection = vi.fn((value: boolean) => {
      this.protected = value;
    });
    private protected = false;
    isContentProtected() {
      return this.protected;
    }
    setVisibleOnAllWorkspaces() {}
    loadURL() {
      return Promise.resolve();
    }
  }
  const primary = {
    id: 1,
    label: '讲台',
    size: { width: 1920, height: 1080 },
    bounds: { x: 0, y: 0, width: 1920, height: 1080 },
    workArea: { x: 0, y: 24, width: 1920, height: 1056 },
  };
  const secondary = {
    id: 2,
    label: '教室大屏',
    size: { width: 3840, height: 2160 },
    bounds: { x: -3840, y: 0, width: 3840, height: 2160 },
    workArea: { x: -3840, y: 0, width: 3840, height: 2160 },
  };
  const displays = [primary, secondary];
  const events = new Map<string, () => void>();
  return {
    Window,
    primary,
    secondary,
    displays,
    events,
  };
});
vi.mock('electron', () => ({
  BrowserWindow: mock.Window,
  systemPreferences: { getAnimationSettings: () => ({ prefersReducedMotion: true }) },
  screen: {
    getPrimaryDisplay: () => mock.primary,
    getAllDisplays: () => mock.displays,
    getDisplayMatching: (bounds: { x: number }) => (bounds.x < 0 ? mock.secondary : mock.primary),
    on: (event: string, listener: () => void) => mock.events.set(event, listener),
    removeListener: (event: string) => mock.events.delete(event),
  },
}));
import { BoardWindows } from '../src/main/board/windows';

const setups: BoardWindows[] = [];
function setup(platform?: NodeJS.Platform) {
  const windows = new BoardWindows({
    entry: 'app://board/index.html',
    preload: '/preload.js',
    devTools: false,
    screenInches: undefined,
    background: '#111113',
    headless: false,
    ...(platform ? { platform } : {}),
  });
  setups.push(windows);
  return windows;
}
afterEach(() => {
  for (const windows of setups.splice(0)) windows.dispose();
  mock.displays.splice(0, mock.displays.length, mock.primary, mock.secondary);
});

const native = (window: ReturnType<BoardWindows['open']>) => window as unknown as InstanceType<typeof mock.Window>;
const ready = (window: ReturnType<BoardWindows['open']>) => {
  native(window).handlers.get('ready-to-show')?.();
  const windows = setups.find((windows) => windows.all().includes(window));
  if (windows?.kindFor(window.webContents.id) === 'toolbar-panel')
    windows.sizeToolbarPanel(windows.state().toolbar.panel, window.getBounds().width, 240, window.webContents.id);
};

describe('独立工具窗口', () => {
  it('原生窗口底色只跟随当前不透明窗口，拒绝非法颜色和透明选区', () => {
    const windows = setup('win32');
    windows.start();
    const toolbar = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar')!;
    const classroom = windows.openMain();
    windows.beginCapture(classroom.webContents.id);
    const capture = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'capture')!;
    expect(windows.setSurfaceBackground(toolbar.webContents.id, '#ffffff')).toBe(true);
    expect(native(toolbar).getBackgroundColor()).toBe('#ffffff');
    expect(windows.setSurfaceBackground(classroom.webContents.id, '#0a0a0a')).toBe(true);
    expect(native(classroom).getBackgroundColor()).toBe('#0a0a0a');
    expect(windows.setSurfaceBackground(toolbar.webContents.id, 'not-a-color')).toBe(false);
    expect(windows.setSurfaceBackground(capture.webContents.id, '#ffffff')).toBe(false);
  });
  it('截图时只预热原生答案窗，松手后按内容测量显示且不更改当前工具', () => {
    const windows = setup('win32');
    const prepared = windows.open('practice');
    ready(prepared);
    windows.beginCapture(1);
    const capture = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'capture')!;
    const editor = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'capture-editor')!;
    ready(capture);
    ready(editor);
    windows.revealCapture();
    expect(editor.isVisible()).toBe(false);
    expect(native(editor).options['transparent']).toBe(false);
    expect(native(editor).options['hasShadow']).toBe(true);
    expect(native(editor).options['parent']).toBe(capture);
    expect(windows.captureExcluded).toBe(true);
    windows.openCaptureEditor({ x: 80, y: 80, width: 18, height: 18 });
    expect(editor.isVisible()).toBe(false);
    expect(windows.sizeCaptureEditor(editor.getBounds().width + 1, 360)).toBe(false);
    expect(windows.sizeCaptureEditor(editor.getBounds().width, 360)).toBe(true);
    expect(editor.isVisible()).toBe(true);
    expect(editor.getBounds().height).toBe(360);
    expect(windows.state().activeTool).toBe('practice');
    expect(windows.captureExcluded).toBe(true);
    windows.hideCaptureEditor();
    expect(editor.isVisible()).toBe(false);
    expect(windows.sizeCaptureEditor(editor.getBounds().width, 800)).toBe(false);
    windows.finishCapture();
    expect(prepared.isVisible()).toBe(true);
    expect(editor.isVisible()).toBe(false);
  });
  it('更多等待内容测量后显示；确认页缩高，旧面板/宽度/发送方与关闭后的报告无效', () => {
    const windows = setup();
    windows.start();
    const classroom = windows.openMain();
    windows.expandToolbar(true);
    const popup = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar-panel')!;
    native(popup).handlers.get('ready-to-show')?.();
    expect(popup.isVisible()).toBe(false);
    const width = popup.getBounds().width;
    expect(windows.sizeToolbarPanel('more', width, 280, classroom.webContents.id)).toBe(false);
    expect(windows.sizeToolbarPanel('more', width - 1, 280, popup.webContents.id)).toBe(false);
    expect(windows.sizeToolbarPanel('more', width, 280, popup.webContents.id)).toBe(true);
    expect(popup.getBounds().height).toBe(280);
    expect(popup.isVisible()).toBe(true);
    windows.expandToolbar(true, 'quit');
    expect(windows.sizeToolbarPanel('more', width, 400, popup.webContents.id)).toBe(false);
    expect(windows.sizeToolbarPanel('quit', width, 136, popup.webContents.id)).toBe(true);
    expect(popup.getBounds().height).toBe(136);
    windows.expandToolbar(false);
    const closed = popup.getBounds();
    expect(windows.sizeToolbarPanel('quit', width, 400, popup.webContents.id)).toBe(false);
    expect(popup.getBounds()).toEqual(closed);
    expect(popup.isVisible()).toBe(false);
    windows.expandToolbar(true);
    expect(popup.isVisible()).toBe(false);
    expect(windows.sizeToolbarPanel('more', width, 280, popup.webContents.id)).toBe(true);
    expect(popup.isVisible()).toBe(true);
  });
  it('Windows 选区窗显示前启用系统排除，每次恢复显示重新应用；普通工具不受影响', () => {
    const windows = setup('win32');
    const practice = windows.open('practice');
    ready(practice);
    windows.beginCapture(1);
    const capture = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'capture')!;
    expect(native(capture).setContentProtection).toHaveBeenCalledExactlyOnceWith(true);
    expect(capture.isVisible()).toBe(false);
    expect(windows.captureExcluded).toBe(true);
    ready(capture);
    windows.revealCapture();
    expect(native(capture).setContentProtection).toHaveBeenCalledTimes(2);
    expect(capture.isVisible()).toBe(true);
    windows.finishCapture();
    windows.beginCapture(1);
    windows.revealCapture();
    expect(native(capture).setContentProtection).toHaveBeenCalledTimes(3);
    expect(native(practice).setContentProtection).not.toHaveBeenCalled();
  });
  it.each(['practice', 'classroom'] as const)('选区结束恢复来源工具 %s 及原有排布', (kind) => {
    vi.useFakeTimers();
    try {
      const windows = setup();
      const practice = windows.open(kind);
      const toolbar = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar')!;
      ready(practice);
      ready(toolbar);
      const bounds = practice.getBounds();
      windows.beginCapture(1);
      const capture = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'capture')!;
      ready(capture);
      expect(native(capture).options['transparent']).toBe(true);
      expect(native(practice).options['transparent']).not.toBe(true);
      expect(capture.isVisible()).toBe(false);
      expect(practice.isVisible()).toBe(false);
      expect(toolbar.isVisible()).toBe(false);
      expect(capture.getBounds()).toEqual(mock.primary.bounds);
      expect(practice.getBounds()).toEqual(bounds);
      windows.revealCapture();
      expect(capture.isVisible()).toBe(true);
      windows.finishCapture();
      expect(capture.isVisible()).toBe(false);
      expect(practice.getBounds()).toEqual(bounds);
      expect(practice.isVisible()).toBe(true);
      expect(toolbar.isVisible()).toBe(true);
      expect(windows.state().activeTool).toBe(kind);
    } finally {
      vi.useRealTimers();
    }
  });
  it('切换工具先唤回后台窗口，当前工具再次点击才收起，恢复复用原实例', () => {
    const windows = setup();
    const canvas = windows.open('canvas');
    ready(canvas);
    const practice = windows.open('practice');
    ready(practice);
    const bounds = canvas.getBounds();
    windows.toggle('canvas');
    expect(canvas.isVisible()).toBe(true);
    expect(native(canvas).focus).toHaveBeenCalledTimes(2);
    expect(windows.state().activeTool).toBe('canvas');
    expect(practice.isVisible()).toBe(true);
    windows.toggle('canvas');
    expect(canvas.isVisible()).toBe(false);
    expect(practice.isVisible()).toBe(true);
    expect(windows.state().windows.find((item) => item.kind === 'toolbar')?.visible).toBe(true);
    windows.toggle('canvas');
    expect(canvas.isVisible()).toBe(true);
    expect(canvas.getBounds()).toEqual(bounds);
    expect(windows.open('canvas')).toBe(canvas);
    expect(windows.all()).toHaveLength(3);
  });
  it('原生内容焦点决定当前工具，控制条与更多面板的焦点不覆盖它', () => {
    const windows = setup();
    const prepared = windows.open('practice');
    ready(prepared);
    const canvas = windows.open('canvas');
    ready(canvas);
    native(prepared).handlers.get('focus')?.();
    const toolbar = windows.open('toolbar');
    ready(toolbar);
    native(toolbar).handlers.get('focus')?.();
    expect(windows.state().activeTool).toBe('practice');
    windows.toggle('canvas');
    expect(canvas.isVisible()).toBe(true);
    windows.expandToolbar(true);
    const popup = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar-panel')!;
    ready(popup);
    native(popup).handlers.get('focus')?.();
    windows.toggle('practice');
    expect(prepared.isVisible()).toBe(true);
    expect(canvas.isVisible()).toBe(true);
    native(toolbar).handlers.get('focus')?.();
    windows.toggle('practice');
    expect(prepared.isVisible()).toBe(false);
    expect(canvas.isVisible()).toBe(true);
  });
  it('当前工具被系统最小化时仍恢复，而不是再次收起', () => {
    const windows = setup();
    const prepared = windows.open('practice');
    ready(prepared);
    vi.spyOn(native(prepared), 'isMinimized').mockReturnValue(true);
    const restore = vi.spyOn(native(prepared), 'restore');
    windows.toggle('practice');
    expect(restore).toHaveBeenCalledOnce();
    expect(prepared.isVisible()).toBe(true);
    expect(windows.open('practice')).toBe(prepared);
  });
  it('首次点入口按需创建，加载中再点收起，加载完成不自行弹回', () => {
    const windows = setup();
    windows.toggle('timer');
    const timer = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'timer')!;
    windows.toggle('timer');
    ready(timer);
    expect(timer.isVisible()).toBe(false);
    windows.toggle('timer');
    expect(timer.isVisible()).toBe(true);
    expect(windows.all().filter((window) => windows.kindFor(window.webContents.id) === 'timer')).toHaveLength(1);
  });

  it('独立弹窗显示期间控制条边界不变，关闭再开复用原弹窗', () => {
    const windows = setup();
    const canvas = windows.open('canvas');
    ready(canvas);
    const toolbar = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar')!;
    const original = toolbar.getBounds();
    const canvasBounds = canvas.getBounds();
    windows.expandToolbar(true);
    const popup = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar-panel')!;
    ready(popup);
    expect(toolbar.getBounds()).toEqual(original);
    expect(native(popup).options['parent']).toBe(toolbar);
    expect(popup.getBounds().y + popup.getBounds().height).toBe(original.y - 4);
    expect(popup.isVisible()).toBe(true);
    windows.expandToolbar(false);
    expect(popup.isVisible()).toBe(false);
    expect(toolbar.getBounds()).toEqual(original);
    windows.expandToolbar(true);
    expect(windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar-panel')).toBe(popup);
    windows.foldToolbar(true);
    expect(popup.isVisible()).toBe(false);
    expect(toolbar.getBounds().width).toBeLessThan(original.width);
    expect(windows.state(toolbar.webContents.id).toolbar.folded).toBe(true);
    windows.expandToolbar(true);
    expect(windows.state(toolbar.webContents.id).toolbar.folded).toBe(true);
    windows.expandToolbar(false);
    windows.foldToolbar(false);
    expect(toolbar.getBounds()).toEqual(original);
    expect(canvas.getBounds()).toEqual(canvasBounds);
    expect(canvas.isVisible()).toBe(true);
  });
  it('面板开着或折叠时换屏/拔屏仍保持可见，并恢复正确尺寸', () => {
    const windows = setup();
    windows.start();
    const toolbar = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar')!;
    windows.expandToolbar(true);
    windows.moveToDisplay(2, toolbar.webContents.id);
    expect(toolbar.getBounds().height).toBe(80);
    const popup = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar-panel')!;
    expect(popup.getBounds().x).toBeLessThan(0);
    expect(toolbar.getBounds().x).toBeLessThan(0);
    windows.foldToolbar(true);
    mock.displays.splice(1, 1);
    mock.events.get('display-removed')?.();
    expect(toolbar.getBounds().x).toBeGreaterThanOrEqual(0);
    expect(windows.state(toolbar.webContents.id).toolbar.folded).toBe(true);
    expect(toolbar.getBounds().width).toBeLessThan(400);
    windows.foldToolbar(false);
    expect(toolbar.getBounds().width).toBe(1040);
  });
  it('工具条移动时弹窗跟随，失焦和系统关闭只关闭弹窗', () => {
    const windows = setup();
    windows.start();
    const toolbar = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar')!;
    windows.expandToolbar(true);
    const popup = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar-panel')!;
    ready(popup);
    const before = popup.getBounds();
    const anchor = toolbar.getBounds();
    toolbar.setBounds({ ...anchor, x: anchor.x + 80 });
    expect(popup.getBounds().x - before.x).toBe(80);
    const escape = { preventDefault: vi.fn() };
    native(popup).inputHandlers.get('before-input-event')?.(escape, { type: 'keyDown', key: 'Escape' });
    expect(escape.preventDefault).toHaveBeenCalledOnce();
    expect(popup.isVisible()).toBe(false);
    windows.expandToolbar(true);
    native(popup).handlers.get('blur')?.();
    expect(popup.isVisible()).toBe(false);
    expect(windows.state(toolbar.webContents.id).toolbar.panelOpen).toBe(false);
    windows.expandToolbar(true, 'quit');
    expect(windows.state(popup.webContents.id).toolbar.panel).toBe('quit');
    const preventDefault = vi.fn();
    native(popup).handlers.get('close')?.({ preventDefault });
    expect(preventDefault).toHaveBeenCalledOnce();
    expect(popup.isVisible()).toBe(false);
    expect(toolbar.getBounds()).toEqual({ ...anchor, x: anchor.x + 80 });
    windows.expandToolbar(true);
    expect(windows.state(popup.webContents.id).toolbar.panel).toBe('more');
  });
  it('弹窗里的屏幕选择移动控制条，其他工具窗口不跟着移动', () => {
    const windows = setup();
    const canvas = windows.open('canvas');
    const canvasBounds = canvas.getBounds();
    windows.expandToolbar(true);
    const popup = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar-panel')!;
    expect(windows.moveToDisplay(2, popup.webContents.id)).toBe(true);
    expect(popup.getBounds().x).toBeLessThan(0);
    expect(canvas.getBounds()).toEqual(canvasBounds);
  });
  it('控制条左右停靠只改变自身，计时也是独立单实例窗口', () => {
    const windows = setup();
    const timer = windows.open('timer');
    ready(timer);
    const timerBounds = timer.getBounds();
    const toolbar = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar')!;
    windows.anchorToolbar('right');
    expect(toolbar.getBounds().x).toBeGreaterThan(mock.primary.workArea.width / 3);
    windows.anchorToolbar('left');
    expect(toolbar.getBounds().x).toBe(16);
    expect(timer.getBounds()).toEqual(timerBounds);
    expect(windows.open('timer')).toBe(timer);
    expect(windows.state(toolbar.webContents.id).activeTool).toBe('timer');
    native(toolbar).handlers.get('focus')?.();
    expect(windows.state(toolbar.webContents.id).activeTool).toBe('timer');
  });

  it('控制条、画布、答题均为单实例顶层窗口，打开一个不隐藏另一个', () => {
    const windows = setup();
    const canvas = windows.open('canvas');
    ready(canvas);
    const practice = windows.open('practice');
    ready(practice);
    const toolbar = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar')!;
    ready(toolbar);
    expect(windows.all()).toHaveLength(3);
    expect(windows.open('canvas')).toBe(canvas);
    expect(windows.all()).toHaveLength(3);
    for (const window of [canvas, practice, toolbar]) {
      expect(window.isVisible()).toBe(true);
      expect(native(window).options['parent']).toBeUndefined();
      expect(native(window).options['frame']).toBe(false);
    }
    expect(native(canvas).options['alwaysOnTop']).toBeUndefined();
    expect(native(toolbar).options['alwaysOnTop']).toBe(true);
  });
  it('收起或系统关闭只隐藏目标，恢复使用原页面和尺寸', () => {
    const windows = setup();
    const canvas = windows.open('canvas');
    ready(canvas);
    const practice = windows.open('practice');
    ready(practice);
    const bounds = canvas.getBounds();
    const preventDefault = vi.fn();
    native(canvas).handlers.get('close')?.({ preventDefault });
    expect(preventDefault).toHaveBeenCalledOnce();
    expect(canvas.isVisible()).toBe(false);
    expect(practice.isVisible()).toBe(true);
    expect(windows.open('canvas')).toBe(canvas);
    expect(canvas.getBounds()).toEqual(bounds);
    windows.prepareToQuit();
    preventDefault.mockClear();
    native(canvas).handlers.get('close')?.({ preventDefault });
    expect(preventDefault).not.toHaveBeenCalled();
  });
  it('加载中收起窗口，ready-to-show 不会再次弹出', () => {
    const windows = setup();
    const canvas = windows.open('canvas');
    windows.hide(canvas.webContents.id);
    ready(canvas);
    expect(canvas.isVisible()).toBe(false);
    windows.open('canvas');
    expect(canvas.isVisible()).toBe(true);
  });
  it('移动和铺满仅影响发出命令的窗口；拔屏回退不带走其他窗口', () => {
    const windows = setup();
    const canvas = windows.open('canvas');
    const practice = windows.open('practice');
    const practiceBounds = practice.getBounds();
    windows.setMode('full', canvas.webContents.id);
    expect(windows.moveToDisplay(2, canvas.webContents.id)).toBe(true);
    expect(canvas.getBounds().x).toBe(mock.secondary.workArea.x);
    expect(canvas.getBounds().height).toBeLessThan(mock.secondary.workArea.height);
    expect(practice.getBounds()).toEqual(practiceBounds);
    expect(windows.state(canvas.webContents.id).displays.find((item) => item.current)?.id).toBe(2);
    expect(windows.state(practice.webContents.id).displays.find((item) => item.current)?.id).toBe(1);
    mock.displays.splice(1, 1);
    mock.events.get('display-removed')?.();
    expect(canvas.getBounds().x).toBe(0);
    expect(practice.getBounds()).toEqual(practiceBounds);
    expect(windows.moveToDisplay(999, canvas.webContents.id)).toBe(false);
  });
  it('同屏并排不隐藏课堂或控制条；返回课件才收起全部内容窗口', () => {
    const windows = setup();
    windows.start();
    const classroom = windows.openMain();
    ready(classroom);
    windows.arrange();
    const canvas = windows.open('canvas');
    ready(canvas);
    const practice = windows.open('practice');
    ready(practice);
    expect(canvas.getBounds().x + canvas.getBounds().width).toBeLessThan(practice.getBounds().x);
    expect(classroom.isVisible()).toBe(true);
    windows.returnToCourseware();
    for (const kind of ['classroom', 'canvas', 'practice'] as const)
      expect(windows.state().windows.find((item) => item.kind === kind)?.visible).toBe(false);
    expect(windows.state().windows.find((item) => item.kind === 'toolbar')?.visible).toBe(true);
  });
  it('投屏时保持画布后台导出，停止投屏后恢复节流', () => {
    const windows = setup();
    const canvas = native(windows.open('canvas'));
    windows.setCanvasStreaming(true);
    expect(canvas.webContents.setBackgroundThrottling).toHaveBeenLastCalledWith(false);
    windows.setCanvasStreaming(false);
    expect(canvas.webContents.setBackgroundThrottling).toHaveBeenLastCalledWith(true);
  });
  it('窗口的毫米参数按各自显示器计算', () => {
    const windows = new BoardWindows({
      entry: 'app://board/index.html',
      preload: '/preload.js',
      devTools: false,
      screenInches: 86,
      background: '#111113',
      headless: false,
    });
    setups.push(windows);
    const canvas = windows.open('canvas');
    const practice = windows.open('practice');
    windows.moveToDisplay(2, canvas.webContents.id);
    expect(windows.state(canvas.webContents.id).mm).toBeCloseTo(windows.state(practice.webContents.id).mm * 2);
  });
});

it('折叠短条居中，移动后展开以短条中心恢复', () => {
  const windows = setup();
  windows.start();
  const toolbar = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar')!;
  const base = toolbar.getBounds();
  windows.foldToolbar(true);
  const folded = toolbar.getBounds();
  expect(folded.width).toBe(200);
  expect(folded.height).toBe(64);
  expect(folded.x + folded.width / 2).toBe(base.x + base.width / 2);
  expect(folded.y + folded.height).toBe(base.y + base.height);
  toolbar.setBounds({ ...folded, x: folded.x + 60 });
  windows.foldToolbar(false);
  expect(toolbar.getBounds()).toEqual({ ...base, x: base.x + 60 });
});

it.each(['darwin', 'win32'] as const)('控制条与课堂共用不透明原生阴影窗口，收放恢复原边界：%s', (platform) => {
  const windows = setup(platform);
  windows.start();
  const toolbar = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar')!;
  const classroom = windows.openMain();
  const bounds = toolbar.getBounds();
  for (const option of ['transparent', 'hasShadow', 'roundedCorners', 'backgroundColor'])
    expect(native(toolbar).options[option]).toBe(native(classroom).options[option]);
  expect(native(toolbar).options['transparent']).toBe(false);
  expect(native(toolbar).options['hasShadow']).toBe(true);
  expect(native(toolbar).options['roundedCorners']).toBe(true);
  expect(bounds.width).toBe(1040);
  expect(bounds.height).toBe(80);
  windows.foldToolbar(true);
  expect(toolbar.getBounds().width).toBe(200);
  windows.foldToolbar(false);
  expect(toolbar.getBounds()).toEqual(bounds);
});

it('收起状态要求立即投递，随后才开始缩窗', () => {
  const windows = setup();
  windows.start();
  const toolbar = windows.all().find((window) => windows.kindFor(window.webContents.id) === 'toolbar')!;
  const expandedWidth = toolbar.getBounds().width;
  const updates: { folded: boolean; width: number; immediate: boolean }[] = [];
  windows.onChange((immediate) =>
    updates.push({
      folded: windows.state(toolbar.webContents.id).toolbar.folded,
      width: toolbar.getBounds().width,
      immediate: immediate === true,
    }),
  );
  windows.foldToolbar(true);
  expect(updates.find((state) => state.folded)?.width).toBe(expandedWidth);
  expect(updates.find((state) => state.folded)?.immediate).toBe(true);
  expect(toolbar.getBounds().width).toBe(200);
});

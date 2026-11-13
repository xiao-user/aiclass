// 大屏端的两个窗口：全屏主窗口，和平时盖在希沃白板上的置顶小工具条（ADR-8、D 的 US-2）。
// 两个窗口加载同一个页面，用 #toolbar 区分；页面里按毫米排版，每毫米多少像素从地址参数 mm 传进去（D 第 5.2 节）。
import { BrowserWindow, screen } from 'electron';
import { secureWindowOptions } from '../security';

export interface WindowSetup {
  readonly entry: string;
  readonly preload: string;
  readonly devTools: boolean;
  /** 屏幕对角线英寸（安装时选，默认 86）；开发时不按真实尺寸算。 */
  readonly screenInches: number | undefined;
  readonly background: string;
  /** 端到端测试：窗口照常创建、照常绘制，但不显示。 */
  readonly headless: boolean;
}

/** 每毫米多少个 CSS 像素：按屏幕对角线和长宽比算物理宽度，Windows 的显示缩放已经算在工作区尺寸里了。 */
export function pixelsPerMm(setup: WindowSetup): number {
  // 开发时窗口当一块约 1.3 米宽的小屏看（每毫米 1 像素），字不至于小到看不清
  if (setup.screenInches === undefined) return 1;
  const { width, height } = screen.getPrimaryDisplay().size;
  const diagonal = Math.hypot(width, height);
  const widthMm = setup.screenInches * 25.4 * (width / diagonal);
  return width / widthMm;
}

function withScale(setup: WindowSetup, hash: string): string {
  const url = new URL(setup.entry);
  url.searchParams.set('mm', pixelsPerMm(setup).toFixed(4));
  url.hash = hash;
  return url.toString();
}

export class BoardWindows {
  private readonly setup: WindowSetup;
  private mainWindow: BrowserWindow | undefined;
  private toolbarWindow: BrowserWindow | undefined;
  mode: 'toolbar' | 'full' = 'full';

  constructor(setup: WindowSetup) {
    this.setup = setup;
  }

  all(): BrowserWindow[] {
    return [this.mainWindow, this.toolbarWindow].filter(
      (window): window is BrowserWindow => window !== undefined && !window.isDestroyed(),
    );
  }

  openMain(): BrowserWindow {
    if (this.mainWindow !== undefined && !this.mainWindow.isDestroyed()) return this.mainWindow;
    const work = screen.getPrimaryDisplay().workArea;
    const window = new BrowserWindow(
      secureWindowOptions(
        {
          x: work.x,
          y: work.y,
          width: this.setup.screenInches === undefined ? Math.min(1280, work.width) : work.width,
          height: this.setup.screenInches === undefined ? Math.min(820, work.height) : work.height,
          show: false,
          backgroundColor: this.setup.background,
          autoHideMenuBar: true,
        },
        { preload: this.setup.preload, devTools: this.setup.devTools },
      ),
    );
    window.once('ready-to-show', () => {
      if (this.mode === 'full' && !this.setup.headless) window.show();
    });
    window.on('closed', () => {
      this.mainWindow = undefined;
    });
    void window.loadURL(withScale(this.setup, ''));
    this.mainWindow = window;
    return window;
  }

  private openToolbar(): BrowserWindow {
    if (this.toolbarWindow !== undefined && !this.toolbarWindow.isDestroyed()) return this.toolbarWindow;
    const work = screen.getPrimaryDisplay().workArea;
    const mm = pixelsPerMm(this.setup);
    const width = Math.round(Math.min(work.width, Math.max(560, 600 * mm)));
    const height = Math.round(Math.max(72, 44 * mm));
    const window = new BrowserWindow(
      secureWindowOptions(
        {
          x: Math.round(work.x + (work.width - width) / 2),
          y: Math.round(work.y + work.height - height - 16),
          width,
          height,
          frame: false,
          resizable: false,
          movable: true,
          minimizable: false,
          maximizable: false,
          fullscreenable: false,
          skipTaskbar: true,
          alwaysOnTop: true,
          show: false,
          backgroundColor: this.setup.background,
        },
        { preload: this.setup.preload, devTools: this.setup.devTools },
      ),
    );
    // 盖在全屏的希沃白板上面：用最高的置顶层级（ADR-8 技术验证第 1 项要在真机上确认）
    window.setAlwaysOnTop(true, 'screen-saver');
    window.setVisibleOnAllWorkspaces(true);
    window.once('ready-to-show', () => {
      if (this.mode === 'toolbar' && !this.setup.headless) window.showInactive();
    });
    window.on('closed', () => {
      this.toolbarWindow = undefined;
    });
    void window.loadURL(withScale(this.setup, 'toolbar'));
    this.toolbarWindow = window;
    return window;
  }

  setMode(mode: 'toolbar' | 'full'): void {
    this.mode = mode;
    if (this.setup.headless) {
      this.openMain();
      this.openToolbar();
      return;
    }
    if (mode === 'toolbar') {
      const toolbar = this.openToolbar();
      if (!toolbar.webContents.isLoading()) toolbar.showInactive();
      this.mainWindow?.hide();
    } else {
      const main = this.openMain();
      if (!main.webContents.isLoading()) {
        main.show();
        main.focus();
      }
      this.toolbarWindow?.hide();
    }
  }

  /** 截屏前把自己的窗口都藏起来，截完再恢复。 */
  async hiddenWhile<T>(task: () => Promise<T>): Promise<T> {
    if (this.setup.headless) return task();
    const visible = this.all().filter((window) => window.isVisible());
    for (const window of visible) window.hide();
    await new Promise((resolve) => setTimeout(resolve, 200));
    try {
      return await task();
    } finally {
      for (const window of visible) {
        if (window === this.toolbarWindow) window.showInactive();
        else window.show();
      }
    }
  }

  focusCurrent(): void {
    const window = this.mode === 'toolbar' ? this.toolbarWindow : this.mainWindow;
    if (window === undefined) return;
    if (window.isMinimized()) window.restore();
    window.show();
  }
}

import { BrowserWindow, screen, systemPreferences, type Display } from 'electron';
import type { WindowView } from '../../shared/board-view';
import { supportsWindowsCaptureExclusion } from '../../shared/capture-platform';
import {
  WINDOW_KINDS,
  type ContentWindowKind,
  type ToolbarOrientation,
  type ToolbarPanelKind,
  type WindowKind,
  type WindowMode,
  type WindowRole,
} from '../../shared/commands';
import { secureWindowOptions } from '../security';
import {
  fitBounds,
  toolbarBounds,
  toolbarPresentationBounds,
  toolbarPopupBounds,
  windowedBounds,
  type Bounds,
} from './window-bounds';

export interface WindowSetup {
  readonly platform?: NodeJS.Platform;
  readonly systemVersion?: string;
  readonly entry: string;
  readonly preload: string;
  readonly devTools: boolean;
  readonly screenInches: number | undefined;
  readonly background: string;
  readonly headless: boolean;
  readonly idleHibernateMs?: number;
  readonly onRendererGone?: (kind: WindowRole, details: { readonly reason: string; readonly exitCode: number }) => void;
}
interface ToolWindow {
  readonly kind: WindowRole;
  readonly window: BrowserWindow;
  displayId: number;
  mode: WindowMode;
  previousBounds?: Bounds;
  visible: boolean;
  ready: boolean;
  hiddenAt?: number | undefined;
}
const TITLES: Record<WindowRole, string> = {
  classroom: 'AIClass · 课堂',
  quiz: 'AIClass · 随堂测练',
  interactive: 'AIClass · 互动答题',
  canvas: 'AIClass · 画布',
  timer: 'AIClass · 计时',
  toolbar: 'AIClass · 控制条',
  'toolbar-panel': 'AIClass · 更多',
  capture: 'AIClass · 屏幕选区',
};
export function pixelsPerMm(setup: WindowSetup, display = screen.getPrimaryDisplay()): number {
  if (setup.screenInches === undefined) return 1;
  return Math.max(0.85, Math.hypot(display.size.width, display.size.height) / (setup.screenInches * 25.4));
}

export class BoardWindows {
  private readonly entries = new Map<WindowRole, ToolWindow>();
  private readonly setup: WindowSetup;
  private quitting = false;
  private focused: WindowRole = 'classroom';
  private activeTool: WindowKind = 'classroom';
  private lastPracticeKind: 'quiz' | 'interactive' = 'quiz';
  private toolbarFolded = false;
  private toolbarOrientation: ToolbarOrientation = 'horizontal';
  private readonly toolbarPositions = new Map<ToolbarOrientation, { displayId: number; bounds: Bounds }>();
  private toolbarResizeTimer: ReturnType<typeof setTimeout> | undefined;
  private toolbarPanelOpen = false;
  private toolbarPanel: ToolbarPanelKind = 'more';
  private toolbarPanelSize: { panel: ToolbarPanelKind; width: number; height: number } | undefined;
  private toolbarBase: Bounds | undefined;
  private resizingToolbar = false;
  private captureRestore: { visible: WindowRole[] } | undefined;
  private capturePreparing = false;
  private idleSweepTimer: ReturnType<typeof setInterval> | undefined;
  private changed: (immediate?: boolean) => void = () => {};
  constructor(setup: WindowSetup) {
    this.setup = setup;
    screen.on('display-removed', this.displaysChanged);
    screen.on('display-metrics-changed', this.displaysChanged);
    screen.on('display-added', this.displaysChanged);
    const ttl = setup.idleHibernateMs ?? 20 * 60 * 1000;
    if (ttl > 0 && !setup.headless) {
      this.idleSweepTimer = setInterval(() => this.hibernateIdle(), Math.min(ttl, 5 * 60 * 1000));
      this.idleSweepTimer.unref();
    }
  }
  onChange(listener: (immediate?: boolean) => void): void {
    this.changed = listener;
  }
  private display(entry?: ToolWindow): Display {
    return screen.getAllDisplays().find((display) => display.id === entry?.displayId) ?? screen.getPrimaryDisplay();
  }
  private work(display: Display): Bounds {
    const mm = pixelsPerMm(this.setup, display);
    const reserved = toolbarBounds(display.workArea, mm).height + 24;
    return { ...display.workArea, height: Math.max(1, display.workArea.height - reserved) };
  }
  private forSender(senderId?: number): ToolWindow | undefined {
    return [...this.entries.values()].find((entry) => entry.window.webContents.id === senderId);
  }
  kindFor(senderId?: number): WindowRole {
    return this.forSender(senderId)?.kind ?? 'classroom';
  }
  setSurfaceBackground(senderId: number | undefined, color: string): boolean {
    const entry = this.forSender(senderId);
    if (entry === undefined || entry.kind === 'capture' || !/^#[0-9a-f]{6}$/i.test(color)) return false;
    entry.window.setBackgroundColor(color);
    return true;
  }
  displayFor(senderId?: number): Display {
    return this.display(this.forSender(senderId));
  }
  state(senderId?: number): WindowView {
    const entry = this.forSender(senderId) ?? this.entries.get('classroom');
    const kind = entry?.kind ?? 'classroom';
    const display = this.display(entry);
    return {
      kind,
      activeTool: this.activeTool,
      toolbar: {
        orientation: this.toolbarOrientation,
        folded: this.toolbarFolded,
        panelOpen: this.toolbarPanelOpen,
        panel: this.toolbarPanel,
      },
      mode: entry?.mode ?? 'windowed',
      mm: pixelsPerMm(this.setup, display),
      windows: WINDOW_KINDS.map((key) => ({
        kind: key,
        open: this.entries.has(key),
        visible: this.entries.get(key)?.visible ?? false,
        focused: key === this.focused && (this.entries.get(key)?.visible ?? false),
      })),
      displays: screen.getAllDisplays().map((item, index) => ({
        id: item.id,
        label: item.label || `屏幕 ${index + 1}`,
        current: item.id === display.id,
      })),
    };
  }
  all(): BrowserWindow[] {
    return [...this.entries.values()].map((entry) => entry.window);
  }
  activeWindows(): BrowserWindow[] {
    return [...this.entries.values()]
      .filter((entry) => entry.visible || (entry.kind === 'capture' && this.selectingScreen))
      .map((entry) => entry.window);
  }
  get selectingScreen(): boolean {
    return this.captureRestore !== undefined && this.entries.get('capture')?.visible === true;
  }
  private get winCaptureExclusionSupported(): boolean {
    if ((this.setup.platform ?? process.platform) !== 'win32') return false;
    const version =
      this.setup.systemVersion ??
      (process.platform === 'win32' && typeof process.getSystemVersion === 'function'
        ? process.getSystemVersion()
        : '10.0.22631');
    return supportsWindowsCaptureExclusion(version);
  }
  get captureExcluded(): boolean {
    if ((this.setup.platform ?? process.platform) !== 'win32') return false;
    const entry = this.entries.get('capture');
    return entry === undefined || entry.window.isContentProtected() === true || !entry.window.isVisible();
  }
  private readonly displaysChanged = (): void => {
    for (const entry of this.entries.values()) {
      const display = this.display(entry);
      entry.displayId = display.id;
      const bounds = entry.window.getBounds();
      if (entry.kind === 'toolbar-panel') continue;
      if (entry.kind === 'toolbar') {
        this.toolbarBase = toolbarBounds(
          display.workArea,
          pixelsPerMm(this.setup, display),
          this.toolbarBase ?? bounds,
          this.toolbarOrientation,
        );
        this.resizeToolbar();
      } else entry.window.setBounds(entry.mode === 'full' ? this.work(display) : fitBounds(bounds, this.work(display)));
    }
    this.positionToolbarPanel();
    this.changed();
  };
  private show(entry: ToolWindow): void {
    if (this.setup.headless || !entry.ready || !entry.visible || this.capturePreparing) return;
    const win32 = (this.setup.platform ?? process.platform) === 'win32';
    const widthMismatch =
      this.toolbarPanelSize !== undefined &&
      (win32
        ? Math.abs(this.toolbarPanelSize.width - entry.window.getBounds().width) > 4
        : this.toolbarPanelSize.width !== entry.window.getBounds().width);
    if (entry.kind === 'toolbar-panel' && (this.toolbarPanelSize?.panel !== this.toolbarPanel || widthMismatch)) return;
    if (entry.kind === 'capture' && this.winCaptureExclusionSupported) entry.window.setContentProtection(true);
    if (entry.window.isMinimized()) entry.window.restore();
    if (entry.kind === 'toolbar') {
      if (win32) entry.window.setAlwaysOnTop?.(true, 'floating');
      entry.window.showInactive();
      if (win32) entry.window.moveTop?.();
    } else {
      if (entry.kind === 'toolbar-panel' && win32) entry.window.setAlwaysOnTop?.(true, 'pop-up-menu');
      entry.window.show();
      entry.window.focus();
      if (win32 && entry.kind !== 'toolbar-panel' && entry.kind !== 'capture') {
        const toolbarEntry = this.entries.get('toolbar');
        if (toolbarEntry?.ready && toolbarEntry.visible && !this.capturePreparing) {
          toolbarEntry.window.setAlwaysOnTop?.(true, 'floating');
          toolbarEntry.window.moveTop?.();
        }
      }
    }
  }
  open(kind: WindowKind): BrowserWindow {
    this.expandToolbar(false);
    return this.openManaged(kind);
  }
  private openManaged(kind: WindowRole, background = false): BrowserWindow {
    let entry = this.entries.get(kind);
    const createdNow = entry === undefined;
    if (entry === undefined) {
      const popup = kind === 'toolbar-panel';
      const toolbarEntry = this.entries.get('toolbar');
      const display = this.display(popup ? toolbarEntry : this.entries.get(this.focused));
      const toolbar = kind === 'toolbar';
      // ScreenCaptureKit can grow non-resizable windows on first capture (Electron #55908).
      const macToolbar = toolbar && (this.setup.platform ?? process.platform) === 'darwin';
      const capture = kind === 'capture';
      const floating = toolbar || popup || capture;
      const bounds =
        popup && toolbarEntry !== undefined
          ? toolbarPopupBounds(
              display.workArea,
              toolbarEntry.window.getBounds(),
              pixelsPerMm(this.setup, display),
              this.toolbarPanelAnchor,
              undefined,
              this.toolbarOrientation,
            )
          : toolbar
            ? toolbarBounds(display.workArea, pixelsPerMm(this.setup, display), undefined, this.toolbarOrientation)
            : kind === 'timer'
              ? windowedBounds(this.work(display), {
                  x: 0,
                  y: 0,
                  width: Math.round(560 * pixelsPerMm(this.setup, display)),
                  height: Math.round(430 * pixelsPerMm(this.setup, display)),
                })
              : kind === 'quiz' || kind === 'interactive'
                ? windowedBounds(this.work(display), {
                    x: 0,
                    y: 0,
                    width: Math.round(1360 * pixelsPerMm(this.setup, display)),
                    height: Math.round(860 * pixelsPerMm(this.setup, display)),
                  })
                : windowedBounds(this.work(display));
      const window = new BrowserWindow(
        secureWindowOptions(
          {
            ...bounds,
            title: TITLES[kind],
            frame: false,
            resizable: !floating || macToolbar,
            minWidth: Math.min(toolbar ? 1 : floating ? 160 : 380, bounds.width),
            minHeight: Math.min(toolbar ? 1 : floating ? 64 : 360, bounds.height),
            show: false,
            backgroundColor: capture ? '#00000000' : this.setup.background,
            transparent: capture,
            hasShadow: !capture,
            roundedCorners: !capture,
            autoHideMenuBar: true,
            ...(popup && (this.setup.platform ?? process.platform) === 'darwin' && toolbarEntry !== undefined
              ? { parent: toolbarEntry.window }
              : {}),
            ...(floating
              ? { alwaysOnTop: true, skipTaskbar: true, minimizable: false, maximizable: false, fullscreenable: false }
              : {}),
          },
          { preload: this.setup.preload, devTools: this.setup.devTools },
        ),
      );
      if (capture && this.winCaptureExclusionSupported) window.setContentProtection(true);
      entry = {
        kind,
        window,
        displayId: display.id,
        mode: toolbar ? 'toolbar' : 'windowed',
        visible: !background,
        ready: false,
        ...(background ? { hiddenAt: Date.now() } : {}),
      };
      const created = entry;
      this.entries.set(kind, created);
      if (toolbar) this.toolbarBase = bounds;
      if (macToolbar) window.on('will-resize', (event) => event.preventDefault());
      if (floating) window.setVisibleOnAllWorkspaces(true, { skipTransformProcessType: true });
      if (popup) {
        window.on('blur', () => this.expandToolbar(false));
        window.webContents.on('before-input-event', (event, input) => {
          if (input.type === 'keyDown' && input.key === 'Escape') {
            event.preventDefault();
            this.expandToolbar(false);
          }
        });
      }
      const markReady = () => {
        if (created.ready || window.isDestroyed()) return;
        created.ready = true;
        this.show(created);
        this.changed();
      };
      window.once('ready-to-show', markReady);
      if (toolbar) {
        window.webContents.once?.('did-finish-load', () => {
          const timer = setTimeout(markReady, 400);
          timer.unref();
        });
      }
      window.on('close', (event) => {
        if (this.quitting) return;
        event.preventDefault();
        if (popup) this.expandToolbar(false);
        else if (kind !== 'toolbar') this.hide(window.webContents.id);
      });
      window.on('closed', () => {
        if (this.entries.get(kind) === created) this.entries.delete(kind);
        this.changed();
      });
      window.webContents.on('render-process-gone', (_event, details) => {
        if (this.quitting || details.reason === 'clean-exit') return;
        const wasVisible = created.visible;
        this.setup.onRendererGone?.(kind, { reason: details.reason, exitCode: details.exitCode });
        if (this.entries.get(kind) === created) this.entries.delete(kind);
        if (!window.isDestroyed()) window.destroy?.();
        if (wasVisible || kind === 'toolbar') {
          this.openManaged(kind, false);
        } else {
          this.changed();
        }
      });
      window.on('focus', () => {
        this.focused = kind;
        if (kind !== 'toolbar' && kind !== 'toolbar-panel' && kind !== 'capture') this.activeTool = kind;
        if (kind === 'quiz' || kind === 'interactive') this.lastPracticeKind = kind;
        this.changed();
      });
      window.on('minimize', () => {
        created.visible = false;
        this.changed();
      });
      window.on('restore', () => {
        created.visible = true;
        this.changed();
      });
      const moved = () => {
        created.displayId = screen.getDisplayMatching(window.getBounds()).id;
        if (kind === 'toolbar' && !this.resizingToolbar && this.toolbarBase !== undefined) {
          const current = window.getBounds();
          this.toolbarBase = toolbarBounds(
            this.display(created).workArea,
            pixelsPerMm(this.setup, this.display(created)),
            {
              ...this.toolbarBase,
              x: current.x - (this.toolbarFolded ? Math.round((this.toolbarBase.width - current.width) / 2) : 0),
              y: current.y + current.height - this.toolbarBase.height,
            },
            this.toolbarOrientation,
          );
        }
        if (created.mode === 'windowed') created.previousBounds = window.getBounds();
        if (toolbar) this.positionToolbarPanel();
        this.changed();
      };
      window.on('move', moved);
      window.on('resize', moved);
      if (toolbar) window.on('resized', () => this.finishToolbarResize());
      const url = new URL(this.setup.entry);
      url.searchParams.set('mm', pixelsPerMm(this.setup, display).toFixed(4));
      url.hash = kind === 'classroom' ? '' : kind;
      void window.loadURL(url.toString());
    }
    if (background) return entry.window;
    const wasHidden = !createdNow && !entry.visible;
    entry.visible = true;
    entry.hiddenAt = undefined;
    if (kind !== 'toolbar' && kind !== 'toolbar-panel' && kind !== 'capture') this.activeTool = kind;
    if (kind === 'quiz' || kind === 'interactive') this.lastPracticeKind = kind;
    if (kind === 'toolbar-panel' && !createdNow) this.positionToolbarPanel();
    this.show(entry);
    if (kind !== 'toolbar' && kind !== 'toolbar-panel' && kind !== 'capture') this.openManaged('toolbar');
    this.changed(wasHidden);
    return entry.window;
  }
  toggle(kind: ContentWindowKind): void {
    const entry = this.entries.get(kind);
    if (entry?.visible && !entry.window.isMinimized() && this.activeTool === kind)
      this.hide(entry.window.webContents.id);
    else this.open(kind);
  }
  openMain(): BrowserWindow {
    return this.open('classroom');
  }
  start(): void {
    this.open('toolbar');
    this.open('classroom');
  }
  hide(senderId?: number): void {
    const entry = this.forSender(senderId) ?? this.entries.get('classroom');
    if (entry === undefined || entry.kind === 'toolbar') return;
    if (entry.kind === 'toolbar-panel') {
      this.expandToolbar(false);
      return;
    }
    entry.visible = false;
    entry.hiddenAt = Date.now();
    entry.window.hide();
    this.open('toolbar');
    this.changed();
  }
  returnToCourseware(): void {
    for (const entry of this.entries.values()) if (entry.kind !== 'toolbar') this.hide(entry.window.webContents.id);
    this.expandToolbar(false);
  }
  warm(kind: WindowRole): void {
    if (this.entries.has(kind) || this.quitting) return;
    if (kind === 'capture') this.capturePreparing = true;
    try {
      this.openManaged(kind, true);
    } finally {
      if (kind === 'capture') this.capturePreparing = false;
    }
  }
  warmCapture(): void {
    this.warm('capture');
  }
  beginCapture(displayId: number): void {
    const display = screen.getAllDisplays().find((item) => item.id === displayId);
    if (!display) throw new Error('截图来源屏幕已断开');
    const visible = [...this.entries.values()]
      .filter((entry) => entry.visible && entry.kind !== 'capture')
      .map((entry) => entry.kind);
    this.capturePreparing = true;
    this.captureRestore ??= { visible };
    const window = this.openManaged('capture');
    const entry = this.entries.get('capture')!;
    for (const other of this.entries.values()) {
      if (other.kind === 'capture') continue;
      other.visible = false;
      other.window.hide();
    }
    entry.displayId = displayId;
    entry.mode = 'full';
    window.setBounds(display.bounds);
    window.setAlwaysOnTop(true, 'screen-saver');
    this.show(entry);
    this.changed(true);
  }
  revealCapture(): void {
    if (!this.captureRestore || !this.capturePreparing) return;
    this.capturePreparing = false;
    const entry = this.entries.get('capture');
    if (entry) this.show(entry);
  }
  pauseCapture(): void {
    if (!this.captureRestore) return;
    const entry = this.entries.get('capture');
    if (!entry) return;
    const display = this.display(entry);
    const mm = pixelsPerMm(this.setup, display);
    const work = display.workArea;
    const width = Math.min(work.width - Math.round(24 * mm), Math.round(440 * mm));
    const height = Math.round(76 * mm);
    entry.window.setBounds({
      x: Math.round(work.x + (work.width - width) / 2),
      y: Math.round(work.y + work.height - height - 16 * mm),
      width,
      height,
    });
    entry.window.setAlwaysOnTop(true, 'screen-saver');
    this.changed(true);
  }
  resumeCapture(displayId: number): void {
    if (!this.captureRestore) return;
    const display = screen.getAllDisplays().find((item) => item.id === displayId) ?? screen.getPrimaryDisplay();
    const entry = this.entries.get('capture');
    if (!entry) return;
    if ((this.setup.platform ?? process.platform) === 'win32' && !this.winCaptureExclusionSupported) {
      this.capturePreparing = true;
      entry.window.hide();
    }
    entry.displayId = display.id;
    entry.mode = 'full';
    entry.window.setBounds(display.bounds);
    entry.window.setAlwaysOnTop(true, 'screen-saver');
    this.show(entry);
    this.changed(true);
  }
  finishCapture(): void {
    const previous = this.captureRestore;
    const foreground = this.activeTool;
    this.captureRestore = undefined;
    this.capturePreparing = false;
    if (!previous) return;
    const entry = this.entries.get('capture');
    if (entry) {
      entry.visible = false;
      entry.window.hide();
    }
    for (const kind of previous.visible) if (kind !== 'toolbar-panel' && kind !== 'capture') this.open(kind);
    if (this.entries.get(foreground)?.visible) this.open(foreground);
    this.changed(true);
  }
  setMode(mode: WindowMode, senderId?: number): void {
    if (mode === 'toolbar') {
      this.hide(senderId);
      return;
    }
    const kind = this.kindFor(senderId);
    if (kind === 'toolbar' || kind === 'toolbar-panel' || kind === 'capture') return;
    this.open(kind);
    const entry = this.entries.get(kind)!;
    if (entry.mode === 'windowed') entry.previousBounds = entry.window.getBounds();
    entry.mode = mode;
    entry.window.setBounds(
      mode === 'full'
        ? this.work(this.display(entry))
        : windowedBounds(this.work(this.display(entry)), entry.previousBounds),
    );
    this.changed();
  }
  place(side: 'left' | 'right', senderId?: number): void {
    const entry = this.forSender(senderId);
    if (entry === undefined || entry.kind === 'toolbar') return;
    const work = this.work(this.display(entry));
    const width = Math.min(work.width, Math.max(380, Math.floor((work.width - 12) / 2)));
    entry.mode = 'windowed';
    entry.window.setBounds({ ...work, x: work.x + (side === 'right' ? work.width - width : 0), width });
    this.changed();
  }
  arrange(): void {
    const canvas = this.open('canvas');
    const practice = this.open(this.lastPracticeKind);
    const displayId = this.displayFor(canvas.webContents.id).id;
    this.moveToDisplay(displayId, practice.webContents.id);
    this.place('left', canvas.webContents.id);
    this.place('right', practice.webContents.id);
  }
  moveToDisplay(id: number, senderId?: number): boolean {
    const display = screen.getAllDisplays().find((item) => item.id === id);
    if (display === undefined) return false;
    const source = this.forSender(senderId);
    const entry =
      source?.kind === 'toolbar-panel' ? this.entries.get('toolbar') : (source ?? this.entries.get('classroom'));
    if (entry === undefined) return false;
    entry.displayId = id;
    if (entry.kind === 'toolbar') {
      this.toolbarBase = undefined;
      this.resizeToolbar();
    } else
      entry.window.setBounds(
        entry.mode === 'full' ? this.work(display) : windowedBounds(this.work(display), entry.window.getBounds()),
      );
    this.changed();
    return true;
  }
  private toolbarPanelAnchor: number | undefined;
  expandToolbar(open: boolean, panel: ToolbarPanelKind = 'more', anchor?: number): void {
    if (anchor !== undefined) this.toolbarPanelAnchor = anchor;
    this.toolbarPanelOpen = open;
    this.toolbarPanel = panel;
    if (open) {
      if (!this.entries.has('toolbar')) this.openManaged('toolbar');
      this.openManaged('toolbar-panel');
      this.positionToolbarPanel();
    } else {
      const popup = this.entries.get('toolbar-panel');
      if (popup !== undefined && popup.visible) {
        popup.visible = false;
        popup.window.hide();
      }
    }
    this.changed();
  }
  private positionToolbarPanel(): void {
    const toolbar = this.entries.get('toolbar');
    const popup = this.entries.get('toolbar-panel');
    if (toolbar === undefined || popup === undefined || !popup.visible) return;
    const display = this.display(toolbar);
    popup.displayId = display.id;
    const width = Math.min(display.workArea.width, Math.round(480 * pixelsPerMm(this.setup, display)));
    const measured = this.toolbarPanelSize;
    const height =
      measured?.panel === this.toolbarPanel && measured.width === width
        ? measured.height
        : popup.ready
          ? popup.window.getBounds().height
          : undefined;
    popup.window.setBounds(
      toolbarPopupBounds(
        display.workArea,
        toolbar.window.getBounds(),
        pixelsPerMm(this.setup, display),
        this.toolbarPanelAnchor,
        height,
        this.toolbarOrientation,
      ),
    );
  }
  sizeToolbarPanel(panel: ToolbarPanelKind, width: number, height: number, senderId?: number): boolean {
    const popup = this.forSender(senderId);
    const currentWidth = popup?.window.getBounds().width ?? -1;
    const win32 = (this.setup.platform ?? process.platform) === 'win32';
    const widthOk = win32 ? Math.abs(width - currentWidth) <= 4 : width === currentWidth;
    if (
      !this.toolbarPanelOpen ||
      popup?.kind !== 'toolbar-panel' ||
      !popup.visible ||
      panel !== this.toolbarPanel ||
      !widthOk
    )
      return false;
    this.toolbarPanelSize = { panel, width: currentWidth, height };
    this.positionToolbarPanel();
    if (!popup.window.isVisible()) this.show(popup);
    return true;
  }
  foldToolbar(folded: boolean): void {
    if (this.resizingToolbar || folded === this.toolbarFolded) return;
    this.expandToolbar(false);
    this.toolbarFolded = folded;
    this.changed(true);
    this.resizeToolbar(true);
  }
  orientToolbar(orientation: ToolbarOrientation): void {
    const entry = this.entries.get('toolbar');
    if (!entry || orientation === this.toolbarOrientation) return;
    if (this.toolbarBase) {
      this.toolbarPositions.set(this.toolbarOrientation, { displayId: entry.displayId, bounds: this.toolbarBase });
    }
    const previous = this.toolbarPositions.get(orientation);
    this.toolbarOrientation = orientation;
    this.toolbarBase = previous?.displayId === entry.displayId ? previous.bounds : undefined;
    this.expandToolbar(false);
    this.changed(true);
    this.resizeToolbar();
  }
  anchorToolbar(anchor: 'left' | 'center' | 'right'): void {
    const entry = this.entries.get('toolbar');
    if (entry === undefined) return;
    const display = this.display(entry);
    const work = display.workArea;
    const mm = pixelsPerMm(this.setup, display);
    const base = toolbarBounds(work, mm, undefined, this.toolbarOrientation);
    const center = Math.round(work.x + (work.width - base.width) / 2);
    const x = anchor === 'left' ? work.x + 16 : anchor === 'right' ? work.x + work.width - base.width - 16 : center;
    this.toolbarBase = fitBounds({ ...base, x }, work);
    this.resizeToolbar();
  }
  private finishToolbarResize(): void {
    clearTimeout(this.toolbarResizeTimer);
    this.toolbarResizeTimer = undefined;
    this.resizingToolbar = false;
  }
  private resizeToolbar(transition = false): void {
    const entry = this.entries.get('toolbar');
    if (entry === undefined) return;
    const display = this.display(entry);
    const mm = pixelsPerMm(this.setup, display);
    this.toolbarBase = toolbarBounds(display.workArea, mm, this.toolbarBase, this.toolbarOrientation);
    this.finishToolbarResize();
    const animate =
      transition &&
      process.platform === 'darwin' &&
      !this.setup.headless &&
      !systemPreferences.getAnimationSettings().prefersReducedMotion;
    this.resizingToolbar = true;
    try {
      entry.window.setBounds(
        toolbarPresentationBounds(
          display.workArea,
          mm,
          this.toolbarBase,
          this.toolbarFolded ? 'folded' : 'bar',
          this.toolbarOrientation,
        ),
        animate,
      );
    } finally {
      if (animate) this.toolbarResizeTimer = setTimeout(() => this.finishToolbarResize(), 1000);
      else this.finishToolbarResize();
    }
    this.positionToolbarPanel();
    this.changed();
  }
  setCanvasStreaming(streaming: boolean): void {
    this.entries.get('canvas')?.window.webContents.setBackgroundThrottling(!streaming);
  }
  hibernateIdle(now = Date.now()): readonly WindowRole[] {
    const ttl = this.setup.idleHibernateMs ?? 20 * 60 * 1000;
    if (ttl <= 0 || this.quitting) return [];
    const reclaimed: WindowRole[] = [];
    const heavy: readonly WindowRole[] = ['canvas'];
    for (const kind of heavy) {
      const entry = this.entries.get(kind);
      if (!entry || entry.visible || entry.hiddenAt === undefined) continue;
      if (now - entry.hiddenAt < ttl) continue;
      this.entries.delete(kind);
      if (!entry.window.isDestroyed()) entry.window.destroy?.();
      reclaimed.push(kind);
    }
    if (reclaimed.length > 0) this.changed();
    return reclaimed;
  }
  prepareToQuit(): void {
    this.quitting = true;
  }
  dispose(): void {
    this.finishToolbarResize();
    if (this.idleSweepTimer !== undefined) {
      clearInterval(this.idleSweepTimer);
      this.idleSweepTimer = undefined;
    }
    screen.removeListener('display-added', this.displaysChanged);
    screen.removeListener('display-removed', this.displaysChanged);
    screen.removeListener('display-metrics-changed', this.displaysChanged);
  }
  focusCurrent(): void {
    this.open('toolbar');
    const focused = this.entries.get(this.focused);
    if (
      focused &&
      focused.kind !== 'toolbar' &&
      focused.kind !== 'toolbar-panel' &&
      focused.kind !== 'capture' &&
      focused.visible
    ) {
      this.show(focused);
      return;
    }
    const anyVisible = [...this.entries.values()].find(
      (item) => item.visible && item.kind !== 'toolbar' && item.kind !== 'toolbar-panel' && item.kind !== 'capture',
    );
    if (anyVisible) {
      this.show(anyVisible);
      return;
    }
    this.open(this.activeTool);
  }
}

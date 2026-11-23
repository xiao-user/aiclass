import './design/theme-store';
import { StrictMode, Suspense, lazy } from 'react';
import { createRoot } from 'react-dom/client';
import { MainApp } from './app/MainApp';
import './design/theme.css';
import './design/tokens.css';
import './design/base.css';
import './design/components.css';
import './app/layout.css';
import './app/preparation.css';
import './app/item-editor.css';
import './app/teaching-workspaces.css';
import './app/statistics.css';
import { ToolbarApp } from './toolbar/ToolbarApp';
import { ToolbarPopupApp } from './toolbar/ToolbarPopupApp';
import { CaptureApp } from './features/check/CaptureApp';
import { CaptureEditorApp } from './features/check/CaptureEditorApp';
import { PreparedApp } from './features/prepared/PreparedApp';
import { ToastHost } from './design/components';

const CanvasApp = lazy(() => import('./features/canvas/CanvasApp').then((module) => ({ default: module.CanvasApp })));
const TimerApp = lazy(() => import('./features/tools/TimerApp').then((module) => ({ default: module.TimerApp })));
const kind = window.location.hash.slice(1);
document.documentElement.dataset['surface'] = kind;
document.title = `AIClass · ${{ 'toolbar-panel': '更多', 'capture-editor': '设置题目', capture: '截屏', toolbar: '控制条', canvas: '画布', practice: '答题', timer: '计时', prepared: '备课' }[kind] ?? '课堂'}`;

const mm = Number(new URLSearchParams(window.location.search).get('mm'));
if (Number.isFinite(mm) && mm > 0) document.documentElement.style.setProperty('--mm', `${mm}px`);

const root = document.getElementById('root');
if (root === null) throw new Error('#root is missing');

createRoot(root).render(
  <StrictMode>
    {kind === 'prepared' ? (
      <PreparedApp />
    ) : kind === 'capture-editor' ? (
      <CaptureEditorApp />
    ) : kind === 'capture' ? (
      <CaptureApp />
    ) : kind === 'toolbar-panel' ? (
      <ToolbarPopupApp />
    ) : kind === 'toolbar' ? (
      <ToolbarApp />
    ) : kind === 'timer' ? (
      <Suspense fallback={<div className="stage-center col">正在打开计时…</div>}>
        <TimerApp />
      </Suspense>
    ) : kind === 'canvas' ? (
      <Suspense fallback={<div className="stage-center col">正在打开画布…</div>}>
        <CanvasApp />
      </Suspense>
    ) : (
      <MainApp surface={kind === 'practice' ? 'practice' : 'classroom'} />
    )}
    <ToastHost />
  </StrictMode>,
);

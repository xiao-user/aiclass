import './design/theme-store';
import { StrictMode, Suspense, lazy } from 'react';
import { createRoot } from 'react-dom/client';
import { MainApp } from './app/MainApp';
import { CloudSetup } from './app/CloudSetup';
import { startBoardView } from './api';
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
import { ToastHost } from './design/components';

const CanvasApp = lazy(() => import('./features/canvas/CanvasApp').then((module) => ({ default: module.CanvasApp })));
const TimerApp = lazy(() => import('./features/tools/TimerApp').then((module) => ({ default: module.TimerApp })));
const kind = window.location.hash.slice(1);
if (kind !== 'cloud-setup') startBoardView();
document.documentElement.dataset['surface'] = kind;
document.title = `AIClass · ${{ 'cloud-setup': '连接云课堂', 'toolbar-panel': '更多', capture: '截屏', toolbar: '控制条', canvas: '画布', practice: '练习', timer: '计时' }[kind] ?? '课堂'}`;

const mm = Number(new URLSearchParams(window.location.search).get('mm'));
if (Number.isFinite(mm) && mm > 0) document.documentElement.style.setProperty('--mm', `${mm}px`);

const root = document.getElementById('root');
if (root === null) throw new Error('#root is missing');

createRoot(root).render(
  <StrictMode>
    {kind === 'cloud-setup' ? (
      <CloudSetup />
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

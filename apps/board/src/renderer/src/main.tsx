import './design/theme-store';
import { StrictMode, Suspense, lazy } from 'react';
import { createRoot } from 'react-dom/client';
import { startBoardView } from './api';
import './design/theme.css';
import './design/tokens.css';
import './design/base.css';
import './design/components.css';
import './app/layout.css';
import './app/item-editor.css';
import './app/teaching-workspaces.css';
const ToastHost = lazy(() => import('./design/components').then((m) => ({ default: m.ToastHost })));
const MainApp = lazy(() => import('./app/MainApp').then((m) => ({ default: m.MainApp })));
const CloudSetup = lazy(() => import('./app/CloudSetup').then((m) => ({ default: m.CloudSetup })));
const ToolbarApp = lazy(() => import('./toolbar/ToolbarApp').then((m) => ({ default: m.ToolbarApp })));
const ToolbarPopupApp = lazy(() => import('./toolbar/ToolbarPopupApp').then((m) => ({ default: m.ToolbarPopupApp })));
const CaptureApp = lazy(() => import('./features/check/CaptureApp').then((m) => ({ default: m.CaptureApp })));
const PracticeWorkspace = lazy(() =>
  import('./features/practice/PracticeWorkspace').then((m) => ({ default: m.PracticeWorkspace })),
);
const CanvasApp = lazy(() => import('./features/canvas/CanvasApp').then((m) => ({ default: m.CanvasApp })));
const TimerApp = lazy(() => import('./features/tools/TimerApp').then((m) => ({ default: m.TimerApp })));

const kind = window.location.hash.slice(1);
if (kind !== 'cloud-setup') startBoardView();
document.documentElement.dataset['surface'] = kind;
document.title = `AIClass · ${{ 'cloud-setup': '连接云课堂', 'toolbar-panel': '更多', capture: '截屏', toolbar: '控制条', canvas: '画布', quiz: '随堂测练', interactive: '互动答题', timer: '计时' }[kind] ?? '课堂'}`;

const mm = Number(new URLSearchParams(window.location.search).get('mm'));
if (Number.isFinite(mm) && mm > 0) document.documentElement.style.setProperty('--mm', `${mm}px`);

const root = document.getElementById('root');
if (root === null) throw new Error('#root is missing');

createRoot(root).render(
  <StrictMode>
    <Suspense fallback={null}>
      {kind === 'cloud-setup' ? (
        <CloudSetup />
      ) : kind === 'capture' ? (
        <CaptureApp />
      ) : kind === 'toolbar-panel' ? (
        <ToolbarPopupApp />
      ) : kind === 'toolbar' ? (
        <ToolbarApp />
      ) : kind === 'timer' ? (
        <TimerApp />
      ) : kind === 'canvas' ? (
        <CanvasApp />
      ) : kind === 'quiz' || kind === 'interactive' ? (
        <PracticeWorkspace surface={kind} />
      ) : (
        <MainApp />
      )}
    </Suspense>
    <Suspense fallback={null}>
      <ToastHost />
    </Suspense>
  </StrictMode>,
);

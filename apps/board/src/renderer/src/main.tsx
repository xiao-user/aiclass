import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { MainApp } from './app/MainApp';
import './design/theme.css';
import './design/tokens.css';
import './design/base.css';
import './design/components.css';
import './app/layout.css';
import { ToolbarApp } from './toolbar/ToolbarApp';

// 每毫米多少像素由主进程按屏幕尺寸算好，从地址参数传进来（D 第 5.2 节）
const mm = Number(new URLSearchParams(window.location.search).get('mm'));
if (Number.isFinite(mm) && mm > 0) document.documentElement.style.setProperty('--mm', `${mm}px`);

const root = document.getElementById('root');
if (root === null) throw new Error('#root is missing');

createRoot(root).render(<StrictMode>{window.location.hash === '#toolbar' ? <ToolbarApp /> : <MainApp />}</StrictMode>);

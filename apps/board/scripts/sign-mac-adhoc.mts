// macOS 版打完包后整体做 ad-hoc 签名（本机自用，不需要开发者证书）。
// 翻过安全开关的 Electron 二进制、改过的 Info.plist 都要重新签，否则 Apple 芯片上可能起不来、校验也过不了。
// 用法：npm run dist:mac（会自动调用）。用 .mts：大屏端的 package.json 不是 ESM（沙箱预加载要 CommonJS）
import { execFileSync } from 'node:child_process';
import { readdirSync } from 'node:fs';
import { join, resolve } from 'node:path';

const dir = resolve(import.meta.dirname, '../dist/mac-arm64');
const bundle = readdirSync(dir).find((name) => name.endsWith('.app'));
if (bundle === undefined) throw new Error(`${dir} 里没有 .app`);
const path = join(dir, bundle);
execFileSync('codesign', ['--force', '--deep', '--sign', '-', path], { stdio: 'inherit' });
execFileSync('codesign', ['--verify', '--deep', '--strict', '--verbose=2', path], { stdio: 'inherit' });
console.log(`ad-hoc 签名完成：${path}`);

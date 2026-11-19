import { execFileSync } from 'node:child_process';
import { readdirSync } from 'node:fs';
import { join, resolve } from 'node:path';

const dir = resolve(import.meta.dirname, '../dist/mac-arm64');
const bundle = readdirSync(dir).find((name) => name.endsWith('.app'));
if (bundle === undefined) throw new Error(`${dir} 里没有 .app`);
const path = join(dir, bundle);
execFileSync('codesign', ['--force', '--sign', '-', join(path, 'Contents/Resources/native/screen-capture')], {
  stdio: 'inherit',
});
execFileSync('codesign', ['--force', '--deep', '--sign', '-', path], { stdio: 'inherit' });
execFileSync('codesign', ['--verify', '--deep', '--strict', '--verbose=2', path], { stdio: 'inherit' });
console.log(`ad-hoc 签名完成：${path}`);

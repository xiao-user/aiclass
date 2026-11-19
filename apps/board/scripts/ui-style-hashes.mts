import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { runInNewContext } from 'node:vm';

const dependency = (path: string) =>
  readFileSync(fileURLToPath(new URL(`../node_modules/${path}`, import.meta.url)), 'utf8');
const hash = (text: string) => `'sha256-${createHash('sha256').update(text).digest('base64')}'`;
export function uiStyleHashes() {
  const sonner = dependency('sonner/dist/index.mjs');
  const literal = /__insertCSS\(("(?:\\.|[^"\\])*")\);/s.exec(sonner)?.[1];
  if (!literal) throw new Error('Sonner style format changed');
  const scroll = dependency('react-remove-scroll-bar/dist/es2015/component.js');
  const fn = /var getStyles = function ([\s\S]*?)\n};/.exec(scroll)?.[1];
  if (!fn) throw new Error('Radix scroll-lock style format changed');
  const result: unknown = runInNewContext(
    `(function ${fn}\n})({left:0,top:0,right:0,gap:0},true,'margin','!important')`,
    {
      noScrollbarsClassName: 'with-scroll-bars-hidden',
      lockAttribute: 'data-scroll-locked',
      zeroRightClassName: 'right-scroll-bar-position',
      fullWidthClassName: 'width-before-scroll-bar',
      removedBarSizeVariable: '--removed-body-scroll-bar-size',
    },
  );
  if (typeof result !== 'string') throw new Error('Invalid Radix style');
  return [hash(JSON.parse(literal) as string), hash(result), hash('')];
}

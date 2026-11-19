import { liteAdaptor } from 'mathjax-full/js/adaptors/liteAdaptor.js';
import type { LiteElement } from 'mathjax-full/js/adaptors/lite/Element.js';
import { RegisterHTMLHandler } from 'mathjax-full/js/handlers/html.js';
import { TeX } from 'mathjax-full/js/input/tex.js';
import 'mathjax-full/js/input/tex/ams/AmsConfiguration.js';
import 'mathjax-full/js/input/tex/base/BaseConfiguration.js';
import 'mathjax-full/js/input/tex/newcommand/NewcommandConfiguration.js';
import 'mathjax-full/js/input/tex/noundefined/NoUndefinedConfiguration.js';
import { mathjax } from 'mathjax-full/js/mathjax.js';
import { SVG } from 'mathjax-full/js/output/svg.js';

const adaptor = liteAdaptor();
RegisterHTMLHandler(adaptor);
const document = mathjax.document('', {
  InputJax: new TeX({ packages: ['base', 'ams', 'newcommand', 'noundefined'] }),
  OutputJax: new SVG({ fontCache: 'none' }),
});

const EX_PX = 8;

export interface FormulaImage {
  readonly svg: string;
  readonly width: number;
  readonly height: number;
}

export function renderFormula(latex: string, scale = 2.5): FormulaImage | null {
  const trimmed = latex.trim().replace(/^\$+|\$+$/g, '');
  if (trimmed === '' || trimmed.length > 500) return null;
  const html = adaptor.outerHTML(document.convert(trimmed, { display: true }) as LiteElement);
  const svg = /<svg[\s\S]*<\/svg>/.exec(html)?.[0];
  if (svg === undefined || svg.includes('data-mml-node="merror"')) return null;
  const widthEx = Number(/width="([\d.]+)ex"/.exec(svg)?.[1]);
  const heightEx = Number(/height="([\d.]+)ex"/.exec(svg)?.[1]);
  if (!(widthEx > 0) || !(heightEx > 0)) return null;
  const width = Math.ceil(widthEx * EX_PX * scale);
  const height = Math.ceil(heightEx * EX_PX * scale);
  let sized = svg
    .replace(/width="[\d.]+ex"/, `width="${width}"`)
    .replace(/height="[\d.]+ex"/, `height="${height}"`)
    .replace(/ style="[^"]*"/, '');
  if (!sized.includes('xmlns="http://www.w3.org/2000/svg"')) {
    sized = sized.replace('<svg', '<svg xmlns="http://www.w3.org/2000/svg"');
  }
  return { svg: sized, width, height };
}

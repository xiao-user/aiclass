// 公式：LaTeX → SVG。MathJax 的 SVG 输出把字形画成路径，不依赖字体，当图片放进画布（ADR-4 的"公式"）。
// 只登记常用的几个 TeX 扩展，不用 AllPackages（里面有按需下载的扩展，离线的大屏上用不了）。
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

/** MathJax 的尺寸单位是 ex：按 1ex = 8px 换成像素，放进画布的图片才有确定的大小。 */
const EX_PX = 8;

export interface FormulaImage {
  readonly svg: string;
  readonly width: number;
  readonly height: number;
}

/** 写错的 LaTeX 返回 null（MathJax 会画一段红色的错误提示，不往画布上放）。 */
export function renderFormula(latex: string, scale = 2.5): FormulaImage | null {
  const trimmed = latex.trim().replace(/^\$+|\$+$/g, '');
  if (trimmed === '' || trimmed.length > 500) return null;
  // convert 的返回类型声明是 any：lite 适配器下实际是 LiteElement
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

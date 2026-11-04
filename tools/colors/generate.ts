import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import * as radix from '@radix-ui/colors';
import { generateRadixColors } from './vendor/generate-radix-colors';

const here = new URL('./', import.meta.url);
const config = JSON.parse(await readFile(new URL('config.json', here), 'utf8'));
const families = ['gray', 'red', 'purple', 'blue', 'green', 'orange', 'amber', 'mint'] as const;
const themes = ['light', 'dark'] as const;
const upstreamCommit = '402e749613ab2e7ab7139c65b0029842b0360f07';
const source = await readFile(new URL('vendor/generate-radix-colors.ts', here));
const sourceSha256 = createHash('sha256').update(source).digest('hex');
assert.equal(sourceSha256, '12cca4466d89f6383ca8189b4417ee627b0567a086f7d77aeb9c46df74e56adf', 'Keep the vendored official generator unchanged');
assert.deepEqual(config.families, [...families], 'Only the eight approved families may be exported');
assert.equal(config.blueSeed, '#1CB0F6', 'Keep the existing brand seed');
const packageInfo = JSON.parse(await readFile(new URL('node_modules/@radix-ui/colors/package.json', here), 'utf8'));
assert.equal(packageInfo.version, '3.0.0');

// Normalize CSS #RGB / #RGBA to #RRGGBB / #RRGGBBAA, preserving alpha order.
function hex(value: string): string {
  assert.match(value, /^#[\da-f]{3,8}$/i);
  const full = value.length === 4 || value.length === 5
    ? '#' + [...value.slice(1)].map((x) => x + x).join('')
    : value;
  assert.ok(full.length === 7 || full.length === 9);
  return full.toUpperCase();
}

// Keep the supplied CSS (including wide-gamut metadata) as the source of truth.
// Select only hex-valued blocks; P3 / OKLCH blocks are preserved, not converted.
const greenSource = await readFile(new URL(config.greenOverride.source, here), 'utf8');
const greenSourceSha256 = createHash('sha256').update(greenSource).digest('hex');
const greenScales = Object.fromEntries(themes.map((theme) => {
  const selector = theme === 'light' ? ':root, .light, .light-theme' : '.dark, .dark-theme';
  const css = greenSource.replace(/\/\*[\s\S]*?\*\//g, '');
  const blocks = [...css.matchAll(/([^{}]+)\{([^{}]*)\}/g)];
  const matches = blocks.filter(([, selectors, body]) =>
    selectors.trim() === selector && /--lime-1:\s*#[\da-f]+;/i.test(body));
  assert.equal(matches.length, 1, `Expected one sRGB Green ${theme} block`);
  const declarations = [...matches[0][2].matchAll(/--([\w-]+):\s*([^;]+);/g)];
  const values = new Map(declarations.map(([, name, value]) => [name, value.trim()]));
  assert.equal(values.size, 28, 'Green requires 12 solid, 12 Alpha and 4 metadata values');
  assert.equal(declarations.length, values.size, 'Duplicate Green declarations');
  const scale = (prefix: string) => Array.from({ length: 12 }, (_, i) => {
    const value = values.get(`${config.greenOverride.cssFamily}-${prefix}${i + 1}`);
    assert.ok(value, `Missing Green ${theme} ${prefix}${i + 1}`);
    return hex(value);
  });
  return [theme, { solid: scale(''), alpha: scale('a') }];
}));

const data = {
  provenance: {
    package: '@radix-ui/colors', version: packageInfo.version,
    generator: `https://github.com/radix-ui/website/blob/${upstreamCommit}/components/generate-radix-colors.tsx`,
    generatorSha256: sourceSha256,
    blueSeed: config.blueSeed, graySeed: config.graySeed,
    greenOverride: { ...config.greenOverride, sourceSha256: greenSourceSha256 },
    backgrounds: config.backgrounds, colorSpace: 'sRGB',
  },
  themes: Object.fromEntries(themes.map((theme) => {
    // The official algorithm uses the complete Radix library as reference input.
    // We filter only its output, so pruning never changes color generation.
    const blue = generateRadixColors({
      appearance: theme, accent: config.blueSeed,
      gray: config.graySeed, background: config.backgrounds[theme],
    });
    const scales = Object.fromEntries(families.map((family) => {
      const suffix = theme === 'dark' ? 'Dark' : '';
      const solid = family === 'blue' ? blue.accentScale
        : family === 'green' ? greenScales[theme].solid
        : Object.values(radix[`${family}${suffix}`]);
      const alpha = family === 'blue' ? blue.accentScaleAlpha
        : family === 'green' ? greenScales[theme].alpha
        : Object.values(radix[`${family}${suffix}A`]);
      assert.equal(solid.length, 12);
      assert.equal(alpha.length, 12);
      return [family, { solid: solid.map(hex), alpha: alpha.map((value) => {
        const normalized = hex(value);
        return normalized.length === 7 ? normalized + 'FF' : normalized;
      }) }];
    }));
    assert.equal(scales.blue.solid[8], config.blueSeed);
    assert.equal(scales.green.solid[8], config.greenOverride.seed);
    assert.deepEqual(Object.keys(scales), [...families]);
    for (const scale of Object.values(scales)) {
      scale.solid.forEach((color) => assert.match(color, /^#[\dA-F]{6}$/));
      scale.alpha.forEach((color) => assert.match(color, /^#[\dA-F]{8}$/));
    }
    return [theme, scales];
  })),
};

// Flutter Color uses AARRGGBB, whereas CSS stores RRGGBBAA.
function dartColor(color: string): string {
  const bits = color.slice(1);
  return `Color(0x${bits.length === 8 ? bits.slice(6) + bits.slice(0, 6) : 'FF' + bits})`;
}
const tokenName = (theme: string, family: string, kind: string, index: number) =>
  `AppRadix${theme === 'light' ? 'Light' : 'Dark'}.${family}${kind === 'alpha' ? 'A' : ''}${index + 1}`;
const flatDart = themes.map((theme) => `/// Const-friendly raw tokens for the ${theme} appearance. Design system only.
abstract final class AppRadix${theme === 'light' ? 'Light' : 'Dark'} {
${families.map((family) => ['solid', 'alpha'].map((kind) =>
  data.themes[theme][family][kind].map((color, index) =>
    `  static const ${family}${kind === 'alpha' ? 'A' : ''}${index + 1} = ${dartColor(color)};`).join('\n')).join('\n')).join('\n')}
}`).join('\n\n');
const themeDart = themes.map((theme) => `  static const ${theme} = RadixThemePalette(\n${families.map((family) => {
  const scale = data.themes[theme][family];
  return ['solid', 'alpha'].map((kind) =>
    `    ${family}${kind === 'alpha' ? 'Alpha' : ''}: RadixScale._([\n${scale[kind].map((color, index) => `      ${tokenName(theme, family, kind, index)},`).join('\n')}\n    ]),`).join('\n');
}).join('\n')}\n  );`).join('\n\n');
const dart = `// GENERATED FILE. DO NOT EDIT. Run npm run generate in tools/colors.
// Radix Colors 3.0.0 (MIT); custom Blue via the official Radix generator.
// Custom Green: user-provided Lime scales from tools/colors/overrides/green.css.
// Upstream: ${upstreamCommit}
// CSS sRGB converted to Flutter AARRGGBB, including theme-specific Alpha.
import 'dart:ui' show Brightness, Color;

/// A Radix scale has twelve semantic steps, not equal brightness intervals.
/// Only design-system code should use raw steps; features use semantic roles.
final class RadixScale {
  const RadixScale._(this.values);

  /// Ordered steps 1–12. Generated const lists are immutable.
  final List<Color> values;

  /// One-based indexing, matching Radix's documented step numbers.
  Color operator [](int step) {
    RangeError.checkValueInInterval(step, 1, 12, 'step');
    return values[step - 1];
  }

${Array.from({ length: 12 }, (_, i) => `  Color get step${i + 1} => values[${i}];`).join('\n')}
}

/// One appearance of the eight approved color families, solid and Alpha.
final class RadixThemePalette {
  const RadixThemePalette({
${families.map((f) => `    required this.${f},\n    required this.${f}Alpha,`).join('\n')}
  });

${families.map((f) => `  final RadixScale ${f};\n  final RadixScale ${f}Alpha;`).join('\n')}
}

${flatDart}

abstract final class AppRadixColors {
  static const brandSeed = ${dartColor(config.blueSeed)};
  static const lightBackground = ${dartColor(config.backgrounds.light)};
  static const darkBackground = ${dartColor(config.backgrounds.dark)};

  static RadixThemePalette forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

${themeDart}
}
`;

function swatches(colors: string[]) {
  return colors.map((color, i) => `<div class="swatch"><div class="chip" style="background:${color}"></div><b>${i + 1}</b><code>${color}</code></div>`).join('');
}
const preview = `<!doctype html>
<html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>AIClass · Radix 色板</title><style>
*{box-sizing:border-box}body{margin:0;font:14px/1.5 system-ui,sans-serif;background:#eee;color:#222}
header{padding:28px 32px}h1{font-size:24px;margin:0 0 6px}p{margin:0}section{padding:24px 32px;overflow:auto}h2{margin:0 0 16px;font-size:20px}.light{background:#fff;color:#202020}.dark{background:#111;color:#eee}
.row{display:grid;grid-template-columns:85px repeat(12,minmax(70px,1fr));gap:6px;min-width:1100px;margin-bottom:18px;align-items:center}.name{text-transform:capitalize;font-weight:650}.chip{height:56px;border-radius:8px;outline:1px solid #8883;outline-offset:-1px}.swatch{text-align:center}b{font-size:11px;font-weight:500}code{font-size:10px;display:block}summary{cursor:pointer;margin-bottom:18px}footer{padding:24px 32px;color:#555}
</style><header><h1>AIClass · Radix 12 阶色板</h1><p>8 个色系 · 浅色 / 深色 / Alpha · Blue 品牌种子 ${config.blueSeed} · Green 自定义 Lime ${config.greenOverride.seed}</p><p>1–2 背景　3–5 组件　6–8 边界　9–10 实色强调　11–12 文字</p></header>
${themes.map((theme) => `<section class="${theme}"><h2>${theme === 'light' ? '浅色 · Light' : '深色 · Dark'} <small>${config.backgrounds[theme]}</small></h2>${families.map((f) => `<div class="row"><span class="name">${f}${f === 'blue' || f === 'green' ? ' *' : ''}</span>${swatches(data.themes[theme][f].solid)}</div>`).join('\n')}<details><summary>展开对应 Alpha 透明色板（叠加于该主题的参照底色）</summary>${families.map((f) => `<div class="row"><span class="name">${f} A</span>${swatches(data.themes[theme][f].alpha)}</div>`).join('\n')}</details></section>`).join('\n')}
<footer>Radix Colors ${packageInfo.version} · MIT · * Blue 为官方算法生成的自定义色板；Green 为用户提供的 Lime 色阶。透明色在不同背景上合成结果会变化。全应用通过共享语义令牌使用这八个色系。</footer></html>\n`;

const outputs = new Map([
  [new URL('palette.json', here), JSON.stringify(data, null, 2) + '\n'],
  [new URL('../../apps/pad/lib/design_system/tokens/radix_colors.dart', here), dart],
  [new URL('preview.html', here), preview],
]);
for (const [path, content] of outputs) {
  if (process.argv.includes('--check')) {
    assert.equal(await readFile(path, 'utf8'), content, `Stale output: ${fileURLToPath(path)}`);
  } else {
    await writeFile(path, content);
  }
}
console.log(`${process.argv.includes('--check') ? 'Verified' : 'Generated'} 8 families × 2 themes × 12 steps × solid/alpha = 384 colors.`);
for (const theme of themes) console.log(`${theme} Blue: ${data.themes[theme].blue.solid.join(' ')}`);

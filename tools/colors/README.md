# AIClass Radix 色板

保留 `gray / red / purple / blue / green / orange / amber / mint` 八个色系。
每组有 light、dark 两套 12 阶实色和 Alpha 色板，总计 384 个色值。

## 生成与校验

```sh
cd tools/colors
npm ci
npm run generate
npm run check
```

- `config.json`：色系白名单、品牌种子、生成背景及 Green 来源配置。
- `overrides/green.css`：用户指定的完整 Lime 色板，生成器提取 sRGB 色阶并记录来源 SHA256。
- `palette.json`：生成结果与版本 / 源码校验信息；CSS HEX 使用 `#RRGGBB` / `#RRGGBBAA`。
- `../../apps/pad/lib/design_system/tokens/radix_colors.dart`：Flutter 常量，Alpha 已转换为 `AARRGGBB`。
- `preview.html`：离线查看全部浅深色板，展开可看 Alpha。

浅色背景 `#FFFFFF`，深色背景 `#111111`，是 Radix 官方自定义工具的默认参照底色。
Blue 两套均以 `#1CB0F6` 为基准；Gray 参照种子 `#8D8D8D`。
Gray、Red、Purple、Orange、Amber、Mint 六个标准色系使用官方原值；Blue 使用官方 `generateRadixColors` 生成。
Green 使用用户提供的自定义 Lime 色板（`overrides/green.css`），保持 `green` API，浅深两套 Green9 均为 `#58CC02`；实色及 Alpha 共 48 个值原样提取，不重新生成。
当前输出 sRGB；Green 的完整 P3 / OKLCH 及 contrast / surface / indicator / track 元数据保留在 CSS 来源文件，暂未接入运行时。不要将 sRGB 标记为 P3，或手工推导深色色板。
Alpha 在相应参照底色上合成；应用到其他底色时，合成后颜色会不同。

## Flutter 用法

仅设计系统内部使用原始色板，页面仍使用 `AppTone` / `AppColors` / `ColorScheme`。

```dart
final palette = AppRadixColors.forBrightness(brightness);
final fill = palette.blue.step9; // 或 palette.blue[9]，索引为 1–12
final border = palette.grayAlpha.step6;
final text = palette.blue.step11;
// const 构造、枚举使用同源命名常量（不复制另一份色值）：
const brand = AppRadixLight.blue9;
const darkBorder = AppRadixDark.grayA6;
```

刻度并非等距亮度；9 阶也不一定比 8 阶暗。特别是 Amber / Mint 的实心底，
不要假设白色前景可读。Blue 的 9 阶仍是当前品牌色。全应用语义映射已经通过 `AppTheme` / `AppColors` / `AppTone` 接入；首页、图谱和书写材质也复用这八组色阶。加载动画与识题等待背景按用户要求保留原 `ThinkingPalette` 固定材质，为明确的配色例外。

## 官方来源与许可证

- [Radix Colors 3.0.0](https://www.npmjs.com/package/@radix-ui/colors)，MIT，许可证见 `RADIX-COLORS-LICENSE`。
- [Radix 自定义色板说明](https://www.radix-ui.com/colors/docs/overview/custom-palettes)。
- [官网生成算法固定提交](https://github.com/radix-ui/website/blob/402e749613ab2e7ab7139c65b0029842b0360f07/components/generate-radix-colors.tsx)。
  `vendor/generate-radix-colors.ts` 为该文件原样复制（仅去掉文件名的 x；无 JSX），
  SHA256 `12cca4466d89f6383ca8189b4417ee627b0567a086f7d77aeb9c46df74e56adf`，MIT，许可证见 `vendor/LICENSE`。
- `colorjs.io@0.5.2` / `bezier-easing@2.1.0` 与该官网实现保持一致；工具依赖由 lockfile 锁定。

完整 npm 颜色包仅作为**开发时生成算法的参考数据**，不修改上游包的内容。
官方算法会在完整色库中寻找邻近色系来生成自定义 Blue；裁剪算法输入会改变结果。
只有上述八个色系进入生成 JSON、预览及 Dart 产物，其他色系不会进入 Flutter 应用。
应用构建不依赖 Node；生成、校验完成后可以删除整个 `node_modules/`，需要重新生成时执行 `npm ci`。

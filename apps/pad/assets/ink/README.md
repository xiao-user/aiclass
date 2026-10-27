# 手写工具图（笔、铅笔、橡皮）

手写工具托盘（草稿纸与「手写提问」共用，`design_system/widgets/app_tool_tray.dart`、`shared/ink/ink_tool_art.dart`）里三件工具的图。规格见 `docs/product/features/tutor.md`「手写工具托盘」。

图是工具的"顶端"：笔尖朝上，笔身一直画到图的底边；托盘把图的底部裁在浮条下沿，所以看到的是探出来的那一截。图自带投影，周围留了透明边。

| 文件 | 逻辑尺寸（dp） | 来源 | 日期 |
|---|---|---|---|
| `pen.png` | 34 × 68 | 用户提供的 `pen.svg`（钢笔尖 + 黑色笔身） | 2026-10-27 |
| `pencil.png` | 34 × 67 | 用户提供的 `Pencil.svg` | 2026-10-27 |
| `eraser.png` | 36 × 67 | 用户提供的 `Eraser.svg` | 2026-10-27 |

PNG 是 4 倍图（像素尺寸 = 逻辑尺寸 × 4），透明底。**为什么是 PNG 不是 SVG**：原图用了模糊、投影、蒙版这些滤镜，`flutter_svg` 不完整支持，直接渲染会丢投影和光泽。

`source/` 里是原始 SVG，只作留存，不打进 App（`pubspec.yaml` 只登记了 `assets/ink/` 这一层，不含子目录）。

## 重新生成

在 `source/` 里改了 SVG 之后，用无头 Chrome 按原尺寸 × 4 渲染（透明底，窗口大小就是 SVG 的宽高）：

```bash
CH="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
# r.html：<body style="margin:0;background:transparent"><img src="pen.svg" style="position:absolute;left:0;top:0;width:34px;height:68px"></body>
"$CH" --headless=new --disable-gpu --hide-scrollbars --default-background-color=00000000 \
  --force-device-scale-factor=4 --window-size=34,68 --screenshot=pen.png file://$PWD/r.html
```

三张图的 `--window-size` 分别是 `34,68`、`34,67`、`36,67`。出来的 PNG 要带透明通道（`sips -g hasAlpha`）。

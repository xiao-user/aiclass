# 通用加载动画组件

两种动画都经 `package:aiclass_pad/design_system/design_system.dart` 导出，不依赖业务功能，不绘制页面背景，也不包含文案或页面布局。放在项目标准的 `AppDesignScope` 主题内使用；组件负责自己的入场、循环、销毁与系统「减少动态效果」适配。

## 翻页书

```dart
const FlippingBook(
  size: AppSizes.loadingBook,
  expanded: false,
  playing: true,
)
```

默认宽 208，高为宽 × `FlippingBook.aspect`（0.9）。`expanded` 可在同一个实例上切换，原书页自然展开 / 收拢；`playing` 为 false 时暂停，再开启时接着原来的相位播放。独立使用且需要读屏时传入本地化的 `semanticsLabel`。

## 旋转页片

```dart
const RotatingPages(
  size: AppSizes.loadingPages,
  playing: true,
)
```

默认宽 280，高为宽 × `RotatingPages.aspect`（0.6）。保持当前青绿材质、从右向左的圆柱式旋转、1.6 秒节拍及两侧渐隐。`playing` 与 `semanticsLabel` 的规则与翻页书一致。旧名字 `FanningPages` 保留为兼容别名；新代码使用 `RotatingPages`。

## 动画、说明与背景分别组合

只需要动画时直接使用上述组件，外层自行决定背景、对齐和间距。组件画布是透明的，父级的背景不会被它覆盖。

需要居中的加载说明时使用既有 `ThinkingView`：

```dart
ThinkingView(
  message: message, // 调用页面传入本地化的说明。
  visual: ThinkingVisual.book, // 或 ThinkingVisual.pages。
  deep: deep, // 只控制翻页书的展开形态。
  playing: playing,
)
```

`ThinkingView` 负责可用空间内的缩放、说明文字切换及读屏，不绘制背景。页面可独立选择 `AppScaffold.background`，例如使用 `ThinkingBackground`，也可用自己的背景；不必为了换背景而更改动画组件。

`playing: false` 初次构建时直接展示可见静止画面；播放过程中暂停则保留当前位置。被 `TickerMode(enabled: false)` 隐藏时停止推进；恢复时不追赶隐藏期间的时间。系统开启「减少动态效果」时展示静止形态。

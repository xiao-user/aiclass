# 通用加载动画组件

两种动画都经 `package:aiclass_pad/design_system/design_system.dart` 导出，不依赖业务功能，不绘制页面背景，也不包含文案或页面布局。放在项目标准的 `AppDesignScope` 主题内使用；组件负责自己的入场、循环、销毁与系统「减少动态效果」适配。

配色（2026-11-03）：按用户要求恢复迁移前的青绿透光材质，统一取 `ThinkingPalette`；翻页书、光效书、旋转页片与复用材质的等待视觉共用原始色值。等待背景恢复原冷色弥散，深色仅保留 11% 色雾。此材质为全局 Radix 色板的明确例外；普通转圈 loading 仍使用品牌蓝，按钮 loading 使用按钮前景。

## 翻页书

```dart
const FlippingBook(
  size: AppSizes.loadingBook,
  expanded: false,
  playing: true,
)
```

默认宽 208，高为宽 × `FlippingBook.aspect`（0.9）。`expanded` 可在同一个实例上切换，原书页自然展开 / 收拢；`playing` 为 false 时暂停，再开启时接着原来的相位播放。独立使用且需要读屏时传入本地化的 `semanticsLabel`。

## 书页里的光

```dart
const BookGlow(
  size: AppSizes.preparingBook, // 190；紧凑窗口用 preparingBookCompact（148）
  playing: true,
)
```

和 `FlippingBook` 同一本书，外面多了两层光：书后面一圈很淡的环境光，书前面是书页开口的一线亮边、从书脊升起的光雾和 6 颗慢慢升起的光点。没有大星光（2026-10-19：过程页原先的大 `AiSparkle` 显得突兀，用户要求完全去掉）。默认宽 208，高为宽 × `BookGlow.aspect`（1.22）。`playing` 为 false 时暂停；初次暂停和"减少动态效果"时是一张完整的静止画，不是暗的。`TickerMode` 关闭时暂停，恢复时不追赶隐藏期间的时间。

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

## AI 的"正在做什么"一行（2026-10-16）

不是整页等待，而是对话里或过程页里的一行说明：`AiSparkle` 是小号的星光，`Shimmer` 给文字扫光，`GraphemeRevealText` 让新的一句逐字显示，`AiStatusLine` 把它们排成一行。

```dart
AiStatusLine(
  label: '验算数学关系', // 每次换成新的一句，都会逐字显示
  running: true,        // false：左边是 ✓（或 doneIcon），文字不扫光
)

// 只要星光
const AiSparkle(size: AppIconSizes.s)

// 流式输出的文字：MathText 的 reveal 交给 GraphemeRevealText
MathText(markdown, streaming: streaming, reveal: true)
```

它们都读"减少动态效果"（静止 / 直接显示）、都在 `TickerMode` 关闭时暂停。星光和扫光只在 AI 真的在做事时放，做完就换成静态的 ✓ 和文字。


## 全屏 AI 过程页（2026-11-16）

讲题前的「AI 正在准备」和练习的「正在出题」是同一个组件 `AiProcessPage`（`design_system/layout/ai_process_page.dart`），页面只给内容：

```dart
AiProcessPage(
  title: l10n.tutorPreparingTitle,          // 书本下面的标题，带扫光、逐字出现
  subtitle: focused ? l10n.xxx : null,      // 可省：确实要解释时才给一行
  steps: [                                  // AI 在做的事，一行一步（左右排时在右栏最上面）；空列表不显示
    AiProcessStep(label: '第 1 道出好了', running: false),
    AiProcessStep(label: '正在出第 2 道', running: true),
  ],
  content: AiProcessCard(                   // 右边（窄窗口在下面）的卡片，可省
    title: '春',
    meta: '第一单元',
    child: …,                               // 原题、错题列表、细则列表……
  ),
  onBack: () => context.pop(),              // 左上角悬浮的白底圆按钮
  announce: l10n.xxx,                        // 读屏播报，默认用 title
)
```

- 背景固定是 `ThinkingBackground`（有颜色的雾面），没有顶栏；返回按钮悬浮在左上角（安全区 + `AppSpacing.l`），`AppIconButtonKind.paper`
- 窗口宽 ≥ 840（`atLeastExpanded`）左右排：左边书本动画、标题、说明；右边从上到下是步骤卡和 `content`，两张卡同一种样子（块层底色、`AppShapes.card`、内边距 `AppSpacing.l`），间隔 `AppSpacing.l`；没有 `content` 时步骤卡留在标题下面。两栏 5 : 6，间隔 `AppSpacing.xxl`，整体最宽 `AppSizes.processMaxWidth`（1120），上下居中。左右两边各留出返回按钮那一条（按钮离边 `AppSpacing.l` + 48 + 再隔 `AppSpacing.l`），内容不会钻到返回按钮底下。左边放不下时只滚左边
- 更窄时上下排，最宽 `AppSizes.preparingMaxWidth`（640），整页可以滚动
- `AiProcessCard` 的内容太高时底部渐隐（`fade: false` 时改成等比缩小放进去，给原题照片）：左右排时最高到右栏除去步骤卡剩下的高度，上下排时最高到窗口高的 38%
- 步骤行按序号保持身份（同一行从「正在」变成 ✓ 不重建），新增的一行用 `StaggerIn` 出现；整页「减少动态效果」时书本静止、文字直接显示
- 入场 / 退场的淡入淡出（讲题的 `TutorPreparingOverlay`）由调用的页面自己做，组件不管

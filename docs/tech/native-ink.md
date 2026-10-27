# 原生低延迟手写（packages/native_ink）

草稿纸和手写提问用的手写画布。iPad、安卓平板上使用系统的原生手写组件，其他平台（以及测试）继续使用 Flutter 绘制的 `InkCanvas`。

## 1. 目标

| 项 | 标准 |
|---|---|
| 书写延迟 | iPad（PencilKit）< 20 ms；安卓 10 及以上（Jetpack Ink 前缓冲渲染）< 25 ms；Flutter 版 < 50 ms |
| 功能 | 与 Flutter 版完全一致：笔 / 铅笔 × 3 种颜色、整笔橡皮、撤销 / 重做 / 清空、只用笔书写（防误触）、自动保存、导出识别图片 |
| 业务无感 | 业务代码只和 `InkController` 打交道，不关心底下是哪种实现 |

## 2. 结构

```
InkController（Dart：笔迹数据、撤销重做、橡皮命中、序列化，唯一的数据来源）
      ↑ 写完的一笔、橡皮经过的位置        ↓ 增删笔迹、切换工具、防误触开关
InkSurface（按平台选择实现）
 ├─ NativeInkCanvas ── packages/native_ink（平台视图）
 │     ├─ iOS：PencilKit（PKCanvasView）
 │     ├─ 安卓：Jetpack Ink（androidx.ink 1.0）+ 运动预测
 │     └─ 鸿蒙：Pen Kit（M2，随鸿蒙版一起做）
 └─ InkCanvas（Flutter 绘制）
```

`packages/native_ink` 不依赖 App 的任何代码，笔迹用自己的简单格式，可以被其他 Flutter 工程复用。

**底色（2026-10-10）**：`InkSurface` / `NativeInkCanvas` / `InkCanvas` 默认在画布下面铺一层不透明的纸（`AppColors.paper`）和网格；传 `showPaper: false` 就只画网格、不铺纸，由外面的容器给底色。草稿纸弹层（`ScratchpadLayer` → `AppFloatingPanel`）用后者：底色是半透明的纸（`AppColors.scratchPaper`），题目从下面隐约透出来。原生视图本来就是透明的，笔迹（原生视图）永远在半透明纸和题目的**上面**，所以笔迹是实色。弹层每次打开才创建画布（收起时不挂载），笔迹在 `InkController` 里，重新创建后由 `setStrokes` 同步回去。

**铅笔（2026-10-27）**：铅笔是 Dart 侧的笔迹样式（`InkBrush.pencil`：基础粗细 2 dp，实色、颜色向纸色靠近 22%），不是原生的新笔刷。下发给原生的仍是 `setTool(pen, color, width)` 和每笔的 `color` / `width`，**通道协议、PencilKit 和 Jetpack Ink 的代码都没有改**；每一笔是笔还是铅笔记在 `InkStroke.brush` 里（存档字段 `b`，缺省是笔），重新下发时按它取颜色和粗细。不用透明度：Flutter 版逐段画线，半透明的圆头叠起来会出现一串深点，原生两边对半透明的混合方式也各不相同，实色在三套渲染里一致。要真正的铅笔纹理（PencilKit 的 `.pencil`）是以后的事，那时才需要给协议加样式字段。导出识别图时铅笔与笔同色（`InkPalette.recognition`），只是细一点。

**导出给草稿纸识别的图（2026-10-27）**：`InkCanvas.renderForReading(strokes)` 只导出有笔迹的那一块（所有笔点的外接矩形，四周留 24 dp，至少 160 × 96 dp），白底，用 `InkPalette.recognition`，不画网格；小字按 2～3 倍放大，整块太大时缩小到长边 ≤ 1600 px，结果小于网关圈选转写的上限（解码后 ≤ 2 MB、≤ 4 百万像素）。和「手写提问」导出整张画布（`renderForRecognition`）不同：那个要保留整页的版面，这个只要字。图与原生还是 Flutter 画布无关——笔迹都在 `InkController` 里，不需要原生视图截图。

## 3. 分工

| 事情 | 谁负责 | 原因 |
|---|---|---|
| 正在写的这一笔：采集、预测、渲染 | 原生 | 低延迟的关键 |
| 已经写完的笔迹：渲染 | 原生 | 与正在写的一笔用同一套渲染，落笔前后不会"变样" |
| 笔迹数据、撤销重做、自动保存、序列化 | Dart（`InkController`） | 各平台共用一套逻辑和存储格式 |
| 橡皮 | 原生把橡皮经过的位置发给 Dart；Dart 判断擦掉哪几笔，记入撤销历史，再通知原生删除 | 擦除规则和撤销历史只有一份 |

## 4. 通道协议

每个画布一个 `MethodChannel('native_ink/<viewId>')`。

| 方向 | 方法 | 参数 |
|---|---|---|
| Dart → 原生 | `setTool` | `tool`：`pen` / `eraser`；`color`（ARGB 整数）、`width` |
| | `setStylusOnly` | `value` |
| | `setStrokes` | `strokes`：全部笔迹（载入、撤销重做后同步） |
| | `addStroke` / `removeStrokes` / `clear` | 单笔增加、按 ID 删除、清空 |
| 原生 → Dart | `strokeFinished` | `stroke`：写完的一笔 |
| | `eraseAt` | `x`、`y`：橡皮经过的位置 |
| | `stylusDetected` | 第一次检测到手写笔 |

笔迹格式：`{"id": "…", "color": 4280361249, "width": 3.0, "points": [x, y, 压力, x, y, 压力, …]}`，坐标是画布内的逻辑像素，压力 0～1。

## 5. 平台细节

### iOS：PencilKit

- `PKCanvasView` 背景透明，网格由 Flutter 画在下面
- 笔：`PKInkingTool(.pen)`，颜色、粗细由 Dart 决定，笔锋和压感由 PencilKit 处理
- 防误触：开启"只用笔书写"时 `drawingPolicy = .pencilOnly`
- 第一次检测到 Apple Pencil 时通知 Dart，自动开启防误触（与 Flutter 版行为一致）
- 橡皮模式：关闭 PencilKit 的绘制手势，改用自己的手势把位置发给 Dart
- 已知问题：工具切换是异步到达的，点完橡皮立刻（几十毫秒内）落笔时，这一次触摸可能既不写也不擦，抬笔再擦即可。改进方向是让橡皮手势一直跟踪触摸、只在橡皮模式下上报，待真机验证后再合入
- 防误触对橡皮同样有效：开启"只用笔书写"后，橡皮只响应笔，手掌碰到画布不会擦掉笔迹
- 固定浅色外观：PencilKit 默认会在深色模式下反转笔迹颜色，颜色统一由 Dart 按主题决定
- 笔迹 ID：原生维护一个与 `drawing.strokes` 顺序一致的 ID 数组
- 压力：用笔迹点的粗细换算成 0～1 保存，载入时按同一公式换算回来，保存前后笔迹一致

**iOS 的目录结构（Swift Package Manager）**

Flutter 3.47 默认用 Swift Package Manager 引入 iOS 插件，只支持 CocoaPods 的插件会被警告"以后会变成错误"。所以 iOS 部分按 Flutter 官方的插件模板组织：

```
packages/native_ink/ios/
 ├─ native_ink/                       Swift Package（Flutter 只认这个路径：ios/<插件名>/Package.swift）
 │   ├─ Package.swift
 │   └─ Sources/native_ink/           Swift 源码和隐私清单（PrivacyInfo.xcprivacy）
 └─ native_ink.podspec                CocoaPods 的描述，指向同一份源码，给关掉 Swift Package Manager 的人用
```

- 源码只有一份：改 `Sources/native_ink/` 下的文件，podspec 的 `source_files` / `resource_bundles` 路径跟着源码目录走，移动文件时一起改
- `Package.swift` 依赖 Flutter 工具链生成的 `FlutterFramework` 包（`../FlutterFramework`），照抄官方模板，不要改这一项；只在 Flutter 3.47 上验证过（插件 `pubspec.yaml` 里的 Flutter 下限保持 3.35，是给安卓和鸿蒙用的，不代表 iOS 也能用 3.35 构建）
- 最低系统版本和 Flutter 一致（iOS 15）；代码里还留着 iOS 14 的 `#available` 判断，不影响使用
- App 工程（`apps/pad/ios`）因此不再需要 CocoaPods：没有 `Podfile`、`Podfile.lock`、`Pods/`。以后加的插件如果只支持 CocoaPods，Flutter 会自动补回 Podfile，并在构建时警告，优先换成支持 Swift Package Manager 的插件

### 安卓：Jetpack Ink

- `InProgressStrokesView` 负责正在写的一笔。安卓 10 及以上使用前缓冲渲染，延迟最低；写完后移交给已完成笔迹层（`CanvasStrokeRenderer` 自绘）
- 运动预测：`androidx.input` 的 `MotionEventPredictor`
- `requestUnbufferedDispatch` 获取不经合并的触摸事件
- 平台视图使用 Hybrid Composition（`initExpensiveAndroidView`）：前缓冲渲染要求视图在真实的窗口层级里
- 防误触：开启"只用笔书写"时忽略手指触摸
- 切到橡皮、开启防误触时，取消已经按下、正在写的那一笔（否则它会一直停在"正在写"的图层上）
- 物理像素和逻辑像素的换算，只用传给视图的 `context`（Activity）的 `resources.displayMetrics.density`。`MainActivity` 会按面板真实 ppi 调整 Activity 的 density（[02-pad-experience.md](../product/02-pad-experience.md) 第 3.3 节），Flutter 的像素比取自同一个值，两边才一致；不要用 `Resources.getSystem()` 或 Application 的 density。（Flutter 3.47.5 里平台视图拿到的 `context` 就是 Activity：`FlutterEngineConnectionRegistry.attachToActivityInternal` 把 Activity 传给 `PlatformViewsControllerDelegator.attach`。升级 Flutter 后要重新核对：对 Gradle 缓存里的 `flutter_embedding_*.jar` 用 `javap -c` 看这个方法）

### 鸿蒙：Pen Kit（M2）

随鸿蒙版一起适配（见 [harmonyos.md](harmonyos.md)）。在此之前鸿蒙上使用 Flutter 版。

## 6. 降级

- 平台不支持（含鸿蒙、测试环境）时，使用 Flutter 版 `InkCanvas`
- 原生画布出错（安卓上视图创建失败，或者任何一条命令执行失败）时，当场换成 Flutter 版，本次运行不再尝试原生版，并记录日志（`ink` 模块）。已写的笔迹都在 `InkController` 里，不会丢
- 启动参数 `--dart-define=NATIVE_INK=false` 关闭原生手写，方便对比和排查问题
- 启动后第一次用到画布时，日志里记录用的是哪一种（`native ink on` / `unavailable` / `off`）

## 7. 测试

| 层 | 方法 |
|---|---|
| Dart | 插件：通道协议、命令排队、命令失败上报（`packages/native_ink/test`）；App：`NativeInkCanvas` 与 `InkController` 的同步、出错退回 Flutter 版、启动参数（`test/shared/ink/native_ink_canvas_test.dart`，用假的平台视图代替 PencilKit） |
| iOS | 模拟器上用触摸书写：笔迹、颜色、撤销重做、橡皮、撤销橡皮、清空 |
| 安卓 | 编译通过；书写、延迟和压感在真机上验证；调整过 density 的设备（如华为 BZT3-AL00）上还要核对落笔位置和笔画粗细 |
| 延迟 | 240 fps 慢动作录像，数笔尖与笔迹末端之间差几帧 |

### 圈选截图的端侧回归

全局通道 `native_ink` 的 `canCaptureWindow` 独立于书写的 `isAvailable`：Android API 26+ 返回 true，API 24/25 返回 false；iOS 返回 true。客户端在不支持窗口截图的原生平台隐藏圈选入口，不能退回不含原生视图的截图。未注册原生插件的测试及桌面环境仍可使用 Flutter 截图。

**Android 目前由客户端（`circleCaptureAvailableProvider`）默认关闭入口**，插件的 `canCaptureWindow` 本身不变：`captureWindow` 用 `PixelCopy.request(Window…)`，它只复制窗口自己的缓冲，而 Flutter 默认画在独立的 SurfaceView 里，只有 Hybrid Composition 平台视图（原生笔画布）在屏时才会切成普通视图，所以没有笔画布的页面可能拿到缺少 Flutter 画面的位图。验证办法和修法见 `docs/product/features/circle-ask.md`「Android 窗口快照尚未在真机验证」；真机验证时用 `--dart-define=CIRCLE_ANDROID_CAPTURE=true` 构建打开。`integration_test/circle_native_test.dart` 的页面始终挂着原生笔画布，测不到这种情形，Android 上要另加一个没有笔画布页面的用例。

`apps/pad/integration_test/circle_native_test.dart` 在真实原生视图中载入合成笔迹，检查窗口快照及实际上传裁图的像素，验证 Flutter / 原生混合画面与全局圈选链路。该测试不等同于实体笔和手掌误触测试。默认使用模拟答疑；显式传入 `CIRCLE_LIVE_GATEWAY` 才调用真实视觉模型。

历史页回归按当前 AI 会话需求检查常驻输入框、打开时不自动聚焦、不触发新模型回合及不新增作答记录；不能再使用旧的「历史只读、没有输入框」断言。软件键盘回归要求测试模拟器关闭硬件键盘连接，保留键盘实际出现及回合结束后不消失的断言。

Android CameraX 1.6.0 的元数据将 `androidx.concurrent:concurrent-futures:1.1.0` 仅列为 runtime 依赖；JDK 25 编译相机插件时会解析其带类型注解的成员，需要在该插件的 compile classpath 补上同版本 compileOnly 依赖。版本与原有 runtime 保持一致，不修改运行时相机版本。

2026-10-22 维护：原生笔 Dart 包加入独立 analyze/test 检查，移除 foundation 已导出的重复 typed_data 导入；通道、笔画格式与平台实现不变。插件为仓库内部包（`publish_to: none`），保留当前已验证的 `pubspec.lock` 并纳入版本管理，CI 使用 `--enforce-lockfile`。模板里的忽略规则曾导致干净检出缺少锁文件，不能用开发机已有文件代替可复现输入。

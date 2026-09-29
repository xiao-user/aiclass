# 原生低延迟手写（packages/native_ink）

草稿纸和手写提问用的手写画布。iPad、安卓平板上使用系统的原生手写组件，其他平台（以及测试）继续使用 Flutter 绘制的 `InkCanvas`。

## 1. 目标

| 项 | 标准 |
|---|---|
| 书写延迟 | iPad（PencilKit）< 20 ms；安卓 10 及以上（Jetpack Ink 前缓冲渲染）< 25 ms；Flutter 版 < 50 ms |
| 功能 | 与 Flutter 版完全一致：3 种颜色 × 3 种粗细、整笔橡皮、撤销 / 重做 / 清空、只用笔书写（防误触）、自动保存、导出识别图片 |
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
- 固定浅色外观：PencilKit 默认会在深色模式下反转笔迹颜色，颜色统一由 Dart 按主题决定
- 笔迹 ID：原生维护一个与 `drawing.strokes` 顺序一致的 ID 数组
- 压力：用笔迹点的粗细换算成 0～1 保存，载入时按同一公式换算回来，保存前后笔迹一致

### 安卓：Jetpack Ink

- `InProgressStrokesView` 负责正在写的一笔。安卓 10 及以上使用前缓冲渲染，延迟最低；写完后移交给已完成笔迹层（`CanvasStrokeRenderer` 自绘）
- 运动预测：`androidx.input` 的 `MotionEventPredictor`
- `requestUnbufferedDispatch` 获取不经合并的触摸事件
- 平台视图使用 Hybrid Composition（`initExpensiveAndroidView`）：前缓冲渲染要求视图在真实的窗口层级里
- 防误触：开启"只用笔书写"时忽略手指触摸

### 鸿蒙：Pen Kit（M2）

随鸿蒙版一起适配（见 [harmonyos.md](harmonyos.md)）。在此之前鸿蒙上使用 Flutter 版。

## 6. 降级

- 平台不支持时，自动使用 Flutter 版 `InkCanvas`
- 原生视图创建失败时，自动退回 Flutter 版，并记录日志
- 开发者选项里可以关闭"原生手写"，方便对比和排查问题

## 7. 测试

| 层 | 方法 |
|---|---|
| Dart | `InkController` 与通道协议的单元测试（假通道） |
| iOS | 模拟器上用鼠标书写：笔迹、颜色粗细、撤销重做、橡皮、退出再进入后恢复 |
| 安卓 | 编译通过；延迟和压感在真机上验证 |
| 延迟 | 240 fps 慢动作录像，数笔尖与笔迹末端之间差几帧 |

# 性能：预算、降档与守卫（apps/pad）

目标：**低配的安卓平板和老 iPad 上也不顿**。以"最差的目标机"为准——2000 元档安卓平板（华为 BZT3-AL00：Kirin 710A、Mali-G51、EMUI 10.1 / Android 10）。这份文档只写规则和检查办法；图谱的具体做法见 [知识图谱](../product/features/knowledge-graph.md) 的"性能"一节，视觉规范见 [06-hub-style](../product/06-hub-style.md)。

## 1. 预算

| 项 | 预算 |
|---|---|
| 空闲（没有手指在动、没有进行中的反馈动画） | 装饰动画最多 25 帧/秒，**30 秒没有触摸就停**，之后 0 帧 |
| 一帧 build 与 raster | 各 ≤ 16.6 ms（60 Hz）；超过 20 ms 算一次卡顿帧 |
| 选中一个节点（点一下到画面更新） | 不重建整张图，不超过 1 帧 |
| 全目录（285 个细则）平移 / 捏合 | 同屏构建的节点 ≤ 90 个；缩得很小（< 0.45）只画章，不画节点和连线 |
| 冷启动到首页可操作 | < 2 秒（[02](../product/02-pad-experience.md) 第 11 节）；图谱页不在启动时做重活 |

这些数字里**只有结构性的能在没有设备时验证**（第 4 节的守卫测试）；毫秒要在真机上量（第 5 节）。

## 2. 规则

1. **空闲 ≈ 0 帧**。引擎每画一帧都要把整棵图层树重新合成一遍，所以"一直在动"的代价是整屏的，不是那个小动画的。
2. **装饰动画走 `AmbientClock`**（`design_system/motion/ambient_clock.dart`），不自己 `repeat()`：它是定时器驱动的低帧率时钟（帧率由档位定），只在有订阅者时运行，隐藏页、"减少动态效果"、空闲 30 秒都不走。星空是这类动画。
3. **选中反馈是有限次的**：选中球的边缘流光、连线的光带演几圈就停（圈数由档位定），选中态本身（放大、柔光）一直保持。
4. **枢纽页和图谱里不用离屏层**：不用 `MaskFilter` / `ImageFilter` / `BackdropFilter` / `saveLayer` / `Opacity` / `AnimatedOpacity` / `FadeTransition` / 带模糊的 `BoxShadow`。变淡改成在绘制时直接乘透明度；柔和的投影用几层实心形状叠出来。唯一的例外是 `HubEdgeFade`（装不下的方向才有一层遮罩，没有渐隐的边零成本），登记在 `design_rules_test.dart` 里。
5. **静态几何算一次**：连线的路径（线身和箭头）随布局算一次，重画只是 `drawPath`；逐帧不 `computeMetrics`、不新建渐变 Shader。
6. **只建看得见的节点**：全目录地图按视口（外扩一格）建节点；缩得很小时只画章（语义缩放）。局部图（一章加它的先学，不到 25 个）不裁剪。
7. **看不见的页面不跟着数据重建**：图谱页在被盖住或翻到别的页时不再重建，回到前台时补一次。
8. 画布里的 `CustomPaint` 要么有 `RepaintBoundary`，要么确定它每帧重画也便宜：`InteractiveViewer` 平移时，子树里没有 `RepaintBoundary` 的画笔**每个平移帧都会重画**（2026-10-28 探针证实）。

## 3. 档位

`FrameBudgetMonitor`（`design_system/perf/`）用 `SchedulerBinding.addTimingsCallback` 看最近 90 帧：超过 20 ms 的帧占 20% 以上就降一档；之后 1800 帧里卡顿帧不到 2% 才升一档；升上去又在 2 分钟内降下来，本次运行不再升。启动后前 120 帧不算。只在 profile / release 包里接线（debug 包本来就慢）。

| 档位 | 环境动画（星空） | 选中球流光 | 连线光带 | 面板投影 |
|---|---|---|---|---|
| `full` | 25 帧/秒 | 3 圈 | 2 圈 | 有 |
| `balanced` | 10 帧/秒 | 2 圈 | 1 圈 | 有 |
| `lite` | 静止 | 不演 | 不演 | 无 |

- 手动指定：`--dart-define=PERF_TIER=full|balanced|lite`（指定后不再自动升降），在设备上对比三档的观感和帧率用。
- 档位变化会写一行日志 `perf tier full -> balanced (janky 21/90)`，真机上用 `adb logcat | grep perf` 看。
- 档位只改**装饰**，不改信息：节点、连线、状态色、选中态在三档里一样。

## 4. 守卫测试（不需要设备）

| 测试 | 守住什么 |
|---|---|
| `test/design_system/perf_test.dart` | `FrameBudgetMonitor` 的升降档与防抖；`AmbientClock` 的帧率、隐藏 / 空闲停止、冻结相位、无订阅时没有定时器；`PerfScope` |
| `test/app/perf_host_test.dart` | `PerfHost`：默认 `full`、指定档位固定、听引擎的帧耗时自动降档（预热期不算）、debug 包不听、销毁时撤掉监听 |
| `test/design_system/hub_graph_stars_test.dart` | 星空按档位帧率重绘（1 秒内 ≤ 25 次），空闲 30 秒后不再排帧，`lite` 静止 |
| `test/design_system/hub_graph_orb_test.dart` | 选中流光演完圈数后停止排帧、`lite` 档不演；变淡的不透明度乘进每一笔 |
| `test/design_system/hub_edge_fade_test.dart` | 渐隐的像素结果不变；**遮罩层数**：没有渐隐的边 0 层、一个方向 1 层、两个方向 2 层；边没变时重建不重画里面的子树 |
| `test/design_system/hub_panel_shadow_test.dart` | 前层面板的投影：`full` 档在面板外、向下偏、由近到远逐层变淡；`lite` 档面板外一个像素都不画 |
| `test/features/graph/graph_flow_layer_test.dart` | 连线光带演完圈数就停，换了选中点才重演，隐藏 / 减少动态效果停止，`balanced` 少一圈、`lite` 不演 |
| `test/features/graph/graph_perf_test.dart` | 局部图 / 章级图平移时整张地图和连线两层的图片层不换（没重画）；流光、光带演着的时候地图那一层不重画；全目录同屏节点 ≤ 90、平移到别处节点跟着建、缩到 0.45 以下节点和连线都没有（0.5 才回来）；局部图不裁剪；地图里没有 `Opacity` / `AnimatedOpacity` / `FadeTransition`；翻走后学情变了图谱页不重建、翻回来补一次；翻走又翻回来什么都没变连这一次也省了 |
| `test/design_system/design_rules_test.dart`（性能规则） | `design_system/hub/`、`features/graph/`、`app/shell/` 不出现离屏层 / 模糊 / 遮罩 / 透明度层 / 带模糊的 `BoxShadow` / 自己跑的 `repeat()` 和 `Timer.periodic`；例外（`HubEdgeFade` 的遮罩）要登记并写理由 |

## 5. 在设备上验证（之后自己做）

1. 看渲染后端：`adb logcat | grep -iE "impeller|skia|vulkan"`，确认是 Impeller（Vulkan）还是 Skia（GL）。要对比就分别用 `flutter run --profile --enable-impeller` / `--no-enable-impeller`。
2. 三档各跑一遍：`flutter run --profile -d <设备> --dart-define=PERF_TIER=lite`（再换 `balanced`、`full`），打开 DevTools 的 Performance 叠层或 `flutter run --profile` 里按 `P`。
3. 看这几个动作的 UI 线程和 raster 线程耗时（柱子不超过 16 ms）：
   - 图谱页空闲 10 秒（应该几乎没有帧，30 秒后一帧都没有）；
   - 选中一个节点（流光演完就停）；
   - 年级选"全部"，平移、双指缩放、缩到最小再放大；
   - 详情面板滑入滑出；
   - 五页左右翻页（翻到图谱页那一下）。
4. 不放心自动降档的阈值，改 `design_system/tokens/perf.dart` 里的 `AppPerf`。

## 6. 基线（实测）

发版前用同样的方法量一遍，加一行和上一行比。「包」一列抄设置 → 关于 → 版本（构建号和提交号由 `make build-ios` / `make build-info` 带进包里）。

| 日期 | 包 | iOS release 包 | 压缩后 | Dart 代码 | 资源 | Flutter 引擎 | 冷启动（到首帧） |
|---|---|---|---|---|---|---|---|
| 2026-11-23 | `0.1.0+122.3aa20be8-dirty` | 56.2 MB | 32.2 MB | 14.5 MB | 29.4 MB | 10.0 MB | 没量：iPad 离线 |

资源里字体占 15.6 MB（霞鹜文楷 Lite 13.3 MB、毛垦糖圆 2.3 MB），插图 6.7 MB，导航图 3.2 MB，forui 带的 Inter 字体 1.7 MB。

- **包体**：在 `apps/pad` 里 `flutter build ios --release --no-codesign --analyze-size $(make -s build-info)`（再加上连网关的 `--dart-define`）。量 `build/ios/iphoneos/Runner.app` 的 `du -sk`，压缩后的大小用 `ditto -c -k --keepParent Runner.app runner.zip`，接近下载量（App Store 还会加密、按机型裁剪）。各个包占多少在 `~/.flutter-devtools/ios-code-size-analysis_*.json`，`dart devtools --appSizeBase=<那个文件>` 打开。
- **冷启动**：真机连上并解锁，`flutter run --profile --trace-startup -d <设备> $(make -s build-info)`，结束后读 `build/start_up_info.json` 的 `timeToFirstFrameRasterizedMicros`（引擎启动到第一帧画出）。杀掉 App 重跑 3 次，取中位数。首帧之后首页还要等数据，所以它只是「冷启动到首页可操作 < 2 秒」（第 1 节）的下限。profile 包会覆盖设备上装的那一版。

## 7. 取舍和没做的

- **节点变淡是瞬时切换，没有逐点的淡入淡出**。以前每个节点一个 `AnimatedOpacity`，285 个节点就是 285 个离屏层（每帧 285 次 `saveLayer`），而且停着不动时也在。现在变淡乘进绘制的颜色里（球的 `opacity`、名称字的透明度），停着是零层；代价是选中 / 筛选时其余节点"一下变淡"而不是 280 ms 渐变。以后想要渐变，只在局部图（不到 25 个点）上做，全目录不做。
- 细则目录 JSON（113 KB）仍在主线程解析：约十几毫秒，一次，只发生在启动；没有换成后台 isolate（要处理测试里的假时钟）。
- 档位只在本次运行里记，不落盘；重启后重新学（前 120 帧不算，之后几秒内就会降下来）。
- 图谱页第一次还是会在启动时建一遍（五个枢纽页都是 `preload`，翻页时相邻页才有内容）；"盖住就不重建"管的是之后的更新。启动耗时要等真机数据再决定要不要把第一次也推迟到首次翻到。
- 其余四个枢纽页没有做"盖住时不重建"；它们的页面比图谱轻得多，以后量出问题再加。
- 星空、光球、遮罩、投影的毫秒数没有设备数据，上面的预算是结构性的。

# 客户端架构（apps/pad）

## 1. 技术栈

| 类别 | 选型 | 版本 | 说明 |
|---|---|---|---|
| 框架 | Flutter / Dart | 3.47.5 / 3.13.4 | 高于 Flutter-OH（鸿蒙版）的 3.35 基线，鸿蒙适配时再处理，见 [harmonyos.md](harmonyos.md) |
| 界面库 | forui / material_ui / cupertino_ui | 0.27.3（锁定）/ 1.5 / 1.1 | 只在 `lib/design_system/` 里引入，页面只用 `AppXxx` 组件，见第 12 节 |
| 状态管理 | flutter_riverpod | 3.4 | 手写 Provider，不用 riverpod_generator |
| 路由 | go_router | 17.2 | `StatefulShellRoute` 保留各标签页的状态 |
| 数据模型 | freezed + json_serializable | 4.0 / 6.14 | 不可变模型、联合类型（sealed）、JSON；生成器要和 Dart 版本匹配（`make gen`） |
| 网络 | dio | 5.11 | SSE 流式解析在 `core/network/sse.dart` |
| 本地存储 | sembast | 3.8 | 纯 Dart 文档数据库，鸿蒙可直接用 |
| 敏感数据 | flutter_secure_storage | 11.2 | 家长 PIN 摘要、登录令牌 |
| 公式 | flutter_math_fork | 0.7 | 原生渲染 LaTeX |
| 函数图 | math_expressions | 3.2 | 解析 `x^2 - 4*x + 3` 这类表达式 |
| 互动内容 | webview_flutter | 4.13 | 只用于"互动内容块" |
| 拍题 | camera / image_picker / image | 0.12 / 1.2 / 4.10 | 图片处理是纯 Dart，在 isolate 中运行 |

## 2. 目录结构

```
apps/pad/
├── lib/
│   ├── main.dart                 入口 → bootstrap()
│   ├── bootstrap.dart            配置、日志、全局错误处理、数据库、启动状态注入
│   ├── app/                      组合层：只有这里可以把各功能拼在一起
│   │   ├── app.dart              MaterialApp：主题、文案、字号、暖色护眼、护眼浮层
│   │   ├── router/               路由表与守卫（app_router.dart）、路由常量（app_routes.dart）
│   │   ├── shell/                主框架 HubShell：深色背景 + 离线横幅 + 五个枢纽页（HubPager，左右滑动翻页）+ 底部的坞（五个目的地）
│   │   ├── app_lifecycle_host.dart  前后台切换：暂停护眼计时、锁定家长模式
│   │   ├── display_metrics_reporter.dart  启动后上报一次显示信息（display_metrics）
│   │   ├── perf_host.dart        性能档位宿主：FrameBudgetMonitor 听帧耗时自动升降档 + 共用的 AmbientClock，经 PerfScope 交给整棵树（`--dart-define=PERF_TIER` 可固定档位）
│   │   └── demo_seeder.dart      开发环境示例数据
│   ├── core/                     与业务无关的基础设施
│   │   ├── config/               AppConfig（--dart-define）、模拟 / 远程服务切换
│   │   ├── network/              Dio 与拦截器、SSE 客户端
│   │   ├── storage/              sembast 数据库、安全存储、键值设置
│   │   ├── error/                AppException 异常体系
│   │   ├── analytics/            埋点接口
│   │   ├── platform/             原生层信息（安卓：真实 ppi、density 决策）
│   │   ├── connectivity/         网络状态
│   │   ├── logging/              日志（含内存环形缓冲，开发者选项可查看）
│   │   └── utils/                Clock（可替换时间源）、ID
│   ├── design_system/            设计令牌、主题、窗口尺寸分级、通用组件、公式文字、动效零件（motion/，含低帧率的环境时钟 `ambient_clock.dart`）、声音与触感出口（feedback/）、枢纽页组件（hub/）、性能档位（perf/：`PerfTier`、`FrameBudgetMonitor`、`PerfScope`，规则见 [performance.md](performance.md)）
│   ├── shared/                   跨功能共享的业务模块
│   │   ├── domain/               题目、知识点、学生档案、家长设置、偏好设置
│   │   ├── data/                 档案、设置、家长 PIN、知识点目录、题目图片存储
│   │   ├── ink/                  手写画布（草稿纸、手写提问）、草稿纸识别（InkReader：笔迹 → 文字）
│   │   ├── feedback/             声音与触感：播放器实现（audioplayers）、读设置的 appFeedbackProvider
│   │   ├── eye_care/             护眼计时与提醒浮层、每日时长
│   │   ├── demo/                 示例题与讲题脚本的加载
│   │   └── widgets/              题目展示 ProblemView、枢纽页块里的题干摘要 ProblemSnippet
│   ├── features/                 按功能划分，每个功能内部再分三层
│   │   ├── onboarding/           首次使用引导
│   │   ├── home/                 首页
│   │   ├── capture/              拍题：相机、框题、图片处理、识别、确认、手写提问
│   │   ├── tutor/                引导讲题：协议模型、事件组装、提示规则、模拟引擎、界面
│   │   ├── ask/                  答疑（问 AI 一个问题）：开始请求、远程 / 模拟仓库、答疑页；对话区和输入区用讲题的
│   │   ├── mistakes/             错题本
│   │   ├── review/               间隔复习：调度规则、复习队列、复习概览 ReviewHub（练习页「错题复习」页签的内容）
│   │   ├── learning/             学情：知识图谱（前置、卡点、补学链、布局）、掌握度模型、知识点状态、作答记录；
│   │   │                         没有页面，练习、讲题、图谱都通过 `learning.dart` 使用它
│   │   ├── practice/             练习：推题请求、取题、判分、一组练习的状态机、首页 / 做题页 / 小结 / 知识点页
│   │   ├── graph/                AI 知识图谱：地图、列表、详情面板
│   │   ├── parent/               家长模式：PIN 验证、周报、设置
│   │   ├── settings/             我的与设置、开发者选项
│   │   └── diagnosis/            知识诊断（M2，当前为占位页）
│   └── l10n/                     文案：arb/app_zh.arb → generated/；labels.dart 枚举与异常文案
├── assets/
│   ├── data/                     知识点目录、示例讲题脚本
│   ├── sounds/                   音效（tools/sounds/generate.py 合成，原创）
│   └── web/                      互动内容的 WebView 外壳
└── test/                         单元测试与界面冒烟测试
```

每个功能内部：

| 层 | 放什么 | 约束 |
|---|---|---|
| `domain/` | 实体、仓库接口、纯规则（调度、提示阶梯、周报计算） | 不依赖界面；规则都要有单元测试 |
| `data/` | 仓库实现（本地 / 远程 / 模拟）、Provider 组装 | 实现 domain 接口；把底层错误转换成 `AppException` |
| `presentation/` | 页面、控制器（Notifier）、组件 | 通过 Provider 使用数据层，不直接 new 仓库 |

## 3. 依赖规则

```
app  →  features  →  shared  →  design_system / core
```

- `core` 不依赖任何业务代码
- 功能之间只能通过对方的**公开出口**（`features/<名字>/<名字>.dart`）或 `domain/` 互相引用，**不能**引用对方的 `data/` 实现或 `presentation/`
  - 例如错题本通过 `features/tutor/tutor.dart` 创建讲题会话
- 所有功能都可以引用 `app/router/app_routes.dart`（只有路由常量）
- 唯一的例外：设置页的开发者选项引用 `app/demo_seeder.dart`
- 需要被多个功能共用的界面组件，放到 `shared/` 或 `design_system/`（例如草稿纸 `shared/ink/scratchpad_layer.dart`：左下角的悬浮按钮 + 近全屏的半透明弹层，讲题、练习、复习共用；页面把"弹层开着没有"放在自己的 State 里，旋转、窗口尺寸切换时不丢）

## 4. 状态管理约定（Riverpod 3）

- Provider 写在它所依赖的类的同一个文件底部，按"名词 + Provider"命名
- 页面状态用 `Notifier` / `AsyncNotifier`；family 参数通过**构造函数**传入（Riverpod 3 的写法）：
  ```dart
  final tutorControllerProvider = NotifierProvider.autoDispose
      .family<TutorController, TutorViewState, String>(TutorController.new);
  ```
- 启动期就确定的依赖（`AppConfig`、`AppDatabase`、档案、设置）在 `bootstrap.dart` 中 override 注入，路由守卫和首屏因此不需要等待
- `ProviderScope(retry: (_, _) => null)` 关闭了 Riverpod 3 的自动重试：失败交给界面上的「重试」
- **Notifier 销毁前后，`ref` 和 `state` 的使用有限制**（违反时 Riverpod 3 在调试模式下报断言错误）：
  - `onDispose` 里不能使用 `ref`，也不能读写 `state`。需要的依赖在 `build()` 中先取好存成字段；离开页面时还要保存的数据，也单独存成字段（见 `TutorController` 的 `_pendingSave`、`EyeCareController`）
  - 异步方法在 `await` 之前把依赖都取好：`await` 期间页面可能已经关闭。`await` 之后先判断 `ref.mounted`，再修改 `state`（见 `ReviewSessionController.answer`）
  - `Timer` 回调、事件流回调里，同样先判断 `ref.mounted`
- 模拟服务 / 远程网关由 `serviceModeProvider` 决定，各仓库 Provider 据此返回不同实现

## 5. 路由

| 路径 | 页面 | 导航器 |
|---|---|---|
| `/onboarding` | 首次引导 | 根 |
| `/home` | 首页 | 标签 0 |
| `/home/capture`（`?source=gallery`） | 相机 | 根（全屏） |
| `/home/solve` | 拍题讲题页（整页图 + 题号条 + 识别结果 + 讲题，一页到底） | 根（全屏） |
| `/home/crop` | 框题（只有「按单题重新框」会进来） | 根（全屏） |
| `/home/handwrite` | 手写提问 | 根（全屏） |
| `/home/tutor/:sessionId` | 引导讲题 | 根（全屏） |
| `/home/ask` | 答疑：问 AI 一个问题（[ask.md](../product/features/ask.md)） | 根（全屏） |
| `/home/diagnosis` | 知识诊断 | 根（全屏） |
| `/practice`（`?tab=chapters` 或 `?tab=review`） | **枢纽页**：练习（为你推荐 / 按章节 / 错题复习三个页签） | 标签 1 |
| `/practice/kp/:id` | 知识点页（一章的题目和「练这一章」），功能区 | 根（全屏） |
| `/practice/textbook` | 按教材目录看（版本 → 册 → 章 → 节，点知识点进知识点页），功能区 | 根（全屏） |
| `/practice/session` | 一组练习（做题、反馈、小结） | 根（全屏） |
| `/practice/review-session` | 错题复习进行中 | 根（全屏） |
| `/graph` | **枢纽页**：AI 知识图谱 | 标签 2 |
| `/mistakes` | **枢纽页**：错题本（待复习 + 全部 / 按知识点 / 按错因 / 最近错题） | 标签 3 |
| `/mistakes/list`、`/mistakes/:id` | 错题列表（列表 + 详情）、错题详情（窄窗），功能区 | 根（全屏） |
| `/me` | **枢纽页**：我的（档案 + 设置 / 家长模式 / 关于） | 标签 4 |
| `/me/settings`、`/me/parent-gate`、`/me/parent`、`/me/dev-bank` | 设置列表、家长 PIN、家长模式、题库浏览，功能区 | 根（全屏） |
| `/review`、`/review/session` | 老的复习入口，重定向到 `/practice?tab=review`、`/practice/review-session` | — |

- 全屏流程和所有**功能区**挂在所属标签下，但 `parentNavigatorKey` 指向根导航器：盖住坞，返回时回到原来的标签，枢纽页的状态原样保留（五个分支的导航器同时挂载，由 `HubPager` 摆放：`StatefulShellRoute` 的 `navigatorContainerBuilder`）；五个枢纽页是标签的根页面，深色、不滚动（[06-hub-style.md](../product/06-hub-style.md)）
- 流程内部前进用 `push`（保留返回路径）；流程结束用 `go`（例如讲完「再拍一道」回相机页）；拍题的几页之间用 `pushReplacement`（相机 → 拍题讲题页 →「按单题重新框」的框题页 → 拍题讲题页：框题页和旧的拍题讲题页都被替换，返回直接回相机页）
- 主导航 5 个标签：首页 / 练习 / 图谱 / 错题本 / 我的（底部的坞，也可以左右滑动切换；坞里没有拍题球）
- 守卫（`app_router.dart` 的 `redirect`）：没有学生档案 → 首次引导；家长模式未验证 → PIN 页；老的复习地址 → 练习页。档案和家长验证状态变化时通过 `refreshListenable` 重新执行守卫

## 6. 数据流：以引导讲题为例

1. 拍题讲题页（或讲题入口，如练习的「AI 带我做这题」）调用 `TutorSessionRepository.create(problem)`，在本地建一个空会话；讲题页 `go('/home/tutor/<id>')`，拍题讲题页则在页面里直接用 `tutorControllerProvider(sessionId)` 渲染
2. `TutorController` 读取会话：
   - 没有任何回合 → `TutorRepository.startSession()`
   - 已有回合（退出后回来） → `restore()`，界面直接显示保存的对话
3. 仓库返回 `Stream<TutorEvent>`。远程实现来自网关的 SSE；模拟实现由 `MockTutorEngine` 按脚本生成**同样的事件**
4. 每个事件经过纯函数 `TurnAssembler.apply()` 折叠进 `TutorSession`，界面随之刷新；流式输出期间每 600 ms 最多保存一次，回合结束立即保存
5. 学生输入 → `TutorController.send()`：先追加学生回合，再请求下一轮（如果 AI 还在输出，先打断）
6. `turn_completed` 带有 `outcome` 时讲题结束：按 `MistakeRules` 决定是否写入错题本 → sembast 的查询流通知错题本、复习、首页自动更新

```
拍题讲题页 / 入口 ──create──▶ 本地会话 ──▶ TutorController ──startSession / sendInput──▶ TutorRepository
                                   ▲                                             │
                                   └──── TurnAssembler.apply ◀── Stream<TutorEvent>
                                   │
                            outcome ▼
                    MistakeRules → MistakeRepository → 错题本 / 复习 / 首页
```

### 6.1 整页识题事件与讲题并行（批次 B 设计，已确认，已实施）

`RecognitionRepository` 保留 `Future<RecognitionResult> recognize(...)`（只补可选教材参数，传本次冻结值），新增 `Stream<RecognitionEvent> recognizePage(ProcessedImage image, {Grade? grade, TextbookEdition textbook = pep})`（不接收 single mode）。事件模型和纯折叠器放在 capture 的 `domain/recognition_event.dart`、`domain/recognition_assembler.dart`，事件/字段/顺序以 [ai-protocol.md 3.1](ai-protocol.md) 为唯一约定。成功事件顺序为 `page+ → problem* → regions → done`，失败以 `error` 终止；done 表示 regions 已发。每题分类完成后才发 `problem`，知识点为最终值；命中题库无需分类，未命中逐题分类最多并发 3 个，每次 10 秒超时及关键词兜底，严格按 index 发题。首题对象闭合、题库匹配和裁图完成即注册共享备课，与分类并行，不随流断开取消。取消 stream 订阅必须传到 Dio CancelToken，不能只停 UI；不把 Dio 类型泄露到 domain 接口。

拍题流程在 begin 时保存档案 id/本次 grade/textbook 快照；档案 id / 年级 / 教材变化时整体重置，所以本流程创建的会话读到的当前档案就是冻结值；不改 tutor 的接口。学情仍在开讲时按当前题知识点筛选并冻结，snapshot 的年级/教材必须与识题早预热相同；无档案用既有 grade7/pep 默认开讲，但识题缺 grade 就不预热。切换档案应取消旧拍题流程，不能把旧题继续写入新档案。

- **远程**：复用 `SseClient.post`（body 已是 Object，可传 FormData），识题仓库负责 multipart、鉴权、45 秒字节空闲超时、错误转 `AppException`；页面不解析 SSE。page/配图下载通过已有带令牌客户端启动；每道题的配图在 yield 该题之前下载好，同题配图并发、后题下载与前题并行，但 problem 严格按 index 顺序发出。下载失败的配图保留 URL。整页图下载不阻塞题目；流在终态与已启动的整页图下载都结束后关闭。流结束后已需要的图片下载可由受控图片任务完成，页面离开/新流程则全部取消，不留无主下载。仅对应 pageRevision 下载成功并生成同尺寸显示图后启用框；失败不把转正坐标画回上传图。降级旧 JSON 在仓库内映射为相同事件（旧最终题目保留完整知识点，只取出框作为后补事件），UI 不分支。
- **模拟**：`MockRecognitionRepository` 基于同一份示例最终结果生成 page/problem/regions/done，默认 page 为 null；先从 problem 隐去 region，后续 regions 补齐；所有题的知识点在 problem 中保留最终值。构造配置支持首题延迟、题间延迟、regions 延迟、在第 k 题失败/无终态 EOF、0 题、换 pageRevision 和下载失败脚本；默认首题延迟沿用现有 latency=1200 ms，题间/后补的额外延迟默认均为 0，可由测试脚本分别配置并通过可注入时钟调度（测试用假时钟），不把生产估算当模拟实测。远程/模拟/旧接口回退都交给同一折叠器和界面，禁止 mock 专用页面。
- **控制器**：`CaptureFlowState` 增加 reading/complete/interrupted 状态（0 题失败仍 failed），与题目列表分开保存；已有 k 题仍 reading，不再用 busy 禁止切题。保存 recognitionId、lastSeq、generation、pageRevision、坐标底图就绪状态、regionsReady、部分错误、稳定 itemId→题目映射；未知总数不使用模型猜测。选中题、每题 session/scratch 绑定改用 itemId，不能用题号或题库 problem.id。第一道 problem 仅触发一次自动选中/开讲；追加、下载、补框不触发开讲。
- **折叠规则**：本请求 seq 重复且内容相同忽略（不依赖网络会重放），重复但内容不同、缺序号/乱序、重复 itemId、非连续 index、未知 item 的框、pageRevision 不匹配、done 数量不符均作为协议错误；保留此前有效题。终态后事件不生效，主动取消不展示错误。原始远程最终快照与用户编辑后的视图分开：编辑题干后按既有逻辑重讲，旧识题流后补不得覆盖新题干，page/regions 仍属于原图，可展示但不据此推断改题的知识点。
- **生命周期**：保留 generation 防旧回调，额外管理识题、下载订阅。reset/retake/recrop/最后一个源图持有者离开时先取消再释放源图；依赖在 await 前取出，异步回调检查 ref.mounted 与 generation，onDispose 只关已捕获句柄、不读 ref/state。状态装配计时从 clockProvider 取。流读完不取消正在讲题；切题不取消流。
- **框后到的裁图**：现有 choose 在第一次选题时裁图，流式首次选题常无框，不能因此永远漏裁。regions 与对应底图就绪后，对已选过且无 imagePath 的题补裁一次；未选过的仍首次选中才裁。用原彩色图，按 itemId/generation 和每题裁图 in-flight 去重；只补本地 imagePath，不重开讲、不换配图 URL、不影响缓存键；关闭保存题图则不裁。无框/下载失败允许题目无整题图保存，不把整页塞进单题错题。

**一致性**：折叠器另保留不含学生修改/下载状态的最终 wire 快照，与旧接口逐字段比较；客户端固定本地图片存储分配器后，还应比较完整 RecognitionResult（本地路径、page bytes/尺寸、识别信息）。随机值与 URL 在测试输入端固定，不在断言时删除。真实模型质量/首题语义完整性不由 mock 等价测试证明。

## 7. AI 内容渲染

- 网关返回结构化内容块（协议见 [ai-protocol.md](ai-protocol.md)），`TutorBlockView` 按类型渲染：
  - 文字、提问、提示、反馈：`MathText`（支持 `**加粗**`、`$行内公式$`、`$$独立公式$$`），可流式输出，未闭合的公式显示为占位符
  - 简单的行内公式（只含数字、字母、`+ − = ( ) %` 等，如 `20\%`、`0.8x`）直接按文字排版、字母斜体：与中文一起正常断行，不会把句号挤到下一行行首；含 `^`、`\frac` 等的公式才用公式组件
  - 公式块：`MathDisplay`，可横向滚动
  - 函数图：`FunctionPlotView` 原生绘制
  - 互动内容：`InteractiveBlockView`，在 WebView 中运行，**禁止跳转任何外部链接**，通过 `AiClass.postMessage` 回报高度；外壳以 data URL 嵌入 App 的全局糖圆体字体，保持离线可用，字体加载后重新回报高度
  - 未知类型：解析为 `UnsupportedBlock`，提示升级，不崩溃
- 每张 AI 卡片带"AI 生成"标识（生成合成内容标识要求）
- 新增块类型的步骤：更新协议文档 → `TutorBlock` 加一个工厂 → `TutorBlockView` 加一个分支 → `dart run build_runner build`

## 8. 平台能力与替换点

| 能力 | 当前实现 | 以后替换 |
|---|---|---|
| 手写 | `shared/ink`：`InkSurface` 在 iPad / 安卓平板上用原生低延迟组件（`packages/native_ink`：PencilKit / Jetpack Ink），其他平台和原生出错时用 Flutter 绘制；笔迹数据、撤销重做、橡皮、防误触都在 `InkController`（[native-ink.md](native-ink.md)） | 鸿蒙 Pen Kit（M2） |
| 拍照 | `camera` 插件；无相机时走相册，开发环境可用示例图片。预览里实时找边：找完一帧马上取下一帧（取到就停流），`FrameSampler` 缩成长边 256 px，`LiveDocumentDetector` 在 isolate 里用同一个找边算法，`QuadTracker` 确认、平滑后画出来；`SteadyGate` 判断"拿稳了"，自动拍，拍完播扫描动画（`ScanResultAnimation`：透视拉平 → 文稿滤镜 → 收缩到左下角）。**相机方向**：iOS 的相机插件读机身的物理朝向（平放时当竖屏），所以由 `core/platform/interface_orientation.dart` 向原生层（`AppDelegate.swift`）要界面方向，再 `lockCaptureOrientation`；iOS 使用 `ResolutionPreset.max` 取得完整传感器画面，其他平台保留 `veryHigh`；预览用 `CoverFit` 满屏显示，仅做铺满所需裁切，按钮保持浮层布局；实时找边与自动扫描按 `coverVisible` 判断实际可见范围，扫描动画共用 `coverRect` 映射 | 鸿蒙的相机方向、取帧另行适配 |
| 图片处理 | `ImagePipeline`：纯 Dart（`image` 包），isolate 中完成找纸张四角（`DocumentDetector`：找四条边，白纸白桌也能找）、矫正、质量检查、文稿滤镜（`DocumentFilter`：去阴影、白底黑字）、压缩；每次拍题的后台 isolate 持有原始 RGB8 像素和无损小图，`PreparedImage` 只保存预览与源图句柄，后续裁题、旋转只传参数；相机页与手写页等待处理时持有源图，处理中返回、重拍、离开拍题或销毁流程时释放，讲题页与重新框题页替换时交接句柄。旋转只记方向，正式矫正从源像素一次取样到长边 ≤ 3000 px，缩小时按覆盖范围增加取样，不经过预览 JPEG；滤镜只平滑底色估计，不模糊笔画，近白区设线性对比下限以保留浅灰字缘；整页上传与裁题保留彩色，另生成同尺寸滤镜图供讲题页显示，网关再次矫正时对新图加滤镜以保持题框对齐；`scanPreview` 给相机页的扫描动画出小图 | 曲面矫正可换原生实现，接口不变 |
| 题目识别 | `RecognitionRepository`：远程网关 / 模拟 | — |
| 讲题 | `TutorRepository`：远程 SSE / 模拟引擎 | — |
| 界面大小（安卓） | `MainActivity` 用 `DisplayDensity`（纯逻辑，`android/app/src/main/kotlin`）按面板真实 ppi 调整 Activity 的 density，让 1 dp ≈ 1/132 英寸，Flutter 的像素比随之变化；`core/platform/display_info.dart` 读出决策结果，`DisplayMetricsReporter` 启动后上报 `display_metrics`（规则见 [02-pad-experience.md](../product/02-pad-experience.md) 第 3.3 节） | 鸿蒙在它的原生层按同一规则做（M2） |
| 安全存储 | `SecureStore` 接口 | 鸿蒙需确认插件或另写实现 |
| 网络状态 | `connectivity_plus` | — |

## 9. 本地存储

| Store | 内容 | Key |
|---|---|---|
| `profiles` | 学生档案 | `current` |
| `settings` | 偏好设置、家长设置、练习的当天计数（`practice_daily`）、引导草稿、示例数据标记 | 设置名 |
| `mistakes` | 错题（含复习状态） | 错题 ID |
| `tutor_sessions` | 讲题会话（完整对话） | 会话 ID |
| `scratchpads` | 草稿纸笔迹（坐标压平存储） | 会话 ID |
| `usage` | 每日学习秒数 | `yyyy-MM-dd` |
| `kp_mastery` | 每个知识点的学情（θ、证据量、最近 5 次对错、复习状态、掌握时间） | 知识点 ID |
| `practice_records` | 每次作答（题号、知识点、结果、难度、来源、用时） | 记录 ID |
| `practice_sessions` | 进行中的那一组练习（最多一条，一天内可继续） | `current` |

- 题目图片存在 App 文档目录的 `problems/` 下，数据库里只存**相对路径**（iOS 升级后沙盒绝对路径会变）；题库配图按网关给的文件名缓存在 `problems/cache/`，同一张图不重复下载
- 数据结构变化时提升 `AppDatabase.schemaVersion`，在 `_migrate` 中逐级迁移
- 排序字段（`_startedAtMs`、`_createdAtMs`）由仓库在写入时附加，模型里没有

## 10. 网络与错误处理

- `dioProvider` 统一配置超时和拦截器：请求 ID、App 版本、平台、登录令牌；非正式环境打印日志
- App **不持有任何模型密钥**，所有 AI 请求都经过自建网关
- 数据层把一切错误转换成 `AppException`（网络、超时、内容拦截、限流、识别失败……），界面层用 `context.l10n.errorMessage(e)` 转成给学生看的话

## 11. 配置与环境

通过 `--dart-define` 传入（`core/config/app_config.dart`）：

| 变量 | 默认 | 说明 |
|---|---|---|
| `APP_ENV` | `dev` | `dev` / `staging` / `prod` |
| `API_BASE_URL` | 占位地址 | AI 网关地址 |
| `USE_MOCK` | dev 为 true | 是否使用模拟服务 |
| `SEED_DEMO` | dev 为 true | 首次启动填充示例数据 |
| `APP_VERSION` | `0.1.0` | 随请求上报 |

开发环境的「我的 → 开发者选项」可以随时切换模拟 / 远程服务、重新填充示例数据、清空数据、查看日志。

## 12. 设计系统

设计规范（色彩、字号、圆角、间距、动效、组件目录、激励）见 [../product/03-design-system.md](../product/03-design-system.md)，这里只说代码组织：

```
design_system/
├── design_system.dart     统一出口：页面只 import 这一个文件
├── tokens/                令牌（tokens.dart 统一导出）
│   ├── spacing.dart       AppSpacing（4 dp 格）、AppInsets
│   ├── radii.dart         AppRadii
│   ├── sizes.dart         AppSizes（触控、按钮、内容宽度）、AppIconSizes
│   ├── motion.dart        AppMotion（时长、曲线、减少动态效果、页面过渡）
│   ├── typography.dart    AppTypography（字号表，AppTheme 据此生成 TextTheme）
│   ├── icons.dart         AppIcons：语义图标目录（Lucide 线性图标）
│   ├── palette.dart       AppPalette（原始色值，仅设计系统内部使用）、AppCameraColors
│   ├── perf.dart          AppPerf：卡顿判定、升降档阈值、环境动画帧率、选中反馈圈数
│   └── hub_palette.dart   HubPalette、HubHue：枢纽页的背景、功能块渐变、玻璃和胶囊（枢纽页永远是深色，不随系统主题变）
├── app_colors.dart        AppColors：学习语义色，浅色 / 深色各一套；context.appColors
├── app_tone.dart          AppTone：语气（neutral / brand / success / hint / corrective / summary / danger）
├── app_theme.dart         AppTheme：ColorScheme + TextTheme + AppColors + 页面过渡，是令牌的来源（不再配置各个 Material 组件）
├── app_design_scope.dart  AppDesignScope（forui 主题 + 提示条宿主，放在 MaterialApp.builder 里）、AppDarkScope（深色专属界面）
├── forui/                 把令牌翻译成 forui 主题：forui_theme.dart（颜色、字号、圆角、尺寸、按压反馈）、forui_overlays.dart（弹窗、面板、提示条、进度条、输入框、分隔线）
├── window_size.dart       按窗口宽度分四级（compact / medium / expanded / large），**布局判断一律用它**，不判断设备型号
├── layout/                AppScaffold（页面骨架）、PageBody、AppActionBar、AppBottomPanel
├── hub/                   枢纽页组件（[06-hub-style.md](../product/06-hub-style.md)）：HubScope / HubBackdrop、HubTopBar / HubTabs、HubBlock / HubHeroBlock / HubPill / HubActionPill、HubMosaic / HubGrid（排法是纯函数 layoutMosaic / chooseGrid）、HubDock、ArtSlots / AssetSlot（插图占位）
└── widgets/               组件：按钮、弹窗、提示条、卡片、列表行、输入框、标签、分段选择、悬浮按钮、菜单、统计块、进度、里程碑、状态视图、公式文字……
```

- forui、`material_ui`、`cupertino_ui` **只在 `design_system/` 里引入**（`app/app.dart` 创建 `MaterialApp`，是唯一例外）；页面只引入 `package:flutter/widgets.dart` 和 `design_system.dart`：页面骨架 `AppScaffold`、按钮 `AppButton` / `AppIconButton`、弹窗 `showAppConfirm` / `showAppDialog` / `showAppSheet`、提示条 `showAppToast`、列表行 `AppListTile`、输入框 `AppTextField`、图标 `AppIcons`
- 底层库升级时只改 `design_system/`：forui 锁定版本，升级清单见 [03-design-system.md](../product/03-design-system.md) 第 8.5 节
- 页面里不写 `Colors.xxx`、`Color(0x…)`、`Curves.xxx`、`fontSize`、圆角和间距的数字；颜色传 `AppTone`，动画用 `AppMotion`
- 这些规则由 `test/design_system/design_rules_test.dart` 检查（`design_system/` 自身、示例照片合成等少数文件有豁免，清单写在测试里）
- 页面过渡在 `app_theme.dart` 的 `pageTransitionsTheme` 中统一配置（iOS 保留系统滑动返回）
- `app.dart` 的 `MaterialApp.builder` 里依次是：字号缩放（`MediaQuery`）→ `AppDesignScope`（forui 主题、提示条宿主）→ 暖色护眼叠加层、护眼浮层

## 13. 文案与多语言

- 所有界面文案在 `lib/l10n/arb/app_zh.arb`，代码中用 `context.l10n.xxx`，**不在代码里写中文字符串**
- 枚举和异常到文案的映射集中在 `lib/l10n/labels.dart`（功能自己的枚举放在该功能里，例如 `review_labels.dart`）
- AI 输出、示例脚本属于"内容"，不走 ARB
- 以后出海：新增 `app_en.arb` 即可

## 14. 测试

| 文件 | 覆盖 |
|---|---|
| `test/core/sse_test.dart` | SSE 解析：分帧、多行 data、心跳、CRLF、提前断开 |
| `test/design_system/rich_text_parser_test.dart` | 文字与公式混排解析、流式未闭合公式 |
| `test/design_system/tokens_test.dart` | 间距在 4 dp 格上、圆角递增、时长范围、曲线过冲、触控尺寸、字号下限、页面过渡、标签触控高度 |
| `test/design_system/forui_theme_test.dart` | forui 主题是令牌的忠实翻译（颜色、字号、圆角、尺寸档、按压反馈）；浅 / 深色切换、深色专属界面、提示条宿主在导航器之上 |
| `test/design_system/layout_components_test.dart` | 页面骨架（返回按钮、顶栏、底栏）、列表行 / 开关行 / 复选行、标签、分段选择、悬浮按钮、加载指示、色块 |
| `test/design_system/hub_test.dart`、`hub_palette_test.dart` | 枢纽页组件：马赛克和网格的排法（纯函数）、不滚动与兜底、块的按大小取舍、主推块的预算、坞（选中 / 角标 / 读屏 / 触控）、胶囊、页签、占位块和素材清单（和文档一致）；每个色相的文字对比度 |
| `test/app/hub_shell_test.dart` | 坞（只有五个目的地、切换、状态保留）、两层页面（功能区盖住坞、返回回到枢纽页）、各枢纽页一屏不滚动、最多一个行动胶囊、块 / 坞的间距 |
| `test/design_system/hub_pager_test.dart` | 左右滑动翻页：拖动 / 快划翻到相邻页并更新地址和坞、拖一半松手弹回、两端不越界、`HubSwipeLock` 区域里不翻页、减少动态效果时直接切 |
| `test/design_system/color_contrast_test.dart` | 每个语气配色在浅色 / 深色下的对比度（文字 4.5、图标 3），文字按钮放在各种底上 |
| `test/design_system/design_harness.dart` | 设计系统测试的共用外壳（和真 App 一样带 forui 主题）和读渲染结果的小工具（底色、描边、按压缩放） |
| `test/design_system/app_button_test.dart` | 按钮各种类、尺寸、禁用态真的变灰、加载态不改变宽度也不可再点、图标按钮 tooltip 与语义 |
| `test/design_system/app_dialog_test.dart` | 确认弹窗返回值、危险确认、自定义弹窗、进入动画与减少动态效果、提示条、页面跳转后仍能提示、底部面板、菜单 |
| `test/design_system/milestone_test.dart` | 里程碑徽章入场与静止、进度条平滑填充、掌握度分段与语义、统计块、主操作卡按压、空状态与错误状态 |
| `test/design_system/components_test.dart` | 卡片、标签、提示块与横幅、操作栏（宽窗 / 窄窗）、底部面板、处理中遮罩、头像、PIN 盘 |
| `test/design_system/design_rules_test.dart` | 页面代码不绕过设计系统（不引入 Material / forui、原生按钮、弹窗、原始颜色 / 曲线 / 字号 / 圆角 / 间距），并验证规则本身抓得到违规、不误报；枢纽页组件、图谱、坞的外壳里不出现离屏层 / 模糊 / 自己跑的循环动画（性能规则） |
| `test/design_system/perf_test.dart`、`hub_graph_stars_test.dart`、`hub_graph_orb_test.dart`、`hub_edge_fade_test.dart`、`hub_panel_shadow_test.dart`、`test/app/perf_host_test.dart`、`test/features/graph/graph_perf_test.dart` | 性能档位与环境时钟、按档位降帧 / 停、选中反馈演有限圈数、遮罩层数、投影、平移时不重画、全目录只建看得见的节点、盖住的页不重建（见 [performance.md](performance.md) 第 4 节） |
| `test/features/tutor/session_encouragement_test.dart` | 讲题结束的鼓励语分类，以及文案不夸聪明、不评判 |
| `test/app_text_scale_test.dart` | "特大"字号（1.3 倍）下，compact / medium / large 与安卓平板两种横屏（1176 × 706、1000 × 600）共 5 种窗口里，**路由表中的每个页面**都不溢出、也没被守卫跳走；页面清单自动遍历路由表，新页面无需登记（带路径参数的补一行造地址的方法，打不开的写明原因）；引导页另测 |
| `test/core/display_info_test.dart` | 原生层显示信息的解析（缺字段、整数 / 小数）与上报字段 |
| `test/app/display_metrics_reporter_test.dart` | 启动后只上报一次 `display_metrics`；没有原生信息（iPad）时仍上报逻辑尺寸与窗口分级 |
| `android/app/src/test/…/DisplayDensityTest.kt` | 密度归一：华为实测值、各类设备、只缩小不放大、系数下限、ppi 不可信时不处理（`make test-android`） |
| `test/features/tutor/turn_assembler_test.dart` | 事件折叠、会话完成、打断、未知事件兼容 |
| `test/features/tutor/hint_policy_test.dart` | 三种严格度下的提示解锁规则 |
| `test/features/tutor/answer_matcher_test.dart` | 学生数字输入解析（全角、分数、单位） |
| `test/features/tutor/mock_tutor_engine_test.dart` | 用真实示例脚本走完整讲题流程 |
| `test/features/review/review_scheduler_test.dart` | 间隔调度、每日上限、交错、7 天预测 |
| `test/features/mistakes/mistake_rules_test.dart` | 错题自动入本规则 |
| `test/features/parent/weekly_report_test.dart` | 周报统计与建议（含练习数据、新掌握、仍在卡点的知识点） |
| `test/features/parent/parent_daily_limit_test.dart` | 家长页「每天最多练几组」选择并存盘 |
| `test/features/home/home_page_test.dart` | 首页枢纽页：主推块（推荐 / 继续 / 做满）、各个小块和它们的去向、没有数据时少哪些块 |
| `test/features/practice/practice_pages_test.dart`、`practice_quota_pages_test.dart` | 练习枢纽页（三个页签）、一组练习、提示、小结；每天最多练几组做满后各页面的表现 |
| `test/features/mistakes/mistake_hub_page_test.dart`、`mistake_book_page_test.dart` | 错题本枢纽页（待复习、各个块、带筛选进入列表）、错题列表（功能区）的筛选与复习提示 |
| `test/features/review/review_hub_test.dart` | 错题复习页签：待复习、未来 7 天、已掌握；都复习完了 |
| `test/features/settings/me_hub_page_test.dart` | 我的枢纽页：档案（修改弹窗）、设置 / 家长模式 / 开发者的去向 |
| `test/app_smoke_test.dart` | 以 iPad 横屏尺寸启动整个 App：引导、首页、错题本 |

运行：`make test`；提交前：`make check`（analyze + test）；改了 `android/` 下的原生代码后再跑 `make test-android`。

## 15. 新增一个功能的步骤

1. 先写 `docs/product/features/<功能>.md`：目标、流程、页面结构、交互、异常、验收标准、埋点
2. 建目录 `lib/features/<功能>/{domain,data,presentation}`
3. domain：实体（freezed）、仓库接口、纯规则 + 单元测试
4. data：仓库实现（本地 / 远程 / 模拟）与 Provider
5. presentation：页面与控制器；在 `app/router/` 注册路由
6. 文案写进 `app_zh.arb`；埋点事件名与文档一致
7. 需要被别的功能使用的内容，放进 `features/<功能>/<功能>.dart` 公开出口
8. `make gen && make check`

## 16. 代码约定

- 界面尺寸、颜色只用设计令牌，不写魔法数字
- 所有页面都要处理五种状态：加载、空、错误、离线、内容被拦截
- 纯逻辑（调度、规则、解析）放在 domain，写单元测试
- 时间一律从 `clockProvider` 取，便于测试
- 生成的代码（`*.freezed.dart`、`*.g.dart`、`l10n/generated/`）提交到仓库，新拉代码无需先生成就能编译；修改模型后运行 `make gen`
- lint 规则见 `analysis_options.yaml`（strict-casts / strict-inference 等），`flutter analyze` 必须零问题

## 2026-10-13 学习活动与证据存储

`PracticeRecord` 增加证据来源（objective/selfAssessment/activityOnly）、是否应用证据、AI 带练标记。LearningService 串行处理并以稳定活动 ID 幂等；活动与掌握变化在同一数据库事务提交。24 小时窗口只抑制证据，不抑制活动。自评低权重作用于反馈，不增加客观证据次数；客观作答不会被之前的自评挡住。数据库 v2 为旧记录补齐兼容字段，旧活动不重算掌握度。同一会话已经在本地完成的待补全错题，从现有答案和方法补齐，保留学生标注、错因和复习历史。

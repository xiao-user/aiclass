# 项目约定（给 AI 编程助手）

AI 学习机：面向初中生的平板 AI 学习 App。产品核心是"引导而不直接给答案"+ 错题闭环。

## 先读文档

- 改功能前先读对应的 `docs/product/features/<功能>.md`（目标、交互、验收标准都在里面）；**先改文档，再改代码**
- 架构、目录、分层规则：`docs/tech/architecture.md`
- 界面样式、组件、激励方式：`docs/product/03-design-system.md`（改任何界面前先读）；按钮、弹窗、文字的细则：`docs/product/button-standard.md`、`dialog-standard.md`、`typography-standard.md`；一级页（坞里的五个页面）的结构和样式：`docs/product/06-hub-style.md`
- AI 网关接口与流式协议：`docs/tech/ai-protocol.md`
- 性能预算、降档、动画与离屏层规则、守卫测试：`docs/tech/performance.md`（碰枢纽页、图谱、任何持续动画之前读）
- 以前做错过、不缜密的地方和踩过的坑：`docs/tech/lessons-learned.md`（开工前读一遍，新的教训追加进去）

## 环境

- Flutter **3.47.5 / Dart 3.13.4**，路径 `~/development/flutter/bin`。升级 Flutter 之前先读 `docs/product/03-design-system.md` 第 8.5 节的升级清单：forui、material_ui 的版本要跟着变
- 界面底层是 **forui**（**锁定** 0.27.3：它在 1.0 之前几乎每个小版本都有破坏性改动，不要随手升）；Material、Cupertino 来自 Flutter 3.47 拆出的官方包 `material_ui`、`cupertino_ui`。这几个库**只在 `lib/design_system/` 里引入**（`app/app.dart` 要创建 `MaterialApp`，是唯一例外），页面只引入 `package:flutter/widgets.dart` 和 `design_system`
- Dart 3.13：构造函数参数前不能写 `final`；代码生成器要用 freezed 4 以上、build_runner 2.16 以上（`build_runner` 已没有 `--delete-conflicting-outputs` 参数）
- 鸿蒙版 Flutter（Flutter-OH）的基线是 3.35，当前版本已经高于它：鸿蒙适配开工时再决定怎么办（见 `docs/tech/harmonyos.md`）
- 新增依赖前先确认它支持 Dart 3.13 / Flutter 3.47；能用纯 Dart 包就不用插件
- iOS 插件走 **Swift Package Manager**，`apps/pad/ios` 里没有 Podfile、不需要装 CocoaPods。新加的插件要有 `ios/<插件名>/Package.swift`；只支持 CocoaPods 的插件，Flutter 会自动补回 Podfile 并警告，优先换插件。自己的 `native_ink` 的目录结构见 `docs/tech/native-ink.md` 第 5 节
- 国内镜像：`PUB_HOSTED_URL=https://pub.flutter-io.cn`、`FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`

## 命令（在 apps/pad 下）

- `make gen`：改了 freezed / json 模型后运行
- `make l10n`：改了 `lib/l10n/arb/app_zh.arb` 后运行
- `make check`：`flutter analyze`（必须零问题）+ `flutter test`，每次改完都要跑
- `make test-android`：改了 `android/` 下的原生代码后运行（Kotlin 单元测试，需要 Android SDK）
- `python3 tools/sounds/generate.py`（在仓库根目录）：改了音效的合成配方后运行，会重新生成 `apps/pad/assets/sounds/*.wav`；加 `--check` 只检查大小和峰值

## 必须遵守的规则

1. **分层**：`app → features → shared → design_system / core`。功能之间只能通过对方的公开出口 `features/<名字>/<名字>.dart` 或 `domain/` 引用，不能引用对方的 `data/` 实现和 `presentation/`
2. **文案**：界面文字一律写进 `app_zh.arb`，代码中用 `context.l10n.xxx`；枚举到文案的映射放 `lib/l10n/labels.dart`（功能自己的枚举，如知识点状态、推荐理由，映射放该功能的 `presentation/<功能>_labels.dart`，写成 `AppLocalizations` 的扩展，经公开出口导出）
3. **布局**：用 `context.windowSize`（compact / medium / expanded / large）判断布局，不判断设备型号；间距、圆角、尺寸用 `design_system/tokens/` 里的令牌，不写数字；不在页面里做屏幕等比缩放（不用 `flutter_screenutil`、`Transform.scale`）——各设备上 1 dp 的实际大小由安卓原生层统一，见 `docs/product/02-pad-experience.md` 第 3.3 节
4. **Riverpod 3**：family 参数通过构造函数传入；`onDispose` 里不能用 `ref`、不能读写 `state`，依赖在 `build()` 中先取好；异步方法在 `await` 前取好依赖，`await` 之后和计时器回调里先判断 `ref.mounted` 再改 `state`（详见 `docs/tech/architecture.md` 第 4 节）
5. **AI 内容**：AI 回复是结构化内容块（`TutorBlock`）。新增块类型：协议文档 → `tutor_block.dart` → `block_views.dart` → `make gen`
6. **模拟服务**与远程网关输出同一套事件，界面只有一条代码路径；新增 AI 能力时两边都要实现
7. **时间**从 `clockProvider` 取；纯逻辑放 `domain/` 并写单元测试
8. **错误**：数据层把错误转换成 `AppException`，界面用 `l10n.errorMessage(e)` 展示
9. **产品底线**：不直接给答案；AI 卡片带"AI 生成"标识；不在客户端保存模型密钥；题目标准答案只在讲题结束后下发（练习里是这一题作答之后，由 `/v1/practice/check` 随判分结果下发，题目响应里没有答案和解析）
10. 生成的代码（`*.freezed.dart`、`*.g.dart`、`lib/l10n/generated/`）要提交
11. **设计系统**：页面只用 `design_system` 的组件和令牌（详见 `docs/product/03-design-system.md`）：
    - 页面骨架用 `AppScaffold`，列表行用 `AppListTile` / `AppSwitchTile`，输入框用 `AppTextField`，筛选 / 快捷回复用 `AppChip`，分段选择用 `AppSegmented`，图标用 `AppIcons`（语义图标目录）
    - 按钮用 `AppButton` / `AppIconButton`；弹窗用 `showAppConfirm` / `showAppDialog` / `showAppSheet`；提示条用 `showAppToast`
    - **页面不引入 Material / Cupertino / forui**（只引入 `package:flutter/widgets.dart`）：需要的组件设计系统里还没有，就先在 `design_system/widgets/` 补一个 `AppXxx`，写测试，在 03-design-system 第 3 节登记
    - 颜色传语气 `AppTone`，不写 `Colors.xxx` / `Color(0x…)`；动画用 `AppMotion` 的时长和曲线，不写 `Curves.xxx`；字号用 `context.textStyles`，不写 `fontSize`
    - **圆角是超椭圆**（苹果那种连续曲率）：形状只经 `AppShapes`（`tokens/shapes.dart`）取，用 `ShapeDecoration`、裁内容用 `ClipRSuperellipse`，不写 `BoxDecoration(borderRadius:)`、`ClipRRect`、`RoundedRectangleBorder`（胶囊 `StadiumBorder`、正圆 `CircleBorder` 除外；`design_rules_test` 检查）
    - **用块和间距分层，不用线**：页面里不画描边、分隔线、下划线（不写 `BorderSide`、`Border.all`、`AppDivider`——`AppDivider` 已删除）。东西和东西的分开，先靠间距，再靠块；块里再套块时底色逐层交替（画布 `canvas` → 块 `block` → 嵌入 `inset`，Radix 灰阶，在 `AppColors` 里；`AppSurfaceScope` 记着当前层，`AppCard` / `AppChip` / `AppTextField` / `AppSegmented` / `AppOptionTile` 自己按层取色，页面不传颜色）。选中靠底色加对勾，出错靠纠正浅底加文字。**例外只有四类**：焦点环和选中指示环（可达性）、内容本身的线（表格线、函数图、取景框、板书圈划）、按钮和选项块按压的"底边"、描边按钮 `AppButton.outline`（2026-11-05 恢复，只给和主按钮并列的备选，如重拍、查看图谱、返回首页；描边由设计系统内部画，页面照样不写 `BorderSide`，见 03 第 2.7、3.1 节）。枢纽页的块、卡片、胶囊、面板同样**不描边**，选中只靠大小或底色（见 03 第 2.7 节）
    - **少用次要标签和说明（Avoid unnecessary secondary labels and descriptions. Let the layout do the explaining.）**：标题说清了的就不再配副标题、一行解释；让位置、分组、图标、状态和真实数据自己说话。次要文字只留四类：真实数据（数量、日期、状态）、不可恢复或涉及隐私的后果说明、合规必须的文字（AI 生成标识、监护人同意）、空状态和出错的解释。新增 `subtitle` / `…Desc` 之前先问：去掉它学生会卡住吗？不会就不加（见 03 第 4 节）
    - **AI 输出里按类型分的块用淡底**：讲解里的提问 / 提示 / 反馈 / 方法总结 / 变式题 / 下一步、练习提示卡、板书分组卡、错因和状态标签、讲题结束卡的标签，底色比普通语气底色淡一档（Radix 2 阶，`AppColors.*Subtle`，经 `AppToneColors.subtle` 取）。`AppCard` / `AppCallout` / `TagChip` 传 `subtle: true`，新增这类块照做；类型要同时有图标或文字，不能只靠底色。横幅、选项块的对错底色、提示条不用淡底（见 03 第 2.1 节「淡底」）
    - 一屏只有一个主按钮；答错用 `corrective`（珊瑚橙），红色只给不可恢复的操作（角标也不用红）；激励只做掌握度和里程碑，不做积分、排行、连续打卡
    - **声音和触感**：页面不直接用播放器和 `HapticFeedback`，只用 `context.feedback.fire(FeedbackEvent.xxx)`（`AppFeedback` 按设置过滤，21:30 到次日 7:00 只留触感，同一声音 80 ms 内不重复；`design_rules_test` 检查）。只在作答反馈、一组做完、知识点真正掌握这些时刻响，读题、思考、草稿纸时安静；实心主按钮、主导航切换、选项块已经自动带声音，不要重复触发。新增音效：改 `tools/sounds/generate.py` 重新生成，每个文件 ≤ 40 KB，原创合成，不用外部素材
    - **动效**：弹簧用 `AppSprings`（`snappy` / `bouncy` / `gentle`，时长用 `context.springDuration`），按压下沉用 `PressDepth`（`AppButton` 的实心 / 浅底外观已经带了），新的动效零件放 `design_system/motion/` 并读取"减少动态效果"；彩纸 `ConfettiBurst` 只在真实成就时刻出现（一组大体做对、知识点真正掌握），0 分也放彩纸是敷衍
    - **枢纽页与功能区**：坞里的五个页面（首页、练习、图谱、错题本、我的）是深色沉浸的**枢纽页**，用 `design_system/hub/` 的 `Hub*` 组件搭：一屏装得下的功能块（`HubMosaic` / `HubGrid`）、**不滚动**（只有窗口太窄或字号太大才兜底滚动）、每页**最多一个** `HubActionPill`；颜色传 `HubHue`，不写色值；留白要松（块间隙 24、外边距 32、块到坞 ≥ 24，窗口高度够时上下边距 32）：边距、间隙、块到坞一律取 `HubInsets.of(context)`，页面里自己排的东西（图谱画布、筛选行）也一样，不另写数字，也不为多装内容把间隙收窄。坞只有五个目的地（没有 AI 球和底板），五个枢纽页可以**左右滑动切换**（`HubPager`）；页面里自己要横向拖动的区域（画布、草稿纸）用 `HubSwipeLock` 包起来，免得拖动变成翻页。从功能块点进去的是**功能区**，就是普通页面（`AppScaffold`、可滚动、全屏），路由用 `fullScreen(...)` 挂在根导航器上盖住坞。复杂的插图（3D 物件、吉祥物、背景）先用 `AssetSlot(ArtSlots.xxx)` 占位，在 `ArtSlots` 和 06 第 7 节的表里登记，素材放进 `assets/art/` 后把 `ready` 改成 true；`hub_shell_test` 检查各枢纽页不滚动、不超过一个行动胶囊、块与块 / 块与坞的间距不小于 24
    - 练习用的组件：选择题选项 `AppOptionTile`（必须传 `semanticsLabel`）、判分后的底部反馈条 `AppFeedbackBar`、一组的进度 `SegmentedProgress`、掌握度 `MasteryRing`
    - 容器里放文字或公式、又要写死宽高时，用 `context.scaled(...)`，字号放大到 130% 才不会溢出（`test/app_text_scale_test.dart` 自动遍历路由表里的所有页面检查，新页面不用登记；只有带路径参数的页面要在该测试里补一行造地址的方法）
    - `test/design_system/design_rules_test.dart` 会检查这些规则；确实需要例外时，先想是不是该补令牌或组件
12. **学情与练习**：掌握度的更新规则在客户端 `features/learning/domain/mastery_model.dart`，选题策略在网关 `practice/policy.py`；两边的常数（难度档、选择题猜测因子、年级先验）用 `services/ai-gateway/tests/practice/mastery_contract.json` 对齐，改一边就改另一边并重新生成这个文件。别的功能要记作答证据只调 `LearningService.record(PracticeRecord)`（同一道题 24 小时内只计一次，跳过不计），要让学生练某个知识点只用 `startKpPractice`，都经 `features/learning/learning.dart`、`features/practice/practice.dart`。推荐列表跟着学情变（`RecommendationController` 监听学情），不要在页面里缓存推荐结果。「练这个细则」的逐题模式（AI 精准学第一版，网关 `PRACTICE_POLICY=v2` + 客户端 `ADAPTIVE_PRACTICE` 两个开关，默认关，见 `docs/tech/adaptive-practice.md` 第 12 节）：细则 Elo 在客户端 `learning/domain/elo_model.dart` 和网关 `practice/elo.py`，选题在网关 `practice/adaptive.py`，常数和用例在同一个契约文件的 `elo` 一节（`tests/practice/make_mastery_contract.py` 生成）
13. **性能**：低配安卓平板是最差基准机，规则在 `docs/tech/performance.md`。装饰性的持续动画走 `AmbientClock`（`PerfScope` 提供），不自己 `repeat()`；选中反馈只演有限圈数；`design_system/hub/`、`features/graph/`、`app/shell/` 里不用离屏层和模糊（`MaskFilter` / `ImageFilter` / `BackdropFilter` / `saveLayer` / `ShaderMask` / `Opacity` / `AnimatedOpacity` / `FadeTransition` / `BoxShadow`），变淡在绘制时乘透明度（`Color.dimmed`、`HubGraphOrb.opacity`），柔和的投影用几层实心形状叠；静态几何（连线路径 `GraphLinkShapes`）算一次、逐帧不新建 Shader；画布里的 `CustomPaint` 放 `RepaintBoundary`，`InteractiveViewer` 里的整张地图也是一层；`design_rules_test` 的性能规则会检查，例外（`HubEdgeFade` 的遮罩）要登记并写理由
14. **widget 测试**用 `test/support/app_harness.dart`：整个 App + 内存数据库 + 演示数据，声音和触感只记录不播放；`h.go(路径)` 跳转，`h.location` 读当前最上面的页面的地址（`push` 进去的也算）。它在每个测试开始前清了 `rootBundle` 的缓存——缓存里的 Future 是上一个测试（已结束的假时钟）里创建的，到下一个测试里等不到结果，页面会一直在"加载中"；自己搭外壳时也要清。页面一个文件里测多个场景可以，但渲染截图的临时脚本一个场景一个进程（连着渲染很多场景会卡死），临时脚本不要放进仓库

## AI 网关（services/ai-gateway）

- 设计见 `docs/tech/ai-gateway.md`。改接口先改 `docs/tech/ai-protocol.md`，再同时改网关、客户端远程实现、客户端模拟服务三处
- Python 3.12，依赖用 uv 管理。命令（在 `services/ai-gateway` 下）：`make setup`（加 `OCR=1` 安装识题引擎）、`make dev`、`make check`（ruff + pytest，每次改完都要跑）
- **新增 AI 能力 = 新增一个技能**（`harness/skill.py`）：声明档位、工具、输出结构、策略，交给 `Harness` 运行，不在业务代码里直接调模型；学习域 Skill 显式声明 `education.policy.LEARNING_RULES`，学生写的内容用 `education.policy.student_content()` 包起来；复杂学习任务通过 AgentDefinition / AgentRunner 接入，教学策略和 TutorBlock 不得进入通用 Harness（见 `docs/tech/learning-agent-runtime.md`）
- 讲题规则（提示阶梯、答案判定）与客户端 `hint_policy.dart`、`answer_matcher.dart` 保持一致：改一边就改另一边，测试用例同步。客户端 `mock_tutor_engine.dart` 是离线演示，和网关输出同一套事件；讲题怎么走以网关的带练 Agent 为准（教研分析 + 账本 + 一回合决策，见 `docs/tech/learning-agent-runtime.md`）
- 练习的判分（`practice/judge.py`）和推题策略要和客户端的模拟服务（`MockPracticeRepository`）输出同一套数据；新增练习相关接口先改 `ai-protocol.md` 4.11，再同时改网关、`RemotePracticeRepository`、`MockPracticeRepository`
- 模型密钥只放本地 `.env`（不提交）；测试用 `ScriptedModel`，不调用真实模型

## 课堂大屏（apps/board）和课堂协议（packages/classroom-protocol）

- 设计见 `docs/classroom/`（README + A～I，进展看 I 第 6 节）；学生端课堂模式见 `docs/product/features/classroom.md`（代码在 `apps/pad/lib/features/classroom/`）
- 大屏端是 Electron + TypeScript + React（electron-vite）。命令（在 `apps/board` 下）：`npm run check`（格式、lint、类型检查、构建、测试，每次改完都要跑）；`npm run build` 后 `DART=~/development/flutter/bin/dart npx tsx e2e/board.e2e.ts <截图目录>` 跑无界面端到端测试（不在用户屏幕上开窗口）；`npm run dist:mac` 出 macOS 版（2026-11-12 起先只做 Mac，Windows 暂停）
- **分层**：`src/main/`（主进程；中枢在 `hub/`，是纯 Node，不引 `electron`）、`src/preload/`（只把列好的几个调用挂到 `window.board`）、`src/renderer/`（沙箱，不引 `electron` 和 Node 模块）、`src/shared/`（类型、常量、纯函数）
- **安全**（Electron 官方安全清单，`test/static-rules.test.ts`、`test/security.test.ts` 检查）：窗口只用 `secureWindowOptions(...)` 建；界面只从 `app://board/` 加载；内容安全策略不放行内联脚本和任何外部来源；IPC 只用 `handleTrusted(...)` 注册，界面发来的命令先过 `parseCommand`；打包后不认开发用的环境变量（`AICLASS_HEADLESS` 等）；打包时翻 Electron 的安全开关（`electron-builder.yml` 的 `electronFuses`）
- **协议**：改协议走"F 文档 → `spec/classroom-v1.asyncapi.yaml` → `npm run gen`（在 `packages/classroom-protocol/ts` 下）→ 两边测试 → `npm run gen:check`"；协议类型从 `@aiclass/classroom-protocol`（TypeScript）和 `classroom_protocol`（Dart）引入，不自己再写一份
- **画布**：只有 `src/renderer/src/features/canvas/ExcalidrawHost.tsx` 碰 Excalidraw 的接口，别处用 `CanvasApi`；教学工具（坐标系、函数图……）只算几何、写单元测试；算式解析只用 `src/shared/expression.ts`（和中枢判分共用）
- **界面**：组件库是 HeroUI 3（Tailwind 4 构建，决定见 `docs/classroom/E-adr.md` ADR-9）。按钮、输入框、弹层、提示条用库的，不自己再写；一屏一个主按钮（库的 `Button` 默认就是主按钮，其余写 `variant="tertiary"`）；外观跟库的默认深色主题，不写色值；尺寸按毫米（库里的 1 个默认像素 = 1 mm，全班可读的字用 `--t-class`，≥ 45 mm，见 D 第 5.4 节）；不改根字号（画布里 Excalidraw 的界面用 rem）。页面不写原生 `<button>` / `<input>`、样式表和 `.tsx` 不写色值（`test/static-rules.test.ts` 的"界面约定"检查，例外名单在测试里）。正式包的 `style-src` 只许 `'self'` 和 `sha256-` 哈希（React Aria 的一条固定样式），不加 `unsafe-inline`；升级 HeroUI / react-aria 后 `test/csp-style-hash.test.ts` 先红，就更新 `src/main/csp.ts` 里的哈希
- **依赖**写死版本、只装发布满两周的；界面用的依赖放 `devDependencies`（打包时只带主进程运行时 `require` 的几个）
- 产品底线和平板一样：揭晓前学生端没有答案；不计分、不排行（抢答只显示这一次谁先抢到）；课上学生端 AI 全关

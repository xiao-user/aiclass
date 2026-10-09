# 项目约定（给 AI 编程助手）

AI 学习机：面向初中生的平板 AI 学习 App。产品核心是"引导而不直接给答案"+ 错题闭环。

## 先读文档

- 改功能前先读对应的 `docs/product/features/<功能>.md`（目标、交互、验收标准都在里面）；**先改文档，再改代码**
- 架构、目录、分层规则：`docs/tech/architecture.md`
- 界面样式、组件、激励方式：`docs/product/03-design-system.md`（改任何界面前先读）
- AI 网关接口与流式协议：`docs/tech/ai-protocol.md`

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

## 必须遵守的规则

1. **分层**：`app → features → shared → design_system / core`。功能之间只能通过对方的公开出口 `features/<名字>/<名字>.dart` 或 `domain/` 引用，不能引用对方的 `data/` 实现和 `presentation/`
2. **文案**：界面文字一律写进 `app_zh.arb`，代码中用 `context.l10n.xxx`；枚举到文案的映射放 `lib/l10n/labels.dart`
3. **布局**：用 `context.windowSize`（compact / medium / expanded / large）判断布局，不判断设备型号；间距、圆角、尺寸用 `design_system/tokens/` 里的令牌，不写数字；不在页面里做屏幕等比缩放（不用 `flutter_screenutil`、`Transform.scale`）——各设备上 1 dp 的实际大小由安卓原生层统一，见 `docs/product/02-pad-experience.md` 第 3.3 节
4. **Riverpod 3**：family 参数通过构造函数传入；`onDispose` 里不能用 `ref`、不能读写 `state`，依赖在 `build()` 中先取好；异步方法在 `await` 前取好依赖，`await` 之后和计时器回调里先判断 `ref.mounted` 再改 `state`（详见 `docs/tech/architecture.md` 第 4 节）
5. **AI 内容**：AI 回复是结构化内容块（`TutorBlock`）。新增块类型：协议文档 → `tutor_block.dart` → `block_views.dart` → `make gen`
6. **模拟服务**与远程网关输出同一套事件，界面只有一条代码路径；新增 AI 能力时两边都要实现
7. **时间**从 `clockProvider` 取；纯逻辑放 `domain/` 并写单元测试
8. **错误**：数据层把错误转换成 `AppException`，界面用 `l10n.errorMessage(e)` 展示
9. **产品底线**：不直接给答案；AI 卡片带"AI 生成"标识；不在客户端保存模型密钥；题目标准答案只在讲题结束后下发
10. 生成的代码（`*.freezed.dart`、`*.g.dart`、`lib/l10n/generated/`）要提交
11. **设计系统**：页面只用 `design_system` 的组件和令牌（详见 `docs/product/03-design-system.md`）：
    - 页面骨架用 `AppScaffold`，列表行用 `AppListTile` / `AppSwitchTile`，输入框用 `AppTextField`，筛选 / 快捷回复用 `AppChip`，分段选择用 `AppSegmented`，图标用 `AppIcons`（语义图标目录）
    - 按钮用 `AppButton` / `AppIconButton`；弹窗用 `showAppConfirm` / `showAppDialog` / `showAppSheet`；提示条用 `showAppToast`
    - **页面不引入 Material / Cupertino / forui**（只引入 `package:flutter/widgets.dart`）：需要的组件设计系统里还没有，就先在 `design_system/widgets/` 补一个 `AppXxx`，写测试，在 03-design-system 第 3 节登记
    - 颜色传语气 `AppTone`，不写 `Colors.xxx` / `Color(0x…)`；动画用 `AppMotion` 的时长和曲线，不写 `Curves.xxx`；字号用 `context.textStyles`，不写 `fontSize`
    - 一屏只有一个主按钮；答错用 `corrective`（珊瑚橙），红色只给不可恢复的操作（角标也不用红）；激励只做掌握度和里程碑，不做积分、排行、连续打卡
    - 容器里放文字或公式、又要写死宽高时，用 `context.scaled(...)`，字号放大到 130% 才不会溢出（`test/app_text_scale_test.dart` 自动遍历路由表里的所有页面检查，新页面不用登记；只有带路径参数的页面要在该测试里补一行造地址的方法）
    - `test/design_system/design_rules_test.dart` 会检查这些规则；确实需要例外时，先想是不是该补令牌或组件

## AI 网关（services/ai-gateway）

- 设计见 `docs/tech/ai-gateway.md`。改接口先改 `docs/tech/ai-protocol.md`，再同时改网关、客户端远程实现、客户端模拟服务三处
- Python 3.12，依赖用 uv 管理。命令（在 `services/ai-gateway` 下）：`make setup`（加 `OCR=1` 安装识题引擎）、`make dev`、`make check`（ruff + pytest，每次改完都要跑）
- **新增 AI 能力 = 新增一个技能**（`harness/skill.py`）：声明档位、工具、输出结构、策略，交给 `Harness` 运行，不在业务代码里直接调模型；学生写的内容用 `student_content()` 包起来
- 讲题规则（提示阶梯、答案判定、讲题引擎）与客户端 `hint_policy.dart`、`answer_matcher.dart`、`mock_tutor_engine.dart` 保持一致：改一边就改另一边，测试用例同步
- 模型密钥只放本地 `.env`（不提交）；测试用 `ScriptedModel`，不调用真实模型

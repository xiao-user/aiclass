**2026-10-14 带练工作区**：独立带练页复用 `AppStudyLayout`，通过 `backgroundColor` 使用主题蓝纯色，练习页默认蓝灰与拍题弥散背景保持。两层四边边距均为 16 dp，白色主面板内 4:5 分栏，左侧整栏冷灰纸面。新增 `AppStudyHeaderButton` 复用按钮样式解析，白字 / 白图标与半透明白胶囊，至少 48 dp 触控；步骤条支持仅工作区使用白色已完成 / 当前 / 未到配色。右侧组件只提供布局 padding 参数，不改变交互与协议。

# 学生端设计规范（设计系统）

**2026-10-14 带练输入组件**：`AppTutorQuickAction` 为 40 dp 视觉/48 dp 触控的柔和胶囊，提示用品牌浅底；`AppTutorComposerButton` 为 72 × 56 dp 胶囊，窄窗缩至 56 dp 宽；`AppTutorResponsePanel` 为 32 dp 顶部连续圆角的独立作答面板，使用稿件导出的光晕素材。`AppTextField.composer` 复用原输入实现，使用胶囊表面和品牌焦点描边；`AppOptionTile.tutor` 使用 32 dp 方形徽章、64 dp 最小高度、16 dp 连续圆角与 6 dp 浅底边。其他输入框与练习选项保持。动作区域显示条件沿用原实现，不新增输入类型触发或历史问题提取；输入框与普通按钮胶囊叠加 5% 黑色，提示按钮保留品牌浅底、不叠加黑色。`AppFab.quiet` 支持关闭投影，共用草稿纸入口使用无投影外观。

**2026-10-13 中性信息面板**：`HubSummaryPanel` 用中性底而不是功能色；`HubSummaryRow` 提供触控与简洁导航，`HubMetric` 展示真实统计，摘要保留公式渲染。复杂错题面板在 `HubMosaic` 中使用专门的最小高度令牌，窄窗允许滚动，确保筛选不被挤掉。面板依然使用系统字体、连续圆角、白字与既有颜色令牌。

**2026-10-13 卡内内容组与马赛克**：`HubMosaicArrangement.centered` 提供中央主卡与左右组合；默认布局在仅一两张副卡时增大主区，其余保留宽度不足的原有降级规则。`HubBlock` 无插图时采用下方内容组，图标与标题相邻，必要时标题两行。`HubIllustration` 展示已存在的透明素材并限制解码尺寸；主任务插图置于文本上方，按钮置底。尺寸、触控和字号继续使用令牌，图谱真实画布与筛选不改业务。

**2026-10-13 枢纽平涂与导航素材**：`HubHue` 改为单一 `fill`，蓝色引用主题蓝；`HubBlock` 不再渲染渐变。`HubAssets` 登记五个导航 PNG，`HubDestination.iconAsset` 接入位图，同时保留语义图标作为无素材时的显示。素材保持透明与原色，解码尺寸按导航槽与设备像素比控制。枢纽白字搭配品牌纯色为用户指定规则；对比度验证仍覆盖中性底、面板、胶囊和顶部文字。

**2026-10-13 枢纽内容精简**：`HubBlock` 的无插图布局采用身份区与内容区，支持真实数量 `value`；`HubHeroBlock` 的任务内容与底部操作分区。`AssetSlot` 在素材未就绪时返回空组件，父容器也不分配图片空间。沿用字号、间距、连续圆角与渐变令牌。

枢纽页按最新要求采用纯色色块，`HubBlockScope` 的标题、说明、标签和图标统一白色；蓝色使用 `AppPalette.brand`，按钮独立按蓝底白字、浅底主题蓝字的规则处理。底部导航使用 `HubAssets` 的原色素材。

枢纽页色块当前采用主题蓝主块与中性次块，见 06-hub-style 的最新说明。`HubBlockScope` 为主块内容提供深色正文、胶囊与占位图前景，次块内容保留白色；`HubActionPill` 在主块上使用白底主题蓝字，在普通深色背景上使用蓝底白字。按钮业务、大小反馈和声音保持。

五个主导航枢纽页的 2026-10-13 冷色迁移见 06-hub-style：统一偏蓝炭灰背景与冷色卡片，去掉绿色背景光晕；功能区、题目与判分的语义色继续使用本文件的 AppColors / AppTone。

`AppCallout.hub` 用于枢纽页内的提示（图谱小测入口）：冷蓝底、白色说明与主题蓝文字行动，沿用提示组件的布局与按钮交互，避免把普通 hint 的棕黄大底带进枢纽页。

本文件规定所有界面共用的**色彩、字号、圆角、间距、动效、组件和激励方式**。代码在 `apps/pad/lib/design_system/`；页面代码只使用这里定义的令牌和组件，不自己写颜色、数字和动画参数，也不直接引入 Material / forui（组件的底层是 forui，见第 8 节）。`test/design_system/design_rules_test.dart` 会自动检查，违规时测试失败并提示该用什么。

全局交互规则（布局分级、输入、页面状态、护眼）见 [02-pad-experience.md](02-pad-experience.md)，本文件是它在视觉和组件上的落地。

## 1. 为谁设计

使用者是初一到初三的学生（12～15 岁）。真实场景：工作日 19:00～22:00，书桌上，平板横屏，离屏幕 35～50 cm，旁边有纸质作业，经常被打断，家里很安静。

| 关键词 | 含义 | 落到设计上 |
|---|---|---|
| **专注** | 界面不抢戏，注意力留给题目 | 白底 + 冷灰中性色；只有一种"响亮"的颜色（品牌蓝）指向下一步；一个页面只有一个主按钮；没有装饰性循环动画 |
| **平等** | 不幼稚、不说教，像靠谱的学长学姐 | 没有卡通形象和夸张配色；圆角适中（12～24），不做气泡般的圆；文案见 02 第 6 节 |
| **清爽** | 晚上看不累，不刺眼 | 白色功能面板、冷灰题目底与细边框；深色模式降低饱和；暖色护眼叠加层仅由护眼设置控制，不再预先染黄页面 |
| **有成就感** | 成就感来自"我真的会了"，不是积分 | 掌握度可视化；只有真实成就才出现庆祝，且克制；不做积分、排行榜、连续打卡、老虎机式奖励（见第 5 节） |

> **2026-10-03 起体验方向调整为"明快、有回应"**（[05-experience-design.md](05-experience-design.md)）：参照多邻国的**手感**——有分量的按钮、即时反馈、弹簧动画、好听的音效和触感——但不照搬它的路径图和游戏化经济。上表的四个关键词仍然成立，落地方式变了：
>
> - **专注** → 分"专注区"和"庆祝区"：读题、思考、草稿纸时界面安静（没有声音，没有循环动画）；作答、判分、一组做完才有动画、声音和触感
> - **平等** → 允许更饱和的色彩、更有分量的造型（按钮和选项块有底边）、更活泼的文案，仍然不说教、不奶声奶气；默认不加卡通角色
> - **清爽**、**有成就感** → 不变。红线不变：没有经验值、连续打卡、排行榜、生命值；庆祝只在真实成就时刻出现
>
> **2026-10-09 起一级页分两层**（[06-hub-style.md](06-hub-style.md)）：底部的坞里的五个页面是**枢纽页**（深色沉浸、功能块、不滚动，用 `Hub*` 组件，第 3.7 节）；从功能块点进去的是**功能区**，仍然是本文规定的普通样式（白底、细边框、可滚动）。上面的令牌、组件、规则对功能区原样适用；枢纽页只多出第 3.7 节的这一层。

## 2. 令牌

令牌是设计系统的最小单位，全部在 `design_system/tokens/` 下（`tokens.dart` 统一导出）。

### 2.1 色彩

三层，页面只能用后两层：

1. `AppPalette`：原始品牌色值，只有设计系统内部引用
2. `ColorScheme`（Material 角色，只用来给颜色起名，是令牌的来源）：结构性颜色，用 `context.colors`
   - 底与文字：`surface*`、`onSurface`、`onSurfaceVariant`
   - 主色：`primary`、`onPrimary`、`primaryContainer`
   - 线条：`outline`、`outlineVariant`
3. `AppColors`（`context.appColors`）：**学习语义色**，以及纸张、笔迹、气泡等专用色

**语气（`AppTone`）**：组件不接收原始颜色，只接收语气。每个语气对应一组"底色 / 底色上的文字 / 强调色"，浅色和深色各一套，对比度由测试保证。

| 语气 | 什么时候用 | 颜色来源 |
|---|---|---|
| `neutral` | 普通信息、标签、AI 内容之外的安静卡片 | `surfaceContainer` |
| `brand` | 提问、选中、主操作 | `primaryContainer`；实心时用 `brandFill` |
| `success` | 做对了、独立完成、已掌握 | `AppColors.success*` |
| `hint` | 提示、提醒、网络状态、"该复习了" | `AppColors.hint*`（明黄） |
| `corrective` | "还差一点"、错因、"做错了" | `AppColors.corrective*`（红色纠正） |
| `summary` | 方法总结、要点 | `AppColors.summary*`（紫） |
| `danger` | 删除、清空等**不可恢复**的操作 | `ColorScheme.error*` |

规则：

- **对错永远同时用"颜色 + 图标 + 文字"**，不只靠颜色（照顾色弱）
- 答错用 `corrective` 的红色浅底，保持温和文案与纠正图标；删除等不可恢复操作仍用 `danger`，语义不混用
- 页面里不出现 `Colors.xxx`（`Colors.transparent` 除外）和 `Color(0x…)`；不直接用 `ColorScheme` 的 `secondary` / `tertiary` / `error` 系列（Material 会按种子色自动派生，容易冒出没人设计过的颜色）
- 实心按钮统一白色文字和图标，支持蓝、绿、红等语气填充；浅色按钮使用主题天蓝前景。鲜亮填充上的白字为用户明确指定的视觉规则，作为文字对比度的例外记录，不压暗填充色；正文和其他语义内容继续满足原有可读性要求。
- 相机 / 框题是深色专属界面，颜色取自 `AppCameraColors`
- 对比度：正文和标签文字 ≥ 4.5:1，图标和描边 ≥ 3:1，深浅两套主题都要满足（测试覆盖每一组配色）。按用户明确的视觉要求，品牌浅底、描边、文字按钮以及浅底图标按钮使用主题天蓝；浅色主题下该按钮前景作为明确的例外记录，不通过另造深蓝替换。正文、输入框、状态与其他语气不受影响。

**浅色主题的关键色值**（深色主题对应值见 `app_colors.dart`）：

| 令牌 | 色值 | 说明 |
|---|---|---|
| `brand` / `brandFill` | `#1CB0F6` | 多邻国 Macaw 天蓝；主按钮底色，白字 `#FFFFFF`，底边 `#1899D6` |
| `primary`（统一品牌色） | `#1CB0F6` | 全局开关、选择、链接、焦点与品牌图标，forui 同步；选择浅底 `#DDF4FF`，正文独立使用可读蓝 |
| `surface` / `paper` | `#FFFFFF` | 白色页面和纸张；题目底保留用户指定的 `#F6F7F9` |
| 中性色 | `#4B4B4B` / `#707070` / `#E5E5E5` | 正文、次要文字、浅描边；次要文字从参考灰略微调深以保持可读 |
| `success`（鲜亮标记） | `#58CC02` | 浅底 `#D7FFB8`，正文 / 描边 `#3D7500`，鲜亮徽章字 `#274A00` |
| `hint`（鲜亮标记） | `#FFC800` | 浅底 `#FFF3C2`，正文 / 描边 `#6C5100`；黄色用于提示语义，不用于纸张和中性色 |
| `corrective`（鲜亮标记） | `#FF4B4B` | 浅底 `#FFDFE0`，正文 / 描边 `#B92D35`，鲜亮徽章字 `#4C0911` |
| `summary`（鲜亮标记） | `#CE82FF` | 浅底 `#F2DFFF`，字 `#74369C` |
| `scratchPaper` | `#FFFFFF`，84% 不透明度 | 半透明纸张，笔迹与网格不随透明度衰减 |

**2026-10-13 全局迁移**：根据用户指定的多邻国视觉，采用明亮天蓝、鲜绿、红、黄、紫与中性灰。参考 Mobbin 的[天蓝按钮小结页](https://mobbin.com/screens/332ade08-19cd-4e37-8885-6b6493f71fa6)、[红色判分反馈](https://mobbin.com/screens/81b520ac-e864-4e64-bc18-f16caca3b124)；原始色值核对官网运行时色表（[官方主题资源](https://d35aaqx5ub95lt.cloudfront.net/js/4779-9b5aed3c.js)）。

鲜亮填充与可读强调色分开：`AppColors` 保存鲜亮标记，`AppToneColors.marker/onMarker` 用于徽章、反馈图标；`accent/onContainer` 用于描边和文字；`brandFill/onBrandFill/brandEdge` 用于蓝色实心按钮（白字）；品牌徽章的字与按钮前景独立。正文保持 ≥ 4.5:1、常规功能图标与描边保持 ≥ 3:1；实色按钮白字、浅色按钮主题蓝以及选项鲜亮状态描边按用户要求作为明确例外，不压暗参考颜色。深色主题与五个枢纽页统一蓝灰底，枢纽块用同色系深版本保证白字，主行动胶囊改为明亮天蓝与白字。

### 2.2 字号

**全局字体（2026-10-13）**：使用「猫啃网糖圆体（测试版）」，随 App 打包在 `assets/fonts/mao_ken_tang_yuan_beta.ttf`，Flutter 字体族名为 `MaoKenTangYuan`。浅色、深色、枢纽页、按钮、输入框、题干与讲解文字统一使用；WebView 互动内容嵌入同一字体，不依赖设备安装或网络下载。字体未覆盖的字形由系统中文字体回退；复杂公式保留数学排版字体，图标保留图标字体。字号、行高及字重继续沿用下表（提供的字体只有常规字重，标题加重由渲染引擎合成）。

字号比手机大一档。页面只用 `context.textStyles.<角色>`，不写 `fontSize`。

| 角色 | 字号 / 字重 | 用在 |
|---|---|---|
| `displaySmall` | 34 / 700 | 倒计时等大数字 |
| `headlineMedium` | 30 / 700 | 欢迎页、完成页标题 |
| `headlineSmall` | 26 / 700 | 页面主标题、统计数字、弹窗内的大标题 |
| `titleLarge` | 22 / 600 | 分区标题、弹窗标题、AppBar 标题 |
| `titleMedium` | 18 / 600 | 卡片标题、大按钮文字 |
| `titleSmall` | 16 / 600 | 小标题、字段名 |
| `bodyLarge` | 18 / 行高 1.6 | AI 讲解、题目、正文（阅读为主） |
| `bodyMedium` | 16 / 行高 1.55 | 次要说明 |
| `bodySmall` | 14 / 行高 1.5 | 辅助说明 |
| `labelLarge` | 16 / 600 | 中小按钮、标签页 |
| `labelMedium` | 14 / 500 | 标签、图注 |
| `labelSmall` | 13 / 500 | **只用于徽标**（如"AI 生成"） |

规则：功能性文字（按钮、提示、错误说明）不小于 14；中文正文行高不小于 1.5；App 内"字号"设置（标准 / 大 / 特大）通过系统 `textScaler` 整体缩放，所有组件在 130% 下不错乱。

### 2.3 圆角

| 令牌 | 值 | 用在 |
|---|---|---|
| `xs` | 4 | 对话气泡的"尾巴"角 |
| `s` | 8 | 缩略图、题目图 |
| `m` = `control` | 12 | 输入框、选项徽章、提示块、菜单、提示条 |
| `button` | 16 | 所有文字按钮：本体、底边、焦点轮廓共用同一超椭圆 |
| `l` = `card` | 16 | 卡片 |
| `xl` = `panel` | 24 | 弹窗、底部面板、首页主操作卡 |
| `hub` | 28 | 枢纽页的功能块（只在深色枢纽页用；里面的胶囊、图标底不大于它） |
| `pill` | 999 | 标签、筛选块、进度条、页码点 |

规则：内层圆角不大于外层；同一层级的同类元素圆角必须相同。

**形状：超椭圆（2026-10-10 起）**：上面的圆角半径画出来是苹果那种**连续曲率的圆角**（超椭圆，Flutter 的 `RoundedSuperellipseBorder` / `ClipRSuperellipse`），不是普通的圆弧圆角——曲线从直边到弧顶是渐变的，大块的面看上去更柔和。令牌的数值不变（12、16、24、28），只是画法变了。

- 形状只经 `tokens/shapes.dart` 的 `AppShapes` 取：`AppShapes.button` / `control` / `card` / `panel` / `hubBlock` / `image` / `sheet`（按上表令牌），自己带半径的用 `AppShapes.of(radius, side: …)`（带描边也走这里，描边放进形状）。**画底**用 `ShapeDecoration(color: …, shape: AppShapes.card)`；**裁内容**用 `ClipRSuperellipse(borderRadius: AppRadii.card, child: …)`（胶囊形的裁剪用 `ClipPath.shape(shape: AppShapes.pill, …)`）。`BoxDecoration` 画不了超椭圆（它只有圆弧圆角），所以页面和组件里的圆角面一律用 `ShapeDecoration`；输入框的边框用 `SuperellipseInputBorder`（`design_system/forui/`，`AppTextField` 已经接好）
- 胶囊（`AppShapes.pill`，也就是 `StadiumBorder`，两端本来就是连续的半圆）和正圆（`CircleBorder`）保持原样
- 页面和设计系统里不再出现 `ClipRRect` / `RoundedRectangleBorder` / 带 `borderRadius` 的 `BoxDecoration`；`design_rules_test` 对 `lib/` 下所有文件检查（页面和设计系统一视同仁）。**例外**只有 `lib/design_system/forui/`：forui 的样式表（按钮、卡片、输入框……）只收 `BoxDecoration` 和 `BorderRadius`，forui 自己画的浮层（菜单 `FPopoverMenu`、`FTooltip`）和主题里的 `FBorderRadius` 也不接受自定义形状，保持普通圆角（我们没有用到菜单和提示气泡的地方，后面用到再换自己画的）；焦点框的圆角（`FFocusedOutlineStyle`）同理
- 单一圆角半径是用在四个角上的；对话气泡"尾巴角"（`xs`）这种四角不同的，用 `AppShapes.of` 传 `BorderRadius.only(...)`（`AppRadii.studentBubble`），一样是超椭圆

### 2.4 间距

以 4 dp 为基本格，所有间距都是 4 的倍数（不使用 `AppSpacing.s + 2` 这类拼凑值）。

| 令牌 | 值 | 用在 |
|---|---|---|
| `xs` | 4 | 图标和文字的间隙；标签内上下边距 |
| `s` | 8 | 相邻可点元素的最小间距（02 第 4.1 节）；换行标签的间距 |
| `m` | 12 | 卡片内元素之间；弹窗按钮之间；列表项之间 |
| `l` | 16 | 卡片内边距；窄窗页边距；卡片与卡片之间 |
| `xl` | 24 | 弹窗内边距；分区之间；中等窗口页边距 |
| `xxl` | 32 | 宽窗页边距；大分区之间 |
| `xxxl` | 48 | 空状态、欢迎页的上下留白 |

页面边距由 `PageBody` 按窗口分级统一给出，页面不自己写。

### 2.5 尺寸

| 令牌 | 值 | 说明 |
|---|---|---|
| `minTouchTarget` | 48 | 任何可点元素的最小触控区域 |
| `buttonLarge` / `Medium` / `Small` | 56 / 48 / 40 | 按钮高度；小按钮的触控区域仍补足到 48 |
| 图标 `AppIconSizes` | 16 / 20 / 24 / 32 / 48 / 64 / 96 | 标签和徽标内 / 小按钮、提示块、筛选块 / 默认（大按钮、图标按钮） / 卡片首图标、弹窗图标 / 统计块图标底、空状态图标 / 主操作卡、弹窗图标底 / 欢迎页、里程碑徽章、空状态图标底 |
| 内容最大宽度 | 1200 / 960 / 720 | 仪表盘类 / 报告类 / 表单与设置 |
| `pressDepth` | 4 | 实心 / 浅底 / 描边按钮、选项块底部那条"底边"的厚度 |
| 掌握度环 | 136 / 96 / 56 / 36 | 结果页顶部 / 知识点页 / 卡片和列表行 / 详情里的前置行 |
| `optionBadge`、`feedbackIcon`、`recentDot` | 32、40、12 | 选项块的字母徽章、反馈条的图标圆、最近几次对错的小点 |

练习的专注页通过 `AppStudyLayout` 形成深色外壳、带内边距的顶带和完整浅色面板，面板用 `AppLightScope` 同步 Material/forui 的浅色主题。横屏面板内左题目、右作答（约 4:5），外壳与内容区统一四边 16 dp、左右栏间隔 16 dp；检查与反馈横跨整个面板底部，草稿按钮固定内容区左下角；答题页外层用单色柔和蓝灰，顶带当前题白 60%、未做题白 30%，底部动作区域同样离左右和底边 16；窄窗顺排。短题字号 22、长题 18，选项文字 18；短题纸面最小高 248（随字号缩放）；`AppOptionTile.roomy` 用 80 最小高度、40 字母徽章与 24 连续圆角，本体与厚度层共用同一个无描边的形状（普通选项为 12），保留字母并将选中/对错标识放在末尾。`AppFeedbackBar` 按实际可用宽度与字号决定横排或换行，不只看设备窗口断点；一组结果的动作固定在底部，成绩与每题状态、学情解释分别成组。
| `optionTileMinWidth` | 150 | 一排等宽的选项块里每块的最小宽度（讲题输入区的短选项） |
| `primaryActionMaxWidth` | 360 | 页面里只有一个主按钮、居中摆放时的最大宽度（引导的欢迎页、完成页） |
| `graphPanelWidth` | 380 | 知识图谱横屏时右边详情面板的宽度 |
| `fabClearance` | 96 | 左下角悬浮按钮（草稿纸：高 56 + 离下边的页边距）占的位置：它下面的长列表、对话、题目卡的底部留这么多空（替换原来的底部内边距），最后一行不会被它盖住 |
| 弹窗宽度 | 480 / 640 | 确认类 / 表单类 |
| `hubTopBarHeight` / `hubDockHeight` | 72 / 76 | 枢纽页顶带高度（不含安全区）/ 坞的高度（图标方块 + 小字，没有底板） |
| `hubDockTile` | 52 | 坞里的图标方块（compact 时 44）；选中时是 100%，没选中是 86%（坞里的位置固定，只有大小变） |
| `hubRoomyHeight` | 760 | 窗口高度 ≥ 它时枢纽页用"宽松档"竖向留白（舞台上 / 下边距 32），低于它用"收紧档"（24）；见 `HubInsets` |
| `hubBlockMinHeight` / `hubHeroMinHeight` | 184 / 264 | 功能块和主推块的最小高度（乘以字号缩放；舞台放不下时才滚动） |
| `hubHeroMinWidth` / `hubCellMinWidth` | 340 / 168 | 横屏马赛克里主推块最窄能让到多宽 / 右边每个小块的最小宽度（不随字号放大） |
| `hubCellMinHeight` | 144 | 等大的块网格（章节）每块的最小高度（乘以字号缩放）；比功能块矮，因为章节块里没有可点的胶囊 |
| `hubDockMaxWidth` | 520 | 宽窗里坞的最大宽度（五个方块 + 间距，没有长条后不需要更宽） |

**1 dp 的实际大小**：令牌里的 dp 以 iPad 为准（1 dp = 1/132 英寸，约 0.192 mm）。安卓上由原生层把各设备统一到接近这个值（[02](02-pad-experience.md) 第 3.3 节），页面不用为不同设备另外缩放尺寸。

**随字号缩放的尺寸**：卡片、图表里那些"按文字量定下来的固定宽高"（例如首页"最近的错题"卡片 280 × 150）要用 `context.scaled(size)`，不要写死。系统字体放大到 130%（App 内"特大"也是 1.3 倍）时，文字和公式变大了，容器不跟着变大就会把内容挤出去。`test/app_text_scale_test.dart` 会在 5 种窗口尺寸下用"特大"字号把路由表里的每个页面走一遍，出现溢出即失败；页面清单是自动遍历路由表得到的，新增页面不用登记。

**公式与题目内容的排版**（`MathText`、`ProblemView`，2026-10-03 用整个题库——2,939 道题、约 1.8 万段公式——压测过）：

- 公式不能冲出容器：行内公式比一行长时，在运算符、最外层的逗号和分号处换行，一段还放不下的整体缩小
- 嵌在文字里的公式只放大一次：Flutter 已经按系统字号放大嵌入的组件，公式组件不再放大（否则字号 130% 时公式比旁边的文字大 1.3 倍，也是溢出的原因）
- 公式组件不认识的写法换成它认识的（圆弧 `\overparen` → `\widehat`），再不认识的退回显示源码
- 题目卡的内容顺序和纸上一样：题干 → 配图 → 选项；题干里的数据表显示成表格（表头有底色；列宽按内容多少分，汉字多的列宽一些，铺满卡片，格子里的文字换行；列太多、每列不到 `AppSizes.tableColumnMinWidth` 时横向滑动；不用 `IntrinsicColumnWidth`，公式组件里有些写法报告不出自然宽度，会让整张表布局失败）；配图高度在 `figureMinHeight`～`figureMaxHeight` 之间（随字号缩放），点按放大；带配图的长题，卡片限制高度、在里面滚动（横屏最高到左栏扣掉左下角草稿纸悬浮按钮的位置，竖屏最多占窗口 38%），不把对话区和输入区挤没
- 选择题的选项（讲题输入区、练习）：用选项块 `AppOptionTile`。都很短时排成一排等宽的块（每块至少 150 dp，放不下就换行），有整句话或长公式时一行一个整行的块（文字换行，选项区最高占窗口的 40%，超出滚动）。`AppButton` 里的文字有宽度上限时会自己换行（见 3.1），不会冲出按钮，但选项不要用按钮：选项块点击区域大、有字母徽章、读起来顺

### 2.6 动效

动效克制：让学生看清"发生了什么"，不制造兴奋。所有动画只从 `AppMotion` 取时长和曲线。

| 时长 | 值 | 用在 |
|---|---|---|
| `instant` | 100 ms | 按压反馈 |
| `fast` | 150 ms | 开关、选中、小状态切换；退出动画 |
| `normal` | 250 ms | 页面过渡、展开折叠、弹窗进入 |
| `slow` | 400 ms | 进度填充 |
| `celebrate` | 600 ms | 里程碑徽章入场（全 App 只此一处用） |
| `rise` | 380 ms | 学习流程（一组练习）从底部升起（`enter` 曲线，返回时落下用 `normal` + `exit`）；减少动态效果时直接出现 |
| `confetti` | 1400 ms | 彩纸从爆开到落尽（只在真实的成就时刻） |
| `reveal` | 90 ms | 逐字显示：一个字从透明、模糊到清楚（`GraphemeRevealText`） |
| `revealStagger` | 30 ms | 逐字显示：相邻两个字错开的间隔 |
| `revealSpan` | 1200 ms | 逐字显示：一批新字最长显现多久（字多就把间隔压紧，不让学生干等） |
| `shimmer` | 1900 ms | `Shimmer` 扫光一轮、`AiSparkle` 闪烁一轮 |

**弹簧**（`AppSprings`，让东西"有重量"：按下去陷、松手弹回、进度条略冲过头再落回；也是 `Curve`，给隐式动画用，`context.springDuration(spring)` 取时长）：

| 弹簧 | 刚度 / 阻尼 | 回弹 | 稳定 | 用在 |
|---|---|---|---|---|
| `snappy` | 520 / 30 | 约 6% | 约 0.5 s | 按压下沉与回弹、反馈条升起 |
| `bouncy` | 380 / 20 | 约 15% | 约 0.7 s | 进度条、掌握度环与数字、徽章、节点选中 |
| `gentle` | 200 / 24 | 几乎没有 | 约 0.6 s | 卡片错开入场（每张晚 40 ms） |

| 曲线 | 值 | 用在 |
|---|---|---|
| `standard` | `cubic(0.2, 0, 0, 1)` | 屏幕内元素的位置、大小、颜色变化 |
| `enter` | `cubic(0.05, 0.7, 0.1, 1)` | 进入：弹窗、面板、提示条、页面 |
| `exit` | `cubic(0.3, 0, 0.8, 0.15)` | 退出（时长比进入短） |
| `bounce` | `cubic(0.34, 1.4, 0.64, 1)` | 轻微回弹（超出 ≤ 8%），只用于里程碑 |
| `revealCurve` | `cubic(0.215, 0.61, 0.355, 1)` | 逐字显示里每个字的淡入、去模糊 |
| `sweep` | `cubic(0.37, 0, 0.63, 1)` | `Shimmer` 的光带从一头走到另一头：中间匀速、两头略慢（`standard` 几乎全在开头，光带一眨眼就过去了） |

规则：

- 页面里不写 `Curves.xxx`，不写动画用的 `Duration(milliseconds: …)`
- **尊重系统"减少动态效果"**：开启时所有时长为 0（`context.motion(d)`）
- 不做循环动画（加载指示除外：翻页书、旋转页片、`AiSparkle`、`Shimmer`，都只在 AI 真的在做事的时候循环）、不做闪烁（频率 < 3 Hz）；答错不做惩罚性的动画：选项块变红色纠正、轻轻抖一下（4 次衰减，400 ms），**不打叉、不做惩罚性动效**
- 动效的零件在 `design_system/motion/`：`PressDepth`（按压下沉）、`Shake`、`PopIn`、`StaggerIn`、`CountUp`、`DrawCheck`、`ConfettiBurst`、`FlippingBook` / `RotatingPages` / `BookGlow`（等 AI 的整页加载动画）、`AiSparkle` / `Shimmer` / `GraphemeRevealText`（AI 的"正在做什么"一行：星光、扫光、逐字显示，第 3.3 节）；全部读取"减少动态效果"（弹簧和回弹降级为直接到位，彩纸、抖动取消）。`PopIn` 和 `StaggerIn` 有 `play` 参数：只在第一次构建时看它，`false` 就直接显示、不做动画（恢复会话、往回滚动时已有的内容不该重播）
- 页面过渡：Android 及其他平台用统一的"淡入 + 轻微上移"，250 ms；iOS 保留系统的滑动返回手势（学生习惯右滑返回，不能拿掉）

### 2.7 层级（阴影）

不用重阴影。层级靠"底色明暗 + 1 dp 细边框"表达：

| 层级 | 做法 |
|---|---|
| 页面 | `surface` |
| 卡片 | `surfaceContainerLowest` + `outlineVariant` 细边框，无阴影 |
| 悬浮（弹窗、菜单、提示条、悬浮按钮） | 弹窗和面板用 `AppColors.scrim` 遮罩（只压暗，不做模糊：背景的光影不抢注意力）；菜单、提示条、悬浮按钮用 2～3 的轻阴影 |
| 草稿纸弹层 | 半透明的纸色底（`scratchPaper`）+ 1 dp 细边框 + 轻阴影，**不加遮罩**：学生要一边写一边看见下面的题（`AppFloatingPanel`） |

## 3. 组件目录

页面里**只用下面的组件**，不引入 Material 或 forui（第 8 节）。需要的组件这里没有时，先在 `design_system/widgets/` 补一个 `AppXxx`。

### 3.1 按钮

**`AppButton`**：所有文字按钮。

| 写法 | 外观 | 用在 |
|---|---|---|
| `AppButton.primary` | 品牌蓝实心 | 这一屏最重要的一个动作 |
| `AppButton.secondary` | 浅蓝底 | 次要但常用的动作（继续、开始复习、揭开答案） |
| `AppButton.outline` | 描边 | 与主按钮并列的备选（重拍、只保存） |
| `AppButton.text` | 纯文字 | 取消、查看全部、折叠等轻量操作 |
| `AppButton.danger` | 红色实心 | 不可恢复的确认（删除、清空） |
| `AppButton.tonal(tone: …)` | 语气浅底深字 | 需要语义色的选择，如复习自评三个按钮、提示按钮 |

- 尺寸：`large` 56（默认；主按钮和并列按钮）、`medium` 48（弹窗、工具栏、文字按钮默认）、`small` 40（只在紧凑卡片里）
- 可带图标（左侧）、`loading`（显示进度圈，保持宽度不跳动，且不可再点）、`expand`（撑满一行）
- 文字太长时换行，按钮随行数变高（文字上下各留 4 dp）；一行放得下的按钮高度不变。没有宽度上限的地方（横向滚动里）仍排成一行。原理：forui 把按钮内容放进一个不给约束的 `Row`，`AppButton` 用 `FButton.builder` 的 `Flexible` 包住内容，才让文字拿到宽度上限（升级 forui 时 `app_button_test` 的"长内容"一组会盯着这件事）
- 一屏只有一个 `primary`；互相排斥的两个动作，主按钮放右侧（`AppActionBar` 在窄窗时让按钮撑满一行、平分宽度，主按钮仍在右侧）
- 破坏性动作**不**做主按钮，除非是在确认弹窗里
- 品牌浅底（含草稿纸入口）、描边和文字按钮的文字与图标统一用 `brandFill`（浅色 #1CB0F6、深色 #49C0F8），不使用 `primary` 或 `onPrimaryContainer` 的深蓝；实心按钮统一白字；语气浅底按钮也使用主题蓝。
- 实心（`primary`、`danger`）、浅底（`secondary`、`tonal`）和描边按钮有一条 4 dp 的"底边"；蓝色实心用独立 `brandEdge`，描边用中性灰底边与白色本体、2 dp 浅灰描边，按下时本体下沉盖住它、松手弹簧回弹（`PressDepth`）；按钮因此比标称高度多 4 dp，禁用时是平的。实心主按钮点一下有一声轻响和一下轻触（`FeedbackEvent.press`）

**`AppIconButton`**：所有图标按钮。`tooltip` 必填（读屏软件用）。样式：`standard`、`tonal`、`filled`、`overlay`（深色取景界面上）。尺寸：`regular` 48、`large` 56（图标都是 24，大的只是触控区域和视觉分量更大）。

**其他可点元素**：

| 组件 | 用在 |
|---|---|
| `AppChip` | 筛选块、选项、快捷回复。胶囊形，视觉高 40、触控区域 48；`compact` 使用 14 dp 标签与 8 dp 横向内边距（默认 16 dp 标签与 12 dp 内边距）；`selected` 是品牌浅底 + 品牌描边 + 前面的对勾；没传 `onPressed` 时只是展示（放进 `AppMenuButton` 当按钮外观） |
| `AppSegmented` | 几个互斥选项排成一排（字号档位、服务模式）。每段高 48，选中的一段品牌浅底并带对勾 |
| `AppFab` | 悬浮操作按钮：`.extended`（图标 + 文字，高 56）、`.large`（80 见方）、`.small`（附属操作，如"回到最新"，48 见方）：品牌蓝实心，悬浮时带轻阴影。`.quiet`（图标 + 文字，高 56）：浅品牌底 + 品牌色字 + 轻阴影，**不抢主按钮**，用在"随时可以点开、但不是这一屏要做的事"的悬浮入口（草稿纸）；不放声音和触感 |
| `AppColorSwatch` | 圆形色块选择（草稿纸的笔色），选中的变大并带品牌色描边；触控 48，要给读屏用的文字标签 |

### 3.2 弹窗、面板、提示条

| 组件 | 用在 |
|---|---|
| `showAppConfirm` | 确认 / 取消一件事，取消和点遮罩都返回 `false`。`destructive: true` 用于不可恢复的操作：确认是红色实心，取消是文字按钮（在左），确认按钮的文字就是动作（"删除""清空"） |
| `showAppDialog` + `AppDialog` | 表单、PIN、日志等自定义内容；或需要自己安排按钮的选择。例如结束讲题时「继续讲」是主按钮、「结束讲题」是文字按钮 |
| `showAppSheet` | 底部面板（练习里的「我不会」、完整解析、窄窗的知识点详情、放大的题目配图）。草稿纸不再用它（2026-10-10 起是悬浮按钮 + `AppFloatingPanel` 弹层） |
| `AppFloatingPanel` | 悬浮面板：盖在页面内容上面的一大块半透明面板（草稿纸弹层）。超椭圆圆角（`panel`）、半透明的纸色底（`AppColors.scratchPaper`）、1 dp 细边框、轻阴影，内容按圆角裁切；**不带遮罩**，也不管自己摆在哪、多大——由调用方（`ScratchpadLayer`）按内容区的边距定位 |
| `showAppToast` | 操作结果提示，1～2 行；可带一个操作（如"撤销"）。按语气着色，带图标；同一时间只显示一条。提示条的宿主在导航器之上，页面跳转不会让它消失；页面即将跳转、之后 `context` 不能用时，先取 `AppToaster.of(context)`，再用 `showAppToastOn` |
| `AppCallout` | 页面内的提示块（提示、反馈、方法总结等）和横幅 `AppCallout.banner`（离线、网络出错、还在吗） |
| `AppMenuButton` | 弹出菜单（筛选、修改错因）：`items` 传 `AppMenuItem(value, label, icon)`，`child` 是被点的东西（通常是 `AppChip`），触控区域补足到 48 |

- 弹窗进入：淡入 + 轻微放大（96% → 100%），`normal` + `enter`；退出淡出 `fast` + `exit`
- 草稿纸弹层（`ScratchpadLayer`）：从左下角的悬浮按钮位置展开（缩放 + 淡入，`normal` + `enter`），收起 `fast` + `exit`；"减少动态效果"时直接出现、直接消失。展开时下面的内容不能点（`IgnorePointer`）、读屏不读（`ExcludeSemantics`）
- 弹窗标题说清"要做什么"，不用"提示""确认"这类空话；按钮文字是动作本身（"结束讲题""删除"），不用"是""否"
- 护眼提醒浮层虽然不是路由弹窗，也用同一个 `AppDialogPanel`，外观一致
- 错误提示（识别失败、网络出错）用 `hint` 语气（明黄），不用 `danger` 或 `corrective`：前者留给不可恢复的操作，后者留给"做错了"

### 3.3 卡片、标签与状态

| 组件 | 说明 |
|---|---|
| `AppCard` | 通用卡片。`tone` 决定底色（默认白底细边框）；`selected` 表示选中；可点击时按下变色。内容按圆角裁切，描边画在内容上面（草稿纸、图片贴边也不会盖住圆角和边框） |
| `ChoiceTile` | 大块单选项（年级、教材、选一张图）：和选项块一样有 4 dp 底边、按下去会下沉，点一下有一声"嗒"（`select`）；选中是品牌描边 + 淡底 + 对勾 |
| `AppOptionTile` | 选择题的选项块（练习用）：字母徽章 + 内容，整块可点，有底边和按压下沉。厚度层与本体共用轮廓；选中、答对、答错的底边与描边都由浅底和鲜亮状态色各半混合，完全同色；鲜亮徽章上的字母、对错图标统一白色。状态 `OptionVisual`：未选 / 选中（品牌描边 + 淡底）/ 判分后对的（成功色 + 对勾描出来，弹一下）/ 选错的（红色纠正 + 纠正图标，抖一下）/ 其余退后。必须传 `semanticsLabel`（读屏读"B，选项内容"）；点一下有"嗒"的一声 |
| `TagChip` | 小标签，按 `tone` 着色 |
| `AiBadge` | AI 内容标识，独立内容卡片保留；带练对话改用底部常驻 `AppTutorAttribution` |
| `SectionHeader` | 分区标题，可带右侧操作 |
| `StatTile` | 统计块：图标 + 数字 + 说明，可 `highlight` |
| `AppTextField` | 输入框（单行、多行、带标签 / 提示 / 说明 / 错误文字 / 后缀）。白底（`surfaceContainerLowest`）+ 1 dp `outline` 边框（与描边按钮同色），聚焦时 2 dp 品牌蓝，出错时红色边框。`compact` 使用 48 dp 最小高度与 8 dp 上下内边距（默认 56 dp 与 12 dp）。**输入框必须一眼看出来**——曾经是无边框的浅灰填充，放在同样浅灰的底部输入区里完全看不见 |
| `AppListTile` / `AppSwitchTile` / `AppCheckboxTile` | 列表行（左图标、标题、说明、右侧内容，最小高 56，可点）、带开关的行（整行可点，可选 `leading` 图标）、带复选框的行（同意条款）。一组行放在 `AppCard(padding: 纵向 xs)` 里，行之间用 `AppDivider` 分隔；行放在已经有内边距的卡片里时传 `flush: true`，文字和卡片里其他内容对齐 |
| `AppDivider` | 1 dp 细线（颜色 `outlineVariant`，自己不带外边距），横竖两种 |
| `StepNumber` | 步骤序号：28 见方的品牌浅底圆点，里面是数字 |
| `AppAvatar` | 学生头像：昵称首字，品牌蓝浅底 |
| `LoadingView` / `EmptyView` / `ErrorView` | 页面状态。空状态：语气色圆底图标 + 一句说明 + 一个行动按钮；错误状态用 `hint` 语气 |
| `ThinkingView` / `FlippingBook` | **等 AI 的整页等待**（识别整页、备课，要等好几秒的那种；短的加载仍用 `LoadingView`）。`FlippingBook` 是自绘的翻页的书（`CustomPainter` + 一个 `Ticker`，纯 Dart，没有美术资源也没有动画库）：摊开的书，四页错开四分之一拍轮流翻（其中两张辅助页更透明），一直翻；`expanded: true` 时书页从翻动的四页里一层层分出来，展开成七页半透明的扇面，慢慢扫过去（同一本书接着翻，页子逐渐散开，不重来；改回 false 则收拢）。出现时从 78% 用轻柔弹簧（`gentle`）进入到 100%，同时淡入，**一出现就在翻**。**轻薄样式（2026-10-13）**：只保留单层封面和翻动的页片，不画封面厚度、叠页边、投影、书脊暗部或字迹横条。**参考材质（2026-10-13，按用户提供的两张图）**：封面为青色 → 薄荷绿的连续渐变，右下有浅绿弥散；书页为半透明白色渐变和柔和亮边（材质不透明度由上至下 68% / 42% / 26%，叠加每张页片的渐显渐隐），不画青色硬描边或落地阴影。前后两段共用 `ThinkingPalette`，展开时只调整页片间距、透明度和节奏；前三秒每张页片用约 360 ms 从透明渐显、540 ms 渐隐（五次平滑曲线，起止处的变化速度与加速度都为零），中段保持半透明材质；透明度一直计算到零，不在 1% 时提前停画，避免落下后突然消失。展开后淡入 / 淡出各约 416 ms；相位回到起点时页片已经完全透明。普通翻页周期 1.8 秒，展开后 3.2 秒，展开/收拢 1.5 秒；画面宽默认 `AppSizes.loadingBook`（208），高是宽 × `FlippingBook.aspect`（0.9）。`ThinkingView(message, deep)` = 一本书 + 一句说明（换句时旧的一句先淡出、新的一句再淡入，两句不叠着显示；2026-10-18），`deep` 就是 `expanded`：等了约 3 秒还没好再改成 true；地方不够时书自己缩小（字号放大到 130% 也不溢出）。"减少动态效果"时是一张静止的画（书摊开、一页翻到半空；展开是定格的扇面）；读屏读说明文字（`liveRegion`）。**这组 AI 等待动画是全 App 允许循环的装饰性动画**（加载指示的一种），不要用在不需要等的地方。**通用组件（2026-10-14）**：`FlippingBook(size, expanded, playing, semanticsLabel)` 只绘制透明底的动画，`playing` 与 `TickerMode` 都能暂停 / 恢复并保留翻页相位；初始暂停时有静止画面。`ThinkingView` 只是动画与说明文字的组合，新增同样的 `playing` 控制；背景由调用页面独立管理。调用示例见 [加载动画组件](../tech/loading-components.md) |
| `BookGlow` | **讲题过程页的主视觉（2026-10-19）**：同一本 `FlippingBook`（翻页、入场、暂停都不变），书后面一圈很淡的环境光，书前面是书页开口的一线亮边、从书脊升起的光雾和 6 颗慢慢升起的光点。**没有大星光**——用户反馈星光出现在书页上方太突兀、不融合，要求完全去掉；光从书里出来才是一个整体（拍题识别页仍是"书 / 扇形"，讲题过程页是"书 + 光"，两者是同一本书的前后文）。光在 0.15 秒后开始、1.7 秒升满，之后用 3.7 秒和 5.3 秒两个正弦叠在一起慢慢呼吸，不和 1.8 秒的翻页节奏打同一拍；没有第二段形态切换，也没有假进度。默认宽 `AppSizes.loadingBook`（208），讲题过程页用 `AppSizes.preparingBook`（190，compact 148），高是宽 × `BookGlow.aspect`（1.22：书 0.9 + 上方升起的光 0.32）。`playing` 与 `TickerMode` 都能暂停 / 恢复；初次暂停和"减少动态效果"都是一张完整的静止画（书一页翻到半空、光完整、光点停在半空）。纯 Dart，自绘，没有美术资源。调用示例见 [加载动画组件](../tech/loading-components.md) |
| `RotatingPages` / `ThinkingVisual.pages` | **构思题目的独立循环动画（2026-10-13，按用户校正的圆柱旋转运动）**：页片沿圆柱环排列，绕固定的竖直中轴从右向左旋转，尺寸与轴心不做展开 / 收拢；用真实三维坐标投影得到页片的透视、宽度与高度，并按深度从后向前绘制。只显示朝向观察者的半周，页片经过左右边缘时用五次平滑曲线逐渐消失，背面完全透明，再从另一侧逐渐出现。16 张页片均匀错开，1.6 秒节拍内推进两个页片间隔（2026-10-14 调整速度与方向），画面连续循环；不是左右同步扇动。没有厚度、阴影或字迹。每张页片与 `FlippingBook` 封面共用 `ThinkingCoverMaterial`：上青下薄荷绿，右下浅绿弥散。`CustomPainter` + 单个 `Ticker`，纯 Dart。首次淡入使用 `AppMotion.slow`；`TickerMode` 关闭时暂停，恢复时不跳帧；减少动态效果时固定为圆柱页片的静止透视画面。默认宽 `AppSizes.loadingPages`（280）、高为宽 × `RotatingPages.aspect`（0.6）。`ThinkingView(message, visual: ThinkingVisual.pages)` 复用原有说明文字、空间自适应与读屏；默认仍为翻页书，`deep` 只作用于翻页书。**通用组件（2026-10-14）**：只绘制透明底的动画，可单独放在卡片、弹窗或页面中；`size` 控制宽度，`semanticsLabel` 为独立使用时的读屏文字，`playing` 控制暂停 / 恢复并保留旋转相位。暂停初始状态也有可见的静止画面。旧名字 `FanningPages` 作为兼容别名保留。仅用于确实需要等待的地方 |
| `ThinkingBackground` | 识题等待背景：浅色为冷白底，上方和右侧青蓝弥散、左侧淡紫，底部渐淡至白；深色为相同布局的低亮度色雾。静态自绘 + `RepaintBoundary`，不跟着书页每帧重画，不挡点击。拍题讲题页经 `AppScaffold.background` 持续铺满整页（包括顶栏），识别完成或失败时保留，只有右侧内容改变 |
| `AiSparkle` / `Shimmer` / `GraphemeRevealText` / `AiStatusLine` | **AI 的"正在做什么"一行（2026-10-16）**，替掉转圈的 `AppSpinner`（`AppSpinner` 仍用于按钮里、不知道要等多久的普通加载）。**`AiSparkle(size, playing, semanticsLabel)`**：自绘的星光（`CustomPainter` + 一个 `Ticker`，纯 Dart）——一颗四角星居中，两颗小星错开着一闪一闪，主星轻轻呼吸、左右摇一点点；一轮 `AppMotion.shimmer`（1.9 秒），主星品牌蓝渐变到青色，小星用同色的淡一点；透明底，`size` 是画面宽高（默认 `AppIconSizes.s`，用在"正在做什么"的一行；过程页的大号主视觉在 2026-10-19 换成了 `BookGlow`）；`playing: false` 或"减少动态效果"时是静止的一颗亮星；`TickerMode` 关闭时暂停。**`Shimmer(child, active)`**：一道光扫过 `child`（文字）——底色是弱化的文字色（`onSurfaceVariant`），亮的一道是 `onSurface`，宽约文字的 40%，从左扫到右，一轮 `AppMotion.shimmer`，每轮之间有一小段停顿；`active: false` 或"减少动态效果"时只显示底色的文字；`child` 里文字自己的颜色不起作用（光和底色决定颜色）。**`GraphemeRevealText(span / text, animateInitial)`**：新出现的字逐个显现——每个字不透明度 0→1、高斯模糊 6→0（`MaskFilter`），时长 `AppMotion.reveal`，曲线 `AppMotion.revealCurve`，相邻两个字晚 `AppMotion.revealStagger`，一批新字最长 `AppMotion.revealSpan`（字多就压紧间隔）。**"新"的判断**：和上一次画的相比，前面一样的部分不动，后面的才算新——流式追加时只有尾巴在动，整句换掉（思考行换了下一步）就整句重播；`animateInitial` 决定第一次构建时已有的字算不算新（流式到达的块是 true，恢复出来的内容是 false）。公式（`WidgetSpan`）整体淡入，不逐字。只改颜色和模糊，不改字形和排版，所以新字到达以外不会引起重新排版；"减少动态效果"时直接显示全部。`MathText(reveal: true)` 把排好的文字（含公式）交给它。**`AiStatusLine(label, running, style, doneIcon)`**：一行 = 左边星光（做完是 ✓，没有正常做完的（失败、转后台）用 `doneIcon` 换一个图标），右边文字（进行中扫光，换一句逐字显示）；讲题页的思考行、对话区的状态行、全屏过程页的每一步共用 |
| `BusyOverlay` | 盖住内容区的"处理中"遮罩（识别题目、处理图片），挡住下面的点击；底色取当前主题的页面底色 |
| `PinPad` | 数字 PIN 盘 |

### 3.4 布局

| 组件 | 说明 |
|---|---|
| `AppScaffold` | 页面骨架：顶栏（返回、标题、操作）+ 内容 + 底部栏。页面能返回时自动出现返回按钮（48 触控）；顶栏最小高 64，标题左对齐、`titleLarge`；`bottom` 放在顶栏下面（复习进度条），`bottomBar` 放页面底部（`AppActionBar`）；`showHeader: false` 没有顶栏（首页、全屏相机）；`backgroundColor` 传取景界面的深色时顶栏文字自动取浅色；`background` 可传设计系统背景组件铺满整页，图层不挡点击，顶栏对比色仍按主题 / `backgroundColor` 判断 |
| `AppStudyLayout` | 专注工作区：四周内边距、顶带与完整浅色内容面板；练习使用深色外壳，拍题通过 background 保留弥散背景与白色半透明面板；bottom 可放窄窗题号条；交互由页面持有 |
| `HubDock` | 主导航：所有窗口尺寸都是底部的坞（第 3.7 节），也可以左右滑动切换（`HubPager`）。2026-10-09 起取代了左侧的 `AppNavRail` 和 compact 的 `AppNavBar`（已删除） |
| `PageBody` | 限制最大宽度并居中，按窗口分级给页边距 |
| `AppActionBar` | 页面底部操作栏（放在 `AppScaffold.bottomBar`）：左侧可放说明文字，右侧放按钮；窄窗时按钮撑满 |
| `AppBottomPanel` | 页面底部的固定面板（讲题输入区、讲题结束卡）：底色 + 顶部细线 + 安全区 |

### 3.5 进度与激励

| 组件 | 说明 |
|---|---|
| `AppSpinner` | 转圈的加载指示（不知道要等多久时用），默认品牌蓝，尺寸取 `AppIconSizes`；整页的加载用 `LoadingView` |
| `AppProgressRing` | 圆环进度（护眼休息的倒计时），中间放内容，值变化时平滑过渡 |
| `MasteryMeter` | 分段掌握度：每段代表一个复习间隔级别，走完最后一段就是"已掌握" |
| `MilestoneBadge` | 里程碑徽章，见第 5 节 |
| `MasteryRing` | 掌握度环：从旧值弹簧式填充到新值，中间的百分比同步滚动（`CountUp`）；`value` 为 null 表示还没有作答（空环）；`child` 可以换掉中间的内容（结果页的"3/4"、图谱节点的状态图标） |
| `SegmentedProgress` | 一组练习的分段进度：每题一格，做完变色（独立答对绿、带帮助明黄、答错红色纠正、跳过灰），格子填满时弹簧式冲进去 |
| `AppQuestionTabs` | 题号条（拍题讲题页的顶栏）：每道题一个胶囊（`QuestionTab`：题号 `label`、选中时的完整名字 `selectedLabel`、`done`、读屏文字 `semanticsLabel`）。选中的展开写完整名字（"第 3 题"，品牌浅底 + 品牌色字），其余只写题号（中性底）；讲完的带 ✓（成功色）；放不下时横向滚动，选中的自动滚到看得见；点一下 `onSelected(index)`。追加题号不移动滚动位置。**切换没有声音**（读题、浏览是安静的）；每个胶囊视觉高 40、触控 48；读屏读"第 3 题，已讲完"并标出选中；开了"减少动态效果"时展开 / 滚动不做动画 |
| `AppFeedbackBar` | 判分后从底部弹簧升起的反馈条：图标 + 标题 + 正文 + 按钮；答对成功语气、答错纠正语气 |
| `ConfettiBurst` | 彩纸：约 30 片（深色主题 15 片），带重力，1.4 s 落尽；**只用在一组做完且大体做对、或知识点真正掌握的时刻**（0 分也放彩纸是敷衍） |

### 3.6 声音与触感

页面**不直接**用播放器和 `HapticFeedback`（`design_rules_test` 检查），只通过 `context.feedback.fire(FeedbackEvent.xxx)`。`AppFeedback` 负责按设置过滤：

| 事件 | 声音 | 触感 | 在哪里触发 |
|---|---|---|---|
| `press` | `tap` | 轻 | 实心主按钮（`AppButton` 自动） |
| `tab` | `tap` | 选择 | 主导航切换（`HubDock` 自动）、枢纽页的文字页签（`HubTabs` 自动） |
| `select` | `select` | 选择 | 选项块（`AppOptionTile` 自动）、大块单选项（`ChoiceTile` 自动）、图谱节点 |
| `correct` / `wrong` | `correct` / `wrong`（更轻、更低） | 中 / 轻两下 | 判分之后 |
| `start` | `whoosh` | — | 进入一组练习 |
| `complete` / `mastery` | `complete` / `mastery` | 中 / 重 | 一组做完 / 有知识点真正掌握（通过 30 天那一级） |
| `hint` | `hint` | — | 提示出现（讲题用，待接） |

规则：默认开、音量偏轻；设置里「声音与隐私」可以关音效、选音量（标准 / 轻）、关触感；家长在家长模式里关掉音效是总开关（`appFeedbackProvider` 把学生的音效开关和家长的开关合并成 `FeedbackSettings.soundEnabled`，`AppFeedback` 本身只认合并之后的结果，触感不受影响）；**21:30 到次日 7:00 自动静音，只保留触感**（`QuietHours`，跨午夜）；同一个声音 80 ms 内不重复，刚响过更重要的声音（400 ms 内）时较轻的让路；播放失败不影响界面。音效文件在 `assets/sounds/`，全部原创合成，配方是 `tools/sounds/generate.py`（`--check` 检查大小和峰值）。

### 3.7 枢纽页组件（`design_system/hub/`）

枢纽页（坞里的五个页面）的专用组件，设计、配色、块清单见 [06-hub-style.md](06-hub-style.md)。**只用在枢纽页和壳里**；功能区继续用上面各节的组件。枢纽页整棵子树是深色主题（`HubScope` = `AppDarkScope` + 背景），所以 `AppButton`、`AppChip`、`TagChip`、`MasteryRing` 等放在里面自动取深色的值。颜色在 `tokens/hub_palette.dart`（`HubPalette`、`HubHue`），页面传 `HubHue`，不直接取色。

| 组件 | 说明 |
|---|---|
| `HubScope` | 枢纽页的外壳：深色主题 + `HubBackdrop`（靛蓝渐变、三团模糊光、点阵纹理；静态）+ 状态栏浅色图标 |
| `HubTopBar` | 顶带：左边标题或 `HubTabs`，右边状态胶囊 / 头像；高 72 + 顶部安全区 |
| `HubTabs` | 文字页签：当前页 `titleLarge` 加粗白字 + 渐变短线，其余 62% 白；触控 ≥ 48；`AppSegmented` 在枢纽页里不用 |
| `HubBlock` | 功能块：色相渐变（`HubHue`）、超椭圆圆角 28、**没有描边**、半透明光晕；整块可点（按压缩小 + 提亮）；`icon` / `title` / `subtitle` / `art` / `footer` 五个位置，按块的大小取舍（宽块插图在右、窄而高的块插图在中间、又窄又矮的块只留标题说明；说明按高度放几行），或用 `child` / `builder`（拿到块内可用的大小）自己排；`featured` 是主推块（内边距 24）；`StaggerIn` 由 `HubMosaic` 套 |
| `HubHeroBlock` | 主推块：顶行小字（AI 推荐标识）→ 标签 + 右上角的环 → 标题 → 说明（为什么）→ 小字 → 插图 → 行动；按块内高度逐项扣预算，放不下的先去插图，再去环、小字、说明；点整块有 `press` 的反馈 |
| `HubGlassCard` | 玻璃卡片：白 10% 的底、没有描边，用在不是功能块的列表行上（图谱的列表视图）；可点，选中时底色变亮（白 22%） |
| `HubBlockHeader` / `HubMasteryRing` / `HubProgressBar` | 自己排内容的块用的标题行（图标徽章 + 标题）/ 彩色块上的白色掌握度环（`MasteryRing` 的 `colors` 覆盖）/ 半透明白底的进度条 |
| `HubPill` | 胶囊：白 24% 底（图标可选），彩色块上深色字、中性块上白字；状态标签高 32，操作态高 48；`glass` 是放在背景上的白 10% 玻璃（顶带状态、年级筛选）；传了 `onTap` 就是按钮（触控补足到 48）；`selected` 选中态更亮、字加粗 |
| `HubActionPill` | **行动胶囊**：亮绿→青渐变、深色字、右边箭头，高 48；一个枢纽页最多一个；点一下有 `press` 的声音和触感 |
| `HubMosaic` | 舞台的马赛克排版：可选的主推块 + 最多 6 个小块；按窗口分级排（横屏左大右小、竖屏上大下小、compact 单列；排法是纯函数 `layoutMosaic`，右边放不下列数时主推块先让宽）；高度够时不滚动，不够才滚动（兜底） |
| `HubGrid` | 等大的块网格（章节）：行列数由 `chooseGrid` 按舞台大小选（每块长宽比接近 1.3），同样的兜底 |
| `HubInsets` | 枢纽页的留白，一处给出，取值**随窗口宽度和高度**：左右边距（compact 16 / 其余 32）、块间隙（16 / 24）、舞台上边距（顶带到第一排块）和舞台下边距（= 最后一排块到坞的距离）——窗口高度 ≥ `hubRoomyHeight`（760）是"宽松档"：上 32 / 下 32（compact 上 16 / 下 24）；更矮是"收紧档"：上 24 / 下 24（compact 上 12 / 下 16）。坞到屏幕底边同样取下边距。外边距 ≥ 块间隙 ≥ 块内边距，页面里自己排的东西（图谱的画布、筛选行）也取这里的值，不另写数字（06 第 3.1 节）。用法：`HubInsets.of(context)`，纯函数 `HubInsets.resolve(Size)` 给测试用 |
| `HubDock` | 底部的坞：五个目的地（渐变圆角方块 + 小字，数字角标），**没有底板和描边，也没有 AI 球**；选中只靠大小区分（选中的方块 100%、其余 86%，位置和字都不动，没有光圈和发光）；可以接 `HubPagerScope` 的连续位置，在手指拖动翻页时大小跟着渐变；读屏标签带选中状态；`FeedbackEvent.tab` |
| `HubPager` / `HubPagerScope` / `HubSwipeLock` | 五个枢纽页的**左右滑动翻页**（06 第 6.1 节）。`HubPager` 是路由壳的分支容器：五页同时挂载，按手指位置平移，同一时刻最多露出相邻两页；`HubPagerScope` 把连续位置（0..4）递给坞；`HubSwipeLock` 包住自己要横向拖动的区域（图谱画布、草稿纸一类），在这个区域里按下的手指不会触发翻页 |
| `HubEdgeFade` | 让子内容的某几条边往里渐隐（`left` / `top` / `right` / `bottom`，渐隐宽度 `extent` 默认 32），提示"这个方向还有内容，可以继续拖"。用遮罩（`BlendMode.dstIn`），玻璃、渐变背景上都能用；结构固定（四条边都不渐隐时也包着全不透明的遮罩），所以边在拖动中亮起、熄灭不会重建里面的画布（`InteractiveViewer` 的手势不断）。图谱的局部细则图装不下时用 |
| `AssetSlot` / `ArtSlots` | 插图位：素材没到位时是透明浅占位块（白 8% 底、白 24% 细线、素材名），`ArtSlots` 里 `ready` 的素材显示 `assets/art/<名字>.png`；读屏跳过 |

## 4. 页面搭建规则

- **一屏一个主按钮**。如果有两个都很重要的动作，一个用 `primary`，另一个用 `secondary`
- 按钮位置：全屏流程的页面，操作放在底部 `AppActionBar`，右侧为前进；返回和关闭在左上角，都是 `AppIconButton`
- 图标：全部用 `AppIcons`（线性图标，见 8.4）；状态靠颜色加勾选标记表达，不靠"实心 / 线性"切换
- 并排的两个按钮，在窄窗或字号放大后放不下时改成上下排（否则标签会被挤成两行）
- 窄窗下讲题页的题目卡默认折叠成一行，给对话区腾地方
- 五种页面状态（加载、空、错误、离线、内容被拦截）按 02 第 7 节，使用统一的状态组件
- 所有可点元素至少 48 × 48 dp，相邻间距至少 8 dp；不靠颜色区分状态

## 5. 激励设计

### 5.1 原则

激励要回答一个问题：**让学生感到"我真的会了"**。因此：

| 允许 | 不允许 |
|---|---|
| 掌握度可视化（分段进度、已掌握占比） | 积分、经验值、等级 |
| 真实成就后的里程碑时刻（讲完一道题、复习完一轮、一道题掌握） | 排行榜、好友对比（产品红线：避免攀比和焦虑） |
| 具体的、针对过程的鼓励语（"一个提示都没用，全靠自己想出来的"） | 泛泛的夸奖（"你真棒""你真聪明"）、连续打卡和断签惩罚 |
| 一次性的入场动画，克制的音量 | 撒花、老虎机式奖励、循环闪烁、抽奖、限时奖励 |
| 数据一律来自真实学习记录 | 编造进度、假的"再学一点就升级" |

### 5.2 里程碑时刻

`MilestoneBadge`：一个圆形徽章（语气底色 + 图标），入场时缩放并淡入（`celebrate`，600 ms），外圈扩散一次后消失。**不循环、不发声、不撒花**；开启"减少动态效果"时直接静止显示。

只在下面几个地方出现：

| 时刻 | 位置 | 配套 |
|---|---|---|
| 一道题讲完 | 讲题结束卡 | 根据结果给一句具体的鼓励（见下） |
| 一轮复习完成 | 复习完成页 | 本轮升级几道、已掌握几道、明天几道 |
| 完成首次引导 | 引导最后一页 | — |

**讲题结束的鼓励语**（原则：具体、鼓励过程、给出下一步、不评判）：

| 结果 | 文案方向 |
|---|---|
| 没用任何提示就做出来了 | 强调"全靠自己想出来" |
| 只用了 L1 / L2 提示，独立完成 | 强调"关键的步骤是你自己走完的" |
| 用到 L3 / L4 才做出来 | 承认题有难度，肯定"能把解法讲通就是收获"，给出下一步："过几天再来试试" |
| 没有解出 | 不评判："先到这里也没关系"，给出下一步："过几天再来试试" |

鼓励语里不夸"聪明""真棒"，也不出现"错了""失败"（`session_encouragement_test` 检查）。"已加入错题本和复习计划"由旁边的标签表达，鼓励语本身不断言这件事（会话是否入本由 `MistakeRules` 决定）。

### 5.3 掌握度

- 错题详情显示 `MasteryMeter`（6 段，对应 1 / 2 / 4 / 7 / 15 / 30 天），已掌握时整条变绿
- 复习页显示"已掌握 / 全部错题"的占比条，回应北极星指标"真正掌握的知识点数"
- 首页"本周进步"用统计块展示，"本周新掌握"用 `success` 语气突出
- "标记已掌握"后弹出提示条并可撤销；复习自评"做对了"时，进度条平滑向前填充

### 5.4 提示音

见第 3.6 节和 [05 第 7 节](05-experience-design.md)：默认开启但很轻，可关闭，21:30 到 7:00 自动静音（只留触感）。里程碑徽章入场时配 `mastery` 的一声，一组做完配 `complete`。

## 6. 扩展设计系统

- **新增颜色**：先想清楚它属于哪个语气；确实需要新语气时，在 `AppColors` 里同时加浅色和深色，并让 `color_contrast_test` 覆盖
- **新增组件**：放进 `design_system/widgets/`，从 `design_system.dart` 导出；只用令牌；写组件测试；在本文件第 3 节登记。底层用 forui 或自己画都行，但页面只看得到 `AppXxx`
- **新增图标**：在 `tokens/icons.dart` 加一行，名字取用途、不取图形（见 8.4）
- **页面里发现需要一次性的特殊值**：先想是不是该补一个令牌，而不是在页面里写数字
- 令牌数值变了，同步改本文件对应表格

## 7. 自动检查

`test/design_system/` 下：

| 测试 | 检查什么 |
|---|---|
| `design_rules_test.dart` | 页面代码不引入 Material / Cupertino / forui（只有 `app/app.dart` 例外）、没有原生按钮和弹窗、没有原始颜色 / 曲线 / 字号 / 圆角 / 间距数字、不直接用播放器和触感（只有 `shared/feedback/audioplayers_sound_player.dart` 例外）；页面和设计系统里的圆角面一律是超椭圆（没有 `ClipRRect`、`RoundedRectangleBorder`、`BoxDecoration` 配 `borderRadius`；只有 `forui/` 目录和 `tokens/shapes.dart` 例外） |
| `color_contrast_test.dart` | 每一组语气配色在浅色和深色下都满足对比度要求；三种笔迹颜色在最不利的底下（半透明的纸 `scratchPaper` 盖在最暗 / 最亮的内容上）仍 ≥ 3:1 |
| `tokens_test.dart` | 间距在 4 dp 格上、圆角递增、时长在 02 规定范围、触控尺寸达标、字号表、页面过渡 |
| `forui_theme_test.dart` | forui 主题是令牌的忠实翻译：颜色、字号、圆角、尺寸档、按压反馈；浅色 / 深色切换、`AppDarkScope`、提示条宿主在导航器之上 |
| `app_button_test.dart`、`app_dialog_test.dart`、`components_test.dart`、`milestone_test.dart`、`layout_components_test.dart`、`app_floating_panel_test.dart` | 组件渲染结果：尺寸、颜色、圆角、禁用、加载、返回值、按压缩放、减少动态效果、语气配色、激励组件、页面骨架与导航；悬浮面板的半透明底、边框、裁切；`AppFab.quiet` 的浅底、尺寸、不出声 |
| `motion_test.dart` | 弹簧的曲线端点、回弹幅度和稳定时间；`PressDepth` 的下沉、回弹、禁用、撑满宽度、减少动态效果；`Shake`、`CountUp`、入场、彩纸 |
| `practice_widgets_test.dart` | 选项块（可点、判分后锁住、图标不只靠颜色、读屏、抖和弹）、反馈条、分段进度条、掌握度环 |
| `feedback_test.dart` | 安静时段（含跨午夜）、事件到声音和触感的对应、设置过滤、80 ms 去重、优先级、播放失败；音效文件的大小、格式、峰值 |
| `hub_test.dart`、`hub_palette_test.dart` | 枢纽页组件：马赛克在各窗口分级下的排法、不滚动与兜底、坞的选中 / 角标 / 读屏、块的按压和点击、行动胶囊、占位块与素材清单；每个色相的白字对比度 |
| `design_harness.dart` | 测试共用外壳（`designApp` / `pumpDesign`，和真 App 一样带 forui 主题）和读渲染结果的小工具；forui 升级后内部层次变了，只改这里 |
| `../app_text_scale_test.dart` | "特大"字号下，5 种窗口尺寸里路由表的每个页面都不溢出（自动遍历，新页面无需登记） |

## 8. 底层：forui

设计系统的组件建在 [forui](https://forui.dev) 之上；Material 3 只保留一个角色：`ThemeData` 是令牌的来源（`ColorScheme`、`TextTheme`、`AppColors`）。选 forui 的原因：它有触控尺寸档，也有导航、列表、面板、提示条这些骨架组件；Material 3 的按钮、弹窗、输入框要靠大量主题覆盖才能做成我们的样子，而且 Flutter 3.47 起 Material 已经拆成独立的包，不再随框架走。

### 8.1 用法边界

- forui、`material_ui`、`cupertino_ui` **只在 `lib/design_system/` 里引入**（`app/app.dart` 要创建 `MaterialApp`，是唯一例外）。页面只引入 `package:flutter/widgets.dart` 和 `design_system.dart`，用 `AppXxx` 组件（`design_rules_test.dart` 检查）
- 页面需要的东西设计系统里没有：先在 `design_system/widgets/` 加一个 `AppXxx`（里面用 forui 或自己画），写测试，在第 3 节登记。这样升级 forui 时只改设计系统，页面不用动
- forui 的版本**锁定**精确版本（`pubspec.yaml` 里不写 `^`）：它在 1.0 之前几乎每个小版本都有破坏性改动，最低 Flutter 版本也随版本走

### 8.2 令牌怎么变成 forui 主题

令牌仍然是唯一来源，forui 主题只是翻译（`design_system/forui/`）：

```
tokens/ + AppColors + AppTheme（Material ThemeData）
        └─ AppForuiTheme.of(themeData) → FThemeData        forui_theme.dart、forui_overlays.dart
                └─ AppDesignScope（放在 MaterialApp.builder 里，导航器之上）
                        ├─ FTheme：整棵树取到 forui 主题，Material 主题换了（浅色 ↔ 深色）它跟着换
                        └─ FToaster：提示条宿主，不属于任何页面，页面跳转不会让提示条消失
```

| forui 的 | 取自 |
|---|---|
| `FColors`（背景、前景、主色、边框、遮罩……） | `ColorScheme` + `AppColors`：`destructive` / `error` 是 `ColorScheme.error`，`border` 是 `outlineVariant`，`barrier` 是 `AppColors.scrim` |
| `FTypography`（xs … xl8） | `AppFontSizes`（xs 14 / sm 16 / md 18 / xl 22 …） |
| 圆角、线宽 | `AppRadii`、`AppSizes.borderThin`（forui 自己画的菜单、提示气泡仍是普通圆角，见 2.3） |
| 尺寸档（输入框 56 / 48 / 40、列表行 48 / 56） | `AppSizes` |
| 按压反馈（100 ms，缩到 98%） | `AppMotion.instant` |
| 弹窗、面板、提示条、进度条、输入框、分隔线 | `forui/forui_overlays.dart` |

深色专属界面（拍题、框题）用 `AppDarkScope` 包起来：Material 主题和 forui 主题要一起换成深色，不能只写 `Theme(data: AppTheme.dark())`。

### 8.3 已知的坑（forui 0.27）

这些都有测试守着，升级时留意它们有没有变：

- `FTappable` 的默认样式取自 `FThemeData.tappableStyle`，不是 `FStyle.tappableStyle`，两处都要设（否则按压缩放是 forui 默认的 97%，大块元素还会少缩）
- `FDivider` 默认上下 / 左右各留 16 的外边距，颜色用 `secondary`：主题里重新配（`AppForuiOverlays.dividers`）
- `FItem` 的内容布局不接受"最小高度"约束（会触发布局断言），所以 `AppListTile` 自己画，只借用 `FTappable`
- 提示条里的内容拿到的高度约束是松的上限：根部要 `IntrinsicHeight`；提示条条目被移除后里面的状态已经释放，不能再碰，所以按宿主记"当前这一条"，消失时清掉
- 按压缩放、动画开关读平台的无障碍设置，不读 `MediaQuery.disableAnimations`；测试里用 `tester.platformDispatcher.accessibilityFeaturesTestValue`
- `FThemeData` 没有 `copyWith`：样式要在构造时传进去
- 描边画在内容下面会被满铺的内容盖住：卡片、分段控件的描边画在前景，卡片内容再按圆角裁切

### 8.4 图标

`AppIcons`（`tokens/icons.dart`）是语义图标目录，图形统一来自官方 Central 圆角线性图标。页面用 `AppIcons.mistakes`、`AppIcons.check`，不写 `Icons.xxx`，也不直接写 Lucide 的名字。新增图标在 `icons.dart` 里加一行，**名字取用途、不取图形**（`mistakes`，不是 `bookOpen`），以后换图标只改这一处。功能区、色块及 forui 控件使用同一套 Central 图标，底部导航保留指定 PNG。选中和完成继续靠颜色和勾选标记表达。

### 8.5 升级清单

升级 Flutter 或 forui 之前：

1. 读 forui 的 CHANGELOG：从当前版本到目标版本逐条看破坏性改动，确认它要求的最低 Flutter 版本
2. 改 `pubspec.yaml`（forui 仍然锁定精确版本）→ `flutter pub get`；`dart run build_runner build`（生成器要和 Dart 版本匹配）
3. 先修 `lib/design_system/` 里的编译错误——页面不应该需要改；需要改页面，说明有 forui 的东西漏到了页面里
4. `make check`：`forui_theme_test` 查令牌到主题的翻译，组件测试查渲染结果（尺寸、颜色、圆角、按压、减少动态效果），`app_text_scale_test` 在 5 种窗口尺寸下把每个页面走一遍
5. 把首页、设置、错题本、讲题等页面渲染成图，浅色 / 深色 × 窄窗 / 横屏各看一遍（widget 测试里画 `RepaintBoundary`，字体要先加载）
6. 安卓、iOS 各打一次包，在真机上看界面大小、触控、手写
7. 看 `flutter build ios` 输出的警告：iOS 插件分 Swift Package Manager 和 CocoaPods 两种，现在 App 里的插件（含自己的 `native_ink`）全是 Swift Package，工程里没有 Podfile。出现 "do not support Swift Package Manager" 说明新加的插件只支持 CocoaPods，Flutter 说以后会变成错误，优先换插件

### 2026-10-13 公共颜色映射补齐

设置的开关、音量选择、错题本筛选、手写工具、输入框焦点、通用卡片选择、学习进度均通过 primary 或 AppTone 取主题蓝，不再使用旧深蓝或算法派生的紫色 secondary。图表和长正文的 onContainer 保留可读深色，纸张笔迹与相机边线使用自己的语义变量。选项白字及浅蓝状态描边按用户明确要求记录为对比度例外；正常正文、状态说明和笔迹可读性检查保留。

讲题 WebView 的互动外壳由 `AppWebTheme.apply` 把 AppTheme / AppColors 映射为浅色和深色 CSS 变量，HTML 不再重复写色值，避免后续颜色迁移漏掉网页内容。

**枢纽图标与胶囊更新（2026-10-13）**：色块内图标现统一经 `AppIcons` 取 Central；`HubBlockScope` 按实际彩色 / 中性底提供胶囊前景。`HubPill` 的操作态（onTap 或 action）与 `HubActionPill` 统一 48 dp、12 dp 横向内边距、labelLarge 字号与 20 dp 图标；状态标签仍为 32 dp。胶囊使用白色半透明底，彩色块使用深色前景。

**2026-10-13 图谱样式恢复**：`HubPillAppearance.graphFilter` 保留图谱原有的 32 dp 视觉高度、细线图标、labelMedium 和未选中黑 24% 底（`HubPalette.graphChipFill`）；触控仍为 48 dp，选中与按压反馈沿用原有状态。只用于图谱筛选和状态，其他枢纽页的标准操作胶囊不变。

### 2026-10-14 操作胶囊与 Central 图标统一

色块操作胶囊和主行动胶囊共用 48 dp 最小高度、112 dp 最小宽度（随字号缩放）、16 dp 水平内边距、labelLarge 粗体文字、20 dp 图标及 8 dp 图文间距。宽度可随长文案增长或受父布局约束收缩；状态标签保持 32 dp，顶部年级与教材筛选保持原有紧凑宽度，图谱筛选保留已恢复的紧凑外观。块本身可点的种类入口“精选”与禁用的“换一组”也按操作规格展示。

应用语义图标统一来自官方 Central，当前功能页使用 `round-outlined-radius-3-stroke-2`，主页面色块功能图标使用同库 `round-filled-radius-3-stroke-2`；导入脚本校验授权，只导入用到的图标，生成专用字体和 AppIcons 常量，保持现有 Icon 组件、语义标签及交互。去掉 Lucide 常量与 Material 实心映射；forui 控件的内置图标也经主题映射为 Central。底部导航按用户明确要求保留现有 PNG。密钥只来自本机配置或环境，不进入源码、资产、日志。

**本次验证**：官方授权校验通过，94 个语义名称映射到 89 个官方字形；校验字体覆盖、轮廓和 24px 网格对齐，已核对图标总览及首页、练习、错题本、我的整页截图。全 App 回归验证导航 PNG、统一操作规格与实际图标字体；`make check` 静态分析零问题、1,368 项测试全部通过。

### 2026-10-14 Central 填充与圆角调整

主页面色块标题、摘要行和操作胶囊中的功能图标使用 Central 官方 `round-filled-radius-3-stroke-2`；箭头等方向控件与功能页采用 `round-outlined-radius-3-stroke-2`，线宽由 1.5 增至 2，圆角由 2 增至 3。两种外观均属于 Central，通过同一字体与语义目录管理，不引入 Lucide 或 Material 图标。底部导航 PNG、按钮尺寸、色彩、布局与业务交互保持。导入脚本分别校验官方授权和分发包校验值，保留各字形来源。

**填充与线宽调整验证**：官方两个变体的授权、分发校验均通过；字体覆盖 89 个线性与 41 个填充字形，轮廓及网格对齐通过校验。首页渲染和真实功能入口核对通过，`make check` 静态分析零问题、1,368 项测试全部通过；iPad Release 编译通过。

### 2026-10-14 色块操作前景色

色块内操作胶囊默认白色文字和白色图标；信息标签不混作操作。用户确认“继续”为例外，讲题继续与练习继续显式保留旧前景色和原有浅底样式。其他主行动在彩色块上使用白色半透明底，避免白字落在白底；标准尺寸、回调、图谱紧凑筛选和底部导航不变。按钮、菜单、图谱节点和下拉箭头均使用 AppIcons 的 Central 字形；控件内置图标由 FThemeData.icons 统一映射。

**按钮前景验证**：首页、练习截图核对通过；讲题继续和练习继续保留原色；菜单展开、图谱和其他页面的实际 Icon 字体均为 Central。相关 92 项测试通过，`make check` 静态分析零问题、1,368 项测试全部通过，iPad Release 编译通过。

**2026-10-14 带练常驻标识**：`AppTutorAttribution` 使用专用 `AppFontSizes.tutorAttribution`（12）和 1 倍行高、黑色 25% 的 `AppTutorColors.attribution`。按用户指定作为次要说明的配色与字号例外，其他正文、徽标与功能文字不改变。`TutorFooter` 在输入 / 完成卡下方只显示一个常驻标识。发送 / 暂停使用同一个 `AppTutorComposerButton` 槽位与 Central 官方图标。


### 2026-10-15 可调整高度的学习作答面板

`AppTutorResponseDock`：接近窗口全宽、四边留白、覆盖主页面的非模态浮块。使用已有 tutorSheet 连续圆角、白色表面与轻光晕；顶部把手有至少 48dp 触控区域和读屏增减高度动作。默认内容撑高且不超过可用高度 40%，学生可拖高至 70%；点按把手收起/展开，拖动只在把手响应，长选项内部滚动。入场/离场使用 AppMotion，减少动态效果时无位移动画；高度变化不影响答题逻辑。


### 2026-10-15 作答浮块修正

AppFloatingPanel 可用 backgroundColor 覆盖纸面；圈选答疑使用不透明 surface 保证正文可读性，草稿纸默认仍为半透明 scratchPaper。

圈选问 AI（2026-10-22）：浮层沿用 AppFloatingPanel 的纸面、细边界与轻投影。选区旁 AiStatusLine 胶囊通过 AppMotion.slow（400ms）与 AppSprings.gentle 轻微回弹变形为面板，几何回弹不提前触发完成；正文保持最终尺寸布局，400ms 进入完成前不接收点击；标题栏移除装饰横杠，仍可独立拖动；面板默认高度 720dp，并按安全区与键盘缩减。识别题目进入 DialogueView.header，与讲解共享滚动区；状态收住沿用同一个输入框，布局变化不触发自动追底。等待时选区多边形内绘制淡扫光，图片与笔迹数据不变；减少动态效果时直接切换且无扫光。尺寸通过 AppSizes.circle* 令牌配置。

AppTutorResponseDock 在窗口根 Stack 上悬浮，四周 AppSpacing.l 留白，AppShapes.panel 四角连续圆角；沿用白底、轻投影与现有光晕。只做从底部滑动/淡入退出，不再用 SizeTransition 改变主工作区高度。最大高度按可用窗口比例限制，不以缩小原页面获得空间。安全区和键盘处理沿用，拖动与长选项滚动互不干扰。

AI 会话历史（2026-10-22）：我的页增加一行统一入口；功能区复用 AppScaffold / AppListTile / DialogueView / MathText，详情默认只读，不挂载教学控制器。仅显式继续按钮启动教学，删除使用 showAppConfirm；消息与圈选材料共享滚动区域。


### 会话列表（2026-10-22）

宽窗口会话栏使用 `AppSizes.conversationSidebarWidth`（280 dp），窄窗口先列表再聊天。聊天复用 DialogueView / TutorInputBar，后者支持外部 textController，由会话容器保留各会话草稿。打开记录即可输入，没有继续按钮。

### 2026-10-22 图谱光核节点

`HubGraphOrb` 渲染星图式六边形光核、薄轮廓与有限径向外晕；状态传 `HubHue`，未学用中性灰；图例使用 `HubGraphLegendItem` 共享相同色相。选中加亮双六边形但保留状态色，选中、取消及状态色变化通过 `AppMotion.slow`（400ms）过渡，尊重减少动态效果。无持续动画、无离屏模糊；外晕只表示焦点，不表示能力。可选数值弧只表达真实章级掌握度，细则不画数值弧。图标与文字共同表达状态，名称下置、最多两行，触控目标至少48dp。此几何轮廓为用户指定数据节点样式，不用于枢纽卡片。


### 2026-10-22 维护清理

旋转页片组件、切换分支、兼容别名、测试及文档完整保留。移除无产品调用的旧首页主操作卡、旧连续进度条与其独占尺寸、测试；现用枢纽组件与分段掌握度保留。

# A. 原始材料清单和调研笔记

课中授课与互动大屏（下称"大屏端"）第一阶段的证据底稿。B～H 里每条结论后面的括号编号都指向本页。

## 0. 怎么读

- **取用日期**：除特别注明，都是 2026-11-11 用 curl 直接取的原文（本会话的网页搜索不可用，检索用的是搜狗结果页，只当线索）。原文快照没有放进仓库。
- **证据等级**：
  - **原文**：官方文档、法规原文、源码、LICENSE、应用商店的原始评价，本人逐段读过
  - **转录**：标准条文是从第三方转录站点读的，数字要对正式文本再确认
  - **官方宣称**：厂商官网的营销描述，没有实测
  - **未取到**：需要账号、付费、真机或真人，写进 [A2-field-kit.md](A2-field-kit.md)
- **引用方式**：`（P1）`、`（K1-答题）`、`（L2 第 36 条）`。"推断"表示是我从证据推出来的，不是原文写的。

## 1. 原始材料清单

### R 本仓库（原文）

| 编号 | 位置 | 用到的内容 |
|---|---|---|
| R1 | `CLAUDE.md` | 分层规则；不直接给答案、答案在作答之后下发（规则 9）；设计系统只在 `design_system/` 里引入底层库（规则 11）；学情与练习的唯一入口 `LearningService.record` / `startKpPractice`（规则 12）；不做积分、排行 |
| R2 | `docs/tech/ai-protocol.md` | §1 通用约定（HTTPS + SSE、设备令牌、`eventId` 幂等）；§3 题目对象（`options` 小写字母、`stem` 不含选项、`figures`）；§4.11 练习接口（题目响应不含答案，`check` 之后才给）；「设备档案学习作用域」（2026-10-17 起**学情只在设备上**）；「2026-10-30 可信结果」（`answerStatus`：verified / unverified / conflict / reference） |
| R3 | `docs/tech/architecture.md` | 依赖方向 `app → features → shared → design_system/core`；sembast 本地存储；§8 原生手写；末节「学习活动与证据存储」（稳定活动 ID 幂等、24 小时窗口只抑制证据） |
| R4 | `apps/pad/lib/features/learning/domain/learning_service.dart` | `record()`：同一记录 ID 第二次直接返回；同一道题 24 小时内只计一次证据；`activityOnly` 只存活动不改掌握度；串行写入 |
| R5 | `apps/pad/lib/features/learning/domain/practice_record.dart` | `PracticeSource` 只有 recommend / challenge / chapter / diagnostic / tutor / review，**没有课堂** |
| R6 | `apps/pad/lib/features/practice/presentation/practice_flow_controller.dart` `submit()` | 答错先进错题本（同题不重复），再 `record(PracticeRecord(id: 'practice:<组>:<题序>', …))` |
| R7 | `services/ai-gateway/src/aigateway/practice/judge.py` | 网关判分：选择题比字母；数值按等价；式子用 SymPy 判等价 |
| R8 | `apps/pad/lib/features/practice/data/mock/mock_practice_repository.dart` `check()` | 客户端模拟判分只比选项字母和数值（`_sameNumber`），**没有式子等价** |
| R9 | `docs/tech/native-ink.md` | 原生低延迟手写：安卓 Jetpack Ink 前缓冲（安卓 10+ 目标 < 25 ms）、iPad PencilKit（< 20 ms）、Flutter 版 < 50 ms；笔迹数据都在 Dart 的 `InkController`；Flutter 截图拿不到原生视图；240 fps 录像测延迟 |
| R10 | `docs/product/02-pad-experience.md` §3.3 | 安卓把 1 dp 调到约 1/132 英寸；只缩小（系数 0.8～1.0）；ppi 不在 100～600 时不处理 |
| R11 | `docs/tech/question-bank.md` | 题库 2,925 题；细分知识点标签（`core` 1 个 + `uses` 0～2 个）；210 道题库 `kp` 标错；约 5% 的 `core` 选得勉强；1,022 题的标准答案没被解析印证；学情和推题还按 31 个章级知识点 |
| R12 | `apps/pad/assets/data/skill_graph.json`、`textbooks/pep-2024.json` | 285 个细分知识点，来源写明"AI 整理……未经教研逐条审核"；人教版 2024 教材目录 `verified: false` |
| R13 | `docs/tech/deployment.md` | 网关只跑一个进程，会话和限流在内存里；每台设备一个令牌；推荐香港 / 新加坡服务器 |
| R14 | `docs/product/01-overview.md` | 老师"不在 M1 范围"；不做排行和社交；合规清单（备案、AI 标识、未成年人） |
| R15 | `services/ai-gateway/tests/practice/mastery_contract.json` | 两端共用一份由网关生成的数值用例，改一边两边测试一起失败 |
| R16 | `docs/reviews/2026-11-05-agent-harness-official/README.md`、`checkpoint-verification.md` | AI 备课写的中间步骤答案键，人工验算 115 个里 3 个明显错、约 5 个有歧义——AI 出的题不能直接拿来判分 |

### P 平台与协议（原文）

| 编号 | 材料 | 要点 |
|---|---|---|
| P1 | Android Developers「Media projection」<https://developer.android.com/media/grow/media-projection> | **每次投影会话前都要用户同意**，一个 token 只能用一次；Android 14 起默认可以只分享单个 App；目标 Android 14 要声明 `mediaProjection` 前台服务类型；**Android 15 QPR1 起状态栏有醒目的投影标志，锁屏自动停止** |
| P2 | Android 14 行为变更 <https://developer.android.com/about/versions/14/behavior-changes-14> | 重复使用同一个 Intent 或同一个 MediaProjection 实例创建虚拟显示，抛 `SecurityException` |
| P3 | Android「Lock task mode」<https://developer.android.com/work/dpc/dedicated-devices/lock-task-mode> | 只有被 DPC（设备管理应用）加入白名单的 App 才能进锁定任务模式；没在白名单里调用 `startLockTask()` 只是"屏幕固定"，**用户随时能退出** |
| P4 | Android「Advanced stylus features」<https://developer.android.com/develop/ui/views/touch-and-input/stylus-input/advanced-stylus-features> | 手掌误触：系统发 `ACTION_CANCEL`；Android 13 起抬起时带 `FLAG_CANCELED`，App 要撤销这一笔并重画（大屏不做安卓后只作参考） |
| P5 | Apple「ReplayKit」「RPSystemBroadcastPickerView」「RPBroadcastSampleHandler」<https://developer.apple.com/documentation/replaykit> | 录屏直播要做广播上传扩展；入口是系统广播按钮，用户点了才弹出选择器 |
| P6 | Apple `requestGuidedAccessSession(enabled:completionHandler:)` | 程序进入"单 App 模式"**只支持 MDM 监管的设备**，且 App 要被 MDM 允许 |
| P7 | Apple「Automatic Assessment Configuration」「AEAssessmentSession」 | iOS 13.4+；要申请 `automatic-assessment-configuration` 权限；考试期间**禁止录屏和截屏**、只允许本 App 联网、关 Siri、清剪贴板；全系统同时只能有一个会话；文档没有要求 MDM（与 P6 对照） |
| P8 | Apple TN3179「Understanding local network privacy」 | App 第一次访问局域网时系统弹窗，用户可拒绝；要写 `NSLocalNetworkUsageDescription`，用 Bonjour 要列 `NSBonjourServices`，发组播要另申请权限；弹窗出现时操作可能先被拒，要能等待或重试 |
| P9 | Apple「Classroom User Guide」<https://support.apple.com/guide/classroom/>（View and lock student screens / Configure AirPlay and screen view / Infrastructure and device requirements / Join and remove classes） | 看学生屏幕取决于设备管理的配置，受管班级可以不提示学生；锁屏只限"附近的班级"，离开蓝牙范围或 20 秒没连接自动解锁；**基础设施强制要求：开放 3284/3285 端口、蓝牙、Wi-Fi 允许设备之间直连、关闭私有 MAC**；学生手动加入时可选"允许 / 始终允许 / 拒绝" |
| P10 | Microsoft「Screen capture」（Windows.Graphics.Capture）<https://learn.microsoft.com/en-us/windows/apps/develop/media-authoring-processing/screen-capture> | 用系统选择器让用户选屏幕或窗口；捕获期间系统画**黄色边框** |
| P11 | RFC 6762（mDNS） | `.local` 是链路本地的；查询发往 224.0.0.251:5353；**不经路由器转发** |
| P12 | RFC 6763（DNS-SD） | 服务实例 = SRV + TXT；TXT 实际宜控制在几百字节 |
| P13 | RFC 6455（WebSocket） | 双向长连接，课堂事件通道的底层 |
| P14 | pub.dev `flutter_webrtc` 1.6.3（2026-10-26）+ GitHub `ios/flutter_webrtc/Package.swift` | 平台：android、ios、macos、windows、linux；Dart SDK ≥ 3.3；仓库主干有 Swift Package（发版包里有没有，`flutter pub get` 时再确认） |
| P15 | pub.dev `livekit_client` 2.13.2 + GitHub `ios/livekit_client/Package.swift` | 平台含 windows、android、ios；要求 Dart ≥ 3.10、Flutter ≥ 3.38；依赖 flutter_webrtc 1.6.3 |
| P16 | LiveKit 服务端 LICENSE | Apache-2.0 |
| P17 | mediasoup LICENSE | ISC |
| P18 | electron/electron `README.md` | **每个版本只提供 macOS、Windows（10 及以上）、Linux 的包**，没有安卓 |
| P19 | Electron「desktopCapturer」<https://www.electronjs.org/docs/latest/api/desktop-capturer> | 主进程里列出屏幕和窗口来源，配合 `getUserMedia` 捕获画面（截屏题、外部内容推送用） |
| P20 | Electron「BrowserWindow」<https://www.electronjs.org/docs/latest/api/browser-window> | `setAlwaysOnTop` 可设置置顶层级（如 `screen-saver`）；支持透明窗口 |
| P21 | Electron「safeStorage」<https://www.electronjs.org/docs/latest/api/safe-storage> | Windows 上用 DPAPI 生成密钥：防得住同机的其他用户，防不住同一用户下的其他程序；同步接口已弃用、Electron 46 移除，要用异步接口 |
| P22 | Electron「Security」清单 <https://www.electronjs.org/docs/latest/tutorial/security> | 渲染进程不开 Node 集成、开上下文隔离、开进程沙箱、设内容安全策略、校验 IPC 消息的发送方等 |
| P23 | tauri-apps/tauri `README.md` | 界面跑在系统 WebView 里（Windows 用 WebView2，安卓用系统 WebView）；Windows 10 及以上、安卓 8 及以上 |
| P24 | Microsoft「Distribute your app and the WebView2 Runtime」 | Evergreen 版 WebView2 运行时随 Windows 11 自带；绝大多数 Windows 10 已装，少数没有 |
| P25 | Flutter「Supported deployment platforms」；本机 Flutter 3.47.5 源码 | Windows 只支持 10、11，8 及以前不支持；引擎 `shell/platform/windows/flutter_window.cc` 处理 `WM_POINTER`，笔有压感和按键、支持多点触控（第 613～635 行）；多窗口接口在 `packages/flutter/lib/src/widgets/_window*.dart`，文件名以下划线开头，还没有公开 |

### C 画布候选（源码与 LICENSE，原文）

| 编号 | 材料 | 要点 |
|---|---|---|
| C1 | excalidraw/excalidraw `LICENSE`、`packages/excalidraw/components/App.tsx` | MIT；两个及以上指针按下时当作视图手势（平移缩放），不是多人同时画 |
| C2 | tldraw/tldraw `LICENSE.md` | **不得用于生产环境**（除非买商业许可或在试用期）；带许可证密钥校验和水印；"可能收集并发送使用数据"用于许可证合规 |
| C3 | OpenBoard-org/OpenBoard `LICENSE`、`README.md` | GPL-3.0；官方维护平台只有 Windows 10+、macOS 12+、Debian 12，**没有安卓** |
| C4 | xournalpp/xournalpp `LICENSE`、`README.md` | GPL-2.0；Linux / Windows / macOS；LaTeX 要另装 LaTeX |
| C5 | steveruizok/perfect-freehand `LICENSE`；pub.dev `perfect_freehand` 2.5.2+1（2026-01-26）及其 `LICENSE` | 都是 MIT；Dart 版要求 SDK ≥ 3.1.3，纯 Dart |
| C6 | saber-notes/saber `LICENSE.md` | GPL-3.0（Flutter 写的手写笔记 App） |
| C7 | yjs / automerge / y-crdt `LICENSE` | 都是 MIT；Yjs 是 JS，Automerge、y-crdt 的核心是 Rust，Dart 只能经 FFI 或 WebView 接入（推断：没有逐个核实现成的 Dart 绑定） |

### K 竞品（原文 / 官方宣称）

| 编号 | 材料 | 要点 |
|---|---|---|
| K1 | 希沃易课堂帮助中心 <https://help.seewo.com/easiclass>（文章 ID 见括号） | 付费，学校采购，管理员开教师 / 学生账号（如何开通 x95IA6v4nB）；老师在一体机上用 PC 端（PC端登录 PU4v0GRirc）；**授课时默认锁住全班平板**（班级管理 kNkRGZo6Xv）；**答题 = 自动截取当前大屏页面下发**，老师设题数和时长，一体机上实时看进度、正确率、每个人（aRGhsJVdzw）；课件推送要希沃白板保持授课状态（SP9AetoKB7）；截屏推送、教师传屏、学生投屏、拍照上传、抢答 / 抽选、主观评价 1～10 分、收集数据（6clcsDCQdA、XfjPlNTTkt、eescAC926A、JPr7ecz37p、Bff12MfUj4、vqrnmmQ3mv、UieYC0trgJ）；学情评价看正确率、用时、活跃度（GZdW7x5jDO）；作业报告有"分层巩固"三套难度卷（0XKOTxlC7i）；**平板显示不在线：电脑和平板要同一网段，防火墙会挡**（GI0f6OACLN）；**带宽每个学生终端约 1 Mbps**（8O4FFEaIo7）；**离线模式：老师端显示连接码，学生输入姓名和连接码**（BED8ZCqnaj）；登录有效期默认 14 天（i7lqyvptqJ）；第三方平板要刷机装易课堂（Bw72uTMJhO） |
| K2 | 希沃白板 5 帮助中心 <https://help.seewo.com/easinote> | 几何工具（平面 / 立体、辅助线、角度，m9Ur2VZPx9、78JKGgM4xB）；数学画板按学段配置（qouiaqU3VT）；板中板（fj422DSiit）；授课笔迹只能存成图片（jmfyEriCel）；在教室一体机上授课（f2jxdD3qNX）；**Windows 版内嵌 Chromium（CefSharp，组件目录有 `WpfCefCore`、`WinFormCefCore`，jTOuFg63mV）**，5.2.2.4330 之前依赖 .NET Framework 4.8（CrSFD7Ns8x）；**安装要求 Windows 10 及以上**，另有一个只给 Windows 7 的旧版本（i1wTu6GeoJ）；2025-10 还在教学校从 Windows 7 升级到 11（Pa94kIbyJA） |
| K3 | App Store 中国区「希沃白板」id1433177930 的评价 RSS（最近 250 条，2025-03-07～2026-11-08） | 评分 1★69 / 2★32 / 3★52 / 4★50 / 5★47；"闪退" 53 条，其中 51 条集中在 2026-01-25～27（v2.1.52 发版后）；连接 / 投屏 / 网络 13 条（如 14586791673 局域网投屏连不上、13632645649 一体机投屏时好时坏、13453458699 投屏黑边影响授课）；登录 / 扫码 18 条（如 13658003485 每个老师上课都要扫码登录、13119913803 老是登录过期）；书写断触、误触（13404373456、13399569878） |
| K4 | App Store「畅言授课助手教师端」id1643659373（10 条，8 条 1★）、「畅言晓学教师」id1426162637（5 条） | 10091451518：要先打开"超脑"、连同一 Wi-Fi 才投屏成功；13488427186：太难用；5710497971：经常崩溃，希望能在学生上传的照片上直接批改 |
| K5 | App Store「鸿合多屏互动」id1352950110（77 条，1★38） | 连接 / 投屏 / 网络相关 20 条：同一网络连接失败、系统升级后连不上、扫码连接失败、手机投屏延迟大、音画不同步 |
| K6 | 科大讯飞智慧教育「智慧课堂」<https://edu.iflytek.com/solution/school/smart-classroom>（官方宣称） | 实时互动作答、动态调整进度；"精准到题、到人、到薄弱点"；专属 AI 知识图谱；智能分层；配套硬件有教师机、学生机和 **"AI 超脑"（"网络升级 保障课堂稳定"）** |
| K7 | App Store 搜索结果（2026-11-11） | 同类工具里有"班级小红花——管理班级积分、查看积分排行榜"、"班宠积分"、"班级优化大师"等积分类应用，说明积分排行在课堂工具里很常见 |

### L 法规、政策、标准、课标

| 编号 | 材料 | 等级 | 要点 |
|---|---|---|---|
| L1 | 《个人信息保护法》全文（网信办发布）<https://www.cac.gov.cn/2021-08/20/c_1631050028355286.htm> | 原文 | 第 13 条处理的合法性基础；第 21 条委托处理要签约、受托人不得超范围；**第 28 条不满 14 周岁的个人信息是敏感个人信息**；第 29 条单独同意；**第 31 条要监护人同意、制定专门处理规则**；**第 55 条处理敏感个人信息前做个人信息保护影响评估**；第 56 条评估内容，报告和记录**至少保存 3 年** |
| L2 | 《未成年人网络保护条例》（国务院令，2024-01-01 施行）<https://www.gov.cn/zhengce/content/202310/content_6911288.htm> | 原文 | 第 32 条不得强制同意非必要处理；第 34 条查阅、复制、更正、删除要便捷；第 35 条泄露要报告并告知；**第 36 条员工访问按最小授权，要审批、留记录**；**第 37 条每年做合规审计并报告** |
| L3 | 《儿童个人信息网络保护规定》（2019-10-01 施行）<https://www.cac.gov.cn/2019-08/23/c_1124913903.htm> | 原文 | 第 2 条儿童指不满 14 周岁；第 8 条专门规则和专人；第 9～10 条显著告知、监护人同意、提供拒绝选项；第 11 条不收集无关信息；第 12 条存储不超过必要期限；第 13 条加密存储；第 15 条员工最小授权；第 16 条委托第三方要评估、签协议；第 20 条删除；第 21 条事件应急 |
| L4 | 《教育移动互联网应用程序备案管理办法》（教技厅〔2019〕3号）<http://www.moe.gov.cn/srcsite/A16/s3342/201911/t20191122_409333.html> | 原文 | 第 3 条分提供者备案和使用者备案；第 8 条学校只能选已备案的应用并做使用者备案；**第 9 条提供者要先完成 ICP 备案和网络安全等级保护定级备案**；第 14 条在应用里公示备案信息 |
| L5 | 《综合防控儿童青少年近视实施方案》（教体艺〔2018〕3号）<http://www.moe.gov.cn/srcsite/A17/moe_943/s3285/201808/t20180830_346672.html> | 原文 | **严禁学生把个人手机、平板电脑等电子产品带入课堂**；**用电子产品开展教学的时长原则上不超过教学总时长的 30%**；原则上纸质作业；用电子产品学习 30～40 分钟后休息 10 分钟 |
| L6 | 《教育部办公厅关于加强中小学生手机管理工作的通知》（教基厅函〔2021〕3号） | 原文 | 个人手机原则上不进校园，确需带入的统一保管，禁止带入课堂 |
| L7 | 《教育部办公厅关于加强义务教育学校作业管理的通知》（教基厅函〔2021〕13号） | 原文 | 严控书面作业总量；严禁给家长布置或变相布置作业 |
| L8 | GB 50099-2011《中小学校设计规范》5.1.15、5.2.2（经 gf.cabr-fire.com 转录） | 转录 | 中学黑板下沿离讲台面 1.00～1.10 m，讲台高约 0.20 m；**中学最后排课桌后沿到黑板不宜大于 9.00 m**（小学 8.00 m）；最前排课桌前沿到黑板不宜小于 2.20 m；前排边座与黑板远端水平视角不小于 30° |
| L9 | 《义务教育数学课程标准（2022 年版）》（教育部 PDF，扫描件，印刷页 88～91）<http://www.moe.gov.cn/srcsite/A26/s8001/202204/W020220510531636118932.pdf> | 原文 | 六（一）5"注重信息技术与数学教学的融合"；六（二）评价建议"以评促学、以评促教"，评价方式含书面测验、口头测验、课堂观察等；评价结果"更多地关注学生的进步"；"教师要注意分析全班学生评价结果的变化"；"将学生一些积极的变化及时反馈给学生"；学业水平考试以纸笔测试为主 |
| L10 | AVIXA DISCAS 官方计算器（ANSI/AVIXA V202.01:2026，原 ANSI/INFOCOMM V202.01:2016）<https://www.avixa.org/resources/display-image-size-calculators/analytical-and-basic-decision-making-calculations> | 原文（计算器页面及其脚本；**标准正文未购买**） | 课堂属于"基本决策"（BDM）；BDM 视力系数 200：**最远观看距离 = 图像高度 × %EH × 200 ÷ 100**；最近观看距离系数 1.732（图像顶边仰角 30°），没有项目标准时眼高取 1200 mm；"分析决策"（ADM）系数 3438，按看清一个线对 |
| L11 | GB/T 10000-2023《中国成年人人体尺寸》（2024-03-01 实施，代替 GB/T 10000-1988 和 GB/T 13547-1992） | 未取到 | 国家标准全文公开系统可在线预览；本次没有读到表格数值，伸手高度要实地量（A2） |
| L12 | 《教育部等八部门关于引导规范教育移动互联网应用有序健康发展的意见》（教技函〔2019〕55号）<http://www.moe.gov.cn/srcsite/A16/moe_784/201908/t20190829_396505.html> | 原文 | **未经教育行政部门、学校集体决策选用的教育应用，不得要求学生使用**；中小学学习类应用落实"双审核"；**作为教学工具要求统一使用的，不得向学生及家长收取任何费用**，不得植入广告和游戏；收集个人信息要明示并经同意 |

## 2. 调研笔记（按主题）

### 2.1 学生端的系统限制决定了"看屏幕"和"锁屏"能做到哪一步

- **安卓看别的 App 的画面**：每次都要学生点同意，状态栏一直有标志，锁屏就断（P1、P2）。课堂上每节课都弹一次给 50 个学生点，不可行。
- **iOS 看画面**：只能走录屏直播扩展，由学生点系统按钮开始（P5）；考试模式（AEAssessmentSession）开着时**录屏和截屏都被禁止**（P7）。
- **结论（推断）**：不抓系统画面。学生端本来就是我们自己的 App，老师要看的是"这道题做到哪、草稿纸上写了什么"，直接发状态和矢量笔迹（R9：笔迹都在 `InkController` 里）比截图清楚、省流量，也不需要系统授权。
- **锁屏 / 专注**：安卓真正的锁定任务模式要学校用设备管理（MDM / 设备所有者）把我们加白名单，个人设备只能"屏幕固定"、学生能退出（P3）；iOS 程序锁单 App 要 MDM 监管（P6），但 AEAssessmentSession 不要求 MDM，只要向苹果申请权限（P7）。希沃易课堂能默认锁全班平板，是因为平板是学校的、装了它的管控（K1-班级管理、K1-三方平板）。
- **苹果课堂 App 对网络的要求**：强制要 Wi-Fi 允许设备之间直连 + 蓝牙 + 端口（P9）。很多学校 Wi-Fi 开了客户端隔离，这类方案会直接失效（推断，需 A2 实测）。

### 2.2 网络：老师的抱怨集中在"连不上"

- 希沃易课堂要求电脑和平板同一网段，防火墙会挡（K1-不在线 GI0f6OACLN），并给了"连接码"的离线模式（K1-离线 BED8ZCqnaj）；讯飞配了一个教室里的"AI 超脑"盒子保证网络（K6），老师评价里也说要先开超脑（K4 10091451518）。
- 应用商店评价里，连接 / 投屏 / 网络问题是希沃白板手机端第二大类、鸿合多屏互动的第一大类（K3、K5）。
- mDNS 只在同一链路有效，不过路由器（P11）；iOS 第一次访问局域网会弹窗，学生可能点拒绝（P8）。所以"自动发现"只能当便利，不能当唯一入口。
- 带宽：易课堂按每终端约 1 Mbps 估出口带宽（K1-带宽）。我们如果投屏用"同步状态、学生端自己画"，平均流量能低一个数量级（推断，D 里给目标值）。

### 2.3 竞品做了什么、缺什么（细节见 B）

- 易课堂课中答题是**截屏题**：把当前页面截图下发，学生选选项（K1-答题）。截图没有题目结构，也就没有知识点（推断）；它的分层巩固是作业报告里的功能（K1-作业报告）。
- 学生端是学校的平板或刷机的第三方平板（K1-三方平板），课中错题不会回到学生自己的学习机（推断）。
- 讯飞官网宣称做到"知识点、薄弱点、AI 知识图谱"（K6），没有公开的步骤级帮助文档，未实测。
- 稳定性和发版质量是真实痛点：希沃白板 v2.1.52 发版后 3 天 51 条闪退评价（K3）。

### 2.4 法规和政策：有三条会直接改变产品形态

1. **个人平板不进课堂**（L5、L6）。学生端现在跑在家庭买的学习平板上（R14：家长是付费者）。课中使用要么用学校统一管理的设备，要么由学校集体决定、统一保管发放（L12）。**这是试点能不能开展的前提。**
2. **学校要求统一使用的教学工具，不得向学生和家长收费**（L12）。课堂功能如果被学校要求统一使用，就不能靠家长付费解锁。
3. **学生平板用于教学的时间原则上不超过教学总时长的 30%**（L5）：45 分钟课 ≤ 13.5 分钟。设计上让平板只在"检查理解 / 练习"时亮起，其余时间锁住、抬头看大屏。

> 2026-11-11 用户决定：第 1、2 条暂不处理（产品本身不收费）。证据保留，试点前再看。

另外：不满 14 周岁的信息是敏感个人信息，要监护人同意 + 影响评估（L1 第 28、31、55 条）；员工访问要审批留痕、每年合规审计（L2 第 36、37 条）；教育 App 要先做 ICP 备案和等保定级备案，再做提供者备案，学校还要做使用者备案（L4 第 8、9 条）。

### 2.5 场地和人体工学

- 中学教室最后一排到黑板不宜大于 9.00 m，第一排不小于 2.20 m（L8 5.2.2）。
- 黑板下沿离讲台面 1.00～1.10 m（L8 5.1.15）。86 寸 16:9 屏高约 1.071 m，照这个装法，屏顶离讲台面约 2.07～2.17 m（推断：按黑板的装法计算；实际一体机装法要实测）。
- DISCAS 的 BDM：最远观看距离 = 图像高度 × %EH × 200 ÷ 100（L10）。换算成最远处要看清的最小元素高度 = 最远距离 ÷ 200：**9 m → 45 mm，8 m → 40 mm**，86 寸屏上分别是屏高的 4.20% 和 3.74%。
- 最近观看距离 = 1.732 ×（屏高 + 屏底离地 − 眼高）（L10）：屏底离地 1.2 m、坐姿眼高 1.2 m 时约 1.85 m，小于第一排的 2.20 m，前排仰角不超标（推断，按 L8 的装法）。
- 老师够得着的高度要用 GB/T 10000-2023 的表（L11）和实地测量定，本次没有数值。

### 2.6 课标给的方向

- 课标要求"以评促学"、评价方式多样（含课堂观察、口头和书面测验），**关注每个学生的进步**、教师分析全班结果变化、及时反馈积极变化（L9）。这支持"课中快速检查 + 全班分布 + 关注进步、不排名"。
- 学业水平考试以纸笔为主（L9），课中电子检测是形成性的，不替代纸笔。

### 2.7 画布

- 许可证：Excalidraw、perfect-freehand、Yjs、Automerge 是 MIT（C1、C5、C7）；OpenBoard、Saber 是 GPL-3.0，Xournal++ 是 GPL-2.0（C3、C4、C6），嵌进我们的 App 会要求整个 App 按 GPL 开源；tldraw 不付费不能上生产，还会回传使用数据（C2）——对未成年人产品是额外的数据出境 / 共享问题（推断）。
- 平台：OpenBoard、Xournal++ 是桌面程序（C3、C4），只能在 OPS 上单独运行，接不进我们的应用；Excalidraw 是 Web（React），放进 Electron 很直接，但两指以上当缩放，不支持多人同时画（C1）。
- 学生端（Flutter）已有原生低延迟手写（R9）、公式渲染和函数图（R3）；老师端改用 Electron 后（2.9），这些用不上，画布在网页里自研（ADR-4）。笔迹平滑用 perfect-freehand：JS 原版和学生端的 Dart 版是同一个算法（C5），两边画出来的笔画形状一致。
- 实测墨迹延迟、大屏性能都要真机（A2）。

### 2.8 本仓库的约束（直接影响设计）

- 学情只在学生设备上（R2），网关不存个人信息（R2 §4.11"不含个人信息"）。课堂的全班结果因此**只能来自课中作答本身**，或由学生设备在同意后上报。
- `LearningService.record` 对同一记录 ID 幂等、同一道题 24 小时只计一次证据（R4），课堂作答直接复用，但要新增来源 `classroom`（R5）——是协议改动，先提方案。
- 本地判分和网关判分不一致：客户端模拟只认选项和数值，网关能判式子等价（R7、R8）。断网时大屏本地只能判选择题和数值题。
- 知识点标签是 AI 标的、没经教研审核，210 道章级 `kp` 标错（R11、R12）。热力图先按 31 个章级知识点出，并标"AI 标注"。
- 网关是单进程、会话在内存（R13），不适合扛几十条长连接的课堂中转（推断）。

### 2.9 老师端技术栈（2026-11-11 用户确认：学校大屏基本都是 Windows）

- 大屏只按 Windows（OPS）做，不再做安卓主板版本（用户确认）。
- Electron 只出桌面包（P18），既然不做安卓，这条不再是缺点。它的置顶窗口（P20）、截屏（P19）、加密存储（P21）都是官方现成的。
- 这个品类的老大希沃白板 5 自己就是"Windows 外壳 + 内嵌 Chromium"（K2-jTOuFg63mV），老师的电脑本来就在跑 Chromium。
- Tauri 在 Windows 上用系统自带的 WebView2（P23），Windows 11 自带、绝大多数 Windows 10 已装（P24），所以"WebView 版本旧"在 Windows 上不成立；它的好处只是安装包小、占内存少，代价是多一门 Rust。
- Electron、Tauri、Flutter 都只支持 Windows 10 及以上（P18、P23、P25）；希沃白板 5 的正常版本也要求 Windows 10 以上，学校里仍有 Windows 7（K2-i1wTu6GeoJ、Pa94kIbyJA）。试点前要查 OPS 的系统版本。
- 用户 2026-11-11 拍板：**老师端用 Electron**（E 的 ADR-8）。

## 3. 没取到的、要真人做的

| 事项 | 为什么没取到 | 交给谁 / 方案 |
|---|---|---|
| 在真实大屏或试用版上操作希沃白板 5、易课堂、畅言并计时、录屏 | 要学校账号和硬件；不能在本机安装运行第三方软件 | 你或试点学校；A2 第 4 节"竞品计时" |
| 讯飞畅言的步骤级帮助文档 | 官网只有营销页，没找到公开的帮助中心 | 向讯飞渠道要操作手册，或实地操作 |
| 安卓应用市场（华为、小米、应用宝）的老师评价 | 页面靠脚本渲染，curl 取不到 | A2 第 4 节附带抄录 |
| 国家中小学智慧教育平台的课堂录像 | 页面是前端渲染，取不到列表；也不能看视频 | A2 第 1 节"录像编码" |
| GB/T 10000-2023 表格数值、GB 50099 正式文本 | 在线预览要人工操作 | A2 第 5 节"伸手高度实测" |
| AVIXA 标准正文（元素高度的精确定义） | 要购买（官网 75 美元） | 购买一份，或以试点"最后一排读字测试"为准 |
| 学校 Wi-Fi 实测、老师访谈、课堂观察、真机试点 | 需要到现场 | A2 第 2、3、6 节 |

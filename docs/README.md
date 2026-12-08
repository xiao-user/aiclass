# 文档索引

这里收录 AI 学习机的产品和技术文档。教师端见[课堂大屏](classroom/README.md)。

## 当前默认决策（2026-09-29）

| 问题 | 默认决策 | 说明 |
|---|---|---|
| 产品形态 | 装在现有平板上的 App | M1 支持 iPad、安卓平板，M2 增加鸿蒙 |
| 首发学段学科 | 初中数学，优先人教版 | 架构上支持多学段、多学科 |
| 市场 | 国内 | 使用已备案的国产模型；是否出海以后再定 |
| 客户端框架 | Flutter 3.47.5 / Dart 3.13.4；界面组件库 forui（锁定 0.27.3） | 高于 Flutter-OH（鸿蒙版 Flutter）的 3.35 基线，鸿蒙适配时再处理，见 [tech/harmonyos.md](tech/harmonyos.md)；forui 只在设计系统里用，见 [product/03-design-system.md](product/03-design-system.md) 第 8 节 |
| AI 网关 | Python 3.12 + FastAPI | 识图、OCR、符号计算的生态都在 Python；所有 AI 能力跑在统一的运行时（harness）上，见 [tech/ai-gateway.md](tech/ai-gateway.md) |
| 题目识别 | 视觉大模型（GLM-5.3-Flash）为主，PaddleOCR 3.x（装了才有）备用 | 2026-10 同一批真实照片实测：视觉大模型文字更准、会拆选项、置信度有区分度；PaddleOCR 公式和错字更多，见 [tech/ai-gateway.md](tech/ai-gateway.md) 6.2 |
| 部署 | 一台香港 / 新加坡的服务器，docker compose（网关 + Caddy 自动 HTTPS） | 不需要备案；设计和步骤见 [tech/deployment.md](tech/deployment.md) |
| 学习系统 | 知识图谱（章 → 节 → 技能点）+ 学生掌握度模型 + 网关里的选题策略；学情默认只存设备本地 | 2026-10-03 起：主导航增加「练习」「图谱」，复习并入练习；见 [product/04-learning-system.md](product/04-learning-system.md) |
| 体验方向 | 「明快、有回应」：参照多邻国的手感，不做经验值、连续打卡、排行榜 | 2026-10-03 起，对 03 第 1 节原则的有意调整，见 [product/05-experience-design.md](product/05-experience-design.md) |
| 页面结构 | 一级页是深色沉浸的「枢纽页」（功能块、不滚动、底部的坞），点进功能是普通的「功能区」 | 2026-10-09 起，参照学习机界面；见 [product/06-hub-style.md](product/06-hub-style.md) |
| 题库 | 开源题库 CMM-Math（BSD-3-Clause）的初中部分，带标准答案，用来核对备课结果和评测 | 来源评估、导入规则、版权提醒见 [tech/question-bank.md](tech/question-bank.md) |

## 产品

- [product/01-overview.md](product/01-overview.md)：产品定位、核心闭环、版本规划、指标
- [product/02-pad-experience.md](product/02-pad-experience.md)：Pad 使用场景与全局交互规范（布局、输入、反馈、状态、护眼）
- [product/03-design-system.md](product/03-design-system.md)：学生端设计规范：色彩、字号、圆角、间距、动效令牌，按钮、弹窗等组件目录，激励设计
- [product/04-learning-system.md](product/04-learning-system.md)：**学习系统（底座）**：课标和教材 → 知识图谱 → 题目画像 + 学生画像 → AI 精准推题 → 反馈回写；底层数据从哪来、怎么越用越准
- [product/05-experience-design.md](product/05-experience-design.md)：**体验风格 v2「明快、有回应」**：参照多邻国的手感（小步前进、即时反馈、有分量的按钮、音效、触感、微动效），不照搬游戏化；和 03 的关系、声音与动效规范
- [product/06-hub-style.md](product/06-hub-style.md)：**体验风格 v3「枢纽页与功能区」**：参照四张学习机 / 助手 / 看板界面，一级页改成深色沉浸的功能块（上—中—下、不滚动、底部的坞），点进功能才是普通页面；参考图分析、配色、组件、五个枢纽页的块清单、素材占位清单
- 功能落地方案（每个功能写清目标、流程、页面结构、交互、异常、验收标准和埋点）：
  - [首次使用引导](product/features/onboarding.md)
  - [首页](product/features/home.md)
  - [拍题与文档扫描](product/features/capture.md)
  - [引导讲题](product/features/tutor.md)
  - [答疑：问 AI 一个问题](product/features/ask.md)（已实现，2026-10-18）
  - [错题本](product/features/mistakes.md)
  - [间隔复习](product/features/review.md)
  - [练习（含 AI 精准推题）](product/features/practice.md)
  - [AI 知识图谱](product/features/knowledge-graph.md)
  - [知识诊断（M2）](product/features/diagnosis.md)
  - [家长模式](product/features/parent.md)
  - [我的与设置](product/features/settings.md)

## 技术

- [tech/architecture.md](tech/architecture.md)：客户端架构、目录结构、分层规则、各模块约定
- [tech/ai-protocol.md](tech/ai-protocol.md)：AI 网关接口、流式事件协议、结构化内容块
- [tech/ai-gateway.md](tech/ai-gateway.md)：AI 网关的实现：通用 AI 运行时（harness）、讲题引擎、识题流水线、方案评估
- [tech/ask-agent.md](tech/ask-agent.md)：答疑 Agent 的设计记录（2026-10-18 已实现，现行设计见 [learning-agent-runtime.md](tech/learning-agent-runtime.md) 第 6 节）：怎么接到运行时、一回合、底线、协议增量、评测
- [tech/question-bank.md](tech/question-bank.md)：题库：开源题库评估、导入规则、文件格式、检索规则、版权
- [tech/textbook-catalog.md](tech/textbook-catalog.md)：人教版旧版 / 2022 课标修订系列的教材目录核对记录、来源可信度、31 个知识点的旧 / 新对照、待补材料；数据草稿在 `apps/pad/assets/data/textbooks/`
- [tech/ai-evals.md](tech/ai-evals.md)：AI 质量评测：怎么量模型讲得对不对，当前基线
- [tech/deployment.md](tech/deployment.md)：把 AI 网关部署到云上：架构、选服务器、配置、运维、安全
- [tech/public-cloud-migration.md](tech/public-cloud-migration.md)：师生端、课堂、教学数据和 AI 的全量公网迁移方案
- [tech/native-ink.md](tech/native-ink.md)：原生低延迟手写（PencilKit / Jetpack Ink）
- [tech/harmonyos.md](tech/harmonyos.md)：鸿蒙适配策略与插件清单

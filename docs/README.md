# 文档索引

这里是 AI 学习机 Pad App 的产品与技术文档，也是开发时的唯一依据：**先改文档，再改代码**。

## 当前默认决策（2026-09-29）

| 问题 | 默认决策 | 说明 |
|---|---|---|
| 产品形态 | 装在现有平板上的 App | M1 支持 iPad、安卓平板，M2 增加鸿蒙 |
| 首发学段学科 | 初中数学，优先人教版 | 架构上支持多学段、多学科 |
| 市场 | 国内 | 使用已备案的国产模型；是否出海以后再定 |
| 客户端框架 | Flutter 3.47.5 / Dart 3.13.4；界面组件库 forui（锁定 0.27.3） | 高于 Flutter-OH（鸿蒙版 Flutter）的 3.35 基线，鸿蒙适配时再处理，见 [tech/harmonyos.md](tech/harmonyos.md)；forui 只在设计系统里用，见 [product/03-design-system.md](product/03-design-system.md) 第 8 节 |
| AI 网关 | Python 3.12 + FastAPI | 识图、OCR、符号计算的生态都在 Python；所有 AI 能力跑在统一的运行时（harness）上，见 [tech/ai-gateway.md](tech/ai-gateway.md) |
| 题目识别 | PaddleOCR 3.x 为主，视觉大模型兜底 | 开源、可商用、中文和公式效果好；实测结果见 [tech/ai-gateway.md](tech/ai-gateway.md) 6.2 |

## 产品

- [product/01-overview.md](product/01-overview.md)：产品定位、核心闭环、版本规划、指标
- [product/02-pad-experience.md](product/02-pad-experience.md)：Pad 使用场景与全局交互规范（布局、输入、反馈、状态、护眼）
- [product/03-design-system.md](product/03-design-system.md)：学生端设计规范：色彩、字号、圆角、间距、动效令牌，按钮、弹窗等组件目录，激励设计
- 功能落地方案（每个功能写清目标、流程、页面结构、交互、异常、验收标准和埋点）：
  - [首次使用引导](product/features/onboarding.md)
  - [首页](product/features/home.md)
  - [拍题与文档扫描](product/features/capture.md)
  - [引导讲题](product/features/tutor.md)
  - [错题本](product/features/mistakes.md)
  - [间隔复习](product/features/review.md)
  - [知识诊断（M2）](product/features/diagnosis.md)
  - [家长模式](product/features/parent.md)
  - [我的与设置](product/features/settings.md)

## 技术

- [tech/architecture.md](tech/architecture.md)：客户端架构、目录结构、分层规则、各模块约定
- [tech/ai-protocol.md](tech/ai-protocol.md)：AI 网关接口、流式事件协议、结构化内容块
- [tech/ai-gateway.md](tech/ai-gateway.md)：AI 网关的实现：通用 AI 运行时（harness）、讲题引擎、识题流水线、方案评估
- [tech/native-ink.md](tech/native-ink.md)：原生低延迟手写（PencilKit / Jetpack Ink）
- [tech/harmonyos.md](tech/harmonyos.md)：鸿蒙适配策略与插件清单

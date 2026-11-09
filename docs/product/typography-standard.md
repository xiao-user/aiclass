# 文字使用规范

2026-11-05，以当前板书讲解的正文 18 dp 为基准。普通标题与正文保持接近，通过字重、间距和位置建立层次；不再把“是标题”理解为必须用很大的字。系统字体放大与 App 内字号设置仍有效，不通过锁死缩放解决偏大问题。

## 审查结论

本轮扫描 416 个 Dart 文件，记录 19 处 `fontSize:` 绑定。普通业务页面大多已经使用 `context.textStyles`，设计守卫也会阻止页面直接指定字号。偏大主要来自令牌值和角色选择，不是所有标题都没有用变量。

| 原始证据 | 问题 | 处理 |
|---|---|---|
| `tokens/typography.dart`：标题 22 / 26 / 30，展示 34 | 标题跨度较大，常规功能界面显得比 18 的板书正文粗重 | 常规标题改为 18 / 20 / 22，欢迎与完成标题上限 24 |
| 同文件只覆盖 TextTheme 的 12 个角色 | displayLarge、displayMedium、headlineLarge 继承框架默认值，未来使用时可能再次放大 | 全部 15 个角色显式映射到项目令牌 |
| `AppMistakeStyle.question`：局部 `titleFontSize = 24` | 错题题面比板书正文大约 33%，绕过统一字号表 | 删除局部字号，使用 bodyLarge 18 |
| `AppForuiTheme._typography`：20、40、48、56、64 的数值 | 底层预设与项目文字体系分离；这些是可用预设，不代表所有页面当前都用到了 | 全部绑定 AppFontSizes，普通预设不超过 32 |
| `AppBookCover` 的科目名称使用 displaySmall | 用数字展示档渲染普通标题 | 改为 headlineSmall 22 |
| 教学选项 tutorOption 20 | 与 18 正文没有必要的差异 | 使用 readingBody 18 |
| 网页互动外壳正文、SVG 标签写死 16 px | 原生与互动网页使用两套字号来源 | CSS 尺寸变量由 AppWebTheme 从相同文字角色注入 |
| 板书公式使用 titleLarge | 调整界面标题会意外改动板书公式大小 | 独立 readingFormula 22，正文仍为 readingBody 18 |

保留两类有明确用途的例外：掌握度的核心数值 72 属于数据展示；模拟题目照片中的 40 属于图片中的印刷字，不是应用 UI。现有字体家族和色彩变量保持；未把样式不同的字体强行换成同一字体。

错题解析中的解题要点和个人解析同样使用 18 的阅读角色；来源、日期、复习记录等界面信息仍使用 16 / 14，避免把所有文字一律放大。

## 角色表

| 用途 | 角色 | 基准字号 | 字重 / 行高 |
|---|---|---:|---|
| 学习正文、题面、讲解、教学选项 | bodyLarge / readingBody | 18 | 常规 / 1.6；手写板书沿用 1.9 |
| 卡片、内容分组标题 | titleMedium | 18 | 600 / 1.5 |
| 页面顶栏、弹窗、分区标题 | titleLarge | 20 | 600 / 1.4 |
| 枢纽页主标题、科目书名、完成小结 | headlineSmall | 22 | 600 / 1.4 |
| 欢迎、重要阶段标题 | headlineMedium / headlineLarge | 24 | 600 / 1.4 |
| 字段名、小标题 | titleSmall | 16 | 600 / 1.5 |
| 界面说明 | bodyMedium | 16 | 常规 / 1.55 |
| 辅助说明、图注 | bodySmall | 14 | 常规 / 1.5 |
| 默认 M 按钮、导航标签 | labelLarge | 16 | 600 |
| 小标签 | labelMedium | 14 | 500 |
| 徽标 | labelSmall | 13 | 500 |
| AI 内容标识 | tutorAttribution | 12 | 沿用现有用途，不用于正文或操作 |
| 独立板书公式 | readingFormula | 22 | 常规；不随标题角色调整 |
| 数据 / 倒计时展示 | displaySmall / Medium / Large | 28 / 30 / 32 | 700 / 1.2，不用于普通词句标题 |

## 使用规则

1. 页面只使用文字角色，不写 `fontSize`、不调用 `TextStyle(fontSize: …)`。组件必须自定义尺寸时先在 AppFontSizes 定义有用途的语义令牌。
2. 一段正文与标题字号相同时，用字重和间距区分；不重复添加副标题或解释来补偿层级。
3. 不将短题自动当作大标题；题面以正文为默认。需要强调的已有短题最大只用 titleLarge 20。
4. 单行放不下时按语义换行。不要用 FittedBox 放大、固定高度裁字或禁用系统缩放来掩盖问题。
5. 正文、标题、按钮在 100% 和 130% 下均须可达。公式维持现有“只缩放一次”的混排机制。
6. 网页 CSS 角色与原生主题同源；模型生成内容里的独立行内字号不等于已被程序核验，不以外壳变量宣称所有外部内容都已统一。

## 验收

```sh
cd apps/pad
flutter analyze --no-pub
flutter test --no-pub test/design_system/tokens_test.dart \
  test/design_system/app_board_test.dart \
  test/design_system/app_web_theme_test.dart \
  test/app_text_scale_test.dart
```

同时核对实际练习题面、错题详情、枢纽标题、弹窗、板书：正文接近 18 的阅读感，普通标题不跳到展示档；板书正文和公式仍为 18 / 22，开启大字号后所有角色一致响应。安装时保留设备原有字号偏好和学习数据。

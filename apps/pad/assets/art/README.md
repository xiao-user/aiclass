# 插图素材（枢纽页的 3D 插图、助手形象、背景）

清单、大小和"画什么"见 `docs/product/06-hub-style.md` 第 7 节；代码里的登记表是
`lib/design_system/hub/art_slot.dart` 的 `ArtSlots`。

放进一张图的步骤：

1. 按 `ArtSlots` 里的名字存成 PNG（透明底，`backdrop/hub` 除外），例如 `assets/art/home/next-step.png`
2. 把 `ArtSlots` 里对应一项的 `ready` 改成 `true`（页面不用改，占位块会自动换成这张图）
3. 在下面的"来源"表里记一行

规则：**原创或自有版权**，不用外部素材；插图的主体放在中间 80%，留出投影；暗色调，不要大块纯白（晚上用）。

## 来源

2026-11-05 `dialog-companion.png`：用户授权生成的通用弹窗 IP。内置 image_gen 以现有学生头像的 3D 风格及用户异形弹窗参考生成，1312 × 1199，透明 PNG；像素直接复制未编辑。来源与完整提示词见 `docs/product/dialog-companion-asset.md`。仅角色为图片，弹窗主体、文字与按钮均由组件绘制。

2026-10-25 六张场景图由用户直接提供，按最后一条消息确认的顺序映射。原图逐字节复制，保留完整场景背景，不做抠图、重绘或色彩处理。组件在原图上绘制主题色渐变遮罩，底部颜色不透明度 80%，到卡片中部减为 0%，上半部透明；文字和图标保持白色。

| 文件 | 来源 / 作者 | 日期 |
|---|---|---|

| `home/capture.png` | 用户附件 d9dd2819-70fc-4777-b85e-1b5951759903，拍照答题 | 2026-10-25 |
| `home/mistakes.png` | 用户附件 0c496ca9-efc6-4a73-99ed-d1186a62d8b2，错题本 | 2026-10-25 |
| `home/review.png` | 用户附件 3bd04697-ba67-4eff-a5db-2f154671eccb，今日任务 | 2026-10-25 |
| `home/resume.png` | 用户附件 dc94a87e-ea34-4d3d-ae64-836edb41b16d，继续讲解 | 2026-10-25 |
| `mistakes/review.png` | 用户附件 34ef3cb0-7ddd-495f-af50-a186e658c8d1，错题复习 | 2026-10-25 |
| `me/parent.png` | 用户附件 f563d32b-7536-457b-9b9b-35d9d9a2e946，家长模式 | 2026-10-25 |
| `backdrop/hub.png` | 用户附件 9a59e815-99d2-4af0-baf0-9a3f3b5742c0 原图，逐字节复制，保留原色 | 2026-10-26 |

五个枢纽页共用这一张背景，固定在翻页容器外；等比 cover 裁切，无染色和压暗遮罩。

## 学生头像（2026-10-29）

当前仅使用用户提供的两张原始 PNG，逐字节复制，保留透明通道；供首页、我的、首次引导和修改档案共用。之前生成的四款已由这两张替换，旧头像选择按男生 / 女生映射。

| 文件 | 来源 / 作者 | 日期 |
|---|---|---|
| `student/boy.png` | 用户附件 eb12b6cc-48d4-4f28-9b2f-dd0a25e4a5c6，男生 | 2026-10-29 |
| `student/girl.png` | 用户附件 5bc18447-06c1-4a4d-b47c-abb776b3a517，女生 | 2026-10-29 |

### 2026-11-03 板书参考图资源

- `backdrop/explain-desk.png`：2026-11-04 替换为用户附件 `693bfebf-07db-458f-9113-fbbb4fb60dbf` 的暖色桌面背景（1672×941），原文件逐字节复制，原蓝色桌面图已从应用资源中替换移除。用于讲解页全屏背景，SHA-256：`e5fc8ea2f6c4f42d1fe74b855dcf8c01c995ec641d9e82c83d267814ff3f389d`。
- `explain-pencil.png`：从用户参考图的书写笔尖提取方向生成的透明栅格素材，生成与参考来源见 `artifacts/board-reference-20261103/asset-provenance.md`；不是背景替代图。
- 解析正文采用随 App 打包的 LXGW WenKai Lite v1.530 原版常规字重，字体在 `assets/fonts/LXGWWenKaiLite-Regular.ttf`，OFL 许可证同目录保留。不改变全局字体。


2026-11-04 错题单题详情：`mistakes/detail-*.png` 来自用户授权 Figma 文件 `Xm2tCldSMBiV64OemyXI2f` 的节点 `8328:5813`。教师为原始 PNG；图标和装饰 SVG 在临时工具环境用 resvg 渲染为 3× PNG，未更换图形、描摹路径或引入新的应用依赖。源文件、根尺寸、引用关系与校验记录见 `artifacts/mistake-detail-figma-20261104/`。题面里的动态配图继续使用真实题目数据。

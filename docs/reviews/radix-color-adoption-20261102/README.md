# 全应用 Radix 颜色接入审查

日期：2026-11-02。范围：`apps/pad` Flutter 客户端，以及其互动网页主题映射。

## 结果与边界

静态审查覆盖 `lib/` 下 372 个非代码生成 Dart 文件，包含 26 个 `page` / `hub` 页面文件，以及各页面的子组件、弹窗、图表、画布和共享控件。页面通过现有语义接口接入新色板，不在业务层直接选取 Radix 刻度。

- `AppTheme`：显式设置全部非废弃 Material `ColorScheme` 颜色角色，移除 `ColorScheme.fromSeed`。普通页面、文字、容器、边界、错误态、反色与固定色角色均来自批准的 Radix 色阶。
- `AppColors` / `AppTone`：浅深主题独立的语义容器与文字。增加“有把握”语义，与“已掌握”区分。
- forui：现有适配层继续读取同一个 `ColorScheme` / `AppColors`，按钮、菜单、输入框、分段选择、进度条等不再另维护颜色来源。
- 五个枢纽页：保持固定深色策略；背景、卡片、文字、胶囊、浮层和按压效果改用 Dark Gray / Alpha。原 `indigo/violet/cyan/emerald/coral/rose` 色相入口收敛为真实的八个色系。
- 知识图谱：节点、边缘光、连接线、星点、图例和详情面板接入共同令牌。保留形状、几何、交互、动画时序与绘制缓存。
- 学习状态：列表和图谱共用 Blue / Mint / Green / Amber / Red；未学习为 Gray。
- 书本、识题等待、手写提问：材质由批准色阶派生；静态色雾分别使用浅、深主题的色阶。书本阴影使用本色系 12 阶，避免把徽章文字色误用于封面阴影。
- 识别导出：通过 `AppInkExportColors` 统一固定白纸、黑墨、Blue12 与 Red11；不随页面主题改变导出图。
- 互动网页：`AppWebTheme` 将同一主题翻译为 CSS 变量，浅深色均更新；内容插槽不变。

## 语义映射

| 语义 | 标记 / 填充 | 容器 / 文字 |
|---|---|---|
| 主色、学习中 | 自定义 Blue9 `#1CB0F6` | 当前主题 Blue3 / Blue12 |
| 成功、已掌握 | Green9 | 当前主题 Green3 / Green12 |
| 有把握 | 浅色 Mint11，浅深主题共用实色标记 | 当前主题 Mint3 / Mint12 |
| 提示、待复习 | Amber9 | 当前主题 Amber3 / Amber12 |
| 纠正、错题 | Red9 | 当前主题 Red3 / Red12 |
| 危险操作 | 当前主题 Red11 | 当前主题 Red3 / Red12；实色前景取 onError |
| 总结 | Purple9 | 当前主题 Purple3 / Purple12 |
| 辅助暖色 | Orange9 | 通过用途令牌使用 |
| 页面、中性结构 | Gray | 当前主题 Gray1–12 / Alpha |

品牌按钮保留用户指定的鲜亮蓝底白字；彩色块内白色主按钮继续沿用系统控件规则。普通文字、语义容器、危险按钮、纸上笔迹、枢纽胶囊等继续执行原有对比度门槛，不降低阈值来通过测试。

## 字面量审查

原始 UI 色值仅在生成的 `tokens/radix_colors.dart` 中维护。该文件的结构化色板与 const 友好的 `AppRadixLight` / `AppRadixDark` 常量同源，生成器校验全部 384 个色值。

仅有以下明确边界保留：

1. `tokens/palette.dart` 的黑、白、透明三种技术原语，用于纸面、遮罩与合成；透明度可按用途调整。
2. `features/capture/data/sample_photo_factory.dart` 的 6 个纸张、桌面、印刷与阴影颜色：这是模拟照片像素，不是 UI 色板。
3. 用户指定的背景图片、插画与其他图片 / SVG 资产保持原始像素；本次不重绘素材。
4. 色阶之间的材质插值、渐变、透明度及中性阴影合成允许保留，源色统一来自令牌。

`radix_adoption_test.dart` 扫描全 `lib/`，阻止页面 / 公共组件再添加另一份字面量色板，阻止业务代码直接选取 Radix 刻度，并验证主题角色、学情色系、按钮前景及主题复制 / 插值。

## 验证

- `npm run check --prefix tools/colors`：通过，384 个浅深色 / Alpha 色值与生成结果一致。
- 在 `apps/pad` 执行 `make check`：`flutter analyze` 零问题；全部 **2,473 项 Flutter 测试通过**。
- 其中包括新接入守卫、浅深主题对比度、危险按钮前景、六种学情、图谱实际像素、书封文字区域、网页 CSS、全路由大字号及横竖屏布局检查。
- `git diff --check`：通过。
- 使用真实 App widget 树和项目字体，分别在独立测试进程渲染首页、图谱、设置、手写提问，尺寸为 1180 × 820；已人工查看截图。截图位于 `artifacts/radix-adoption-20261102/`。这是软件渲染的界面核对，不代表 Android 真机帧率测量。
- 最终全量日志：`artifacts/radix-adoption-20261102/make-check.log`；生成器日志：同目录 `generator-check.log`。

首次全量回归发现旧 tertiary / 旧网页蓝色 / 旧珊瑚色预期与新映射不符，并发现紫色书封误用徽章白色作为阴影色。已修正映射和对应测试预期，保留对比度门槛，随后重新运行完整 `make check`，全部通过。

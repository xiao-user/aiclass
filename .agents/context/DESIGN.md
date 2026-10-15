# Design

来源：docs/product/03-design-system.md、06-hub-style.md 和 apps/pad/lib/design_system。

## Theme
学生晚间在书桌上读题与思考，使用白色与冷灰功能区；五个主导航枢纽页固定深色。练习工作区采用深色外壳、带内边距的顶带与完整浅色面板，外层单色蓝灰、当前题白 60% 和待答白 30%，横屏内左题目右作答，检查与反馈横跨面板底部，草稿按钮在内容区左下角，外壳和内容区统一 16 dp 边距。专注区采用克制色彩与清晰状态，不用装饰玻璃和渐变文字。

## Color
最新枢纽色块使用上深下亮的同色系渐变：主题蓝主块，蓝 / 青 / 紫 / 翡翠 / 橙 / 玫瑰次块。色块内标题、说明、标签和图标为白色，按钮单独沿用现有前景规则；页面背景保持炭蓝色。

当前枢纽色块：一屏一个 #1CB0F6 主题蓝主块，中性深色 #262B36 次块；不使用独立彩虹色背景或色块外光晕。蓝色主块使用可读深色说明与白底蓝字行动胶囊，次块用白字与主题蓝图标。坞选中为主题蓝，未选为中性底。

五个主导航枢纽页使用偏蓝炭灰底 #171B26 → #11151F，卡片以冷蓝和蓝灰为主，配少量紫与玫瑰色；不用橄榄绿、棕黄、蓝绿大底或绿色背景光晕。功能区的语义状态色独立保持。

使用项目现有语义颜色 AppTone：品牌天蓝填充 #1CB0F6、统一主题蓝 primary、成功鲜绿 #58CC02、纠正红 #FF4B4B 配浅红底、提示明黄 #FFC800；题目底 #F6F7F9，选中淡蓝，避免米黄中性色。品牌浅底、描边、文字按钮及浅底图标按钮使用主题天蓝前景，按用户要求不压深；正文仍使用可读色。实色按钮（含主行动胶囊）统一白字，浅底按钮统一主题蓝；选项厚度层从浅底与鲜亮状态色混合，不二次加深，描边与厚度同色，实色徽章白字。corrective 与 danger 用语义、图标和文案区分。页面不写原始色值。

## Typography
全局 MaoKenTangYuan 糖圆体，数学公式和图标用专用字体；保留字体回退。文字经 context.textStyles，字号表正文 18/16/14、标题 22/26/30，正文行高至少 1.5。

## Shape and spacing
连续曲率超椭圆，经 AppShapes；文字按钮及底边统一半径 16、其他控件 12、卡片 16、面板 24；练习选项本体和厚度层共享形状，大选项 24、普通选项 12。间距使用 AppSpacing 的 4/8/12/16/24/32/48 档位。

## Components and motion
使用 AppScaffold、AppButton、AppOptionTile、AppFeedbackBar 和其他设计系统组件；页面不导入 Material/forui。按压下沉、弹簧、声音和触感遵守现有项目规则，并支持减少动态效果。

## Responsive layout
按 WindowSize 断点调整结构，支持横屏、竖屏和分屏；长题目/配图/选项可滚动。草稿覆盖内容区，底部检查与反馈动作仍然可用。

## Capture and hub refinement (2026-10-13)
拍题解答复用 AppStudyLayout 的完整内容面板与 16 dp 外留白，保留青蓝淡紫弥散背景。横屏左整页右讲解，输入区横跨面板底部。主导航色块的功能图标为实心；胶囊白色半透明底，彩色块胶囊深蓝灰字、中性色块白字。操作胶囊统一 48 高与 12 水平内边距，状态标签 32 高。

拍照解答页按最新反馈恢复右栏底部输入与提示：左图完整高度，右栏对话下方为紧凑底部面板。提示 / 快捷回复在输入上方，视觉 40 dp、触控至少 48 dp；输入与发送 48 dp。胶囊紧凑档字号 14 dp / 水平内边距 8 dp，保留现有按钮外观。独立讲题页默认尺寸不变。

相机拍照去掉扫描素材准备前的独立 loading：拍下后由原生 pausePreview 保留最后取景帧，透明 AbsorbPointer 阻止重复操作，素材准备好直接衔接扫描动画。返回或失败时 resumePreview；不支持暂停时继续保留预览。相册与示例处理提示维持。

## Reusable loading motion (2026-10-14)
翻页书 `FlippingBook` 与圆柱旋转页片 `RotatingPages` 是独立通用组件，透明底，不包含背景、文案或页面布局；页面自行设置背景。两者统一支持 `size`、`playing` 与 `semanticsLabel`，暂停 / 恢复保留相位，隐藏或减少动态效果时停止播放。旋转页片保持从右向左、1.6 秒节拍与两侧渐隐；旧名 `FanningPages` 保留兼容。需要动画加说明时使用 `ThinkingView`。调用说明见 `docs/tech/loading-components.md`。

## Central and hub actions (2026-10-14)
Application glyphs now use Central round outlined radius 2 / stroke 1.5 exclusively; the five navigation PNGs stay. Card action pills share 48 dp height, a scaled 112 dp minimum width, 16 dp horizontal padding, labelLarge, 20 dp icons and 8 dp icon gap. Information tags stay 32 dp; graph filters keep their compact visual treatment.

## Central weight and fill (2026-10-14)
Hub card functional glyphs now use official Central filled radius 3 / stroke 2. Direction controls and functional pages use outlined radius 3 / stroke 2. Both variants share the same Central font, inventory and licensing. The five navigation PNGs and button metrics stay unchanged.

## Hub action foreground (2026-10-14)
Card actions now use white text and icons. Continue actions explicitly retain their previous colors and light style. Other primary card actions use a translucent white fill instead of white-on-white. Application glyphs, including menus and graph states, remain Central; the navigation PNGs are unchanged.

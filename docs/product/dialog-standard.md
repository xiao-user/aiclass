# 通用异形弹窗

2026-11-05 按用户参考图统一所有居中的确认、删除、编辑、设置和护眼提醒弹窗。按钮复用已有 `AppButton`，默认 M，继续使用当前语义色与危险操作红色。短提示标题与说明居中，表单内容保持自己的阅读对齐。

## 拆分结构

| 部分 | 职责 | 适配方式 |
|---|---|---|
| `AppDialog` / `AppDialogPanel` | 通用入口、标题、说明、内容、操作及路由动画 | 原调用参数兼容；护眼等非路由浮层共用 Panel |
| `AppDialogFrame` | 蓝色后层、白色异形主体、IP 与可选顶部槽位 | 轮廓按实际宽高绘制，角色保持比例；低矮视口用小号装饰 |
| `AppDialogShape` | 大圆角及一高一低的柔和顶部肩线 | 程序路径，不使用整张弹窗背景图片，不缩放正文 |
| 阅读内容 | 标题、说明和自定义表单 | 随内容增高，有高度上限时滚动；标题、说明不截断 |
| `AppDialogActions` | 原有标准按钮的布局 | 有空间时等宽并列；窄窗或大字号时纵排；长标签可以换行 |
| `dialog-companion.png` | 原创白蓝助手半身与双手 | 单独透明 PNG，只叠在顶部，不承载文字或按钮，不读屏 |

普通确认默认「描边取消＋实心确认」。危险确认仍为红色实心确认，不以装饰颜色取代操作语义。返回值、点击遮罩、不可关闭选项、根导航、焦点与减少动态效果保留原有机制。

## 使用

```dart
AppDialog(
  title: '保存个人解析',
  message: '原答案会保留。',
  content: form,
  actions: [cancelButton, saveButton],
)
```

`header` 是可选顶部标记，`illustration` 可替换角色；不传则使用通用 IP，不自动添加第二标题或劝留文案。正文、表单与按钮均为真正的控件。不要把整张参考图或已经带字、带按钮的图当作背景。

确认类最大宽 480，表单类可用 `AppSizes.dialogWide` 640；窗口更窄时让出边距，键盘打开后按剩余高度约束。常规高度下阅读区滚动而操作区保留；极矮窗口中允许整个正文和操作区一起滚动，避免长按钮挤出可用区域。iPad 横屏弹出软键盘时剩余高度常会落进后一种；两种排法来回切换（键盘升起或收起、转屏、字号变化）时正文和表单原样保留，正在输入的框不丢焦点，键盘不会刚升起就被收回。内容槽适合自然高度的 Column、输入框或已有的 SingleChildScrollView；无界滚动内容请显式提供高度。

底部动作面板、判分反馈、菜单与提示条保留各自的位置和交互职责，不转为确认弹窗。

## 独立验收

```sh
cd apps/pad
flutter test --no-pub test/design_system/app_dialog_test.dart test/design_system/app_dialog_adaptive_test.dart
flutter test --no-pub test/design_system/app_dialog_adaptive_test.dart \
  --dart-define=DIALOG_VISUAL_PROOF=true \
  --dart-define=DIALOG_PROOF_DIR=/tmp/aiclass-dialog-proof
```

检查 iPad 横屏、竖屏、320 宽窄窗，130% 字号，长标题与说明、长按钮、编辑表单和软键盘。软键盘按真实顺序测：先点输入框让它获得焦点，再升起键盘（可用高度随之变小），断言还是同一个输入框、焦点和键盘都在；先设好键盘高度再输入，测不出换排法把输入框重建。确认、取消、遮罩关闭的返回值必须一致；危险动作保留危险色，护眼倒计时与继续按钮条件不变。截图验证角色不拉伸、手不挡正文、异形曲线随主体高度增长。

IP 的生成方式、完整提示词和来源见 [素材记录](dialog-companion-asset.md)。

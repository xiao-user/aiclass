# 鸿蒙适配策略

华为平板在国内份额第一（2026 年一季度约 33%），新款多为 HarmonyOS 5 及以上（纯血鸿蒙），不能直接安装安卓 APK。鸿蒙版计划在 M2 上线，但 **M1 起的每一行代码都按"能在鸿蒙上编译"来写**。

## 1. 为什么锁定 Flutter 3.35.7

- 华为与社区维护的 Flutter-OH（OpenHarmony 版 Flutter）截至 2026 年 8 月的稳定基线是 3.35
- iOS / 安卓用同一个基线开发，代码移植到鸿蒙时不需要"降级"语言特性和依赖
- `pubspec.yaml` 中的 `sdk: ">=3.9.0 <4.0.0"` 就是为此设定的，**不要随意抬高**
- Flutter-OH 升级到更新的基线后，再统一升级 Flutter 版本

## 2. 编码规则

1. 只使用 Dart 3.9 已有的语言特性（例如 Dart 3.10 的点号简写 `.center` 不能用）
2. 新增依赖前先确认：纯 Dart 包，或者该插件有 OpenHarmony 适配版本
3. 平台相关的能力都放在接口后面（`SecureStore`、`RecognitionRepository`、`InkController` 等），鸿蒙上只需要换实现
4. 本地数据库选 sembast（纯 Dart），不用依赖原生 SQLite 的方案
5. 图片处理用纯 Dart 的 `image` 包，在 isolate 中运行，各平台行为一致

## 3. 当前依赖清单

| 依赖 | 类型 | 鸿蒙情况 |
|---|---|---|
| flutter_riverpod、go_router、dio、freezed_annotation、json_annotation、sembast、image、math_expressions、flutter_math_fork、logging、uuid、crypto、intl、collection、path | 纯 Dart | 直接可用 |
| path_provider | 插件 | 有 OpenHarmony 适配版本 |
| camera | 插件 | 有 OpenHarmony 适配版本，需在适配时验证 |
| image_picker | 插件 | 有 OpenHarmony 适配版本，需在适配时验证 |
| webview_flutter | 插件 | 有 OpenHarmony 适配版本（基于 ArkWeb），需在适配时验证 |
| connectivity_plus | 插件 | 需在适配时确认；不可用时 `isOnlineProvider` 会退化为"在线"，不影响主流程 |
| flutter_secure_storage | 插件 | 需在适配时确认；不可用时为 `SecureStore` 写一个基于鸿蒙关键资产存储（Asset Store Kit）的实现 |
| native_ink | 同仓库插件（`packages/native_ink`） | 目前没有鸿蒙实现：鸿蒙上 `isAvailable` 返回 false，自动使用 Flutter 版画布，不影响功能；M2 补 Pen Kit 实现（见 [native-ink.md](native-ink.md)） |

"需在适配时验证"指：适配版本存在，但具体版本号与本工程的依赖版本是否匹配，要在 M2 开工时逐个确认。

## 4. M2 移植步骤

1. 安装 DevEco Studio 与 Flutter-OH SDK（OpenHarmony 社区维护的 Flutter 分支）
2. 在 `apps/pad` 中执行 `flutter create --platforms ohos .` 生成 `ohos/` 工程
3. 在 `pubspec.yaml` 中为需要适配的插件加入鸿蒙实现（通常以 `dependency_overrides` 或额外依赖的方式引入）
4. 逐个验证：相机拍题、相册、WebView 互动块、安全存储、网络状态
5. 核对界面大小：在华为平板上量出 1 个逻辑像素的实际大小，应约 0.19 mm（规则见 [02-pad-experience.md](../product/02-pad-experience.md) 第 3.3 节）；偏大就在鸿蒙原生层按同一规则调整，不要在页面里缩放
6. 签名、打包，在华为平板上跑完 M1 的全部验收用例

## 5. 鸿蒙特有能力（M2 以后）

| 能力 | 用途 |
|---|---|
| Pen Kit（手写笔服务） | 给 `packages/native_ink` 补鸿蒙实现，草稿纸和手写提问获得更低的书写延迟（iPad、安卓已用原生组件） |
| 平行视界 / 分屏 | 布局已按窗口宽度适配，需实测各分屏比例 |
| 华为账号 | 家长登录（可选） |
| 健康使用设备 / 儿童模式 | 与系统级的时长管控配合 |

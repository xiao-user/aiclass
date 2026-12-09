# 课堂大屏（老师端）

教室大屏上的老师端：Electron + TypeScript，界面用 React，构建用 electron-vite。设计见 [docs/classroom](../../docs/classroom/README.md)，技术栈的取舍见 E 的 ADR-6、ADR-8；进展看 [I 第 6 节](../../docs/classroom/I-plan-m1-m2.md)。

现在有：中枢（学生平板连进来的服务，在主进程里）、上课的整套界面（开课、名册、加入、检查全班 / 随堂练、收卷、揭晓、抢答、计时、点名、报告、看作答、置顶工具条）、画布（Excalidraw + 教学工具，可以投到学生平板）。**2026-11-12 起先只做 macOS 版**，Windows（安装包、防火墙规则、希沃白板上的验证）暂停。

窗口、课堂流程和协议入口见[课堂大屏](../../docs/classroom/README.md)。

## 命令

```bash
cd apps/board && make setup
```

```bash
cd apps/board && npm run check
```

`check` 依次跑格式、lint、类型检查、构建、测试。CI 里是根目录的 `make ci-board`。

`make setup` 不下载 Electron 二进制（约 100 MB，检查用不到）。要运行界面，先下载一次再启动（开发模式，会开窗口）：

```bash
cd apps/board && node node_modules/electron/install.js && npm run dev
```

无界面的端到端测试（真的启动打包好的界面，但不显示窗口；Dart 模拟 6 个学生从开课点到下课，最后检查结果和控制台报错）：

```bash
cd apps/board && npm run build && DART=~/development/flutter/bin/dart npx tsx e2e/board.e2e.ts /tmp/aiclass-shots
```

## 安装 Central 图标

在 `apps/board/.env.local` 填入 `CENTRAL_LICENSE_KEY`，文件不存在时从 `.env.example` 复制。然后在 `apps/board` 下运行 `npm run icons:install`。安装成功后重启开发进程或重新构建，页面图标就会切换为 Central。`npm ci` 会重建依赖目录，之后可再次运行图标安装命令。没有安装授权包的开发环境使用备用图标。

## macOS 版

```bash
cd apps/board && npm run dist:mac
```

产物是 `dist/mac-arm64/AIClass 课堂大屏.app`（Apple 芯片）。没有用开发者证书签名，打完包整体做了 ad-hoc 签名，只适合在打包的这台 Mac 上用（发给别人要正式签名和公证）。

第一次打开会遇到几个系统询问，都属正常：

- **"是否允许接受传入的网络连接"**：点「允许」，学生平板才连得进来（每次重新打包后可能再问一次）
- **钥匙串**：名册和本机密钥用系统钥匙串加密保存，可能问一次是否允许访问
- **屏幕录制**：第一次用"截屏出题"时要在「系统设置 → 隐私与安全性 → 屏幕录制」里允许

窗口按 86 寸大屏的比例排版（`AICLASS_SCREEN_INCHES` 可改，例如 `AICLASS_SCREEN_INCHES=27 open "dist/mac-arm64/AIClass 课堂大屏.app"`）。数据在 `~/Library/Application Support/AIClass 课堂大屏/hub/`。

## 在这台 Mac 上试一节课

1. 打开 `AIClass 课堂大屏.app` → 导入名册（每行"座号 姓名"）→ 上课，右边出现二维码
2. 学生端任选一种：
   - **模拟学生**（命令行，不开窗口）：点二维码下面的「复制加入链接」，然后

     ```bash
     cd packages/classroom-protocol/dart && ~/development/flutter/bin/dart run bin/classroom_sim.dart --students 6 --link '粘贴链接'
     ```

     模拟学生会自动报座号 1～6、随机作答、抢答；在大屏上逐个点「确认」
   - **iOS 模拟器里的学生端 App**：模拟器没有相机，在课堂页里粘贴「复制加入链接」得到的链接（模拟器和 Mac 共用剪贴板）
   - **真的 iPad**（和 Mac 连同一个 Wi-Fi）：学生端 App 里扫大屏上的二维码。要先装上带课堂模式的新版学生端
3. 检查全班 → 发题 → 收卷 → 揭晓；工具栏里有抢答、点名、计时、画布、报告

## 题库（课前备好的题）

开课页「题库 → 设置」填网关地址和大屏令牌（令牌加密存在本机，界面上不回显）：

- 本机开发用的网关：地址 `http://localhost:8787`，开发模式（`AUTH_MODE=dev`）不用令牌
- 正式网关：令牌要写在网关的 `AUTH_BOARD_TOKENS` 里（学生的令牌取不了答案，返回 403）

出题时点「从题库选」：选年级和知识点，翻选择题或填空题，勾几道放进来。答案键从网关的 `POST /v1/classroom/keys` 取（ai-protocol.md 4.14），配图存进中枢；数据集解析印证过的答案标"答案已印证"，其余标"答案没核验"，老师勾"核对过"才算进学生的学情。网关是 2026-11-12 之前启动的，要重启后才有这个接口，否则这里提示"网关上没有这个接口"。

## 打包安全

打包配置在 `electron-builder.yml`：主进程运行时只带 `dependencies` 里的包，界面的依赖都在 `devDependencies`（已打进 `out/renderer`）。目录分层边界与界面约定由 `eslint.config.mjs` 与 `test/static-rules.test.ts` 自动检查。

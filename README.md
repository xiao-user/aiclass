# AI 学习机

面向初中生的平板 AI 学习 App：卡题时，AI 一步步引导学生自己做出来（不直接给答案）；错题自动收进错题本，在快忘的时候安排复习。

- 产品与技术文档：[docs/README.md](docs/README.md)
- 学生端（Flutter）：[apps/pad](apps/pad)
- 教师端（Electron）：[apps/board](apps/board/README.md)
- AI 网关（Python）：[services/ai-gateway](services/ai-gateway/README.md)

## 仓库结构

```
aiclass/
├── docs/                 产品方案、Pad 交互规范、各功能落地方案、技术架构、AI 协议、鸿蒙适配
├── apps/
│   ├── board/            老师使用的课堂大屏（Electron，macOS / Windows）
│   └── pad/              学生使用的 Pad App（Flutter，iPad / 安卓平板，M2 起支持鸿蒙）
├── packages/
│   └── native_ink/       原生低延迟手写插件（iPad PencilKit / 安卓 Jetpack Ink），可被其他 Flutter 工程复用
├── services/
│   └── ai-gateway/       AI 网关（Python）：通用 AI 运行时、引导讲题、题目识别
└── CLAUDE.md             给 AI 编程助手的项目约定
```

以后新增的部分：`apps/parent/`（家长手机端）。

## 快速开始

### 1. 安装 Flutter 3.47.5

版本是 3.47.5（Dart 3.13.4）：界面组件库 forui 要求 Flutter 3.47 以上。它高于鸿蒙版 Flutter（Flutter-OH）的 3.35 基线，鸿蒙适配时再处理（见 [docs/tech/harmonyos.md](docs/tech/harmonyos.md)）。

国内网络建议使用镜像：

```bash
export PUB_HOSTED_URL=https://pub.flutter-io.cn
```

```bash
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
```

本机已安装在 `~/development/flutter`，把它加入 PATH：

```bash
echo 'export PATH="$HOME/development/flutter/bin:$PATH"' >> ~/.zshrc
```

### 2. 运行

```bash
cd apps/pad && flutter pub get
```

```bash
cd apps/pad && flutter run --dart-define=APP_ENV=dev
```

开发环境默认使用**模拟服务**，不需要后端就能完整体验：拍题（模拟器上点「使用示例题目」）→ 框题 → 识别确认 → 引导讲题 → 错题本 → 复习 → 家长模式。首次启动会填充 3 道示例错题和一些学习记录，方便查看各页面。

平台设置：iOS 只面向 iPad（`TARGETED_DEVICE_FAMILY = 2`），最低 iPadOS 15（Flutter 3.47 的要求），支持分屏和全部方向；安卓最低 7.0（minSdk 24），没有摄像头的平板也能安装。

常用命令（在 `apps/pad` 下）：

| 命令 | 作用 |
|---|---|
| `make gen` | 修改 freezed / json 模型后重新生成代码 |
| `make l10n` | 修改文案（`lib/l10n/arb/app_zh.arb`）后重新生成 |
| `make check` | 静态检查 + 全部测试（提交前必跑） |
| `make run-remote API_BASE_URL=...` | 连接真实 AI 网关 |

仓库根目录提供同 CI 一致的维护入口：`make ci-generated ci-pad ci-gateway ci-ink ci-tooling`（生成检查必须先于其他 Flutter 任务）；平台构建为 `ci-android`、`ci-ios`、`ci-ios-integration` 和 `ci-image`。根目录 Makefile 的 `FLUTTER` / `DART` / `UV` / `PYTHON` 可指定工具路径。GitLab 使用 `.gitlab-ci.yml`，Runner 要求与验证范围见 [部署文档第 12 节](docs/tech/deployment.md#12-检查流水线2026-10-22)。

### 3. 连接真实的 AI 网关（可选）

网关的安装与配置见 [services/ai-gateway/README.md](services/ai-gateway/README.md)。启动后让 App 连接它：

```bash
cd services/ai-gateway && make dev
```

```bash
cd apps/pad && make run-remote API_BASE_URL=http://localhost:8787
```

不配置模型密钥也能跑：示例题按讲题脚本讲，其他题只讲"读懂题意"。

### 4. 当前默认决策

| 问题 | 决策 |
|---|---|
| 形态 | 装在现有平板上的 App（非自有硬件） |
| 首发 | 初中数学，人教版优先 |
| 市场 | 国内，使用已备案的国产模型 |

## 提交流程

每个任务一个分支，合并请求过了 CI 才进 `dev`。

```bash
make hooks                  # 每个克隆做一次：dev / main 上不能直接提交和推送
git switch -c task/<名字>    # 开始一个任务；几个会话同时改时，每个会话用自己的 worktree
make land                   # 提交后：按改动跑检查，推送分支并开一个指向 dev 的合并请求
```

`make land` 要求分支已包含最新的 `origin/dev`（不然先 `git rebase origin/dev`），也不能有没提交的改动；它跑的检查和 CI 是同一套 Make 目标（`check-*` 不装依赖，`ci-*` 先装再查）。

GitLab 上一次性设置：先注册带 `aiclass` 标签的 runner，再把 `dev` 设为保护分支（不允许直接推送），并在合并请求设置里勾选「流水线成功才能合并」。没有 runner 时别勾，不然所有合并请求都合不进去。

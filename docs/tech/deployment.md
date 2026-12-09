# 部署：把 AI 网关放到云上

开发环境可在本机运行网关。生产环境由腾讯云提供师生端的 HTTPS 入口，M1 Pro 继续提供 OCR 和语音能力。网关、已发布题库和练习归档可以先在腾讯云单机部署。跨网实时课堂需要独立验证入班、答卷和重连。

设计见 [ai-gateway.md](ai-gateway.md)，接口见 [ai-protocol.md](ai-protocol.md)。

## 1. 架构

```
平板 App ──HTTPS──▶ Caddy（自动证书）──▶ 网关（1 个进程，非 root，只读文件系统）──▶ 智谱 API
                                             │
                                             └─ /data 卷：识别图片（7 天）、备课缓存、用量、复核队列
```

- 一台服务器，`docker compose` 起两个容器：网关和 Caddy
- 模型密钥只放在服务器上的 `/opt/aiclass/gateway.env`，客户端里没有；平板只带网关的访问令牌
- **只跑一个网关进程**：会话、限流计数、正在备课的任务都在这个进程的内存里。重启会让进行中的讲题中断一下，客户端用 `restore` 接口恢复（[ai-protocol.md 4.8](ai-protocol.md)）；以后要多实例，先把会话和限流换成 Redis（[ai-gateway.md 5.7](ai-gateway.md)）

## 2. 选一台服务器

| 方案 | 备案 | 评价 |
|---|---|---|
| **香港 / 新加坡的轻量服务器**（阿里云、腾讯云都有） | **不需要** | **推荐**。到智谱（国内）延迟几十毫秒；能直接拉 Docker 镜像；域名不用备案，Caddy 自动申请 HTTPS 证书。2 核 2 GB 够用（网关常驻约 300 MB），一个月几十元，域名一年几十元，价格以云厂商页面为准 |
| 内地服务器 | 域名接入按云厂商要求备案 | 已有腾讯云实例可用公网 IPv4 和短期 IP 证书做内测。需核对实例防火墙规则，从外网实测 80 和 443 |
| 海外 PaaS（Fly.io 等） | 不需要 | 部署流程省事、自带 HTTPS，要国际信用卡；国内访问延迟高、偶尔不稳 |
| Serverless（Vercel、Cloudflare Workers 等） | — | **不适合**，评估后否决：网关的会话在内存里，备课是后台任务，讲题是几十秒的 SSE 长连接，都要求进程一直活着；Vercel 的域名在大陆也不稳定 |

买服务器、注册域名、填付款信息只能你自己做。

## 3. 一次性准备

1. 买好服务器（Ubuntu 22.04 / 24.04），记下公网 IP
2. 有域名的话，加一条 A 记录指向这个 IP（例如 `api.example.com`）
3. 安全组 / 防火墙只放行 22（SSH）、80、443
4. 在服务器上装 Docker：

```bash
curl -fsSL https://get.docker.com | sh                    # 海外、香港机器
curl -fsSL https://get.docker.com | sh -s -- --mirror Aliyun   # 内地机器
```

5. 配置发布账户的 SSH 公钥，从本机验证可以免密登录。服务器安装 Docker Compose 插件

## 4. 配置

维护者通过 SSH 公钥登录服务器。由有权限的运维账户预建 `/opt/aiclass`，授予发布账户读写权限。在服务器中参照 `services/ai-gateway/deploy/gateway.env.example` 创建 `/opt/aiclass/gateway.env`，权限设为 `600`。配置平板 `AUTH_TOKENS`、大屏 `AUTH_BOARD_TOKENS`、模型密钥与调用预算。正式网关镜像默认使用 `OCR_ENGINE=vlm`。启用 M1 整页文字行校准时，在服务器环境文件填写 `M1_OCR_URL` 和 `M1_OCR_TOKEN`。腾讯云与 FRP 同机时可用 `http://host.docker.internal:18790`，通道外部使用 HTTPS，令牌仅在网关和 OCR 服务之间使用。M1 超时会保留视觉模型给出的题框。

也可把 OCR 凭据以只读文件挂载到网关容器，并用 `M1_OCR_TOKEN_FILE` 指向容器内的路径。设置文件路径时优先取文件内容。文件不可读或为空会阻止网关启用该配置，修复文件或恢复上一版配置后再启动。

## 5. 发布

构建机从通过验证的 Git 提交打包 Linux amd64 镜像。发布包包含固定版本的网关、Caddy、Compose 配置、提交号和 SHA-256 校验单。

```bash
cd services/ai-gateway/deploy
./build-release.sh /tmp/aiclass-release
GATEWAY_DOMAIN=134.175.143.14 GATEWAY_RELEASE_DIR=/tmp/aiclass-release ./deploy.sh my-server
```

可传第二个参数给 `build-release.sh` 指定提交。省略 `GATEWAY_RELEASE_DIR` 时，`deploy.sh` 先在调用它的机器上从当前 Git 提交构建临时发布包。使用独立 SSH 配置可设置 `GATEWAY_SSH_CONFIG`。目标机核对文件摘要和镜像 ID，从包内加载镜像，复用 `aiclass` 的数据与证书卷，配置与密钥来自服务器环境文件。

切换前，脚本对正在运行的网关做备份并校验 Compose 与 Caddy 配置。启动后验证可信 HTTPS 健康响应和无凭据请求被拒绝。启动或验证失败时，用上一版 Compose 配置和容器镜像恢复服务，保留数据卷。涉及数据格式变化时，发布前在独立环境验证旧版可以读取切换后的数据。

使用公网 IPv4 内测时，`GATEWAY_DOMAIN` 直接填 IP，Caddy 经 80 端口的 HTTP-01 验证申请短期 IP 证书，客户端使用 HTTPS 443。公开入口上线前核对 DNS（域名模式）、访问控制及服务器地域的备案条件。部署后从校外用测试账号确认 HTTPS、鉴权、SSE、旧练习和配图，再试点一间教室。配置变更前保存旧配置，并定期在独立环境做备份还原。

## 6. 让平板连上去

正式包默认连接腾讯云 HTTPS。教师首次打开大屏时输入教师凭据和大屏网关凭据，验证后保存在系统加密存储。需要更新凭据时，用 `--configure-cloud` 启动大屏。`--local-classroom` 用于显式启动局域网课堂。学生在「我的 → 设置 → 学习服务」输入学生访问令牌，测试通过后存入系统加密存储。开发版仍可从开发者选项切换网关，学生正式包的网关地址可由构建配置指定。

平板经同一公网入口调用 AI 网关，实时课堂按入班二维码连接课堂服务。M1 在线时为整页识题提供题框校准，并承担语音转写。

隔离演练可将 Compose 绑定到回环地址，使用临时令牌并经 SSH 转发访问。公网 HTTPS 入口可使用域名，内测也可使用有可信证书的 IPv4。

## 7. 日常运维

| 事 | 怎么做 |
|---|---|
| 更新网关 | 验证候选提交后运行 `./deploy.sh`。在非上课时段切换，当前单机更新可能短暂中断会话 |
| 看日志 | `docker logs -f aiclass-gateway-1`（日志里是每次技能运行的 JSON 记录：模型、耗时、token、工具调用，不含访问令牌；题干可能出现在报错和复核记录里） |
| 看用量 | `GET /v1/admin/usage`：今天各客户端、各模型的调用次数和 token。每天一份文件在 `/data/usage/` |
| 看模型有没有出问题 | `GET /v1/admin/status` 里的 `model_problems`：每个出过错的模型最近一次的报错、是不是在冷却、是不是账户余额用完（智谱 429 code 1113「余额不足或无可用资源包」，不充值不会好；日志里也会有一条 ERROR，10 分钟最多一条）。学生那边只会看到"AI 暂时不可用"，不查就不知道原因 |
| 题库和配图 | 镜像里带着：题库 JSONL 约 4 MB + 配图 `figures/` 约 16 MB，一起放在 `/app/bank`。配图缺了网关照常启动，只是带图的题不进题库（日志里一条警告，写明缺了几道） |
| 看复核队列 | `GET /v1/admin/review`：AI 没把握、和题库答案对不上、备课失败的题。定期看，对不上的题可能是模型讲错了，也可能是题库答案有错 |
| 换令牌 | 在服务器上更新 `gateway.env`，重建网关容器后生效 |
| 备份 | `aiclass-backup.timer` 每天生成加密恢复包，包含网关 SQLite 快照、课堂数据和恢复所需的运行配置。`systemctl start aiclass-backup.service` 可手动执行，结果从该服务的 journal 查看 |

恢复包保存在腾讯云的 `/var/lib/aiclass-backups`，保留最近 30 份。主机只持有加密公钥，解密私钥单独保管。运维端可拉取密文，用 `python3 services/ai-gateway/deploy/cloud-backup.py restore --identity <私钥文件> <恢复包> <新目录>` 解密并核对哈希。网关的内层 `gateway.tar.gz` 用 `python -m aigateway.ops.backup restore` 还原并检查 SQLite，包含跨设备学习记录 `learning.sqlite3`。课堂在隔离实例中加载 `classroom` 目录及 `runtime.json` 记录的存储密钥，核对题组、题图和课堂历史。`runtime.json` 含服务凭据，演练结束后清理明文副本。
| 停服务 | `docker compose down`（数据卷保留） |

## 8. 安全

- `APP_ENV=prod` 时，网关要求 `AUTH_MODE=token` 且令牌足够长，否则拒绝启动；`/healthz` 只返回 `{"status":"ok"}`，不暴露模型和引擎配置
- 令牌比较用常数时间；同一个地址一分钟试错约 20 次令牌就被限流；每个客户端有请求限流和每日 token 预算（[ai-gateway.md 第 9 节](ai-gateway.md)）
- 容器用非 root 用户、只读文件系统（只有 `/data` 可写）、`no-new-privileges`；网关只在 compose 内部网络暴露，对外只有 Caddy 的 80 / 443
- 构建镜像时 `.dockerignore` 是白名单，`.env` 和密钥不会进镜像
- Caddy 限制上传体积，并且按 `X-Forwarded-For` 把真实客户端地址交给网关（`TRUST_PROXY=true`，只有 Caddy 能连到网关，所以可信）
- 令牌在 App 里存在钥匙串 / Keystore；但"装在平板里的令牌"终究可以被提取：它是内测阶段的门槛，不是账号体系。上线前换成按学生账号发的短期令牌（[ai-gateway.md 第 10 节](ai-gateway.md)）

## 9. 成本

- 服务器：几十元 / 月（香港轻量，2 核 2 GB）
- 模型：讲一道新题约 2 分钱，读一页题不到 1 分钱（[ai-gateway.md 第 9 节](ai-gateway.md)）；备课缓存让重复的题没有成本。一个学生每天讲 5 道新题约一毛钱
- 保护：`DAILY_TOKEN_BUDGET` 设上限，超了只会拒绝新的识题和讲题

## 10. 合规提醒

云上网关会保存学生拍的图片（7 天，用于排查问题）、复核队列里的题干和用量记录，进入"处理未成年人个人信息"的范围。正式面向学生之前，按 [01-overview.md 的合规清单](../product/01-overview.md)逐条确认：生成式 AI 服务备案、未成年人模式与监护人同意、教育移动应用备案、隐私政策里写明图片保留期限。

## 11. 验证状态

- **已验证**：用和镜像相同的安装方式（`uv sync --frozen --no-dev --no-editable`，只装运行依赖）在一个干净的环境里起了 `APP_ENV=prod` 的网关，检查了：没有令牌 401、有令牌能讲题（SSE）、管理接口、学生令牌进不了管理接口、`/healthz` 不暴露配置、限流返回 429 + `Retry-After`。
- **2026-12-06 腾讯云演练**：通过 SSH 导入已实测的 Linux x86_64 镜像，核对传输校验值及镜像 ID。在独立的 `aiclass-staging` Compose 项目中验证回环 HTTPS、平板与大屏鉴权、13 MiB 旧归档上传、配图读取和 SQLite 备份还原。演练使用模拟配置与合成数据，公网域名和真实模型待验证。
- **2026-12-06 公网 IP 与 M1 演练**：用 HTTP-01 取得 Let's Encrypt IP 证书。放行腾讯云实例的 TCP 443 后，从外网验证证书及健康接口。归档列表无令牌返回 401，平板令牌返回 403，大屏令牌返回 200。升级前后归档索引一致。新网关镜像在腾讯云容器内经现有 FRP 调用 M1，识别三行合成公式并返回坐标。整页识题用模拟视觉模型验证了 OCR 校准，以及 M1 不可达时保留原题框。演练期间 FRP 曾断线并重新注册。常驻测试网关用模拟识题配置，真实模型及跨网课堂仍需实测。
- **2026-12-06 固定版本发布包演练**：在腾讯云临时 Compose 项目中从包内离线加载两份 amd64 镜像，核对摘要，验证 Caddy 与网关启动、回环 HTTPS、匿名鉴权拒绝、测试账号通过和备份。包损坏、镜像不匹配和健康检查失败的回退路径由故障注入覆盖。
- **2026-12-07 公网真实模型**：腾讯云网关启用项目 `.env` 中的智谱配置。从公网 HTTPS 验证真实识题、讲题和答疑，测试整页图片经 M1 OCR 读取两行并识别两题。公网语音转写接口已用合成语音验证，学生端录音入口待接入。现有网关和归档鉴权及数据卷继续使用，切换前的服务器环境配置已保留供回退。课堂和题组的独立部署见[全量公网迁移方案](public-cloud-migration.md#2026-12-07-腾讯云上线)。
- **2026-12-07 学习记录同步发布**：网关镜像 `aiclass-gateway:5793b54b7cab5d8b59f40fb0e1fcb56df82ec1a1` 加入账号学习记录、游标增量拉取、墓碑删除和清除代次。候选容器先在独立数据卷验证写入、恢复、清除、旧代次拒绝及大屏权限，再切换现有数据卷。切换后验证了公网 `whoami`、学习记录读取和课堂健康。M1 OCR 和语音在切换前已验证。发布后的加密恢复包已还原并检查 `learning.sqlite3`。
- **2026-12-07 清除请求修复**：网关镜像 `aiclass-gateway:learning-clear-20261207` 绑定学生账号与同步代次，允许在确认丢失后安全重试。腾讯云当前网关和课堂容器均使用 `unless-stopped`。试点主机用版本目录内的 `compose-staging` 更新网关，发布后该脚本指向当前镜像。


## 12. 检查流水线（2026-10-22）

代码托管使用 GitLab，主入口为根目录 .gitlab-ci.yml；原 GitHub Actions 配置沿用同一组 Make 目标，避免两套检查漂移。核查时项目无 Runner、历史流水线或自定义 CI 路径，因此配置文件验证与远端实际运行须分开报告。

检查不部署、不调用真实模型、不依赖开发者 .env。快检覆盖客户端、网关、原生笔 Dart 包；生成检查先取产物快照，再安装依赖和运行生成器（包含新增/删除文件），不把既有工作区差异当成新漂移。`pub get` 本身会生成本地化代码，不能提前运行；同一检出中的生成检查必须先于其他 Flutter 任务。Android 执行原生单测与构建；iOS 在 macOS 上执行无签名模拟器构建和确定性原生集成检查；镜像检查实际产物启动、健康和连接检测接口。

Runner 预装 Make、Bash、Flutter 3.47.5、Python 3.12、uv 0.8.22，并把命令放进 PATH。Flutter、uv 版本不符或版本查询自身失败会阻断检查。Docker 构建同样固定 uv 0.8.22。默认使用项目约定的 Flutter 国内镜像，可通过环境变量覆盖；锁文件不允许因镜像切换而漂移。缓存只保留下载内容，按 Runner 和工具版本隔离，不缓存 .env、密钥、工作目录或运行时数据。

| Runner 标签（全部匹配） | 任务 | 附加条件 |
|---|---|---|
| `aiclass` | tooling、gateway、pad、native-ink、generated | 上述基础工具链 |
| `aiclass`、`android` | android | Android SDK、已接受许可证、兼容的 JDK；本机验证使用 JDK 25.0.1 |
| `aiclass`、`macos` | ios | macOS、Xcode 与 iPad 模拟器 runtime；本机验证使用 Xcode 26.6 |
| `aiclass`、`docker` | gateway-image | 可用 Docker daemon、Python 3；镜像映射随机 localhost 端口 |
| `aiclass`、`windows` | board-windows（手动） | Node ≥ 22.18，PowerShell，有独立桌面会话的 Windows x64 |

大屏候选包由同一次构建产出 Windows x64 安装器和应用目录。流水线运行目录中的已打包应用，验证发题、模拟平板作答、收卷和统计，保存截图和 `candidate.json`。该文件记录提交和两份产物的 SHA-256。将通过验证的安装器先发到一间教室试装，确认安装升级和现场操作后再扩大范围，保留上一版安装器供回退。

iOS Runner 必须提供 `IOS_SIMULATOR_ID`（通过 `xcrun simctl list devices available` 选取该 Runner 的专用 iPad 模拟器 UUID），并在 Simulator 的 I/O → Keyboard 中关闭该设备的 Connect Hardware Keyboard，让软件键盘可见。`ci-ios-integration` 等待其启动后执行 `integration_test/`；不提供 UUID 时明确失败。每个并发 iOS 作业应有独立模拟器及检出，避免相互重装 App。集成测试使用程序笔画与模拟服务，不证明实体 Apple Pencil、手掌误触或真实模型效果。

本地在仓库根目录使用 `make ci-generated ci-tooling ci-pad ci-gateway ci-ink`，平台检查用 `make ci-android ci-ios ci-ios-integration ci-image`，执行与 CI 相同的命令。工具不在 PATH 时覆盖 `FLUTTER`、`DART`、`PYTHON`、`UV`。故障注入仅在隔离检出执行，确认分析、断言与生成漂移返回非零后撤销，不提交故障；远端尚未执行则标明待验证。启用远端需配置上述 Runner 并发布代码；本次没有注册 Runner、提交或推送用户工作区。

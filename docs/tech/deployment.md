# 部署：把 AI 网关放到云上

网关现在跑在开发者的 Mac 上，平板用局域网地址连它。这能用，但有四个限制：Mac 要开着、平板要和它在同一个 Wi-Fi、Mac 换了 IP 就连不上、网关谁都能用（没开令牌）。上云解决这些。

设计见 [ai-gateway.md](ai-gateway.md)，接口见 [ai-protocol.md](ai-protocol.md)。

## 1. 架构

```
平板 App ──HTTPS──▶ Caddy（自动证书）──▶ 网关（1 个进程，非 root，只读文件系统）──▶ 智谱 API
                                             │
                                             └─ /data 卷：识别图片（7 天）、备课缓存、用量、复核队列
```

- 一台服务器，`docker compose` 起两个容器：网关和 Caddy
- 模型密钥只放在服务器上的 `deploy/gateway.env`，客户端里没有；平板只带网关的访问令牌
- **只跑一个网关进程**：会话、限流计数、正在备课的任务都在这个进程的内存里。重启会让进行中的讲题中断一下，客户端用 `restore` 接口恢复（[ai-protocol.md 4.8](ai-protocol.md)）；以后要多实例，先把会话和限流换成 Redis（[ai-gateway.md 5.7](ai-gateway.md)）

## 2. 选一台服务器

| 方案 | 备案 | 评价 |
|---|---|---|
| **香港 / 新加坡的轻量服务器**（阿里云、腾讯云都有） | **不需要** | **推荐**。到智谱（国内）延迟几十毫秒；能直接拉 Docker 镜像；域名不用备案，Caddy 自动申请 HTTPS 证书。2 核 2 GB 够用（网关常驻约 300 MB），一个月几十元，域名一年几十元，价格以云厂商页面为准 |
| 内地服务器 | 域名要 ICP 备案才能用 80/443 访问，周期以周计 | 到智谱最快，但备案、拉 Docker 镜像（要换国内镜像源）都麻烦。不备案只能用 IP + HTTP，只适合自己试 |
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

5. 本机能用 SSH 登录服务器（`ssh root@服务器IP`），本机装了 `rsync`（macOS 自带）

## 4. 配置

在本机：

```bash
cd services/ai-gateway/deploy
cp gateway.env.example gateway.env
```

编辑 `gateway.env`（这个文件已被 `.gitignore` 忽略，**不要提交**）：

| 项 | 说明 |
|---|---|
| `AUTH_TOKENS` | 每台平板一个令牌，`标签:令牌`。用 `openssl rand -hex 16` 生成；少于 16 个字符网关拒绝启动 |
| `ADMIN_TOKEN` | 看用量和复核队列用，和学生令牌不同；不填就没有管理接口 |
| `LLM_ZHIPU_API_KEY` | 智谱密钥 |
| `MODEL_*` | 模型配置，样例里是 GLM-5.3-Flash 三档 |
| `DAILY_TOKEN_BUDGET` | 全站每天最多用多少 token，样例 300 万（约 5 元）。超了拒绝新的识题和讲题，先设保守一点 |
| `OCR_ENGINE` | 镜像里没有 PaddleOCR，保持 `vlm` |

## 5. 部署

```bash
cd services/ai-gateway/deploy
GATEWAY_DOMAIN=api.example.com ./deploy.sh root@服务器IP     # 有域名：自动 HTTPS
./deploy.sh root@服务器IP                                     # 没有域名：只开 http://服务器IP
```

脚本做的事：把构建镜像要用的文件用 rsync 传到服务器（本机的 `.env`、`.venv`、`data`、评测结果都不传），然后在服务器上 `docker compose up -d --build`。第一次构建要下载依赖，几分钟。

验证：

```bash
curl https://api.example.com/healthz                                           # {"status":"ok"}
curl -H "Authorization: Bearer 你的令牌" https://api.example.com/v1/whoami    # {"client":"ipad-liu"}
curl -H "Authorization: Bearer 管理令牌" https://api.example.com/v1/admin/status
```

## 6. 让平板连上去

两种方式，任选：

- **不用重装**：App 里「我的」→ 开发者选项 → 网关地址与令牌，填 `https://api.example.com` 和令牌，点「测试连接」，通过后保存（立即生效，重启后保持）
- 重新打包时写进去：`flutter build ios --release --dart-define=APP_ENV=dev --dart-define=USE_MOCK=false --dart-define=API_BASE_URL=https://api.example.com --dart-define=API_TOKEN=你的令牌`

之后平板不需要和 Mac 在同一个 Wi-Fi，Mac 也不用开着。

没有域名、只用 `http://服务器IP` 试一试时：iPad 可以直接连（iOS 的传输安全限制不管直接用 IP 的连接，和现在连 Mac 的局域网地址一样）；安卓的 debug / profile 包允许明文 HTTP，release 包不允许，要有域名 + HTTPS。令牌在明文 HTTP 上会被同一网络里的人看到，只适合自己试，别长期这样用。

## 7. 日常运维

| 事 | 怎么做 |
|---|---|
| 更新网关 | 本机改完代码，再跑一次 `./deploy.sh`（只重建改动的层，会话会中断一下） |
| 看日志 | `ssh 服务器 "cd /opt/aiclass/services/ai-gateway/deploy && docker compose logs -f gateway"`（日志里是每次技能运行的 JSON 记录：模型、耗时、token、工具调用，不含访问令牌；题干可能出现在报错和复核记录里） |
| 看用量 | `GET /v1/admin/usage`：今天各客户端、各模型的调用次数和 token。每天一份文件在 `/data/usage/` |
| 看模型有没有出问题 | `GET /v1/admin/status` 里的 `model_problems`：每个出过错的模型最近一次的报错、是不是在冷却、是不是账户余额用完（智谱 429 code 1113「余额不足或无可用资源包」，不充值不会好；日志里也会有一条 ERROR，10 分钟最多一条）。学生那边只会看到"AI 暂时不可用"，不查就不知道原因 |
| 题库和配图 | 镜像里带着：题库 JSONL 约 4 MB + 配图 `figures/` 约 16 MB，一起放在 `/app/bank`。配图缺了网关照常启动，只是带图的题不进题库（日志里一条警告，写明缺了几道） |
| 看复核队列 | `GET /v1/admin/review`：AI 没把握、和题库答案对不上、备课失败的题。定期看，对不上的题可能是模型讲错了，也可能是题库答案有错 |
| 换令牌 | 改 `gateway.env` 里的 `AUTH_TOKENS`，再 `./deploy.sh`；被换掉的令牌立即失效 |
| 备份 | 数据卷 `gateway-data`。备课缓存丢了只是重新备课；用量和复核队列值得备份 |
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
- **未在本机验证**：Dockerfile、docker compose、Caddy。开发机（Mac）上的 Docker 引擎（colima）没有启动，首次启动还要下载虚拟机镜像，没有擅自去下。第一次在服务器上部署时，先 `docker compose build` 看一遍构建输出；`make docker-build`（本机装了 Docker 时）也可以先试。

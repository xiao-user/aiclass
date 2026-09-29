# AI 网关

AI 学习机的服务端：通用 AI 运行时（harness）、引导讲题、题目识别。设计见 [docs/tech/ai-gateway.md](../../docs/tech/ai-gateway.md)，接口见 [docs/tech/ai-protocol.md](../../docs/tech/ai-protocol.md)。

## 快速开始

需要 [uv](https://docs.astral.sh/uv/)（Python 3.12 由 uv 自动安装）。

```bash
cd services/ai-gateway && make setup
```

```bash
cd services/ai-gateway && make dev
```

默认监听 `http://localhost:8787`。不配置任何模型也能运行（离线模式）：示例题按讲题脚本讲，其他题只讲"读懂题意"。

识题引擎（PaddleOCR，约 1 GB）按需安装：

```bash
cd services/ai-gateway && make setup OCR=1
```

配置模型：复制 `.env.example` 为 `.env`，填入服务商密钥和各档位的模型。

## 让 App 连接本地网关

```bash
cd apps/pad && make run-remote API_BASE_URL=http://localhost:8787
```

## 常用命令

| 命令 | 作用 |
|---|---|
| `make setup` | 安装依赖（`OCR=1` 同时安装识题引擎） |
| `make dev` | 本地启动，改代码自动重载 |
| `make check` | ruff 检查 + 全部测试（提交前必跑） |
| `make format` | 自动修正格式 |

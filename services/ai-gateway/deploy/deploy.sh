#!/usr/bin/env bash
# 把网关部署（或更新）到一台已经装好 Docker 的服务器。
#   ./deploy.sh root@1.2.3.4                    # 默认部署到 /opt/aiclass
#   ./deploy.sh root@1.2.3.4 /srv/aiclass
#   GATEWAY_DOMAIN=api.example.com ./deploy.sh root@1.2.3.4
# 需要先在本目录准备好 gateway.env（复制 gateway.env.example 填写）。
set -euo pipefail

HOST="${1:?用法：$0 <ssh 目标，例如 root@1.2.3.4> [远端目录]}"
DIR="${2:-/opt/aiclass}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../../.." && pwd)"

if [ ! -f "$HERE/gateway.env" ]; then
  echo "没有 $HERE/gateway.env：先复制 gateway.env.example 并填好密钥、令牌" >&2
  exit 1
fi
if grep -q '换成' "$HERE/gateway.env"; then
  echo "gateway.env 里还有没替换的占位令牌（含\"换成\"）" >&2
  exit 1
fi

ssh "$HOST" "mkdir -p '$DIR/services/ai-gateway' '$DIR/apps/pad/assets'"
# 只传构建镜像要用的文件（本地的 .env、.venv、data、评测结果都不传）
rsync -az --delete \
  --exclude '.venv' --exclude '__pycache__' --exclude '.pytest_cache' --exclude '.ruff_cache' \
  --exclude 'data' --exclude '/.env' --exclude 'evals/reports' \
  "$ROOT/services/ai-gateway/" "$HOST:$DIR/services/ai-gateway/"
rsync -az --delete "$ROOT/apps/pad/assets/data/" "$HOST:$DIR/apps/pad/assets/data/"
rsync -az "$ROOT/.dockerignore" "$HOST:$DIR/"
ssh "$HOST" "chmod 600 '$DIR/services/ai-gateway/deploy/gateway.env'"

ssh "$HOST" "cd '$DIR/services/ai-gateway/deploy' && GATEWAY_DOMAIN='${GATEWAY_DOMAIN:-:80}' docker compose up -d --build && docker compose ps"
echo "完成。检查：curl -s http${GATEWAY_DOMAIN:+s}://${GATEWAY_DOMAIN:-${HOST#*@}}/healthz"

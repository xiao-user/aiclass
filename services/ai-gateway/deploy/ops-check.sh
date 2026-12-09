#!/usr/bin/env bash
set -euo pipefail

ORIGIN=${AICLASS_ORIGIN:-https://134.175.143.14}
SSH_CONFIG=${GATEWAY_SSH_CONFIG:-$HOME/.ssh/aiclass-tencent.conf}
SSH_HOST=${GATEWAY_SSH_HOST:-aiclass-tencent}

echo "=== 1. Public HTTPS Health & Auth Gate ==="
for hp in /healthz /v2/healthz; do
  health_code=$(curl -sS -o /tmp/aiclass_ops_health -w '%{http_code}' "${ORIGIN}${hp}")
  echo "GET ${ORIGIN}${hp} -> HTTP ${health_code} $(cat /tmp/aiclass_ops_health)"
  rm -f /tmp/aiclass_ops_health
  test "$health_code" = "200"
done

for p in /v1/whoami /v2/auth/me; do
  code=$(curl -sS -o /dev/null -w '%{http_code}' "${ORIGIN}${p}")
  echo "GET ${ORIGIN}${p} (anon) -> HTTP ${code}"
  test "$code" = "401"
done

echo "=== 2. TLS Certificate Expiry ==="
host_only=${ORIGIN#https://}
host_only=${host_only%%/*}
echo | openssl s_client -servername "$host_only" -connect "${host_only}:443" 2>/dev/null |
  openssl x509 -noout -dates -subject || true

if [[ -f $SSH_CONFIG ]]; then
  echo "=== 3. Remote Containers, Memory, Disk & Backup Freshness ==="
  ssh -F "$SSH_CONFIG" -o BatchMode=yes "$SSH_HOST" 'set -euo pipefail
    sudo -n docker ps --format "table {{.Names}}\t{{.Image}}\t{{.Status}}"
    echo "--- Container Stats ---"
    sudo -n docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}\t{{.PIDs}}"
    echo "--- Disk & Memory ---"
    df -h / | tail -n 1
    free -h | grep -E "Mem:|Swap:"
    echo "--- Latest Encrypted Backups ---"
    ls -lht /var/lib/aiclass-backups 2>/dev/null | head -n 4 || echo "(no backup directory)"
  '
fi

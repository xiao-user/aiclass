#!/usr/bin/env bash
# 跨语言压测：命令行中枢（TypeScript）+ N 个模拟学生端（Dart），本机回环。
# 用法：apps/board/scripts/load-test.sh [学生数，默认 56] [轮数，默认 3]
set -euo pipefail
root="$(cd "$(dirname "$0")/../../.." && pwd)"
students="${1:-56}"
rounds="${2:-3}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
dart="${DART:-dart}"

(cd "$root/apps/board" && npx tsx scripts/hub-cli.ts --students "$students" --rounds "$rounds" --auto-confirm \
  --host 127.0.0.1 --address 127.0.0.1 --port 0 --link-file "$work/link" --data "$work/hub") > "$work/hub.log" 2>&1 &
hub=$!
for _ in $(seq 1 100); do [ -s "$work/link" ] && break; sleep 0.1; done
[ -s "$work/link" ] || { cat "$work/hub.log"; exit 1; }
(cd "$root/packages/classroom-protocol/dart" && "$dart" run bin/classroom_sim.dart --link "$(cat "$work/link")" --students "$students" --think-ms 1000)
wait "$hub"
grep -E '^(JOINED|STATS)=' "$work/hub.log"

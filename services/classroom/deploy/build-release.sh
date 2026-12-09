#!/usr/bin/env bash
set -euo pipefail

target=${1:?Usage: build-release.sh <new-release-directory>}
if [[ -e $target ]]; then
  printf '%s\n' 'Release directory already exists' >&2
  exit 1
fi

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
mkdir -m 700 "$target"
target=$(cd "$target" && pwd)
npm --prefix "$repo/apps/board" run classroom:build
cp "$repo/apps/board/out/classroom/service.mjs" "$target/"
cp "$here/"{Dockerfile,compose.yml,classroom.caddy} "$target/"
(
  cd "$target"
  shasum -a 256 service.mjs Dockerfile compose.yml classroom.caddy > SHA256SUMS
)

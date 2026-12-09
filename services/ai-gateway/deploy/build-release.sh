#!/usr/bin/env bash
set -euo pipefail

destination=${1:?用法：./build-release.sh <产物目录> [Git 提交]}
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
revision=$(git -C "$root" rev-parse --verify "${2:-HEAD}^{commit}")
platform=linux/amd64
gateway="aiclass-gateway:$revision"
caddy="aiclass-caddy:$revision"

mkdir -p "$(dirname "$destination")"
destination="$(cd "$(dirname "$destination")" && pwd)/$(basename "$destination")"
[[ ! -e $destination ]] || { printf '%s\n' "产物目录已存在：$destination" >&2; exit 1; }
scratch=$(mktemp -d "$(dirname "$destination")/.aiclass-build.XXXXXX")
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/source" "$scratch/bundle"

git -C "$root" archive "$revision" -- .dockerignore services/ai-gateway/Dockerfile \
  services/ai-gateway/{README.md,pyproject.toml,uv.lock,src,content} \
  services/ai-gateway/deploy/{Caddyfile,docker-compose.yml} apps/pad/assets/data |
  tar -xf - -C "$scratch/source"
deploy="$scratch/source/services/ai-gateway/deploy"
upstream=$(sed -n 's/^    image: ${GATEWAY_CADDY_IMAGE:-\(caddy:.*\)}$/\1/p' "$deploy/docker-compose.yml")
[[ $upstream =~ ^caddy:[^[:space:]@]+@sha256:[0-9a-f]{64}$ ]] ||
  { printf '%s\n' 'Compose 缺少固定摘要的 Caddy 镜像' >&2; exit 1; }

docker buildx build --platform "$platform" --load --tag "$gateway" \
  --label "org.opencontainers.image.revision=$revision" \
  --build-arg "PIP_INDEX_URL=${PIP_INDEX_URL:-https://mirrors.aliyun.com/pypi/simple/}" \
  --file "$scratch/source/services/ai-gateway/Dockerfile" "$scratch/source"
docker pull --platform "$platform" "$upstream"
docker image tag "$upstream" "$caddy"

cp "$deploy/Caddyfile" "$deploy/docker-compose.yml" "$scratch/bundle/"
(
  cd "$scratch/bundle"
  printf '%s\n' "$revision" > revision
  docker image inspect --platform "$platform" --format '{{.Id}} {{.Architecture}}' "$gateway" "$caddy" > images
  docker image save --platform "$platform" --output images.tar "$gateway" "$caddy"
  shasum -a 256 revision images images.tar Caddyfile docker-compose.yml > SHA256SUMS
)
mv "$scratch/bundle" "$destination"
printf '%s\n' "$destination"

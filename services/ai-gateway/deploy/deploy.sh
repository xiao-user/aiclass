#!/usr/bin/env bash
set -euo pipefail

host=${1:?用法：GATEWAY_DOMAIN=<域名或 IPv4> ./deploy.sh <SSH 目标> [服务器部署目录]}
directory=${2:-/opt/aiclass}
domain=${GATEWAY_DOMAIN:?请设置公网网关域名或 IPv4 地址 GATEWAY_DOMAIN}
here=$(cd "$(dirname "$0")" && pwd)
remote_ssh=(ssh -o BatchMode=yes)
if [[ -n ${GATEWAY_SSH_CONFIG:-} ]]; then
  remote_ssh+=(-F "$GATEWAY_SSH_CONFIG")
fi

if [[ $domain =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]; then
  IFS=. read -r -a octets <<< "$domain"
  for octet in "${octets[@]}"; do
    if [[ ! $octet =~ ^(0|[1-9][0-9]{0,2})$ ]] || (( octet > 255 )); then
      printf '%s\n' 'GATEWAY_DOMAIN 不是有效的 IPv4 地址' >&2
      exit 1
    fi
  done
elif [[ ! $domain =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?)+$ || ! $domain =~ [a-zA-Z]$ ]]; then
  printf '%s\n' 'GATEWAY_DOMAIN 应为域名或 IPv4 地址' >&2
  exit 1
fi
if [[ ! $directory =~ ^(/[a-zA-Z0-9_-]+)+$ ]]; then
  printf '%s\n' '部署目录应为绝对路径，例如 /opt/aiclass' >&2
  exit 1
fi

scratch=$(mktemp -d "${TMPDIR:-/tmp}/aiclass-deploy.XXXXXX")
incoming=
cleanup() {
  rm -rf "$scratch"
  if [[ -n $incoming ]]; then
    "${remote_ssh[@]}" "$host" "rm -rf '$incoming'" || true
  fi
}
trap cleanup EXIT

bundle=${GATEWAY_RELEASE_DIR:-$scratch/release}
if [[ -z ${GATEWAY_RELEASE_DIR:-} ]]; then
  bash "$here/build-release.sh" "$bundle"
fi
payload=(revision images images.tar Caddyfile docker-compose.yml SHA256SUMS)
(cd "$bundle" && shasum -a 256 --check SHA256SUMS)
revision=$(<"$bundle/revision")
[[ $revision =~ ^[0-9a-f]{40}$ ]] || { printf '%s\n' '发布包的 Git 提交无效' >&2; exit 1; }
printf '发布提交 %s\n' "$revision"

upload=$("${remote_ssh[@]}" "$host" \
  "umask 077; test -r '$directory/gateway.env' && mkdir -p '$directory/releases' && mktemp -d '$directory/releases/.upload.XXXXXX'")
[[ $upload =~ ^"$directory/releases/.upload."[a-zA-Z0-9]+$ ]] || exit 1
incoming=$upload
tar -C "$bundle" -cf - "${payload[@]}" | "${remote_ssh[@]}" "$host" "tar -xf - -C '$incoming'"
"${remote_ssh[@]}" "$host" bash -s -- "$directory" "$incoming" "$revision" "$domain" < "$here/activate-release.sh"

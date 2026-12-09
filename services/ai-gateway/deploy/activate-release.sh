#!/usr/bin/env bash
set -euo pipefail

directory=$1
incoming=$2
revision=$3
domain=$4
release="$directory/releases/$revision"

exec 9>"$directory/release.lock"
flock -n 9 || { printf '%s\n' '另一次发布仍在运行' >&2; exit 1; }

engine=(docker)
if ! docker info >/dev/null 2>&1; then
  preserved=GATEWAY_DOMAIN,GATEWAY_ENV_FILE,GATEWAY_IMAGE,GATEWAY_CADDY_IMAGE
  preserved+=,GATEWAY_TLS_GLOBAL,GATEWAY_TLS_DIRECTIVES,GATEWAY_HTTP_PUBLISH,GATEWAY_HTTPS_PUBLISH
  engine=(sudo -n "--preserve-env=$preserved" docker)
  "${engine[@]}" info >/dev/null
fi
export GATEWAY_ENV_FILE="$directory/gateway.env"
export GATEWAY_IMAGE="aiclass-gateway:$revision"
export GATEWAY_CADDY_IMAGE="aiclass-caddy:$revision"

set_address() {
  export GATEWAY_DOMAIN=$1
  export GATEWAY_TLS_GLOBAL=""
  export GATEWAY_TLS_DIRECTIVES=""
  if [[ $1 =~ ^[0-9]+(\.[0-9]+){3}$ ]]; then
    GATEWAY_TLS_GLOBAL="default_sni $GATEWAY_DOMAIN"
    GATEWAY_TLS_DIRECTIVES='tls force_automate {
      issuer acme https://acme-v02.api.letsencrypt.org/directory {
        profile shortlived
        disable_tlsalpn_challenge
      }
    }'
  fi
}

verify_gateway() {
  local address=$1
  local endpoint=(--noproxy '*' --silent --show-error --max-time 8
    --connect-to "$address:443:127.0.0.1:443")
  curl "${endpoint[@]}" --fail --retry 3 --retry-all-errors \
    "https://$address/healthz" | grep -Fxq '{"status":"ok"}' &&
    [[ $(curl "${endpoint[@]}" -o /dev/null -w '%{http_code}' "https://$address/v1/whoami") == 401 ]]
}

set_address "$domain"
(
  cd "$incoming"
  sha256sum --check --strict SHA256SUMS
  [[ $(<revision) == "$revision" ]]
)
if [[ -e $release ]]; then
  cmp "$incoming/SHA256SUMS" "$release/SHA256SUMS"
  cmp "$incoming/Caddyfile" "$release/Caddyfile"
  cmp "$incoming/docker-compose.yml" "$release/docker-compose.yml"
fi

previous_gateway=$("${engine[@]}" ps -q --filter label=com.docker.compose.project=aiclass \
  --filter label=com.docker.compose.service=gateway)
previous_caddy=$("${engine[@]}" ps -q --filter label=com.docker.compose.project=aiclass \
  --filter label=com.docker.compose.service=caddy)
if [[ -n $previous_gateway || -n $previous_caddy ]]; then
  [[ -n $previous_gateway && -n $previous_caddy ]] ||
    { printf '%s\n' '当前服务不完整，无法验证回退基线' >&2; exit 1; }
  old_gateway=$("${engine[@]}" inspect --format '{{.Config.Image}}' "$previous_gateway")
  old_caddy=$("${engine[@]}" inspect --format '{{.Config.Image}}' "$previous_caddy")
  old_files=$("${engine[@]}" inspect --format '{{index .Config.Labels "com.docker.compose.project.config_files"}}' "$previous_gateway")
  old_domain=$("${engine[@]}" inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$previous_caddy" |
    sed -n 's/^GATEWAY_DOMAIN=//p')
  [[ -n $old_domain && -n $old_files ]]
  previous_compose=("${engine[@]}" compose -p aiclass)
  IFS=, read -r -a config_files <<< "$old_files"
  for file in "${config_files[@]}"; do
    [[ -r $file ]]
    previous_compose+=(-f "$file")
  done
  "${engine[@]}" exec "$previous_gateway" python -m aigateway.ops.backup now </dev/null
fi

"${engine[@]}" load -i "$incoming/images.tar"
actual=$("${engine[@]}" image inspect --platform linux/amd64 \
  --format '{{.Id}} {{.Architecture}}' "$GATEWAY_IMAGE" "$GATEWAY_CADDY_IMAGE")
[[ $actual == "$(<"$incoming/images")" ]] ||
  { printf '%s\n' '导入的镜像与发布清单不匹配' >&2; exit 1; }
candidate=("${engine[@]}" compose -p aiclass -f "$incoming/docker-compose.yml")
"${candidate[@]}" config --quiet
"${candidate[@]}" run -T --rm --no-deps --pull never caddy \
  caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile </dev/null

if [[ ! -e $release ]]; then
  mkdir "$incoming/config"
  cp "$incoming"/{SHA256SUMS,Caddyfile,docker-compose.yml} "$incoming/config/"
  mv "$incoming/config" "$release"
fi
compose=("${engine[@]}" compose -p aiclass -f "$release/docker-compose.yml")

rollback() {
  local failure=$?
  if (( failure == 0 )); then return; fi
  if [[ -z $previous_gateway ]]; then
    "${compose[@]}" stop gateway caddy || true
    exit "$failure"
  fi
  set_address "$old_domain"
  export GATEWAY_IMAGE=$old_gateway GATEWAY_CADDY_IMAGE=$old_caddy
  if "${previous_compose[@]}" up -d --no-build --pull never --wait --wait-timeout 90 </dev/null &&
    verify_gateway "$old_domain"; then
    printf '%s\n' '发布未通过验证，已恢复上一版本' >&2
  else
    printf '%s\n' '发布失败，上一版本还需人工检查' >&2
  fi
  exit "$failure"
}

trap rollback EXIT
"${compose[@]}" up -d --no-build --pull never --wait --wait-timeout 90 </dev/null
verify_gateway "$domain" || exit 1
printf '发布验证完成 %s\n' "$revision"

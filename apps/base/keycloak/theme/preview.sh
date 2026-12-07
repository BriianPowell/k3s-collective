#!/usr/bin/env bash
# Preview the "powell" login theme in a throwaway local Keycloak, so CSS edits do not roll the
# live Deployment (a content change there restarts Keycloak and takes SSO down for a minute).
#
# Not part of the cluster: kustomization.yaml lists theme files one by one, so this script is
# never mounted. It lays the files out the way deployment.yaml maps them, starts Keycloak with
# theme caching off, and you reload the browser after each edit.
#
#   ./preview.sh            then open http://localhost:8080/realms/master/account
#   PORT=8081 ./preview.sh  if 8080 is already in use
#   THEME=powell-violet ./preview.sh   preview the violet variant instead
#   http://localhost:8080/              the welcome (landing) page
#
# Once Keycloak is up the script sets the master realm to use the theme and switches on every
# login-page feature (Remember me, Forgot password, registration, GitHub and Google buttons with
# dummy credentials), so each page renders. The container keeps no data, so this runs again on
# every start. Set CONFIGURE=0 to skip it.
#
# Needs podman or docker, curl and jq. The admin login below is for this disposable container only.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
image="${KC_IMAGE:-quay.io/keycloak/keycloak:26.7.5}"
runtime="$(command -v podman || command -v docker)" || { echo 'need podman or docker' >&2; exit 1; }

# Same paths as the volumes block in deployment.yaml.
stage="$(mktemp -d)"
cfg_pid=''
cleanup() {
  [ -n "$cfg_pid" ] && kill "$cfg_pid" 2>/dev/null || true
  rm -rf "$stage" "$stage2"
}
trap cleanup EXIT
mkdir -p "$stage/login/resources/css" "$stage/login/resources/fonts" "$stage/login/resources/img"
cp "$here/theme.properties" "$stage/login/theme.properties"
for f in tokens win98 keycloak; do cp "$here/$f.css" "$stage/login/resources/css/$f.css"; done
cp "$here/w-95-sans-serif.woff2" "$stage/login/resources/fonts/w-95-sans-serif.woff2"
cp "$here/wallpaper.webp" "$stage/login/resources/img/wallpaper.webp"
cp "$here/favicon.ico" "$stage/login/resources/img/favicon.ico"
# Welcome page (server root), same paths as the welcome/ entries in deployment.yaml.
mkdir -p "$stage/welcome/resources/css" "$stage/welcome/resources/fonts" "$stage/welcome/resources/img"
cp "$here/welcome.properties" "$stage/welcome/theme.properties"
cp "$here/welcome-index.ftl" "$stage/welcome/index.ftl"
cp "$here/welcome.css" "$stage/welcome/resources/css/welcome.css"
cp "$here/w-95-sans-serif.woff2" "$stage/welcome/resources/fonts/w-95-sans-serif.woff2"
cp "$here/wallpaper.webp" "$stage/welcome/resources/img/wallpaper.webp"
cp "$here/favicon-png.bin" "$stage/welcome/resources/img/favicon.png"
# The "powell-violet" variant (parent=powell), mounted beside it.
stage2="$(mktemp -d)"
mkdir -p "$stage2/login/resources/css"
cp "$here/violet.properties" "$stage2/login/theme.properties"
cp "$here/violet.css" "$stage2/login/resources/css/violet.css"
chmod -R a+rX "$stage" "$stage2"

port="${PORT:-8080}"
base="http://localhost:${port}"

configure() {
  local token auth p
  for _ in $(seq 1 60); do
    [ "$(curl -s -o /dev/null -m 3 -w '%{http_code}' "$base/realms/master" || true)" = 200 ] && break
    sleep 3
  done
  token="$(curl -s -d client_id=admin-cli -d username=admin -d password=admin -d grant_type=password \
    "$base/realms/master/protocol/openid-connect/token" | jq -r .access_token)"
  auth="Authorization: Bearer $token"
  curl -s -o /dev/null -X PUT -H "$auth" -H 'Content-Type: application/json' \
    -d '{"loginTheme":"'"${THEME:-powell}"'","rememberMe":true,"resetPasswordAllowed":true,"registrationAllowed":true,"loginWithEmailAllowed":true}' \
    "$base/admin/realms/master"
  for p in github google; do
    curl -s -o /dev/null -X POST -H "$auth" -H 'Content-Type: application/json' \
      -d "{\"alias\":\"$p\",\"providerId\":\"$p\",\"enabled\":true,\"config\":{\"clientId\":\"x\",\"clientSecret\":\"x\"}}" \
      "$base/admin/realms/master/identity-provider/instances"
  done
  echo "Preview ready: $base/realms/master/account"
}

echo "Keycloak preview on ${base} (admin / admin). Ctrl-C to stop."
if [ "${CONFIGURE:-1}" = 1 ]; then
  configure &
  cfg_pid=$!
fi
"$runtime" run --rm -p "${port}:8080" \
  -e KC_BOOTSTRAP_ADMIN_USERNAME=admin -e KC_BOOTSTRAP_ADMIN_PASSWORD=admin \
  -e KC_SPI_THEME__WELCOME_THEME=powell \
  -v "$stage:/opt/keycloak/themes/powell:ro" \
  -v "$stage2:/opt/keycloak/themes/powell-violet:ro" \
  "$image" start-dev \
  --spi-theme--static-max-age=-1 --spi-theme--cache-themes=false --spi-theme--cache-templates=false

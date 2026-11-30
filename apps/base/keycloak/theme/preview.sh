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
#   (create or open any realm, set Realm settings > Themes > Login theme = powell)
#
# Needs podman or docker. The admin login below is for this disposable container only.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
image="${KC_IMAGE:-quay.io/keycloak/keycloak:26.7.5}"
runtime="$(command -v podman || command -v docker)" || { echo 'need podman or docker' >&2; exit 1; }

# Same paths as the volumes block in deployment.yaml.
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/login/resources/css" "$stage/login/resources/fonts" "$stage/login/resources/img"
cp "$here/theme.properties" "$stage/login/theme.properties"
cp "$here/powell.css" "$stage/login/resources/css/powell.css"
cp "$here/w-95-sans-serif.woff2" "$stage/login/resources/fonts/w-95-sans-serif.woff2"
cp "$here/wallpaper.webp" "$stage/login/resources/img/wallpaper.webp"
chmod -R a+rX "$stage"

port="${PORT:-8080}"
echo "Keycloak preview on http://localhost:${port} (admin / admin). Ctrl-C to stop."
"$runtime" run --rm -p "${port}:8080" \
  -e KC_BOOTSTRAP_ADMIN_USERNAME=admin -e KC_BOOTSTRAP_ADMIN_PASSWORD=admin \
  -v "$stage:/opt/keycloak/themes/powell:ro" \
  "$image" start-dev \
  --spi-theme--static-max-age=-1 --spi-theme--cache-themes=false --spi-theme--cache-templates=false

#!/usr/bin/env bash
# Preview the "powell" login theme in a throwaway local Keycloak, so CSS edits do not roll the
# live Deployment (a content change there restarts Keycloak and takes SSO down for a minute).
#
# Not part of the cluster: this script is never mounted. It renders the manifests with
# `kustomize build`, writes the theme files out the way deployment.yaml maps them, starts Keycloak
# with theme caching off, and you reload the browser after each edit. Edits to the CSS, templates
# and the vendored package file show up on the next run, with no list of files to keep in step.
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
# Needs podman or docker, curl, jq, kustomize and yq (mikefarah), e.g.
#   nix shell nixpkgs#kustomize nixpkgs#yq-go nixpkgs#jq -c ./preview.sh
# Both themes (powell and powell-violet) are mounted; THEME picks the login theme to preview. The admin login below is for this disposable container only.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
image="${KC_IMAGE:-quay.io/keycloak/keycloak:26.7.5}"
runtime="$(command -v podman || command -v docker)" || { echo 'need podman or docker' >&2; exit 1; }

# Stage the themes exactly as the Deployment mounts them: render the manifests, then for every
# theme volume write each ConfigMap key to its `path` under the volume's mount point. Nothing here
# lists files, so it cannot drift from kustomization.yaml and deployment.yaml.
# Under $HOME, which the podman or docker VM always shares: inside `nix shell` TMPDIR is empty, so a
# plain mktemp lands in /tmp (a symlink the VM does not reliably see).
mkdir -p "$HOME/.cache"
stage="$(mktemp -d "$HOME/.cache/keycloak-theme-preview.XXXXXX")"
cfg_pid=''
cleanup() {
  [ -n "$cfg_pid" ] && kill "$cfg_pid" 2>/dev/null || true
  rm -rf "$stage"
}
trap cleanup EXIT

manifests="$(kustomize build "$here/.." | yq ea -o=json '[.]')"

# One line per mounted file: mount point, ConfigMap name, key, path inside the theme.
mounts="$(jq -r '
  (.[] | select(.kind == "Deployment") | .spec.template.spec) as $pod
  | $pod.volumes[] | select(.name | startswith("theme-")) as $v
  | ($pod.containers[].volumeMounts[] | select(.name == $v.name) | .mountPath) as $mount
  | $v.configMap.items[] | [$mount, $v.configMap.name, .key, .path] | @tsv' <<<"$manifests")"

while IFS=$'\t' read -r mount cm key path; do
  dest="$stage$mount/$path"
  mkdir -p "$(dirname "$dest")"
  # Text files are in .data, binary ones (font, images) base64 in .binaryData.
  if jq -e --arg cm "$cm" --arg key "$key" \
    '.[] | select(.kind == "ConfigMap" and .metadata.name == $cm) | .data[$key]' <<<"$manifests" >/dev/null 2>&1; then
    jq -j --arg cm "$cm" --arg key "$key" \
      '.[] | select(.kind == "ConfigMap" and .metadata.name == $cm) | .data[$key]' <<<"$manifests" >"$dest"
  else
    jq -r --arg cm "$cm" --arg key "$key" \
      '.[] | select(.kind == "ConfigMap" and .metadata.name == $cm) | .binaryData[$key]' <<<"$manifests" |
      base64 --decode >"$dest"
  fi
done <<<"$mounts"
chmod -R a+rX "$stage"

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

theme_mounts=()
while read -r mount; do
  theme_mounts+=(-v "$stage$mount:$mount:ro")
done < <(cut -f1 <<<"$mounts" | sort -u)

echo "Keycloak preview on ${base} (admin / admin). Ctrl-C to stop."
if [ "${CONFIGURE:-1}" = 1 ]; then
  configure &
  cfg_pid=$!
fi
"$runtime" run --rm -p "${port}:8080" \
  -e KC_BOOTSTRAP_ADMIN_USERNAME=admin -e KC_BOOTSTRAP_ADMIN_PASSWORD=admin \
  -e KC_SPI_THEME__WELCOME_THEME=powell \
  "${theme_mounts[@]}" \
  "$image" start-dev \
  --spi-theme--static-max-age=-1 --spi-theme--cache-themes=false --spi-theme--cache-templates=false

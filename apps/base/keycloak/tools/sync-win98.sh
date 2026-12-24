#!/usr/bin/env bash
# Vendors the win98-theme file the Keycloak themes use into theme/vendor/win98-theme.css, at one
# exact version, and the same file for Homepage (apps/utilities/homepage/assets): the package's
# win98-classes.css (its tokens plus every opt-in class, nothing that restyles bare elements).
# Both Keycloak themes and Homepage load that single file.
#
#   ./sync-win98.sh 0.7.0
#
# Why a copy: kustomize's configMapGenerator can only read files inside this directory, and the
# login page should not depend on npm being reachable when a pod starts. The version is written in
# the banner at the top of the file. After running this, commit theme/vendor/ and push; Flux rolls
# Keycloak and Homepage because their ConfigMap names change with the content.
#
# The tarball comes from the npm registry and is checked against the registry's own sha512
# integrity value before anything is written. Needs curl, jq, tar and openssl.
set -euo pipefail

version="${1:?usage: sync-win98.sh <version>, e.g. 0.7.0}"
package='@briianpowell/win98-theme'
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

meta="$(curl -fsSL "https://registry.npmjs.org/${package}/${version}")"
tarball="$(jq -r .dist.tarball <<<"$meta")"
expected="$(jq -r .dist.integrity <<<"$meta")"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fsSL "$tarball" -o "$tmp/package.tgz"

actual="sha512-$(openssl dgst -sha512 -binary "$tmp/package.tgz" | openssl base64 -A)"
if [ "$actual" != "$expected" ]; then
  echo "integrity mismatch for ${package}@${version}: refusing to vendor it" >&2
  exit 1
fi

tar -xzf "$tmp/package.tgz" -C "$tmp" package/dist/win98-classes.css
# One copy per kustomization: kustomize cannot read files outside the directory it builds.
for dest in "$here/../theme/vendor/win98-theme.css" "$here/../../../utilities/homepage/assets/win98-theme.css"; do
  cp "$tmp/package/dist/win98-classes.css" "$dest"
  echo "vendored ${package}@${version}: win98-classes.css -> ${dest#"$here"/}"
done

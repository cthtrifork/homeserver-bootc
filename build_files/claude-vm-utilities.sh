#!/usr/bin/env bash
# Installs iron-proxy (the egress gateway, checksum-verified, see download-lib.sh) and, with mise, the dev tools in claude-vm/mise.toml.
set -euo pipefail

BIN_DIR="/usr/bin"
# shellcheck source=download-lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/download-lib.sh"
mkdir -p "$CACHE_DIR"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

log "Installing iron-proxy"
# The egress gateway. Under /usr/libexec (bin_t, so it runs unconfined and may connect upstream), next to the other claude-vm helpers.
IRON_PROXY_VERSION=v0.61.0 # renovate: datasource=github-releases depName=paradigmxyz/iron-proxy
ver="${IRON_PROXY_VERSION#v}"
IRON_PROXY_TGZ="$(tmp_name iron-proxy "$IRON_PROXY_VERSION" tar.gz)"
base="https://github.com/paradigmxyz/iron-proxy/releases/download/${IRON_PROXY_VERSION}"
download_if_missing "$IRON_PROXY_TGZ" "${base}/iron-proxy_${ver}_linux_amd64.tar.gz"
fetch "$work/iron-proxy.sum" "${base}/checksums.txt"
verify "$IRON_PROXY_TGZ" "iron-proxy_${ver}_linux_amd64.tar.gz" "$work/iron-proxy.sum"
mkdir -p "$work/iron-proxy" /usr/libexec/claude-vm
tar -xzf "$IRON_PROXY_TGZ" -C "$work/iron-proxy" iron-proxy
install -o root -g root -m 0755 "$work/iron-proxy/iron-proxy" /usr/libexec/claude-vm/egress-proxy

log "Installing mise"
# Installs the dev tools pinned in claude-vm/mise.toml. The binary itself is checksum-verified here; mise verifies the tools.
MISE_VERSION=v2026.11.15 # renovate: datasource=github-releases depName=jdx/mise
MISE_BIN="$(tmp_name mise "$MISE_VERSION" bin)"
base="https://github.com/jdx/mise/releases/download/${MISE_VERSION}"
download_if_missing "$MISE_BIN" "${base}/mise-${MISE_VERSION}-linux-x64"
fetch "$work/mise.sum" "${base}/SHASUMS256.txt"
verify "$MISE_BIN" "./mise-${MISE_VERSION}-linux-x64" "$work/mise.sum"
install -m 0755 "$MISE_BIN" "$work/mise"

log "Installing crane, hadolint, actionlint, shfmt, kubectl, helm, kustomize, kubeconform, flux and flux-schema with mise"
# Tools go to a throwaway data dir and only the binaries are copied into /usr/bin, so the image carries no mise and the
# files get the usual /usr/bin SELinux label. The download cache lives in the CI runner cache (CACHE_DIR), like the
# release binaries above.
# /root is a dangling symlink while the image builds, so mise's config and state dirs cannot live under ~: keep them in the work dir.
mkdir -p "$work/home"
export HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config" XDG_STATE_HOME="$work/home/.local/state"
export MISE_DATA_DIR="$work/mise-data" MISE_CACHE_DIR="$CACHE_DIR/mise" MISE_YES=1
# mise looks releases up through the GitHub API: use the workflow's token (build secret, read-only on public releases) when it is
# mounted, as github-release-url.sh does, so shared runner IPs do not hit the unauthenticated rate limit.
if [[ -s /run/secrets/github_api_token ]]; then
    GITHUB_TOKEN="$(cat /run/secrets/github_api_token)"
    export GITHUB_TOKEN
fi
MISE_GLOBAL_CONFIG_FILE="$(dirname "${BASH_SOURCE[0]}")/claude-vm/mise.toml"
export MISE_GLOBAL_CONFIG_FILE
"$work/mise" install
for tool in crane hadolint actionlint shfmt kubectl helm kustomize kubeconform flux flux-schema; do
    install -o root -g root -m 0755 "$("$work/mise" which "$tool")" "$BIN_DIR/$tool"
done

#!/usr/bin/env bash
# One-line entry point for the Proxmox VE host. Downloads this repository and runs host/main.sh.
#   bash -c "$(curl -fsSL https://raw.githubusercontent.com/lee-jinhwan/headscale-lxc/main/install.sh)"
set -Eeuo pipefail

main() {
  local repo=${HSLXC_REPO:-lee-jinhwan/headscale-lxc} ref=${HSLXC_REF:-main}
  command -v pct >/dev/null || { echo "Run this on a Proxmox VE host." >&2; exit 1; }
  HSLXC_TMP=$(mktemp -d)
  trap 'rm -rf "$HSLXC_TMP"' EXIT
  curl -fsSL "https://codeload.github.com/$repo/tar.gz/$ref" | tar xz -C "$HSLXC_TMP" --strip-components=1
  bash "$HSLXC_TMP/host/main.sh" "$@"
}

main "$@"

#!/usr/bin/env bash
# Entry point on the Proxmox VE host.
set -Eeuo pipefail
ROOT=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)
for f in lib/common lib/versions host/validate host/tui host/network host/settings host/container host/commands; do
  # shellcheck source=/dev/null
  . "$ROOT/$f.sh"
done

usage() {
  cat <<'EOF'
Usage: install.sh [command]
  (none)                        menu
  install                       create a new container
  upgrade [CTID] [version]      upgrade headscale
  upgrade-ui [CTID] [version]   upgrade Headplane
  status [CTID]                 show the status
  versions                      list the supported headscale versions
EOF
}

run() {
  local cmd=$1; shift
  case $cmd in
    install) cmd_install ;;
    upgrade) cmd_upgrade "$@" ;;
    upgrade-ui) cmd_upgrade_ui "$@" ;;
    status) cmd_status "$@" ;;
    versions) hs_versions ;;
    -h | --help) usage ;;
    *) usage; exit 2 ;;
  esac
}

((EUID == 0)) || die "run as root"
command -v pct >/dev/null || die "run this on a Proxmox VE host"
if (($#)); then run "$@"; else cmd_menu; fi

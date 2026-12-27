#!/usr/bin/env bash
# Entry point inside the container, installed as hs-manage.
set -Eeuo pipefail
export LC_ALL=C.UTF-8
ROOT=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)
for f in lib/common lib/versions ct/system ct/packages ct/config ct/setup ct/upgrade; do
  # shellcheck source=/dev/null
  . "$ROOT/$f.sh"
done

usage() {
  cat <<'EOF'
Usage: hs-manage <command>
  status                 versions, services, number of devices
  versions               supported headscale versions
  upgrade [version]      upgrade headscale (backup, trial run, automatic rollback)
  upgrade-ui <version>   upgrade Headplane
  backup                 write a backup to /var/backups/headscale
  apply                  after copying files by hand: convert, fix owners, check, start
EOF
}

cmd=${1:-}; shift || true
((EUID == 0)) || die "run as root"
case $cmd in
  setup) ct_setup "$@" ;;
  installed) installed ;;
  status) ct_status ;;
  versions) hs_versions ;;
  upgrade) ct_upgrade "$@" ;;
  upgrade-ui) ct_upgrade_ui "$@" ;;
  backup) ct_backup ;;
  apply) ct_apply ;;
  "" | -h | --help) usage ;;
  *) usage; exit 2 ;;
esac

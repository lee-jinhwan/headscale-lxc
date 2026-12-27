# Shared by the host and the container: versions, paths, messages.
HS_REPO=juanfont/headscale
HP_IMAGE=ghcr.io/tale/headplane
HP_DEFAULT=0.8.4                # tested Headplane version
MIN_HS=0.29.0                   # oldest version offered
HS_DEFAULT=0.30.0-beta.1        # used with YES=1 when no version is given

SELF=/usr/local/sbin/hs-manage
APP_DIR=/opt/headscale-lxc
CACHE=/var/cache/hs-manage
BACKUPS=/var/backups/headscale
CONF=/etc/headscale/config.yaml
ENVFILE=/etc/headscale/headscale.env
DB=/var/lib/headscale/db.sqlite
API=http://127.0.0.1:18081

# Settings passed from the host to the container
SETTINGS=(HS_VERSION HP_VERSION DOMAIN BASE_DOMAIN CF_TOKEN CF_ZONE ACME_EMAIL DERP PUBLIC_DERP ADMIN_ALLOW)

say()  { printf '\033[32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33m[!]\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[31m[x]\033[0m %s\n' "$*" >&2; exit 1; }
trap 'warn "failed at ${BASH_SOURCE[0]##*/}:$LINENO: $BASH_COMMAND"' ERR

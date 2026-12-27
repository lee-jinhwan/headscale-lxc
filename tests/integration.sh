#!/usr/bin/env bash
# Runs the installer in a systemd container on a Docker host, with stubbed Proxmox commands.
# Usage: DOCKER_CONTEXT=docker-vm tests/integration.sh
set -euo pipefail
cd "$(dirname "$0")/.."
NAME=${NAME:-hslxc-test}
cleanup() { docker rm -f -v "$NAME" >/dev/null 2>&1 || true; }
[[ ${KEEP:-0} == 1 ]] || trap cleanup EXIT
docker build -q -t hslxc-test - >/dev/null <<'EOF'
FROM debian:13
RUN apt-get update && apt-get install -y systemd systemd-sysv ca-certificates curl whiptail tmux
CMD ["/sbin/init"]
EOF
for scenario in 029 030; do
echo "##### scenario $scenario"
cleanup
# ACME points at localhost so that no certificate is ever requested
docker run -d --name "$NAME" --privileged --cgroupns=private --tmpfs /run --tmpfs /tmp:exec \
  --add-host acme-v02.api.letsencrypt.org:127.0.0.1 --add-host acme.zerossl.com:127.0.0.1 hslxc-test >/dev/null
COPYFILE_DISABLE=1 tar cf - --no-xattrs --exclude .git . | docker exec -i "$NAME" sh -c 'mkdir -p /src /stub/net/vmbr0/bridge /stub/net/vmbr1/bridge; tar xf - -C /src --no-same-owner; cp /src/tests/stubs/* /stub/; chmod +x /stub/*'
docker exec "$NAME" bash /src/tests/in-container.sh "$scenario"
done

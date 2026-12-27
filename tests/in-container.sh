#!/usr/bin/env bash
# Called by integration.sh inside the test container.
set -uo pipefail
export PATH=/stub:$PATH SYS_NET=/stub/net PVE_LXC=/stub/lxc
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
# lets the test start from an older release
sed -i 's/^MIN_HS=[^ ]*/MIN_HS=0.30.0-alpha.1/' /src/lib/common.sh
H="bash /src/host/main.sh"
TOKEN=test_token_0123456789abcdefghijklmnop

echo "### bad input is refused before anything is created"
YES=1 DOMAIN=hs.example.com IP=1.2.3.999/24 $H install; check "bad address" "[[ $? != 0 && ! -e /stub/created ]]"
YES=1 DOMAIN=ts.example.com BASE_DOMAIN=example.com IP=192.168.100.21/24 $H install; check "overlapping domains" "[[ $? != 0 && ! -e /stub/created ]]"

echo "### install"
YES=1 HS_VERSION=0.30.0-alpha.1 HP_VERSION=0.8.3 DOMAIN=hs.example.com CF_TOKEN=$TOKEN USE_CF=yes \
  ACME_EMAIL=me@example.com IP=192.168.100.21/24 $H install </dev/null >/tmp/out 2>&1
rc=$?; cat /tmp/out
check "install" "((rc == 0))"
check "services" 'systemctl is-active -q headscale headplane caddy'
check "token only in headscale.env" '[[ $(grep -rlF "$TOKEN" /etc /root /opt/headscale-lxc /stub /tmp 2>/dev/null) == /etc/headscale/headscale.env ]]'
check "headscale.env mode" '[[ $(stat -c %a%U /etc/headscale/headscale.env) == 600root ]]'
check "certificates configured" 'grep -q "zone: example.com" /etc/headscale/config.yaml'
check "e-mail" 'grep -q "email me@example.com" /etc/caddy/Caddyfile'

echo "### upgrade"
$H upgrade 105 0.30.0-beta.1 </dev/null; check "upgrade" "[[ $? == 0 && \$(hs-manage installed) == 0.30.0-beta.1 ]]"
$H upgrade-ui 105 0.8.4 </dev/null; check "Headplane upgrade" "[[ $? == 0 && \$(readlink /opt/headplane/current) == */0.8.4 ]]"
$H upgrade 105 0.30.0-alpha.1 </dev/null; check "downgrade refused" "[[ $? != 0 && \$(hs-manage installed) == 0.30.0-beta.1 ]]"
$H status 105
echo "failures: $fails"
exit "$((fails > 0))"

#!/usr/bin/env bash
# Called by integration.sh inside the test container.
set -uo pipefail
export PATH=/stub:$PATH SYS_NET=/stub/net PVE_LXC=/stub/lxc
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
H="bash /src/host/main.sh"
TOKEN=test_token_0123456789abcdefghijklmnop
HS_NEW=$(. /src/lib/common.sh; echo "$HS_DEFAULT")
HP_NEW=$(. /src/lib/common.sh; echo "$HP_DEFAULT")

derp_region() {  # the running server must know the own region, not just accept the file
  sed -i 's/^listen_addr:/metrics_listen_addr: 127.0.0.1:19090\n&/' /etc/headscale/config.yaml
  systemctl restart headscale; sleep 6
  curl -fsS -H 'Accept: application/json' http://127.0.0.1:19090/debug/derp | tee /tmp/derp | grep -q 'hs.example.com'; local rc=$?
  ((rc == 0)) || head -c 600 /tmp/derp
  sed -i '/^metrics_listen_addr:/d' /etc/headscale/config.yaml; systemctl restart headscale; sleep 4
  return $rc
}

if [[ ${1:-030} == 029 ]]; then
  V030=$($H versions | grep -m1 "^0\.30\.")   # 0.29 can only go to 0.30
  echo "### install 0.29"
  YES=1 HS_VERSION=0.29.9 DOMAIN=hs.example.com CF_TOKEN=$TOKEN IP=192.168.100.21/24 $H install </dev/null >/tmp/out 2>&1
  rc=$?; cat /tmp/out
  check "install 0.29.9" "((rc == 0))"
  check "0.29 key command shown" 'grep -q "headscale apikeys create" /tmp/out'
  check "token ignored" '! grep -rqF "$TOKEN" /etc /root'
  check "services" 'systemctl is-active -q headscale headplane caddy'
  check "own DERP region on 0.29" derp_region
  headscale users create alice >/dev/null 2>&1
  users() { sqlite3 /var/lib/headscale/db.sqlite 'select id,name from users'; }
  check "user created" '[[ $(users) == "1|alice" ]]'

  echo "### 0.29 -> 0.30 with a broken package: must roll back"
  D=headscale_${V030}_linux_$(dpkg --print-architecture).deb; C=/var/cache/hs-manage
  curl -fsSL -o /tmp/good.deb "https://github.com/juanfont/headscale/releases/download/v$V030/$D"
  dpkg-deb -R /tmp/good.deb /tmp/bad; printf '#!/bin/sh\nexit 1\n' >/tmp/bad/DEBIAN/postinst; dpkg-deb -b /tmp/bad "$C/$D" >/dev/null
  cp /etc/headscale/config.yaml /tmp/conf029
  $H upgrade 105 $V030 </dev/null; check "failure reported" "[[ $? != 0 ]]"
  check "back on 0.29.9" '[[ $(hs-manage installed) == 0.29.9 ]] && systemctl is-active -q headscale headplane caddy'
  check "0.29 configuration restored" 'cmp -s /tmp/conf029 /etc/headscale/config.yaml'
  check "data after rollback" '[[ $(users) == "1|alice" ]]'
  rm "$C/$D"

  echo "### 0.29 -> 0.30"
  $H upgrade 105 $V030 </dev/null; check "upgrade" "[[ $? == 0 && \$(hs-manage installed) == $V030 ]]"
  check "services after upgrade" 'systemctl is-active -q headscale headplane caddy'
  check "data after upgrade" '[[ $(users) == "1|alice" ]]'
  check "own DERP region on 0.30" derp_region
  $H status 105
  echo "failures: $fails"
  exit "$((fails > 0))"
fi

echo "### versions"
$H versions | tee /tmp/versions
HS_OLD=$(grep -xF -A1 "$HS_NEW" /tmp/versions | tail -n 1)   # the release before the default
check "0.29.0 is the oldest version" '[[ $(tail -1 /tmp/versions) == 0.29.0 ]]'
mkdir -p /tmp/noapi; printf '#!/bin/bash\n[[ $* == *api.github.com* ]] && exit 22\nexec /usr/bin/curl "$@"\n' >/tmp/noapi/curl; chmod +x /tmp/noapi/curl
PATH=/tmp/noapi:$PATH $H versions >/tmp/versions2
check "version list without the API" 'grep -qxF "$HS_NEW" /tmp/versions2 && [[ $(tail -1 /tmp/versions2) == 0.29.0 ]]'

echo "### bad input is refused before anything is created"
YES=1 DOMAIN=hs.example.com IP=1.2.3.999/24 $H install; check "bad address" "[[ $? != 0 && ! -e /stub/created ]]"
YES=1 DOMAIN=ts.example.com BASE_DOMAIN=example.com IP=192.168.100.21/24 $H install; check "overlapping domains" "[[ $? != 0 && ! -e /stub/created ]]"

echo "### install"
YES=1 HS_VERSION=$HS_OLD HP_VERSION=0.8.3 DOMAIN=hs.example.com CF_TOKEN=$TOKEN USE_CF=yes \
  ACME_EMAIL=me@example.com IP=192.168.100.21/24 $H install </dev/null >/tmp/out 2>&1
rc=$?; cat /tmp/out
check "install" "((rc == 0))"
check "template matches the CPU" 'grep -q "^pct create .*_$(dpkg --print-architecture).tar.zst" /stub/calls'
check "services" 'systemctl is-active -q headscale headplane caddy'
check "token only in headscale.env" '[[ $(grep -rlF "$TOKEN" /etc /root /opt/headscale-lxc /stub /tmp 2>/dev/null) == /etc/headscale/headscale.env ]]'
check "headscale.env mode" '[[ $(stat -c %a%U /etc/headscale/headscale.env) == 600root ]]'
check "certificates configured" 'grep -q "zone: example.com" /etc/headscale/config.yaml'
check "e-mail" 'grep -q "email me@example.com" /etc/caddy/Caddyfile'

echo "### upgrade"
$H upgrade 105 $HS_NEW </dev/null; check "upgrade" "[[ $? == 0 && \$(hs-manage installed) == $HS_NEW ]]"
$H upgrade-ui 105 $HP_NEW </dev/null; check "Headplane upgrade" "[[ $? == 0 && \$(readlink /opt/headplane/current) == */$HP_NEW ]]"
$H upgrade 105 $HS_OLD </dev/null; check "downgrade refused" "[[ $? != 0 && \$(hs-manage installed) == $HS_NEW ]]"
$H status 105
echo "### files copied from an older server"
mkdir -p /root/old/config /root/old/data
systemctl stop headplane headscale
cp /etc/headscale/{config.yaml,derp.yaml,extra-records.json} /root/old/config/
cp /var/lib/headscale/db.sqlite* /var/lib/headscale/*.key /root/old/data/
sed -i -e '1i disable_check_updates: false' -e 's/^    add_region_to_map:/    automatically_add_embedded_derp_region:/' \
  -e 's/^listen_addr:.*/listen_addr: 0.0.0.0:8080/' -e 's#^  - 127.0.0.1/32#  - 172.18.0.0/16#' /root/old/config/config.yaml
key=$(sha256sum </root/old/data/noise_private.key)
rm -f /var/lib/headscale/db.sqlite*
cp /root/old/config/* /etc/headscale/
cp /root/old/data/db.sqlite* /root/old/data/*.key /var/lib/headscale/
hs-manage apply; check "apply" "[[ $? == 0 ]]"
check "old keys converted" '! grep -qE "disable_check_updates|automatically_add|172.18|8080" /etc/headscale/config.yaml'
check "server key kept" '[[ $(sha256sum </var/lib/headscale/noise_private.key) == "$key" ]]'
echo "failures: $fails"
exit "$((fails > 0))"

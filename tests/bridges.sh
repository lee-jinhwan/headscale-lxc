#!/usr/bin/env bash
# Bridge detection with made-up networks. Needs neither Proxmox nor Docker.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/net"/{vmbr0,vmbr2,vmbr3}/{bridge,brif} "$T/net/vmbr0/brif/enp1s0" "$T/net/vmbr0/brif/tap100i0" "$T/net/fwbr100i0/bridge"
cat >"$T/bin/ip" <<'E'
#!/usr/bin/env bash
[[ -z ${DEV:-} ]] || echo "default via 10.0.0.1 dev $DEV proto kernel onlink"
E
cat >"$T/bin/ovs-vsctl" <<'E'
#!/usr/bin/env bash
[[ ${OVS:-1} == 1 ]] || exit 1
case "$*" in
  list-br) echo vmbr1 ;;
  "br-exists vmbr1") ;;
  "list-ports vmbr1") printf 'enp2s0\ntap100i1\nvlan1\n' ;;
  "port-to-br vlan1") echo vmbr1 ;;
  "get port vlan1 tag") echo "${TAG:-[]}" ;;
  *) exit 2 ;;
esac
E
cat >"$T/bin/whiptail" <<'E'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$T/menu"
n=$(wc -l <"$T/menu"); if ((n == 1)); then echo "${PICK1}" >&2; else echo "${PICK2:-}" >&2; fi
E
chmod +x "$T/bin"/*
export T PATH="$T/bin:$PATH" SYS_NET="$T/net"
fails=0
check() { if [[ $2 == "$3" ]]; then echo "PASS $1"; else echo "FAIL $1: got '$2', want '$3'"; fails=$((fails + 1)); fi; }
probe() (  # prints "bridge auto-tag"
  rm -f "$T/menu"
  . lib/common.sh; trap - ERR
  . host/validate.sh; . host/tui.sh; . host/network.sh
  BRIDGE=${BRIDGE:-} VLAN=${VLAN:-} AUTO_VLAN=${AUTO_VLAN:-}
  ask_bridge >/dev/null 2>&1; echo "$BRIDGE ${AUTO_VLAN:--} ${VLAN:--}"
)
names() ( . host/network.sh; bridge_names | paste -sd' ' - )

check "Linux and OVS bridges are listed" "$(names)" "vmbr0 vmbr1 vmbr2 vmbr3"
check "without OVS" "$(OVS=0 names)" "vmbr0 vmbr2 vmbr3"
check "host address on an OVS port" "$(YES=1 DEV=vlan1 probe)" "vmbr1 - -"
check "tagged OVS port" "$(YES=1 DEV=vlan1 TAG=20 probe)" "vmbr1 20 -"
check "host address on a Linux bridge" "$(YES=1 DEV=vmbr2 probe)" "vmbr2 - -"
check "VLAN interface on a bridge" "$(YES=1 DEV=vmbr2.30 probe)" "vmbr2 30 -"
check "unknown LAN is not guessed" "$(YES=1 DEV=eth9 probe)" ""
check "explicit bridge is accepted" "$(YES=1 DEV=eth9 BRIDGE=vmbr3 probe)" "vmbr3 - -"
check "missing bridge is refused" "$(YES=1 DEV=vlan1 BRIDGE=vmbr9 probe)" ""
check "placeholder asks again" "$(DEV=eth9 PICK1=- PICK2=vmbr2 probe)" "vmbr2 - -"
check "host tag is dropped on another bridge" "$(DEV=vlan1 TAG=20 VLAN=20 AUTO_VLAN=20 PICK1=vmbr2 probe)" "vmbr2 - -"
DEV=vlan1 PICK1=vmbr1 probe >/dev/null
check "LAN is preselected and labelled" "$(grep -c -- "--default-item vmbr1 .*vmbr0 ports: enp1s0  vmbr1 Proxmox's own network, ports: enp2s0 vlan1" "$T/menu")" 1
echo "failures: $fails"
exit "$((fails > 0))"

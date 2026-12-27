# Finds Linux and Open vSwitch bridges, and the one that carries the host's own network.
has_ovs()   { command -v ovs-vsctl >/dev/null; }
is_bridge() { [[ -e ${SYS_NET:-/sys/class/net}/$1/bridge ]] || { has_ovs && ovs-vsctl br-exists "$1" 2>/dev/null; }; }

bridge_names() {
  local p b
  {
    for p in "${SYS_NET:-/sys/class/net}"/*/bridge; do
      if [[ -e $p ]]; then basename "$(dirname "$p")"; fi
    done
    if has_ovs; then ovs-vsctl list-br 2>/dev/null || true; fi
  } | sort -uV | while read -r b; do
    case $b in fwbr* | docker* | br-*) ;; *) printf '%s\n' "$b" ;; esac
  done
}

bridge_ports() {  # ports of a bridge without the ones that belong to guests
  local p
  {
    for p in "${SYS_NET:-/sys/class/net}/$1/brif"/*; do
      if [[ -e $p ]]; then basename "$p"; fi
    done
    if has_ovs; then ovs-vsctl list-ports "$1" 2>/dev/null || true; fi
  } | sort -uV | while read -r p; do
    case $p in tap* | veth* | fwpr* | fwln*) ;; *) printf '%s ' "$p" ;; esac
  done
}

find_host_bridge() {  # sets HOST_BR and HOST_TAG from the default route
  local dev br
  HOST_BR='' HOST_TAG=''
  dev=$(ip route show default 2>/dev/null | awk '{for (i=1; i<NF; i++) if ($i=="dev") {print $(i+1); exit}}')
  [[ -n $dev ]] || return 0
  if is_bridge "$dev"; then HOST_BR=$dev
  elif has_ovs && br=$(ovs-vsctl port-to-br "$dev" 2>/dev/null); then
    HOST_BR=$br
    HOST_TAG=$(ovs-vsctl get port "$dev" tag 2>/dev/null | tr -cd '0-9') || HOST_TAG=''
  elif [[ $dev =~ ^(.+)\.([0-9]+)$ ]] && is_bridge "${BASH_REMATCH[1]}"; then
    HOST_BR=${BASH_REMATCH[1]} HOST_TAG=${BASH_REMATCH[2]}
  fi
}

ask_bridge() {
  local b label ports def items=()
  find_host_bridge
  while read -r b; do
    [[ -n $b ]] || continue
    ports=$(bridge_ports "$b"); label="ports: ${ports:-none}"
    if [[ $b == "$HOST_BR" ]]; then label="Proxmox's own network, $label"; fi
    items+=("$b" "$label")
  done < <(bridge_names)
  ((${#items[@]})) || die "no network bridge found"

  def=$HOST_BR
  if [[ -z $def ]]; then     # never preselect a bridge that may face the ISP
    [[ ${YES:-0} != 1 || -n $BRIDGE ]] || die "cannot tell which bridge is the LAN, set BRIDGE"
    def=-; items=(- "(choose one)" "${items[@]}")
  fi
  while :; do
    tui_menu BRIDGE "Network bridge for the container. Choose the LAN side, not the bridge that goes to the ISP." "$def" "${items[@]}"
    [[ $BRIDGE == - ]] || break
    BRIDGE=''
  done
  is_bridge "$BRIDGE" || die "bridge not found: $BRIDGE"

  # the host's VLAN tag applies only on the host's own bridge
  if [[ $VLAN == "$AUTO_VLAN" ]]; then VLAN=''; fi
  AUTO_VLAN=''
  if [[ $BRIDGE == "$HOST_BR" ]]; then AUTO_VLAN=$HOST_TAG; fi
}

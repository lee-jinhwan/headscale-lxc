# What the user can do from the Proxmox host.
cmd_install() {
  collect_settings
  create_ct
  local keycmd="api keys"
  is_030 "$HS_VERSION" || keycmd=apikeys
  local undo="Fix it, or remove the container: pct stop $CTID; pct destroy $CTID"
  wait_network "$CTID" || die "CT $CTID has no working network or DNS. $undo"
  push_tool "$CTID"
  push_settings "$CTID"
  pct exec "$CTID" -- "$SELF" setup /root/setup.env || die "setup failed in CT $CTID. $undo"
  say "CT $CTID is ready at ${IP%/*}"
  cat <<EOF

Next steps
  1. Router: forward external TCP 443 to ${IP%/*}:443
  2. Internal DNS: point $DOMAIN to ${IP%/*}
  3. Certificate:   pct exec $CTID -- systemctl restart caddy
  4. Web UI login:  pct exec $CTID -- headscale $keycmd create -e 90d
                    https://$DOMAIN/admin
EOF
}

choose_ct() {  # sets CTID from the argument or a menu
  local f id items=()
  CTID=${1:-}
  if [[ -z $CTID ]]; then
    for f in $(grep -lE '^tags:.*headscale' "${PVE_LXC:-/etc/pve/lxc}"/*.conf 2>/dev/null || true); do
      id=$(basename "$f" .conf); items+=("$id" "$(awk '/^hostname:/{print $2; exit}' "$f")")
    done
    if ((${#items[@]})); then tui_menu CTID "Container" "${items[0]}" "${items[@]}"
    else tui_input CTID "Container ID" "" v_ctid; fi
  fi
  v_ctid "$CTID" || die "invalid container ID: $CTID"
  pct status "$CTID" 2>/dev/null | grep -q running || die "CT $CTID is not running"
}

take_snapshot() {
  local snap; snap="pre_upgrade_$(date +%Y%m%d_%H%M%S)"
  if pct snapshot "$CTID" "$snap"; then say "Snapshot $snap"
  else warn "no snapshot (the storage may not support it); the container still makes its own backup"; fi
}

cmd_upgrade() {  # [ctid] [version]
  local cur new=${2:-}
  choose_ct "${1:-}"
  push_tool "$CTID"
  cur=$(pct exec "$CTID" -- "$SELF" installed)
  [[ -n $cur ]] || die "headscale is not installed in CT $CTID"
  if [[ -z $new ]]; then new=$(pick_version "$cur") || die "cancelled"; fi
  if [[ ${new#v} == "$cur" ]]; then say "Already on $cur"; return 0; fi
  take_snapshot
  pct exec "$CTID" -- "$SELF" upgrade "$new"
}

cmd_upgrade_ui() {  # [ctid] [version]
  local NEW=${2:-}
  choose_ct "${1:-}"
  [[ -n $NEW ]] || tui_input NEW "Headplane version" "$HP_DEFAULT" v_version
  push_tool "$CTID"
  take_snapshot
  pct exec "$CTID" -- "$SELF" upgrade-ui "$NEW"
}

cmd_status() { choose_ct "${1:-}"; pct exec "$CTID" -- "$SELF" status; }

cmd_menu() {
  local ACTION=
  tui_menu ACTION "What do you want to do?" install \
    install "Create a new headscale container" \
    upgrade "Upgrade headscale" \
    upgrade-ui "Upgrade Headplane" \
    status "Show the status"
  run "$ACTION"
}

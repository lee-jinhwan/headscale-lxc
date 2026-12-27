# Creates the container and copies this tool into it.
create_ct() {
  local tmpl arch
  arch=$(dpkg --print-architecture)
  if pct status "$CTID" &>/dev/null || qm status "$CTID" &>/dev/null; then die "ID $CTID is in use"; fi
  if ping -c1 -W1 "${IP%/*}" &>/dev/null; then die "${IP%/*} already answers ping"; fi

  say "Debian 13 template"
  pveam update >/dev/null
  tmpl=$(pveam available --section system | awk -v a="_$arch.tar" '$2 ~ /^debian-13-standard/ && index($2, a){print $2}' | sort -V | tail -1)
  [[ -n $tmpl ]] || die "no Debian 13 template for $arch available"
  pveam list "$TEMPLATE_STORAGE" | grep -qF "$tmpl" || pveam download "$TEMPLATE_STORAGE" "$tmpl"

  say "Creating CT $CTID"
  pct create "$CTID" "$TEMPLATE_STORAGE:vztmpl/$tmpl" --hostname "$CT_HOSTNAME" --ostype debian \
    --unprivileged 1 --features nesting=1 --cores "$CORES" --memory "$MEMORY" --swap 512 --rootfs "$STORAGE:$DISK" \
    --net0 "name=eth0,bridge=$BRIDGE,ip=$IP,gw=$GW${VLAN:+,tag=$VLAN}" --nameserver "$DNS" \
    --timezone host --tags headscale --onboot 1
  pct start "$CTID" || die "CT $CTID does not start. Details: pct start $CTID --debug. Remove it: pct destroy $CTID"
}

wait_network() {
  local _
  for _ in {1..30}; do
    if pct exec "$1" -- getent hosts github.com &>/dev/null; then return 0; fi
    sleep 2
  done
  return 1
}

push_tool() {  # ctid
  local t; t=$(mktemp)
  tar czf "$t" -C "$ROOT" lib ct templates
  pct push "$1" "$t" /root/headscale-lxc.tgz
  rm -f "$t"
  pct exec "$1" -- bash -c "set -e; rm -rf $APP_DIR; mkdir -p $APP_DIR
    tar xzf /root/headscale-lxc.tgz -C $APP_DIR --no-same-owner; rm /root/headscale-lxc.tgz
    chmod 755 $APP_DIR/ct/main.sh; ln -sfn $APP_DIR/ct/main.sh $SELF"
}

push_settings() {  # ctid; the file holds the token, so it is private and short-lived
  local t v; t=$(mktemp)
  chmod 600 "$t"
  for v in "${SETTINGS[@]}"; do printf '%s=%q\n' "$v" "${!v}"; done >"$t"
  if ! pct push "$1" "$t" /root/setup.env --perms 600; then rm -f "$t"; return 1; fi
  rm -f "$t"
}

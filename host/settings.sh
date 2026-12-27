# Collects every setting for a new container.
ADMIN_DEFAULT="10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 100.64.0.0/10 fd7a:115c:a1e0::/48"

init_settings() {
  local v
  for v in "${SETTINGS[@]}" MODE CTID CT_HOSTNAME STORAGE TEMPLATE_STORAGE BRIDGE VLAN IP GW DNS CORES MEMORY DISK USE_CF; do
    [[ -n ${!v:-} ]] || printf -v "$v" '%s' ''
  done
}

bridges() {  # "name address" for each bridge
  local p b
  for p in "${SYS_NET:-/sys/class/net}"/*/bridge; do
    [[ -e $p ]] || continue
    b=$(basename "$(dirname "$p")")
    case $b in fwbr* | docker* | br-*) continue ;; esac
    printf '%s %s\n' "$b" "$(ip -br -4 addr show dev "$b" 2>/dev/null | awk '{print $3}')"
  done
}

ask_bridge() {
  local b addr def items=()
  def=$(ip route show default 2>/dev/null | awk '{for (i=1; i<NF; i++) if ($i=="dev") {print $(i+1); exit}}')
  while read -r b addr; do [[ -n $b ]] && items+=("$b" "${addr:-no address on the host}"); done < <(bridges)
  ((${#items[@]})) || die "no network bridge found"
  [[ " ${items[*]} " == *" $def "* ]] || def=${items[0]}
  tui_menu BRIDGE "Network bridge. Choose the LAN side, not the bridge that goes to the ISP." "$def" "${items[@]}"
}

ask_storage() {
  local n t items=() tmpl
  while read -r n t; do [[ -n $n ]] && items+=("$n" "$t"); done \
    < <(pvesm status --content rootdir | awk 'NR>1 && $3=="active"{print $1, $2}')
  ((${#items[@]})) || die "no storage for containers found"
  tui_menu STORAGE "Storage for the container disk" "${items[0]}" "${items[@]}"
  if [[ -z $TEMPLATE_STORAGE ]]; then
    tmpl=$(pvesm status --content vztmpl | awk 'NR>1 && $3=="active"{print $1}')
    if grep -qx local <<<"$tmpl"; then TEMPLATE_STORAGE=local; else TEMPLATE_STORAGE=${tmpl%%$'\n'*}; fi
    [[ -n $TEMPLATE_STORAGE ]] || die "no storage for container templates found"
  fi
}

check_cf() {  # can the token see the zone? Only warns, a DNS-only token may not list zones
  local body
  body=$(printf 'header = "Authorization: Bearer %s"\n' "$CF_TOKEN" |
    curl -sS -m 15 -K - "https://api.cloudflare.com/client/v4/zones?name=$CF_ZONE" 2>/dev/null) || body=
  if grep -qE "\"name\": *\"$CF_ZONE\"" <<<"$body"; then return 0; fi
  if [[ ${YES:-0} == 1 ]]; then warn "Cloudflare did not confirm access to $CF_ZONE"; return 0; fi
  wt --yesno "Cloudflare did not confirm that this token can access $CF_ZONE.

The token may be wrong, or it may lack the Zone:Read permission.
Use it anyway?" 13 72
}

ask_cloudflare() {
  local def=no
  if ! is_030 "$HS_VERSION"; then
    [[ -z $CF_TOKEN ]] || warn "device certificates need headscale 0.30, the Cloudflare token is ignored"
    USE_CF=no CF_TOKEN='' CF_ZONE=''
    return 0
  fi
  [[ -n $CF_TOKEN ]] && def=yes
  tui_yesno USE_CF "Issue HTTPS certificates for devices (tailscale cert / serve)?

This covers <device>.$BASE_DOMAIN and needs a Cloudflare API token.
VPN connections and https://$DOMAIN work without it." "$def"
  if [[ $USE_CF == no ]]; then CF_TOKEN='' CF_ZONE=''; return 0; fi
  while :; do
    [[ -z $CF_ZONE ]] || v_zone "$CF_ZONE" || CF_ZONE=''
    tui_input CF_ZONE "Cloudflare zone that contains $BASE_DOMAIN" "$(awk -F. '{print $(NF-1)"."$NF}' <<<"$BASE_DOMAIN")" v_zone
    tui_token
    if check_cf; then return 0; fi
  done
}

ask_version() {
  if [[ ${YES:-0} == 1 ]]; then HS_VERSION=${HS_VERSION:-$HS_DEFAULT}
  else HS_VERSION=$(pick_version "" "${HS_VERSION#v}") || die "cancelled"; fi
  HS_VERSION=${HS_VERSION#v}; check_version "$HS_VERSION"
}

ask_all() {
  local gw_def
  tui_menu MODE "Setup mode" basic basic "Ask only what is needed" advanced "Ask every setting"
  ask_version
  tui_input DOMAIN "Public host name of headscale, e.g. hs.example.com" "" v_domain
  tui_input BASE_DOMAIN "MagicDNS domain: devices become <device>.<this domain>.
$DOMAIN must not be inside it." "ts.${DOMAIN#*.}" v_base
  ask_cloudflare
  tui_input CTID "Container ID" "$(pvesh get /cluster/nextid)" v_ctid
  ask_storage
  ask_bridge
  tui_input IP "Static IPv4 address with prefix, e.g. 192.168.1.21/24" "" v_cidr
  gw_def=$(ip route show default dev "$BRIDGE" 2>/dev/null | awk '$2=="via"{print $3; exit}')
  [[ ${gw_def%.*} == "${IP%.*}" ]] || gw_def="${IP%.*}.1"
  tui_input GW "Gateway" "$gw_def" v_ip

  # Basic mode takes the defaults below without asking
  local YES=${YES:-0}
  [[ $MODE == advanced ]] || YES=1
  tui_input DNS "DNS server of the container" "$GW" v_ip
  tui_input VLAN "VLAN tag (empty = none)" "" v_vlan
  tui_input CT_HOSTNAME "Container host name" headscale v_name
  tui_input CORES "CPU cores" 1 v_num
  tui_input MEMORY "Memory in MB" 1024 v_mem
  tui_input DISK "Disk in GB" 8 v_disk
  tui_input HP_VERSION "Headplane version" "$HP_DEFAULT" v_version
  tui_input ACME_EMAIL "E-mail for Let's Encrypt (optional)" "" v_email
  tui_yesno DERP "Run your own DERP relay on https://$DOMAIN?" yes
  tui_yesno PUBLIC_DERP "Also use the public Tailscale DERP relays?" yes
  [[ $DERP == yes || $PUBLIC_DERP == yes ]] || die "at least one kind of DERP relay is required"
  tui_input ADMIN_ALLOW "Networks that may open the web UI (/admin), separated by spaces" "$ADMIN_DEFAULT" v_allow
}

summary() {
  cat <<EOF
headscale     $HS_VERSION
Headplane     $HP_VERSION
Address       https://$DOMAIN
MagicDNS      $BASE_DOMAIN
Cloudflare    $([[ -n $CF_TOKEN ]] && echo "token set, zone $CF_ZONE" || echo "not used")
DERP          own: $DERP, public: $PUBLIC_DERP
/admin from   $ADMIN_ALLOW

Container     $CTID ($CT_HOSTNAME), $CORES CPU, $MEMORY MB, $DISK GB on $STORAGE
Network       $IP on $BRIDGE${VLAN:+ VLAN $VLAN}, gateway $GW, DNS $DNS
EOF
}

collect_settings() {
  init_settings
  while :; do
    ask_all
    if [[ ${YES:-0} == 1 ]]; then summary; return 0; fi
    if wt --yes-button Install --no-button Change --yesno "$(summary)" 22 78; then return 0; fi
    wt --yesno "Go through the settings again?

Your answers are kept as defaults. No = quit." 10 60 || die "cancelled"
  done
}

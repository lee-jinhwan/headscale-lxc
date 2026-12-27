# Writes the configuration of a new server and converts older ones.
render() {  # template destination
  local s v
  s=$(<"$ROOT/templates/$1")
  for v in DOMAIN BASE_DOMAIN CF_ZONE ADMIN_ALLOW DERP_ENABLED DERP_URLS DERP_PATHS EMAIL_LINE ADD_REGION_KEY; do
    s=${s//"@$v@"/"${!v}"}
  done
  printf '%s\n' "$s" >"$2"
}

write_config() {
  local DERP_ENABLED=false DERP_PATHS='[]' DERP_URLS='[]' EMAIL_LINE="${ACME_EMAIL:+email $ACME_EMAIL}"
  local ADD_REGION_KEY=add_region_to_map
  is_030 "$HS_VERSION" || ADD_REGION_KEY=automatically_add_embedded_derp_region
  if [[ $DERP == yes ]]; then
    DERP_ENABLED=true DERP_PATHS='[/etc/headscale/derp.yaml]'
    render derp.yaml /etc/headscale/derp.yaml
  fi
  if [[ $PUBLIC_DERP == yes ]]; then DERP_URLS='[https://controlplane.tailscale.com/derpmap/default]'; fi

  render headscale.yaml "$CONF"
  (umask 077; : >"$ENVFILE")
  if [[ -n $CF_TOKEN ]]; then
    render headscale-certificates.yaml "$CONF.part"      # continues the dns: section
    cat "$CONF.part" >>"$CONF"; rm "$CONF.part"
    printf 'HEADSCALE_DNS_CHALLENGE_PROVIDER_API_TOKEN=%s\n' "$CF_TOKEN" >"$ENVFILE"
  fi
  echo '[]' >/etc/headscale/extra-records.json

  (umask 077; openssl rand -hex 16 | tr -d '\n' >/var/lib/headplane/cookie_secret)
  render headplane.yaml /etc/headplane/config.yaml
  render Caddyfile /etc/caddy/Caddyfile
}

rename_keys() {  # 0.29 keys -> 0.30 keys
  local f=$1
  sed -i -E \
    -e 's/^disable_check_updates: *false/check_updates: true/; s/^disable_check_updates: *true/check_updates: false/' \
    -e '/^  auto_update_enabled:/d' \
    -e 's/^  update_frequency:/  refresh_interval:/' \
    -e 's/^    automatically_add_embedded_derp_region:/    add_region_to_map:/' \
    -e 's/^  allowed_users:/  allowed_emails:/' \
    -e 's/^  email_verified_required:/  require_verified_email:/' \
    -e 's/^  only_start_if_oidc_is_available:/  require_provider_at_startup:/' \
    -e '/^    http_listen:/d' "$f"
}

localize_config() {  # addresses for this container
  local f=$1
  sed -i -E 's|^listen_addr:.*|listen_addr: 127.0.0.1:18081|' "$f"
  # Caddy runs on localhost now, so replace the old Docker subnet
  awk '/^trusted_proxies:/{print "trusted_proxies:\n  - 127.0.0.1/32\n  - ::1/128"; skip=1; next}
       skip && /^([[:space:]]|#|-|$)/{next} {skip=0; print}' "$f" >"$f.new"
  grep -q '^trusted_proxies:' "$f.new" || printf 'trusted_proxies:\n  - 127.0.0.1/32\n  - ::1/128\n' >>"$f.new"
  cat "$f.new" >"$f"; rm "$f.new"
}

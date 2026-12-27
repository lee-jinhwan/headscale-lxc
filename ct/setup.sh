# First installation, and starting with files copied from another server.
ct_setup() {  # settings file, deleted after reading
  local deb f=${1:?settings file required}
  export DEBIAN_FRONTEND=noninteractive
  # shellcheck source=/dev/null
  . "$f"; rm -f "$f"
  [[ -z $(installed) ]] || die "headscale is already installed"
  check_version "$HS_VERSION"

  say "Packages"
  apt-get update -qq </dev/null
  apt-get install -y -qq curl ca-certificates sqlite3 skopeo jq openssl whiptail caddy </dev/null >/dev/null
  systemctl stop caddy
  id headplane &>/dev/null || useradd --system --home-dir /var/lib/headplane --shell /usr/sbin/nologin headplane
  mkdir -p /etc/headscale /etc/headplane /var/lib/headscale /var/lib/headplane

  write_config
  caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile &>/dev/null || die "invalid Caddyfile"

  say "headscale $HS_VERSION"
  deb=$(fetch_hs "$HS_VERSION")
  mkdir -p /etc/systemd/system/headscale.service.d
  printf '[Service]\nEnvironmentFile=-%s\n' "$ENVFILE" >/etc/systemd/system/headscale.service.d/env.conf
  install_deb "$deb" || die "headscale package installation failed"
  usermod -aG headscale headplane
  fix_perms

  say "Headplane $HP_VERSION"
  install_headplane "$HP_VERSION"
  cp "$ROOT/templates/headplane.service" /etc/systemd/system/headplane.service
  load_env
  check_conf headscale "$CONF" || die "configuration check failed"
  fix_perms          # the check may create files as root
  start_all || die "a service did not start"
  ct_status
}

ct_apply() {  # after copying files by hand: convert old keys, fix owners, check, start
  systemctl stop headplane headscale
  cp -p "$CONF" "$CONF.before-apply"
  localize_config "$CONF"
  if is_030 "$(installed)"; then rename_keys "$CONF"; fi
  [[ -f $ENVFILE ]] || : >"$ENVFILE"
  fix_perms
  [[ $(sqlite3 "$DB" 'pragma integrity_check') == ok ]] || die "$DB is damaged"
  chown headscale:headscale /var/lib/headscale/*
  load_env
  check_conf headscale "$CONF" || die "configuration check failed; headscale is stopped"
  fix_perms
  start_all || die "a service did not start"
  ct_status
}

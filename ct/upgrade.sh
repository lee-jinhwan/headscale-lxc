# Backup, upgrade and automatic rollback.
ct_backup() {
  local out ver
  ver=$(installed); out="$BACKUPS/$(date +%Y%m%d-%H%M%S)_$ver.tar.gz"
  mkdir -p "$BACKUPS"; chmod 700 "$BACKUPS"
  local was=0; systemctl is-active -q headscale && was=1
  systemctl stop headplane headscale
  (umask 077; tar czf "$out" -C / etc/headscale etc/headplane etc/caddy/Caddyfile var/lib/headscale var/lib/headplane)
  if ((was)) && [[ ${1:-} != keep-stopped ]]; then start_all; fi
  LAST_BACKUP=$out
  say "Backup: $out"
}

rollback() {  # internal: undo a failed upgrade
  local f=${1:?backup file required} v deb
  [[ -f $f ]] || die "not found: $f"
  tar tzf "$f" >/dev/null
  v=$(basename "$f" .tar.gz); v=${v#*_}; check_version "$v"
  deb=$(fetch_hs "$v")
  systemctl stop headplane headscale || true
  rm -rf /var/lib/headscale/* /var/lib/headplane/*
  tar xzf "$f" -C /
  install_deb "$deb"
  fix_perms; start_all
  say "Restored $f (headscale $v)"
}

trial() {  # package version; checks and starts the new version on copies only
  local deb=$1 new=$2 t pid ok=0 before
  t=$(mktemp -d); mkdir "$t/data"
  dpkg-deb -x "$deb" "$t/pkg"
  load_env
  sqlite3 "$DB" ".backup '$t/data/db.sqlite'"
  cp /var/lib/headscale/*.key "$t/data/"
  sed -E -e "s#/var/lib/headscale#$t/data#g" -e 's#^listen_addr:.*#listen_addr: 127.0.0.1:28081#' \
    -e "s#^unix_socket:.*#unix_socket: $t/hs.sock#" -e 's#^(    stun_listen_addr:).*#\1 "127.0.0.1:23478"#' "$CONF" >"$t/config.yaml"
  if is_030 "$new"; then rename_keys "$t/config.yaml"; fi
  before=$(nodes "$DB")
  if ! check_conf "$t/pkg/usr/bin/headscale" "$t/config.yaml"; then rm -rf "$t"; die "the new version rejects the configuration. Nothing was changed"; fi
  "$t/pkg/usr/bin/headscale" serve -c "$t/config.yaml" >"$t/log" 2>&1 &
  pid=$!
  if wait_url http://127.0.0.1:28081/health 40 && [[ $(nodes "$t/data/db.sqlite") == "$before" ]]; then ok=1; fi
  kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true
  if ((!ok)); then tail -20 "$t/log" >&2; rm -rf "$t"; die "trial run on a database copy failed. Nothing was changed"; fi
  rm -rf "$t"
  say "Trial run on a database copy passed"
}

ct_upgrade() {
  local cur new=${1:-} deb before
  cur=$(installed); [[ -n $cur ]] || die "headscale is not installed"
  if [[ -z $new ]]; then new=$(pick_version "$cur") || die "cancelled"; fi
  new=${new#v}; check_version "$new"
  if [[ $new == "$cur" ]]; then say "Already on $cur"; return 0; fi
  if ver_lt "$new" "$cur"; then die "downgrade $cur -> $new is not possible"; fi
  if [[ $(major "$new") != "$(major "$cur")" ]] || (($(minor "$new") - $(minor "$cur") > 1)); then
    die "do not skip minor versions ($cur -> $new)"
  fi
  say "headscale $cur -> $new"
  deb=$(fetch_hs "$new"); fetch_hs "$cur" >/dev/null   # keep the old package for rollback
  trial "$deb" "$new"
  before=$(nodes "$DB")
  ct_backup keep-stopped
  if is_030 "$new"; then rename_keys "$CONF"; fi   # the backup keeps the old file
  if install_deb "$deb" && fix_perms && start_all && [[ $(nodes "$DB") == "$before" ]]; then
    say "Upgraded to $new"
  else
    warn "upgrade failed, rolling back"
    rollback "$LAST_BACKUP"
    die "still on $cur"
  fi
}

ct_upgrade_ui() {
  local new=${1:?Headplane version required, e.g. $HP_DEFAULT} old
  new=${new#v}; old=$(basename "$(readlink /opt/headplane/current)")
  if [[ $new == "$old" ]]; then say "Already on $old"; return 0; fi
  ct_backup
  install_headplane "$new"
  systemctl restart headplane
  if wait_url http://127.0.0.1:3000/admin/login 40; then say "Headplane $old -> $new"; return 0; fi
  warn "Headplane $new does not start, rolling back"
  systemctl stop headplane
  ln -sfn "/opt/headplane/$old" /opt/headplane/current
  rm -rf /var/lib/headplane/*; tar xzf "$LAST_BACKUP" -C / var/lib/headplane
  systemctl start headplane
  die "still on Headplane $old"
}

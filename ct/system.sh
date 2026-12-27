# Helpers for the services inside the container.
installed() { dpkg-query -W -f='${Version}' headscale 2>/dev/null | sed 's/~/-/' || true; }
load_env()  { if [[ -f $ENVFILE ]]; then set -a; . "$ENVFILE"; set +a; fi; }
nodes()     { sqlite3 "$1" 'select id,ipv4 from nodes where deleted_at is null order by id'; }

check_conf() {  # binary config; before 0.30 this opens the database, so never use it on a live one with a new binary
  if is_030 "$("$1" version | sed -nE '1s/^(headscale version )?v//p')"; then "$1" check all "$2"
  else "$1" configtest -c "$2"; fi
}

wait_url() {  # url seconds
  local i
  for ((i = 0; i < $2; i++)); do curl -fsS -o /dev/null -m 3 "$1" 2>/dev/null && return 0; sleep 1; done
  return 1
}

fix_perms() {
  chown root:headscale /etc/headscale; chmod 750 /etc/headscale
  find /etc/headscale -maxdepth 1 -type f -exec chown root:headscale {} + -exec chmod 640 {} +
  chmod 660 /etc/headscale/extra-records.json          # edited by Headplane
  chown root:root "$ENVFILE"; chmod 600 "$ENVFILE"
  chown -R headscale:headscale /var/lib/headscale; chmod -R u+rwX,go-rwx /var/lib/headscale
  chown -R headplane:headplane /var/lib/headplane; chmod -R u+rwX,go-rwx /var/lib/headplane
  chown -R root:headplane /etc/headplane; chmod 750 /etc/headplane; chmod 640 /etc/headplane/config.yaml
}

start_all() {
  systemctl daemon-reload
  systemctl enable -q headscale headplane caddy
  systemctl restart headscale || { journalctl -u headscale -n 20 --no-pager; return 1; }
  wait_url "$API/health" 40 || { journalctl -u headscale -n 20 --no-pager; return 1; }
  systemctl restart headplane
  wait_url http://127.0.0.1:3000/admin/login 40 || { journalctl -u headplane -n 20 --no-pager; return 1; }
  systemctl restart caddy
}

ct_status() {
  local s
  printf 'headscale  %s\nHeadplane  %s\n' "$(installed)" "$(basename "$(readlink /opt/headplane/current)")"
  for s in headscale headplane caddy; do printf '%-10s %s\n' "$s" "$(systemctl is-active "$s" || true)"; done
  printf 'health     %s\nnodes      %s\n' "$(curl -fsS -m 3 "$API/health" || echo failed)" "$(nodes "$DB" | wc -l)"
}

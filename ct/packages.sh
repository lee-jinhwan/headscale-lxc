# Downloads and installs headscale and Headplane.
fetch_hs() {  # prints the path of the verified .deb
  local v=$1 arch f base
  arch=$(dpkg --print-architecture); f="headscale_${v}_linux_${arch}.deb"
  base="https://github.com/$HS_REPO/releases/download/v$v"
  mkdir -p "$CACHE"
  if [[ ! -f $CACHE/$f ]]; then
    curl -fsSL -o "$CACHE/$f.part" "$base/$f"
    local want got
    want=$(curl -fsSL "$base/checksums.txt" | awk -v f="$f" '$2==f{print $1}')
    got=$(sha256sum "$CACHE/$f.part" | cut -d' ' -f1)
    [[ -n $want && $want == "$got" ]] || { rm -f "$CACHE/$f.part"; die "checksum mismatch: $f"; }
    mv "$CACHE/$f.part" "$CACHE/$f"
  fi
  printf '%s' "$CACHE/$f"
}

install_deb() {  # the package's own check cannot see headscale.env, so show its output only on failure
  local log; log=$(mktemp)
  if ! dpkg -i --force-confold --force-downgrade "$1" >"$log" 2>&1; then cat "$log" >&2; rm -f "$log"; return 1; fi
  rm -f "$log"
}

install_headplane() {  # unpack app + node from the official image (no Docker, no build)
  local v=$1 dir=/opt/headplane/$1 tmp l
  if [[ ! -d $dir ]]; then
    tmp=$(mktemp -d)
    skopeo copy -q "docker://$HP_IMAGE:$v" "dir:$tmp/img"
    mkdir "$tmp/root"
    for l in $(jq -r '.layers[].digest' "$tmp/img/manifest.json"); do
      tar xzf "$tmp/img/${l#sha256:}" -C "$tmp/root" --no-same-owner
    done
    [[ -f $tmp/root/app/build/server/index.js && -x $tmp/root/nodejs/bin/node ]] || die "unexpected Headplane image layout"
    mkdir -p "$dir.part"
    mv "$tmp/root/app" "$tmp/root/nodejs" "$dir.part/"
    chmod -R go+rX "$dir.part"
    mv "$dir.part" "$dir"
    rm -rf "$tmp"
  fi
  ln -sfn "$dir" /opt/headplane/current
}

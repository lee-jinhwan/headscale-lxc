# headscale release list, comparison and selection.
deb_ver() { local v=${1#v}; printf '%s' "${v/-/\~}"; }
ver_lt()  { dpkg --compare-versions "$(deb_ver "$1")" lt "$(deb_ver "$2")"; }
is_030()  { ! ver_lt "$1" 0.30.0-alpha.1; }   # new configuration keys and command line
minor()   { local v=${1#v}; v=${v#*.}; printf '%s' "${v%%.*}"; }
major()   { local v=${1#v}; printf '%s' "${v%%.*}"; }

release_tags() {  # the API allows 60 requests per hour and address; the git tag list has no such limit
  local out
  if out=$(curl -fsSL "https://api.github.com/repos/$HS_REPO/releases?per_page=100" 2>/dev/null); then
    grep -oE '"tag_name": *"v[^"]+"' <<<"$out" | sed -E 's/.*"v([^"]+)"/\1/'
  else
    curl -fsSL "https://github.com/$HS_REPO.git/info/refs?service=git-upload-pack" | tr -d '\000' |
      sed -nE 's#.* refs/tags/v([0-9]+\.[0-9]+\.[0-9]+(-[a-z]+\.[0-9]+)?)$#\1#p'
  fi
}

hs_versions() {   # supported releases, newest first
  local v tags
  tags=$(release_tags) || die "cannot read the headscale release list from GitHub"
  while read -r v; do
    [[ -n $v ]] || continue
    ver_lt "$v" "$MIN_HS" || printf '%s\n' "$v"
  done <<<"$tags" | sed 's/-/~/' | sort -rV | sed 's/~/-/'
}

pick_version() {  # [installed version] [preselected version]
  local cur=${1:-} sel=${2:-} v label list items=()
  list=$(hs_versions)
  [[ -n $list ]] || die "no supported headscale release found"
  while read -r v; do
    if [[ -n $cur ]] && ver_lt "$v" "$cur"; then continue; fi
    label=stable; [[ $v == *-* ]] && label=pre-release
    [[ $v == "$cur" ]] && label="$label, installed"
    items+=("$v" "$label")
  done <<<"$list"
  ((${#items[@]})) || die "no version to choose from"
  whiptail --title "headscale version" --default-item "${sel:-${items[0]}}" --menu "Select a version" 18 60 9 "${items[@]}" 3>&1 1>&2 2>&3
}

check_version() {
  [[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[a-z]+\.[0-9]+)?$ ]] || die "invalid version: $1"
  if ver_lt "$1" "$MIN_HS"; then die "$1 is not supported (minimum $MIN_HS)"; fi
}

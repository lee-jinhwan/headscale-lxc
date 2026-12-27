#!/usr/bin/env bash
# Default versions in this repository. Used by .github/workflows/update-one.yml.
#   tools/versions.sh check headscale|Headplane            prints version= and changed= (needs gh)
#   tools/versions.sh apply headscale|Headplane <version>  writes the version into the files
set -Eeuo pipefail
cd "$(dirname "$0")/.."
. lib/common.sh
. lib/versions.sh
HP_REPO=tale/headplane

tags() {  # repository; published releases without the leading v
  gh api "repos/$1/releases?per_page=100" --jq '.[] | select(.draft | not) | .tag_name' |
    sed -nE 's/^v([0-9]+\.[0-9]+\.[0-9]+(-[a-z]+\.[0-9]+)?)$/\1/p'
}

newest() {  # current version, candidates on stdin; never goes backwards
  { cat; echo "$1"; } | sed 's/-/~/' | sort -V | tail -n 1 | sed 's/~/-/'
}

check() {
  local cur new series changed=false
  if [[ $1 == headscale ]]; then
    cur=$HS_DEFAULT series="$(major "$HS_DEFAULT").$(minor "$HS_DEFAULT")"
    # stable releases, and pre-releases only within the series that is already the default
    new=$(tags "$HS_REPO" | awk -v s="$series." '!/-/ || index($0, s) == 1' | newest "$cur")
  else
    cur=$HP_DEFAULT
    new=$(tags "$HP_REPO" | awk '!/-/' | newest "$cur")
  fi
  [[ $new == "$cur" ]] || changed=true
  printf 'version=%s\nchanged=%s\n' "$new" "$changed"
}

set_default() {  # variable version; keeps the comments aligned, fails when the line is missing
  sed -i -E "s/^$1=[^ ]+ +/$(printf '%-31s ' "$1=$2")/" lib/common.sh
  grep -q "^$1=$2 " lib/common.sh
}

apply() {
  local v=$2
  if [[ $1 == headscale ]]; then
    check_version "$v"
    set_default HS_DEFAULT "$v"
    sed -i -E "s/(headscale 기본 버전은 \`)[^\`]+/\1$v/" README.md
    [[ $v == *-* ]] || sed -i 's/ 0\.30은 아직 베타입니다\.//' README.md
    grep -qF "headscale 기본 버전은 \`$v\`" README.md
  else
    [[ $v =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "invalid Headplane version: $v"
    set_default HP_DEFAULT "$v"
    sed -i -E "s/^(\| Headplane 버전 \| \`HP_VERSION\` \| \`)[^\`]+/\1$v/" README.md
    grep -qF "| \`HP_VERSION\` | \`$v\` |" README.md
  fi
}

case "${1:-} ${2:-}" in
  "check headscale" | "check Headplane") check "$2" ;;
  "apply headscale" | "apply Headplane") apply "$2" "${3:?version}" ;;
  *) sed -n '2,4p' "$0"; exit 2 ;;
esac

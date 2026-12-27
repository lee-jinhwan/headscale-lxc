#!/usr/bin/env bash
# Default versions in this repository. Used by .github/workflows/update.yml.
#   tools/versions.sh check                        prints hs=, hp= and changed= (needs gh)
#   tools/versions.sh apply <headscale> <headplane>  writes the versions into the files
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
  local hs hp series changed=false
  series="$(major "$HS_DEFAULT").$(minor "$HS_DEFAULT")"
  # stable releases, and pre-releases only within the series that is already the default
  hs=$(tags "$HS_REPO" | awk -v s="$series." '!/-/ || index($0, s) == 1' | newest "$HS_DEFAULT")
  hp=$(tags "$HP_REPO" | awk '!/-/' | newest "$HP_DEFAULT")
  [[ $hs == "$HS_DEFAULT" && $hp == "$HP_DEFAULT" ]] || changed=true
  printf 'hs=%s\nhp=%s\nchanged=%s\n' "$hs" "$hp" "$changed"
}

apply() {
  local hs=$1 hp=$2
  check_version "$hs"
  [[ $hp =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "invalid Headplane version: $hp"
  local kv
  for kv in "HS_DEFAULT=$hs" "HP_DEFAULT=$hp"; do   # keep the comments aligned
    sed -i -E "s/^${kv%%=*}=[^ ]+ +/$(printf '%-31s ' "$kv")/" lib/common.sh
  done
  sed -i -E "s/^(\| Headplane 버전 \| \`HP_VERSION\` \| \`)[^\`]+/\1$hp/; s/(headscale 기본 버전은 \`)[^\`]+/\1$hs/" README.md
  [[ $hs == *-* ]] || sed -i 's/ 0\.30은 아직 베타입니다\.//' README.md
  # fail when a pattern no longer matches
  grep -q "^HS_DEFAULT=$hs " lib/common.sh && grep -q "^HP_DEFAULT=$hp " lib/common.sh
  grep -qF "headscale 기본 버전은 \`$hs\`" README.md && grep -qF "| \`HP_VERSION\` | \`$hp\` |" README.md
}

case ${1:-} in
  check) check ;;
  apply) apply "${2:?headscale version}" "${3:?Headplane version}" ;;
  *) sed -n '2,4p' "$0"; exit 2 ;;
esac

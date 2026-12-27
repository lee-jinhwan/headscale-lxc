#!/usr/bin/env bash
# Syntax and shellcheck. SC1090: sourced at run time. SC2034/SC2154: variables are shared between sourced files.
set -euo pipefail
cd "$(dirname "$0")/.."
mapfile -t files < <(find . -name '*.sh' -not -path './.git/*'; find tests/stubs -type f)
for f in "${files[@]}"; do bash -n "$f"; done
shellcheck -s bash -S warning -e SC1090,SC2034,SC2154 "${files[@]}"
echo "lint ok (${#files[@]} files)"

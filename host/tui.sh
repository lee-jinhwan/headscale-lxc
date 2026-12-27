# whiptail dialogs. With YES=1 nothing is asked: environment values or defaults are used.
# A variable that already has a value is offered as the default answer.
TITLE="headscale LXC"

wt() { whiptail --backtitle "headscale + Headplane + Caddy" --title "$TITLE" "$@" 3>&1 1>&2 2>&3; }

tui_input() {  # VAR text default validator
  local -n ref=$1
  local val=${ref:-$3}
  while [[ ${YES:-0} != 1 ]]; do
    val=$(wt --inputbox "$2" 12 72 "$val") || die "cancelled"
    if "$4" "$val"; then break; fi
    wt --msgbox "Not a valid value: ${val:-(empty)}" 8 60 || true
  done
  "$4" "$val" || die "$1 has an invalid value: ${val:-(empty)}"
  ref=$val
}

tui_yesno() {  # VAR text default(yes|no)
  local -n ref=$1
  local val=${ref:-$3} opt=() rc=0
  v_yn "$val" || die "$1 must be yes or no"
  if [[ ${YES:-0} != 1 ]]; then
    [[ $val == no ]] && opt=(--defaultno)
    wt "${opt[@]}" --yesno "$2" 14 72 || rc=$?
    case $rc in 0) val=yes ;; 1) val=no ;; *) die "cancelled" ;; esac
  fi
  ref=$val
}

tui_menu() {  # VAR text default tag label [tag label ...]
  local -n ref=$1
  local val=${ref:-$3}
  if [[ ${YES:-0} != 1 ]]; then
    val=$(wt --default-item "$val" --menu "$2" 18 72 8 "${@:4}") || die "cancelled"
  fi
  [[ -n $val ]] || die "$1 is empty"
  ref=$val
}

tui_token() {  # keeps the secret off every command line
  local val
  [[ ${YES:-0} == 1 ]] && { v_token "$CF_TOKEN" || die "CF_TOKEN has an invalid format"; return 0; }
  while :; do
    val=$(wt --passwordbox "Cloudflare API token (permission: Zone / DNS / Edit)${CF_TOKEN:+

Leave empty to keep the token entered before.}" 12 72) || die "cancelled"
    val=${val:-$CF_TOKEN}
    if v_token "$val"; then CF_TOKEN=$val; return 0; fi
    wt --msgbox "This does not look like an API token." 8 60 || true
  done
}

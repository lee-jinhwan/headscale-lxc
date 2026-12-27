# Input checks. Each returns 0 when the value is acceptable.
v_domain() { [[ $1 =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ ]]; }
v_base()   { v_domain "$1" && [[ $DOMAIN != "$1" && $DOMAIN != *".$1" ]]; }
v_zone()   { v_domain "$1" && [[ $BASE_DOMAIN == "$1" || $BASE_DOMAIN == *".$1" ]]; }
v_token()  { [[ $1 =~ ^[A-Za-z0-9_-]{20,}$ ]]; }
v_email()  { [[ -z $1 || $1 =~ ^[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+$ ]]; }
v_name()   { [[ $1 =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$ ]]; }
v_word()   { [[ $1 =~ ^[A-Za-z0-9._-]+$ ]]; }
v_version(){ [[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; }
v_num()    { [[ $1 =~ ^[1-9][0-9]*$ ]]; }
v_ctid()   { v_num "$1" && (($1 >= 100)); }
v_mem()    { v_num "$1" && (($1 >= 512)); }
v_disk()   { v_num "$1" && (($1 >= 4)); }
v_vlan()   { [[ -z $1 ]] || { v_num "$1" && (($1 <= 4094)); }; }
v_yn()     { [[ $1 == yes || $1 == no ]]; }
v_ip() {
  local o
  [[ $1 =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
  for o in "${BASH_REMATCH[@]:1}"; do ((10#$o <= 255)) || return 1; done
}
v_cidr()   { [[ $1 == */* ]] && v_ip "${1%/*}" && v_num "${1#*/}" && ((${1#*/} <= 32)); }
v_allow() {
  local c
  [[ -n $1 ]] || return 1
  for c in $1; do v_cidr "$c" || [[ $c =~ ^[0-9a-f:]+:[0-9a-f:]*/[0-9]{1,3}$ ]] || return 1; done
}

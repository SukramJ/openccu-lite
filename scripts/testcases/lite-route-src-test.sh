#!/bin/sh
# openccu-lite: the system's IPv4 address is the word after "src" of "ip -4 route get 1" (B-376,
# OpenCCU #4684).
#
# BusyBox ip prints "1.0.0.0 via <gw> dev eth0  src <ip>" - two spaces before "src" - so the
# old "cut -d' ' -f8" was the address only on a route with a gateway; on a static setup without
# one ("1.0.0.0 dev eth0  src <ip>") it was empty: the recovery's rcS showed "ERROR: No IP address
# set" instead of its URL, eQ3StartNetwork logged nothing and S50lighttpd's certificate check
# skipped the address.
#
# Every script that reads the address runs its own line against a mock ip with busybox's and
# iproute2's output, with and without a gateway, and with no route at all. Nothing needs root.
#
# Usage: sh scripts/testcases/lite-route-src-test.sh    (from the fork's checkout)
set -u
HERE=$(cd "$(dirname "$0")/../.." && pwd)
EXT="$HERE/buildroot-external"
FILES="
$EXT/package/recovery-system/external/overlay/base/etc/init.d/rcS
$EXT/overlay/base/etc/init.d/rcS
$EXT/overlay/base/etc/network/if-up.d/eQ3StartNetwork
$EXT/overlay/base/etc/init.d/S50lighttpd
"

T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails+1)); }

mkdir -p "$T/bin"
# the mock prints $ROUTE_OUT for "ip -4 route get 1", fails without a route
cat >"$T/bin/ip" <<'EOF'
#!/bin/sh
[ "$*" = "-4 route get 1" ] || { echo "mock ip: unexpected: $*" >&2; exit 2; }
[ -n "${ROUTE_OUT:-}" ] || { echo "RTNETLINK answers: Network is unreachable" >&2; exit 2; }
printf '%b' "$ROUTE_OUT"
EOF
chmod +x "$T/bin/ip"

# case|output of ip|expected address
CASES='busybox, gateway|1.0.0.0 via 192.168.1.1 dev eth0  src 192.168.1.10 \n|192.168.1.10
busybox, no gateway (static, on-link)|1.0.0.0 dev eth0  src 192.168.1.10 \n|192.168.1.10
busybox, no gateway, wlan0|1.0.0.0 dev wlan0  src 10.0.0.5 \n|10.0.0.5
iproute2, gateway|1.0.0.0 via 192.168.1.1 dev eth0 src 192.168.1.10 uid 0 \n    cache \n|192.168.1.10
iproute2, no gateway|1.0.0.0 dev eth0 src 192.168.1.10 uid 0 \n    cache \n|192.168.1.10
no route||'

for f in $FILES; do
  name=${f#"$EXT"/}
  line=$(grep -n 'IP=$(.*ip -4 route get 1' "$f")
  n=$(printf '%s\n' "$line" | grep -c .)
  [ "$n" -eq 1 ] && ok "$name: one address line" || { bad "$name: $n address lines"; continue; }
  case "$line" in
    *"cut -d' ' -f8"*) bad "$name: still takes field 8" ;;
    *src*) ok "$name: takes the word after src" ;;
    *) bad "$name: address line without src: $line" ;;
  esac
  # the line itself, indentation removed, then the result
  printf '%s\n' "${line#*:}" | sed 's/^[[:space:]]*//' >"$T/line.sh"
  echo 'printf "%s" "$IP"' >>"$T/line.sh"
  printf '%s\n' "$CASES" | while IFS='|' read -r what out want; do
    got=$(PATH="$T/bin:$PATH" ROUTE_OUT="$out" sh "$T/line.sh" 2>&1)
    if [ "$got" = "$want" ]; then
      echo "ok   $name: $what -> '${got}'"
    else
      echo "FAIL $name: $what -> '${got}', want '${want}'"
      echo x >>"$T/fails"
    fi
  done
done
[ -f "$T/fails" ] && fails=$((fails + $(wc -l <"$T/fails")))

if [ "$fails" -eq 0 ]; then
  echo "lite-route-src-test: all checks passed"
else
  echo "lite-route-src-test: $fails failed"
  exit 1
fi

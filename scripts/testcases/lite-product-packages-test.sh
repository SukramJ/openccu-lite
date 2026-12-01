#!/bin/sh
# openccu-lite: packages of the image that addons rely on stay in every lite product.
#
# An addon that uses a program of the system instead of shipping its own breaks without notice on
# a product whose config loses the package. The list below names each such package with the addon
# that relies on it; every lite product (LITE_PRODUCTS in lite-version.mk) must build it. Then the
# check itself on fake configs: one without the package and one that says "is not set" fail.
#
# Usage: sh scripts/testcases/lite-product-packages-test.sh    (from the fork's checkout)
set -u
HERE=$(cd "$(dirname "$0")/../.." && pwd)
EXT="$HERE/buildroot-external"

# <Buildroot option> <who relies on it>
RELIED_ON='
BR2_PACKAGE_RSYNC lite-addon-sync runs the system'"'"'s rsync and ships none
'

T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
fails=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; fails=$((fails+1)); }

# builds <config> <option>: the option is set to y on a line of its own
builds() { grep -qx "$2=y" "$1"; }

products=$(sed -n 's/^LITE_PRODUCTS:=//p' "$HERE/lite-version.mk")
[ -n "$products" ] && ok "lite-version.mk names the lite products: $products" || fail "lite-version.mk names no lite products"
n=0
for p in $products; do
  cfg="$EXT/configs/$p.config"
  if [ ! -f "$cfg" ]; then fail "$p: configs/$p.config is missing"; continue; fi
  n=$((n+1))
  echo "$RELIED_ON" | while read -r opt why; do
    [ -n "$opt" ] || continue
    if builds "$cfg" "$opt"; then echo "ok   $p: $opt=y ($why)"; else echo "FAIL $p: $opt is not built ($why)"; fi
  done >"$T/out"
  cat "$T/out"
  fails=$((fails + $(grep -c '^FAIL' "$T/out")))
done
[ "$n" -ge 6 ] && ok "$n lite product configs checked" || fail "only $n lite product configs found"

# the check itself
printf '%s\n' 'BR2_PACKAGE_RSYNC=y' >"$T/with.config"
printf '%s\n' '# BR2_PACKAGE_RSYNC is not set' >"$T/notset.config"
printf '%s\n' 'BR2_PACKAGE_RSYNC_EXTRA=y' >"$T/other.config"
builds "$T/with.config" BR2_PACKAGE_RSYNC && ok "a config with the option passes" || fail "a config with the option fails"
builds "$T/notset.config" BR2_PACKAGE_RSYNC && fail "a config that says \"is not set\" passes" || ok "a config that says \"is not set\" fails"
builds "$T/other.config" BR2_PACKAGE_RSYNC && fail "a look-alike option passes" || ok "a look-alike option fails"

[ "$fails" -eq 0 ] && echo "lite-product-packages-test: all passed" || echo "lite-product-packages-test: $fails failed"
[ "$fails" -eq 0 ]

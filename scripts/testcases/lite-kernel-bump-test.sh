#!/bin/sh
# openccu-lite: the kernel and firmware bump scripts (update-rpi-kernel.sh, update-rpi-firmware.sh,
# update-kernel-upstream.sh) write lite's product configs - aarch64-rpi3 and aarch64-rpi4 for the
# Pis, x86_64-ova for the VM - and the shared hash files, and leave upstream's configs alone.
# Offline: a stand-in wget serves made-up archives and a made-up sha256sums.asc.
# The archive's hash comes from two downloads that agree (the Pi kernel and firmware) or from one
# download that hashes as sha256sums.asc says (the VM kernel), task 563.
#
# 1. the real tree: the two Pi configs agree on kernel and firmware, and every lite pin has its
#    archive's line in the hash files;
# 2. the current pins again: nothing changes;
# 3. a new pin: the lite configs' line and the new hash line change, nothing else; the old hash
#    line stays while an upstream config still names it and goes when none does;
# 4. refused, with the files unchanged: a hash file that has the new archive's name with another
#    hash, Pi configs that disagree, a version kernel.org does not list, no argument while the Pi
#    kernel is pinned to a commit (the newest stable_ tag may be older), two downloads of a Pi
#    kernel or firmware archive that differ, a VM kernel archive that does not hash as
#    sha256sums.asc says, an archive that cannot be downloaded.
#
# Usage: sh scripts/testcases/lite-kernel-bump-test.sh    (from the fork's checkout)
set -u
HERE=$(cd "$(dirname "$0")/../.." && pwd)
BE="$HERE/buildroot-external"
for f in update-rpi-kernel.sh update-rpi-firmware.sh update-kernel-upstream.sh utils/utils.sh utils/lite-pin.sh; do
  [ -f "$HERE/scripts/$f" ] || { echo "scripts/$f not found"; exit 2; }
done

T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
fails=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; fails=$((fails+1)); }

val() { sed -n "s/^$1=\"\(.*\)\"\$/\1/p" "$2"; }
KVAR=BR2_LINUX_KERNEL_CUSTOM_TARBALL_LOCATION FVAR=BR2_PACKAGE_RPI_FIRMWARE_VERSION
VVAR=BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE
LH=patches/linux/linux.hash HH=patches/linux-headers/linux-headers.hash FH=patches/rpi-firmware/rpi-firmware.hash
has() { awk -v n="$2" '$1 == "sha256" && $3 == n { f = 1 } END { exit !f }' "$1"; }

# 1. the real tree
K3=$(val $KVAR "$BE/configs/aarch64-rpi3.config") K4=$(val $KVAR "$BE/configs/aarch64-rpi4.config")
F3=$(val $FVAR "$BE/configs/aarch64-rpi3.config") F4=$(val $FVAR "$BE/configs/aarch64-rpi4.config")
V=$(val $VVAR "$BE/configs/x86_64-ova.config")
[ -n "$K3" ] && [ "$K3" = "$K4" ] && ok "the Pi configs name one kernel (${K3##*/})" || fail "the Pi kernels: '$K3' / '$K4'"
[ -n "$F3" ] && [ "$F3" = "$F4" ] && ok "the Pi configs name one firmware ($F3)" || fail "the Pi firmware: '$F3' / '$F4'"
KID=$(basename "$K3" .tar.gz)
for h in $LH $HH; do
  has "$BE/$h" "$KID.tar.gz" && ok "$h has the Pi kernel" || fail "$h lacks $KID.tar.gz"
  has "$BE/$h" "linux-$V.tar.xz" && ok "$h has the VM kernel" || fail "$h lacks linux-$V.tar.xz"
done
has "$BE/$FH" "rpi-firmware-$F3.tar.gz" && ok "$FH has the Pi firmware" || fail "$FH lacks rpi-firmware-$F3.tar.gz"

# the stand-in wget: --spider and -O - for the files under $T/www/<host/path>; it counts the
# downloads of each file in <file>.count, and serves <file>.second instead on every second one
mkdir -p "$T/bin" "$T/www"
cat >"$T/bin/wget" <<'EOS'
#!/bin/sh
spider=0 url=
for a in "$@"; do case "$a" in --spider) spider=1 ;; http*) url=$a ;; esac; done
f="$WWW/${url#https://}"
[ -f "$f" ] || exit 8
[ "$spider" = 1 ] && exit 0
n=$(($(cat "$f.count" 2>/dev/null || echo 0) + 1)); echo "$n" >"$f.count"
if [ $((n % 2)) = 0 ] && [ -f "$f.second" ]; then cat "$f.second"; else cat "$f"; fi
EOS
chmod +x "$T/bin/wget"
serve() { # <url> <content>
  mkdir -p "$T/www/$(dirname "${1#https://}")" && printf '%s\n' "$2" >"$T/www/${1#https://}"
}
sum() { sha256sum "$T/www/${1#https://}" | awk '{ print $1 }'; }
downloads() { cat "$T/www/${1#https://}.count" 2>/dev/null || echo 0; }

NEWK=stable_20991231 NEWF=0123456789abcdef0123456789abcdef01234567 NEWV=6.18.999
KURL=https://github.com/raspberrypi/linux/archive
FURL=https://github.com/raspberrypi/firmware/archive
serve "$KURL/$KID.tar.gz" "the current Pi kernel"
serve "$KURL/$NEWK.tar.gz" "a newer Pi kernel"
serve "$FURL/$F3/rpi-firmware-$F3.tar.gz" "the current firmware"
serve "$FURL/$NEWF/rpi-firmware-$NEWF.tar.gz" "a newer firmware"
VURL=https://cdn.kernel.org/pub/linux/kernel/v6.x
serve "$VURL/linux-$V.tar.xz" "the current VM kernel"
serve "$VURL/linux-$NEWV.tar.xz" "a newer VM kernel"
SV=$(sum "$VURL/linux-$V.tar.xz") SN=$(sum "$VURL/linux-$NEWV.tar.xz")
# 6.18.998 is listed with a hash its archive does not have
serve "$VURL/linux-6.18.998.tar.xz" "a VM kernel kernel.org lists with another hash"
serve "$VURL/sha256sums.asc" "-----BEGIN PGP SIGNED MESSAGE-----
$SV  linux-$V.tar.xz
$SN  linux-$NEWV.tar.xz
0000000000000000000000000000000000000000000000000000000000000a05  linux-6.18.998.tar.xz
0000000000000000000000000000000000000000000000000000000000000a06  linux-6.18.997.tar.xz
0000000000000000000000000000000000000000000000000000000000000a03  linux-6.18.9.tar.xz
0000000000000000000000000000000000000000000000000000000000000a04  linux-6.12.999.tar.xz
-----BEGIN PGP SIGNATURE-----"

# a scratch copy of what the scripts read and write; the current pins' lines carry the made-up
# archives' hashes, so the current pins are "current"
R="$T/repo"
setup() {
  rm -rf "$R" && mkdir -p "$R/scripts/utils" "$R/buildroot-external" || exit 2
  cp "$HERE/scripts/update-rpi-kernel.sh" "$HERE/scripts/update-rpi-firmware.sh" \
    "$HERE/scripts/update-kernel-upstream.sh" "$R/scripts/"
  cp "$HERE/scripts/utils/utils.sh" "$HERE/scripts/utils/lite-pin.sh" "$R/scripts/utils/"
  cp -r "$BE/configs" "$BE/patches" "$R/buildroot-external/"
  for h in $LH $HH; do
    sed -i "s/^sha256  [0-9a-f]*  $KID\.tar\.gz\$/sha256  $(sum "$KURL/$KID.tar.gz")  $KID.tar.gz/;
            s/^sha256  [0-9a-f]*  linux-$V\.tar\.xz\$/sha256  $SV  linux-$V.tar.xz/" "$R/buildroot-external/$h"
  done
  sed -i "s/^sha256  [0-9a-f]*  rpi-firmware-$F3\.tar\.gz\$/sha256  $(sum "$FURL/$F3/rpi-firmware-$F3.tar.gz")  rpi-firmware-$F3.tar.gz/" \
    "$R/buildroot-external/$FH"
  rm -rf "$T/orig" && cp -r "$R/buildroot-external" "$T/orig"
}
run() { # <script> [<arg>]  -> $out, $rc
  out=$(cd "$R" && PATH="$T/bin:$PATH" WWW="$T/www" bash "scripts/$1" ${2:+"$2"} 2>&1); rc=$?
}
unchanged() { diff -r "$T/orig" "$R/buildroot-external" >/dev/null; }
# the files that differ from the copy before the run, sorted, space-separated
changed() { diff -rq "$T/orig" "$R/buildroot-external" | sed -n "s|^Files $T/orig/\([^ ]*\) and .*|\1|p" | LC_ALL=C sort | tr '\n' ' '; }
# the lines a run added and removed in one file, as "+line" / "-line"
delta() { diff "$T/orig/$1" "$R/buildroot-external/$1" | sed -n 's/^> /+/p; s/^< /-/p'; }

# 2. the current pins again
setup; run update-rpi-kernel.sh "$KID"
[ $rc = 0 ] && unchanged && ok "update-rpi-kernel.sh with the current pin changes nothing" ||
  { fail "update-rpi-kernel.sh with the current pin (rc $rc): $(changed)"; echo "$out"; }
setup; run update-rpi-firmware.sh "$F3"
[ $rc = 0 ] && unchanged && ok "update-rpi-firmware.sh with the current pin changes nothing" ||
  { fail "update-rpi-firmware.sh with the current pin (rc $rc): $(changed)"; echo "$out"; }
setup; run update-kernel-upstream.sh "$V"
[ $rc = 0 ] && unchanged && ok "update-kernel-upstream.sh with the current pin changes nothing" ||
  { fail "update-kernel-upstream.sh with the current pin (rc $rc): $(changed)"; echo "$out"; }

# 3. a new pin. The Pi kernel: an upstream config on the same pin keeps the old line
setup
sed -i "s|^$KVAR=.*|$KVAR=\"$K3\"|" "$R/buildroot-external/configs/rpi4.config"
cp "$R/buildroot-external/configs/rpi4.config" "$T/orig/configs/rpi4.config"
rm -f "$T/www/${KURL#https://}/$NEWK.tar.gz.count"
run update-rpi-kernel.sh "$NEWK"
[ "$(downloads "$KURL/$NEWK.tar.gz")" = 2 ] && ok "update-rpi-kernel.sh downloads the archive twice" ||
  fail "update-rpi-kernel.sh downloaded the archive $(downloads "$KURL/$NEWK.tar.gz") times"
want="configs/aarch64-rpi3.config configs/aarch64-rpi4.config $HH $LH "
[ $rc = 0 ] && [ "$(changed)" = "$want" ] && ok "update-rpi-kernel.sh writes the two Pi configs and the two hash files" ||
  { fail "update-rpi-kernel.sh changed (rc $rc): $(changed)"; echo "$out"; }
[ "$(delta configs/aarch64-rpi4.config)" = "-$KVAR=\"$K3\"
+$KVAR=\"$KURL/$NEWK.tar.gz\"" ] && ok "  aarch64-rpi4: only the tarball line" || fail "  aarch64-rpi4: $(delta configs/aarch64-rpi4.config)"
[ "$(delta $LH)" = "+sha256  $(sum "$KURL/$NEWK.tar.gz")  $NEWK.tar.gz" ] &&
  ok "  linux.hash: the new line added, the old one kept (rpi4.config names it)" || fail "  linux.hash: $(delta $LH)"
# ... and goes when no config names it
setup
for c in "$R"/buildroot-external/configs/*.config; do
  case "$c" in */aarch64-rpi3.config|*/aarch64-rpi4.config) ;; *) sed -i "\|/archive/$KID\.tar\.gz\"|d" "$c" ;; esac
done
rm -rf "$T/orig" && cp -r "$R/buildroot-external" "$T/orig"
run update-rpi-kernel.sh "$NEWK"
[ $rc = 0 ] && [ "$(delta $HH | sort)" = "$(printf '%s\n' "+sha256  $(sum "$KURL/$NEWK.tar.gz")  $NEWK.tar.gz" \
  "-sha256  $(sum "$KURL/$KID.tar.gz")  $KID.tar.gz" | sort)" ] &&
  ok "  linux-headers.hash: the old line goes when no config names it" || { fail "  linux-headers.hash: $(delta $HH)"; echo "$out"; }

# the firmware
setup; rm -f "$T/www/${FURL#https://}/$NEWF/rpi-firmware-$NEWF.tar.gz.count"
run update-rpi-firmware.sh "$NEWF"
[ "$(downloads "$FURL/$NEWF/rpi-firmware-$NEWF.tar.gz")" = 2 ] && ok "update-rpi-firmware.sh downloads the archive twice" ||
  fail "update-rpi-firmware.sh downloaded the archive $(downloads "$FURL/$NEWF/rpi-firmware-$NEWF.tar.gz") times"
want="configs/aarch64-rpi3.config configs/aarch64-rpi4.config $FH "
[ $rc = 0 ] && [ "$(changed)" = "$want" ] && ok "update-rpi-firmware.sh writes the two Pi configs and its hash file" ||
  { fail "update-rpi-firmware.sh changed (rc $rc): $(changed)"; echo "$out"; }
[ "$(delta configs/aarch64-rpi3.config)" = "-$FVAR=\"$F3\"
+$FVAR=\"$NEWF\"" ] && ok "  aarch64-rpi3: only the firmware line" || fail "  aarch64-rpi3: $(delta configs/aarch64-rpi3.config)"
if grep -rqF "$FVAR=\"$F3\"" "$R/buildroot-external/configs"; then
  fail "  a config still names the old firmware"
else
  [ "$(delta $FH | sort)" = "$(printf '%s\n' "+sha256  $(sum "$FURL/$NEWF/rpi-firmware-$NEWF.tar.gz")  rpi-firmware-$NEWF.tar.gz" \
    "-sha256  $(sum "$FURL/$F3/rpi-firmware-$F3.tar.gz")  rpi-firmware-$F3.tar.gz" | sort)" ] &&
    ok "  rpi-firmware.hash: the new line in, the unnamed old one out" || fail "  rpi-firmware.hash: $(delta $FH)"
fi

# the VM kernel: the newest 6.18.y of sha256sums.asc without an argument; an upstream config on
# the same version keeps the old line (upstream's ova.config is pinned to it here, as the real tree
# need not be: x86_64-ova may be ahead of upstream's configs)
setup
sed -i "s|^$VVAR=.*|$VVAR=\"$V\"|" "$R/buildroot-external/configs/ova.config"
cp "$R/buildroot-external/configs/ova.config" "$T/orig/configs/ova.config"
rm -f "$T/www/${VURL#https://}/linux-$NEWV.tar.xz.count"
run update-kernel-upstream.sh
[ "$(downloads "$VURL/linux-$NEWV.tar.xz")" = 1 ] && ok "update-kernel-upstream.sh downloads the archive once, against sha256sums.asc" ||
  fail "update-kernel-upstream.sh downloaded the archive $(downloads "$VURL/linux-$NEWV.tar.xz") times"
want="configs/x86_64-ova.config $HH $LH "
[ $rc = 0 ] && [ "$(changed)" = "$want" ] && ok "update-kernel-upstream.sh writes x86_64-ova and the two hash files" ||
  { fail "update-kernel-upstream.sh changed (rc $rc): $(changed)"; echo "$out"; }
[ "$(delta configs/x86_64-ova.config)" = "-$VVAR=\"$V\"
+$VVAR=\"$NEWV\"" ] && ok "  x86_64-ova: $V -> $NEWV, only that line" || fail "  x86_64-ova: $(delta configs/x86_64-ova.config)"
[ "$(delta $LH)" = "+sha256  $SN  linux-$NEWV.tar.xz" ] &&
  ok "  linux.hash: kernel.org's hash added, the old line kept (upstream's configs name $V)" || fail "  linux.hash: $(delta $LH)"
# ... and goes when no config names it
setup
for c in "$R"/buildroot-external/configs/*.config; do
  case "$c" in */x86_64-ova.config) ;; *) sed -i "/^$VVAR=\"$V\"\$/d" "$c" ;; esac
done
rm -rf "$T/orig" && cp -r "$R/buildroot-external" "$T/orig"
run update-kernel-upstream.sh
[ $rc = 0 ] && [ "$(delta $LH | sort)" = "$(printf '%s\n' "+sha256  $SN  linux-$NEWV.tar.xz" \
  "$(grep "  linux-$V\.tar\.xz\$" "$T/orig/$LH" | sed 's/^/-/')" | sort)" ] &&
  ok "  linux.hash: the old line goes when no config names $V" || { fail "  linux.hash: $(delta $LH)"; echo "$out"; }

# 4. refused, nothing changed
setup
for h in $LH $HH; do echo "sha256  $(printf %064d 7)  $NEWK.tar.gz" >>"$R/buildroot-external/$h"; done
rm -rf "$T/orig" && cp -r "$R/buildroot-external" "$T/orig"
run update-rpi-kernel.sh "$NEWK"
[ $rc != 0 ] && unchanged && ok "refused: the hash file has the new archive with another hash" ||
  { fail "another hash under the same name (rc $rc): $(changed)"; echo "$out"; }
setup
sed -i "s|^$FVAR=.*|$FVAR=\"$NEWF\"|" "$R/buildroot-external/configs/aarch64-rpi3.config"
rm -rf "$T/orig" && cp -r "$R/buildroot-external" "$T/orig"
run update-rpi-firmware.sh "$NEWF"
[ $rc != 0 ] && unchanged && ok "refused: the Pi configs name different firmware" ||
  { fail "different firmware in the Pi configs (rc $rc): $(changed)"; echo "$out"; }
setup
sed -i "s|^$KVAR=.*|$KVAR=\"$KURL/$NEWK.tar.gz\"|" "$R/buildroot-external/configs/aarch64-rpi4.config"
rm -rf "$T/orig" && cp -r "$R/buildroot-external" "$T/orig"
run update-rpi-kernel.sh "$NEWK"
[ $rc != 0 ] && unchanged && ok "refused: the Pi configs name different kernels" ||
  { fail "different kernels in the Pi configs (rc $rc): $(changed)"; echo "$out"; }
setup
sed -i "s|^$KVAR=.*|$KVAR=\"$KURL/0123456789abcdef0123456789abcdef01234567.tar.gz\"|" \
  "$R/buildroot-external/configs/aarch64-rpi3.config" "$R/buildroot-external/configs/aarch64-rpi4.config"
rm -rf "$T/orig" && cp -r "$R/buildroot-external" "$T/orig"
run update-rpi-kernel.sh
[ $rc != 0 ] && unchanged && echo "$out" | grep -q 'pinned to the commit' && ok "refused: no argument while the Pi kernel is a commit pin" ||
  { fail "no argument on a commit pin (rc $rc): $(changed)"; echo "$out"; }
setup; run update-kernel-upstream.sh 6.18.1000
[ $rc != 0 ] && unchanged && ok "refused: a version kernel.org does not list" ||
  { fail "an unlisted version (rc $rc): $(changed)"; echo "$out"; }

# two downloads that differ: the archive is not stable, there is no hash to pin
serve "$KURL/stable_20991230.tar.gz" "a Pi kernel archive"
serve "$KURL/stable_20991230.tar.gz.second" "the same Pi kernel archive, packed again"
setup; run update-rpi-kernel.sh stable_20991230
[ $rc != 0 ] && unchanged && echo "$out" | grep -q 'two downloads of .* differ' &&
  ok "refused: two downloads of the Pi kernel archive differ" || { fail "differing Pi kernel downloads (rc $rc): $(changed)"; echo "$out"; }
MISF=89abcdef0123456789abcdef0123456789abcdef
serve "$FURL/$MISF/rpi-firmware-$MISF.tar.gz" "a firmware archive"
serve "$FURL/$MISF/rpi-firmware-$MISF.tar.gz.second" "the same firmware archive, packed again"
setup; run update-rpi-firmware.sh "$MISF"
[ $rc != 0 ] && unchanged && echo "$out" | grep -q 'two downloads of .* differ' &&
  ok "refused: two downloads of the firmware archive differ" || { fail "differing firmware downloads (rc $rc): $(changed)"; echo "$out"; }
# the VM kernel's download must hash as sha256sums.asc says
setup; run update-kernel-upstream.sh 6.18.998
[ $rc != 0 ] && unchanged && echo "$out" | grep -q 'the published sum is' &&
  ok "refused: the VM kernel archive does not hash as sha256sums.asc says" || { fail "a VM kernel against another sum (rc $rc): $(changed)"; echo "$out"; }
# an archive that cannot be downloaded
setup; run update-kernel-upstream.sh 6.18.997
[ $rc != 0 ] && unchanged && echo "$out" | grep -q 'downloading .* failed' &&
  ok "refused: the VM kernel archive cannot be downloaded" || { fail "a missing VM kernel archive (rc $rc): $(changed)"; echo "$out"; }
setup; run update-rpi-kernel.sh stable_20991229
[ $rc != 0 ] && unchanged && echo "$out" | grep -q 'downloading .* failed' &&
  ok "refused: the Pi kernel archive cannot be downloaded" || { fail "a missing Pi kernel archive (rc $rc): $(changed)"; echo "$out"; }

echo "failures: $fails"
[ "$fails" -eq 0 ]

#!/bin/sh
# openccu-lite: the recovery's update runs no storage benchmark and logs the write rate.
#
# fwprepare ran fio's sd_bench on every update (128 MiB of direct writes and 20 s of random
# I/O) and only printed a warning from it. Task 529 took the step out: fwprepare has six steps,
# the status CGI and the fixtures count six, fio and check_storage.cgi stay in the recovery as
# the manual diagnosis, and fwinstall prints after each partition's dd how many bytes it wrote
# in what time (write_rate, from /proc/uptime).
#
#   - the static part: no fio in fwinstall.sh, the steps [1/6]..[6/6] and [1/5]..[5/5] each
#     once and in order, the benchmark's files still there, a write_rate after every dd that
#     writes a partition;
#   - now_cs and write_rate, taken from fwinstall.sh, under bash and - when docker is there -
#     under busybox ash (the recovery's shell): the line's shape, and no output and no failure
#     for values that are missing or absurd.
#
# Usage: sh scripts/testcases/lite-fwinstall-steps-test.sh    (from the fork's checkout)
set -u
HERE=$(cd "$(dirname "$0")/../.." && pwd)
REC="$HERE/buildroot-external/package/recovery-system/external"
FW="$REC/overlay/base/bin/fwinstall.sh"
CGI="$REC/overlay/base/www/cgi-bin/lite_unavailable.cgi"

fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails+1)); }

bash -n "$FW" && ok "fwinstall.sh parses" || bad "fwinstall.sh does not parse"
grep -v '^ *#' "$FW" | grep -q 'fio\|sd_bench' && bad "fwinstall.sh still runs the storage benchmark" || ok "no storage benchmark in fwinstall.sh"
grep -q 'Checking storage performance' "$FW" && bad "the storage step is still announced" || ok "the storage step is gone"
[ -f "$REC/overlay/base/usr/share/agnostics/sd_bench.fio" ] && ok "sd_bench.fio stays in the recovery" || bad "sd_bench.fio is gone"
grep -q 'sd_bench.fio' "$REC/package/hm-platform/rootfs-overlay/www/cgi-bin/check_storage.cgi" && ok "check_storage.cgi still runs it (the manual diagnosis)" || bad "check_storage.cgi lost the benchmark"

# the steps: fwprepare's [n/6] and fwinstall's [n/5], each once, in order
fp=$(sed -n '/^fwprepare()$/,/^}$/p' "$FW")
fi=$(sed -n '/^fwinstall()$/,/^}$/p' "$FW")
[ "$(echo "$fp" | grep -o 'echo -ne "\[[0-9]*/[0-9]*\]' | grep -o '[0-9]*/[0-9]*' | tr '\n' ' ')" = "1/6 2/6 3/6 4/6 5/6 6/6 " ] \
  && ok "fwprepare: steps 1/6 to 6/6, each once, in order" || bad "fwprepare's steps: $(echo "$fp" | grep -o '\[[0-9]*/[0-9]*\]' | tr '\n' ' ')"
[ "$(echo "$fi" | grep -o 'echo -ne "\[[0-9]*/[0-9]*\]' | grep -o '[0-9]*/[0-9]*' | tr '\n' ' ')" = "1/5 2/5 3/5 4/5 5/5 " ] \
  && ok "fwinstall: steps 1/5 to 5/5, each once, in order" || bad "fwinstall's steps: $(echo "$fi" | grep -o '\[[0-9]*/[0-9]*\]' | tr '\n' ' ')"
grep -q '\[ "\$m" = 6 \]' "$CGI" && ok "the status CGI counts six prepare steps" || bad "lite_unavailable.cgi does not know [n/6]"
grep -q '\[ "\$m" = 5 \]' "$CGI" && ok "and five install steps" || bad "lite_unavailable.cgi does not know [n/5]"

# every dd that writes a partition is timed and followed by its rate
n_dd=$(echo "$fi" | grep -c 'dd .*of="\${\(ROOTFS\|BOOTFS\)_DEV}".* conv=fsync')
n_start=$(echo "$fi" | grep -c 'WRITE_START=\$(now_cs)')
n_rate=$(echo "$fi" | grep -c 'write_rate ".*" "\${WRITE_START}"')
[ "$n_dd" -ge 4 ] && [ "$n_dd" = "$n_start" ] && [ "$n_dd" = "$n_rate" ] && ok "all $n_dd partition writes are timed and report their rate" || bad "$n_dd partition writes, $n_start timed, $n_rate rates"
echo "$fi" | grep -q 'conv=fsync' && ok "the writes end with fsync (the rate is the card's)" || bad "no conv=fsync"

# task 534: every partition write is announced by write_begin, and only a finished run ends it
n_begin=$(echo "$fi" | grep -c 'write_begin \(rootfs\|bootfs\)$')
[ "$n_begin" = "$n_start" ] && ok "every timed partition write is preceded by write_begin ($n_begin)" || bad "$n_begin write_begin for $n_start writes"
awk '/write_begin (rootfs|bootfs)$/ { w = NR } /WRITE_START=\$\(now_cs\)/ { if (!w || NR - w != 1) bad = 1; w = 0 } END { exit bad }' "$FW" && ok "write_begin sits right before each write's timer" || bad "a write without write_begin right before it"
[ "$(grep -c 'write_begin bootloader$' "$FW")" -ge 3 ] && ok "the boot loader sectors are announced (stream, GRUB, U-Boot)" || bad "write_begin bootloader: $(grep -c 'write_begin bootloader$' "$FW")"
rs=$(sed -n '/^resize_rootfs()$/,/^}$/p' "$FW")
echo "$rs" | grep -q 'write_begin partitions' && echo "$rs" | grep -q 'write_begin userfs' && ok "resize_rootfs announces its table rewrite and the userfs shrink" || bad "resize_rootfs writes unannounced"
[ "$(grep -c '^write_end$' "$FW")" = 1 ] && awk '/^write_end$/ { e = NR } /^echo "Finished firmware update successfully/ { f = NR } END { exit !(e && f && f - e == 1) }' "$FW" && ok "write_end once, right before the finished line" || bad "write_end not right before the finished line"

# the two functions, run: a fixed clock instead of /proc/uptime for the rate, the real one for now_cs
T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
{ sed -n '/^now_cs()$/,/^}$/p; /^write_rate()$/,/^}$/p' "$FW"
  cat <<'PROBE'
c=$(now_cs); case "$c" in ''|*[!0-9]*) echo "now_cs: '$c'" ;; *) echo "now_cs: number" ;; esac
now_cs() { echo 12130; }
echo "A[$(write_rate 268435456 10000)]"
echo "B[$(write_rate 1073741824 4130)]"
echo "C[$(write_rate '' 10000)]"
echo "D[$(write_rate 268435456 '')]"
echo "E[$(write_rate 268435456 12130)]"
echo "F[$(write_rate 268435456 99999)]"
echo "G[$(write_rate 'x; rm' 1)]"
now_cs() { :; }
echo "H[$(write_rate 268435456 10000)]"
write_rate 1 1; echo "rc=$?"
PROBE
} >"$T/probe.sh"
want='now_cs: number
A[268435456 bytes in 21.3 s (12.60 MB/s), ]
B[1073741824 bytes in 80.0 s (13.42 MB/s), ]
C[]
D[]
E[]
F[]
G[]
H[]
rc=0'
got=$(bash "$T/probe.sh" 2>&1)
[ "$got" = "$want" ] && ok "now_cs and write_rate under bash: the line, and nothing for missing or absurd values" || bad "bash: $got"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  docker pull -q busybox:stable >/dev/null 2>&1
  got=$(docker run --rm -v "$T/probe.sh:/probe.sh:ro" busybox:stable sh /probe.sh 2>&1)
  [ "$got" = "$want" ] && ok "the same under busybox ash and awk (the recovery's)" || bad "busybox: $got"
else
  echo "skip the busybox part: docker is not available"
fi

echo; [ "$fails" -eq 0 ] && { echo "lite-fwinstall-steps-test: all checks passed"; exit 0; }
echo "lite-fwinstall-steps-test: $fails check(s) failed"; exit 1

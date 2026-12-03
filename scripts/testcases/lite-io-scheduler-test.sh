#!/bin/sh
# openccu-lite (B-373): the system disk of a VM (virtio, SCSI, Xen) and NVMe drives get mq-deadline
# (64-openccu-lite-io-scheduler.rules). With the kernel's "none" a restore's or a backup's large
# write queued 1024 requests in front of PID 1's reads and the hardware watchdog reset the ova; the
# units' IOSchedulingClass=idle takes effect only with a scheduler that knows the classes.
#
# Usage: sh scripts/testcases/lite-io-scheduler-test.sh    (from the fork's checkout)
set -u
HERE=$(cd "$(dirname "$0")/../.." && pwd)
RULE="$HERE/buildroot-external/overlay/lite/usr/lib/udev/rules.d/64-openccu-lite-io-scheduler.rules"
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails+1)); }

[ -f "$RULE" ] && ok "the rule is in the lite overlay" || bad "no $RULE"
line=$(grep -v '^#' "$RULE" | grep 'ATTR{queue/scheduler}=')
case "$line" in
  *'ATTR{queue/scheduler}="mq-deadline"'*) ok "it sets mq-deadline" ;;
  *) bad "the scheduler line: '$line'" ;;
esac
# the kernel names it matches: a VM's and NVMe disks, never a partition, never mmcblk (the kernel's
# choice is mq-deadline there already) or loop/zram/ram
pat=$(printf '%s' "$line" | sed -n 's/.*KERNEL=="\([^"]*\)".*/\1/p')
match() { # <name>: does the KERNEL== pattern (| alternatives, shell globs) match?
  old=$IFS; IFS='|'
  for p in $pat; do
    IFS=$old
    # shellcheck disable=SC2254
    case "$1" in $p) return 0 ;; esac
  done
  IFS=$old
  return 1
}
for n in vda vdb sda sdb xvda nvme0n1; do match "$n" && ok "matches $n" || bad "does not match $n"; done
for n in mmcblk0 loop0 zram0 ram0 sr0; do match "$n" && bad "matches $n" || ok "leaves $n alone"; done
grep -q 'ENV{DEVTYPE}!="disk", GOTO=' "$RULE" && ok "whole disks only (DEVTYPE=disk)" || bad "partitions are not excluded"
grep -q 'ACTION!="add|change", GOTO=' "$RULE" && ok "on add and change" || bad "the ACTION guard is missing"
if command -v udevadm >/dev/null 2>&1 && udevadm verify --help >/dev/null 2>&1; then
  udevadm verify "$RULE" >/dev/null 2>&1 && ok "udevadm verify" || bad "udevadm verify: $(udevadm verify "$RULE" 2>&1 | head -3)"
else
  echo "skip udevadm verify (not here)"
fi

if [ "$fails" -eq 0 ]; then
  echo "lite-io-scheduler-test: all passed"
  exit 0
fi
echo "lite-io-scheduler-test: $fails failed"
exit 1

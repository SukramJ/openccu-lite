#!/bin/sh
# shellcheck shell=dash disable=SC2169
#
# openccu-lite (task 534): "Install again" on the recovery's page that waits after an update
# could not be written (lib/recovery-waiting.sh). One more attempt from the kept update -
# S90AutoUpdate's "again": the new system on success, the waiting page again on a failure. It
# runs detached from this request, as an update at boot does, and claims the recovery action
# lock itself (fwinstall.sh); this page answers once it has, with the page that shows its output.

echo -ne "Content-Type: text/html; charset=iso-8859-1\r\n\r\n"

# check the request (CSRF); the lock is fwinstall.sh's, so it is only looked at here
. /lib/librecovery.sh
recovery_check_request || exit 1
recovery_trap_signals

if [ ! -f /tmp/.recoveryWaiting ]; then
  echo "ERROR: no update waits to be installed again"
  exit 1
fi
if recovery_locked; then
  echo "ERROR: another recovery action (e.g. firmware update) is currently running"
  exit 1
fi

rm -f /tmp/.recoveryWaiting
if command -v setsid >/dev/null 2>&1; then
  setsid /etc/init.d/S90AutoUpdate again </dev/null >/dev/null 2>&1 &
else
  ( /etc/init.d/S90AutoUpdate again </dev/null >/dev/null 2>&1 & )
fi

# until the install has started (or has already ended and waits again), then its output
i=0
while [ "${i}" -lt 40 ] && [ ! -f /tmp/.runningFirmwareUpdate ] && [ ! -f /tmp/.recoveryWaiting ]; do
  sleep 0.25
  i=$((i + 1))
done
echo '<html><head><meta http-equiv="refresh" content="0; url=/"></head><body><a href="/">Recovery</a></body></html>'

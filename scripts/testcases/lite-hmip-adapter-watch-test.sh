#!/bin/sh
# openccu-lite task 523: lite-hmip-adapter-watch, hmipserver.service's ExecStartPost before the ready
# step, restarts the unit when HMIPServer.jar's radio adapter handshake stalled - no "Adapter ...
# initialized" line DELAY seconds after "Update security counter to calculation" while the server
# still logs "still unfulfilled: [connector.open]" - at most twice per boot, only for HMIPServer.jar,
# only while the start's JVM is the main process of the still activating unit, never while the
# system stops, a radio change holds the units or the recovery is due. Stand-ins for systemctl,
# journalctl and /proc/uptime; nothing needs root.
#
# Usage: sh scripts/testcases/lite-hmip-adapter-watch-test.sh    (from the fork's checkout)
set -u
HERE=$(cd "$(dirname "$0")/../.." && pwd)
W="$HERE/buildroot-external/overlay/lite/usr/libexec/occu/lite-hmip-adapter-watch"
U="$HERE/buildroot-external/overlay/lite/usr/lib/systemd/system/hmipserver.service"
[ -f "$W" ] || { echo "lite-hmip-adapter-watch not found at $W"; exit 2; }

T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails+1)); }

# the systemctl stand-in: answers from files, logs what it is asked to do
cat >"$T/systemctl" <<'EOF'
#!/bin/sh
case "$*" in
  "show -p MainPID --value hmipserver.service") cat "$FAKE/mainpid" ;;
  "show -p ActiveState --value hmipserver.service") cat "$FAKE/active" ;;
  is-system-running) cat "$FAKE/system" ;;
  *) echo "$*" >>"$FAKE/calls" ;;
esac
EOF
# the journalctl stand-in: the JVM's lines when asked for its PID; each read moves the clock on by
# 1000 s, so a watch that saw no stall leaves its loop at the next round (LIMIT 500)
cat >"$T/journalctl" <<'EOF'
#!/bin/sh
echo "$*" >>"$FAKE/journal-args"
read -r up _ <"$FAKE/uptime"
echo "$((${up%.*} + 1000)).00 0.00" >"$FAKE/uptime"
case "$*" in *"_PID=$(cat "$FAKE/mainpid")"*) cat "$FAKE/journal" ;; esac
EOF
chmod +x "$T/systemctl" "$T/journalctl"

L='de.eq3.cbcs.server.local.base.internal.HMIPTRXInitialResponseListener [RXTXPortMonitor(/dev/mmd_hmip)]'
# a journal line of the JVM at <seconds since the boot>
line() { printf '[%8d.%06d] box hmipserver[2540]: %s\n' "$1" 123456 "$2" >>"$T/fake/journal"; }
counter() { line "$1" "$L Current Security Counter: 25454450"; line "$1" "$L Update security counter to calculation: 25760303"; }
initialized() { line "$1" "$L TRX adapter has 12 link partners"; line "$1" "$L Adapter with Access Point id 3014F711A0000000000000 initialized"; }
stuck() { # from to: the server's line every 7 s
  i=$1
  while [ "$i" -le "$2" ]; do
    line "$i" "SYSTEM ADVICE: pre-conditions for deployment of LegacyAPIWorker still not met (still unfulfilled: [connector.open])"
    i=$((i + 7))
  done
}

reset() {
  rm -rf "$T/fake" "$T/state" "$T/radio" "$T/recovery"
  mkdir -p "$T/fake" "$T/radio"
  echo 2540 >"$T/fake/mainpid"
  echo activating >"$T/fake/active"
  echo starting >"$T/fake/system"
  echo "1000.42 1800.00" >"$T/fake/uptime"
  : >"$T/fake/journal"
  line 840 "Init Hardware Info"
}

run() { # [class]
  FAKE="$T/fake" MAINPID=2540 HMIP_CLASS=${1-de.eq3.ccu.server.ip.HMIPServer} \
    HMIP_ADAPTER_WATCH_POLL=0 HMIP_ADAPTER_WATCH_LIMIT=500 \
    HMIP_ADAPTER_WATCH_SYSTEMCTL="$T/systemctl" HMIP_ADAPTER_WATCH_JOURNALCTL="$T/journalctl" \
    HMIP_ADAPTER_WATCH_UPTIME="$T/fake/uptime" HMIP_ADAPTER_WATCH_STATE="$T/state" \
    OCCU_RADIO_RUN_DIR="$T/radio" HMIP_ADAPTER_WATCH_RECOVERY="$T/recovery" \
    timeout 20 sh "$W" --watch >"$T/out" 2>&1
}
restarts() { n=$(grep -c '^--no-block restart hmipserver.service$' "$T/fake/calls" 2>/dev/null); echo "${n:-0}"; }

[ -x "$W" ] && ok "the script is executable" || bad "$W must be executable"

# the stall of openccu-lite#26: the handshake stopped after the security counter step 130 s ago, the
# server has logged that it waits for the adapter ever since
reset; counter 870; stuck 875 995
run
[ "$(restarts)" = 1 ] && ok "stalled 130 s after the security counter step, still waiting: one restart" || bad "stall: restarts=$(restarts) $(cat "$T/out")"
grep -q '^<4>lite-hmip-adapter-watch: the radio adapter is not initialized 130 s after the security counter step' "$T/out" && ok "the warning says how long" || bad "the line: $(cat "$T/out")"
grep -q '(1 of at most 2 this boot)' "$T/out" && ok "the line counts the restart" || bad "count: $(cat "$T/out")"
[ "$(wc -l <"$T/out")" -eq 1 ] && ok "a restart logs one line, nothing else" || bad "extra output: $(cat "$T/out")"
grep -q -- '-o short-monotonic _PID=2540' "$T/fake/journal-args" && ok "it reads the JVM's own lines, in seconds since the boot" || bad "journalctl args: $(cat "$T/fake/journal-args")"
echo "1000.42 1800.00" >"$T/fake/uptime"
run
[ "$(restarts)" = 2 ] && ok "second stall in the same boot: a second restart" || bad "second: restarts=$(restarts)"
reset; counter 870; stuck 875 995; mkdir -p "$T/state"; echo 2 >"$T/state/restarts"; : >"$T/fake/calls"
run
[ "$(restarts)" = 0 ] && ok "third stall: no restart loop" || bad "third: restarts=$(restarts)"
grep -q 'not restarting again (2 restarts this boot, at most 2)' "$T/out" && ok "the limit says so" || bad "limit line: $(cat "$T/out")"

# a healthy start: the handshake ended within the second
reset; stuck 845 866; counter 870; initialized 870
run
[ "$(restarts)" = 0 ] && [ ! -s "$T/out" ] && ok "adapter initialized: quiet, no restart" || bad "healthy: $(cat "$T/out") restarts=$(restarts)"
# a slow start of a large installation: the device data still loads, the server waits for the adapter
# for minutes, and the handshake has not begun
reset; stuck 845 995
run
[ "$(restarts)" = 0 ] && ok "waiting for the adapter while the data loads (no security counter step yet): no restart" || bad "slow load: restarts=$(restarts)"
# the waiting lines from before the handshake do not count for it
reset; stuck 845 866; counter 870
run
[ "$(restarts)" = 0 ] && ok "no waiting line after the security counter step: no restart" || bad "old waiting lines: restarts=$(restarts)"
# not yet long enough
reset; counter 900; stuck 905 995
run
[ "$(restarts)" = 0 ] && ok "100 s after the security counter step: not yet" || bad "too early: restarts=$(restarts)"
reset; counter 880; stuck 885 995
run
[ "$(restarts)" = 1 ] && ok "120 s after it: restart" || bad "at the delay: restarts=$(restarts)"
# the server no longer says it waits
reset; counter 870; stuck 875 960
run
[ "$(restarts)" = 0 ] && ok "no waiting line for 40 s: no restart" || bad "stale waiting line: restarts=$(restarts)"
# the adapter came up late, other lines after it
reset; counter 870; stuck 875 900; initialized 905
run
[ "$(restarts)" = 0 ] && ok "adapter initialized after a while: no restart" || bad "late init: restarts=$(restarts)"
# an initialized adapter is never restarted, whatever else the server logs
reset; counter 870; initialized 871; stuck 875 995
run
[ "$(restarts)" = 0 ] && ok "adapter initialized, waiting lines after it: no restart" || bad "init then waiting: restarts=$(restarts)"
# a second handshake in the same JVM counts from its own step
reset; counter 800; initialized 800; counter 900; stuck 905 995
run
[ "$(restarts)" = 0 ] && ok "a later handshake 100 s ago: not yet" || bad "second handshake: restarts=$(restarts)"

reset; counter 870; stuck 875 995; echo 3999 >"$T/fake/mainpid"
run
[ "$(restarts)" = 0 ] && ok "a newer JVM is the main process (restarted meanwhile): no restart" || bad "mainpid"
reset; counter 870; stuck 875 995; echo active >"$T/fake/active"
run
[ "$(restarts)" = 0 ] && ok "the unit is active (the server finished): no restart" || bad "active"
reset; counter 870; stuck 875 995; echo deactivating >"$T/fake/active"
run
[ "$(restarts)" = 0 ] && ok "the unit is stopping: no restart" || bad "deactivating"
reset; counter 870; stuck 875 995; echo stopping >"$T/fake/system"
run
[ "$(restarts)" = 0 ] && ok "the system shuts down: no restart" || bad "shutdown"
reset; counter 870; stuck 875 995; echo 900 >"$T/radio/changing"
run
[ "$(restarts)" = 0 ] && ok "a radio change holds the units: no restart" || bad "radio change"
reset; counter 870; stuck 875 995; : >"$T/recovery"
run
[ "$(restarts)" = 0 ] && ok "the recovery is due: no restart" || bad "recovery"

reset; counter 870; stuck 875 995
run de.eq3.ccu.server.HMServer
[ "$(restarts)" = 0 ] && [ ! -s "$T/out" ] && ok "HMServer.jar (HmIP none) is not watched" || bad "HMServer.jar"
reset; counter 870; stuck 875 995
run ""
[ "$(restarts)" = 0 ] && ok "no HMIP_CLASS: not watched" || bad "no class"

# the launcher returns at once and leaves the watch in the background
reset; counter 870; stuck 875 995
start=$(date +%s)
FAKE="$T/fake" MAINPID=2540 HMIP_CLASS=de.eq3.ccu.server.ip.HMIPServer HMIP_ADAPTER_WATCH_POLL=1 \
  HMIP_ADAPTER_WATCH_LIMIT=500 HMIP_ADAPTER_WATCH_SYSTEMCTL="$T/systemctl" \
  HMIP_ADAPTER_WATCH_JOURNALCTL="$T/journalctl" HMIP_ADAPTER_WATCH_UPTIME="$T/fake/uptime" \
  HMIP_ADAPTER_WATCH_STATE="$T/state" OCCU_RADIO_RUN_DIR="$T/radio" HMIP_ADAPTER_WATCH_RECOVERY="$T/recovery" \
  "$W" >"$T/out" 2>&1
rc=$?
[ "$rc" = 0 ] && [ $(( $(date +%s) - start )) -le 1 ] && ok "the launcher returns at once with 0" || bad "launcher rc=$rc"
i=0
while [ "$(restarts)" = 0 ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
[ "$(restarts)" = 1 ] && ok "the background watch restarts after its poll" || bad "background watch: restarts=$(restarts)"
reset; counter 870; stuck 875 995
FAKE="$T/fake" MAINPID=2540 HMIP_CLASS=de.eq3.ccu.server.HMServer HMIP_ADAPTER_WATCH_POLL=0 \
  HMIP_ADAPTER_WATCH_LIMIT=500 HMIP_ADAPTER_WATCH_SYSTEMCTL="$T/systemctl" \
  HMIP_ADAPTER_WATCH_JOURNALCTL="$T/journalctl" HMIP_ADAPTER_WATCH_UPTIME="$T/fake/uptime" \
  HMIP_ADAPTER_WATCH_STATE="$T/state" OCCU_RADIO_RUN_DIR="$T/radio" HMIP_ADAPTER_WATCH_RECOVERY="$T/recovery" \
  "$W" >"$T/out" 2>&1
sleep 0.5
[ "$(restarts)" = 0 ] && ok "the launcher starts no watch for HMServer.jar" || bad "launcher HMServer.jar"

# the defaults: 120 s after the step, a waiting line within 30 s, at most twice
grep -q '^DELAY=${HMIP_ADAPTER_WATCH_DELAY:-120}$' "$W" && grep -q '^FRESH=${HMIP_ADAPTER_WATCH_FRESH:-30}$' "$W" &&
  grep -q '^MAX=${HMIP_ADAPTER_WATCH_MAX:-2}$' "$W" && ok "the defaults: 120 s, 30 s, twice per boot" || bad "the defaults changed"

# the unit: the watch before the ready step (which blocks until the server is started), as root, its
# failure ignored; the start timeout stays the backstop
ready=$(grep -n '^ExecStartPost=+/usr/bin/occulited radio ready hmipserver$' "$U" | cut -d: -f1)
watch=$(grep -n '^ExecStartPost=-+/usr/libexec/occu/lite-hmip-adapter-watch$' "$U" | cut -d: -f1)
if [ -n "$ready" ] && [ -n "$watch" ] && [ "$watch" -lt "$ready" ]; then
  ok "hmipserver.service runs the watch before the ready step"
else
  bad "hmipserver.service: ExecStartPost=-+/usr/libexec/occu/lite-hmip-adapter-watch before the ready step (ready=$ready watch=$watch)"
fi
grep -q '^KillMode=control-group$' "$U" && ok "the unit's stop ends the watch (KillMode=control-group)" || bad "KillMode=control-group"
grep -q '^TimeoutStartSec=420$' "$U" && ok "the start timeout is unchanged (420 s)" || bad "TimeoutStartSec changed"

if [ "$fails" -gt 0 ]; then echo "$fails failed"; exit 1; fi
echo "all passed"

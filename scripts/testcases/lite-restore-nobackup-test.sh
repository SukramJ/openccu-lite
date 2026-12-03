#!/bin/sh
# openccu-lite (B-372): a restore keeps the directories tagged .nobackup. A backup carries such a
# directory and its tag but not its contents (createBackup.sh, tar --exclude-tag=.nobackup), so
# S05CheckBackupRestore, which empties /usr/local before it unpacks the backup, keeps them and the
# way to them: the local backups of a nightly backup target on the userfs (/usr/local/sdcard/backup
# on the ova) are still there after the restore, and the target folder with them. Everything
# else is replaced as before. occu-backup-restore.service drops occulited's session store (tagged
# too) when a restore is pending: a restore still logs everyone out. The unit runs the unpack at
# the lowest priority (idle I/O, nice 19, CPUWeight=idle, MemoryHigh=256M): a large backup must not
# starve PID 1's watchdog pings.
#
# Runs S05CheckBackupRestore itself on a stand-in root (its /usr/local and tar -C / rewritten),
# with a backup made by createBackup.sh's own tar line, under bash (busybox ash's [[ ]]).
#
# Usage: sh scripts/testcases/lite-restore-nobackup-test.sh    (from the fork's checkout)
set -u
HERE=$(cd "$(dirname "$0")/../.." && pwd)
S05="$HERE/buildroot-external/overlay/base/etc/init.d/S05CheckBackupRestore"
CREATE="$HERE/buildroot-external/overlay/base-openccu/bin/createBackup.sh"
UNIT="$HERE/buildroot-external/overlay/lite/usr/lib/systemd/system/occu-backup-restore.service"

T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails+1)); }

SH="bash"
command -v bash >/dev/null 2>&1 || SH="sh"
$SH -n "$S05" && ok "S05CheckBackupRestore parses" || bad "S05CheckBackupRestore does not parse"

# the script on the stand-in root
R="$T/root"
sed -e "s#/usr/local#$R/usr/local#g" -e "s#tar -C / #tar -C $R #" "$S05" > "$T/S05"
grep -q "tar -C $R " "$T/S05" && ok "the unpack is redirected to the stand-in root" || bad "S05CheckBackupRestore unpacks differently now - recheck the rewrite"
if grep -n '/usr/local' "$T/S05" | grep -v "$R/usr/local" | grep -qv '^[0-9]*:#'; then
  bad "a /usr/local path escaped the rewrite"
fi

# createBackup.sh's tar line: the excludes and --exclude-tag=.nobackup
TARLINE=$(grep -m1 '/bin/tar -C / .*--exclude-tag=.nobackup' "$CREATE")
[ -n "$TARLINE" ] && ok "createBackup.sh archives with --exclude-tag=.nobackup" || bad "createBackup.sh's tar line is not found"

# the system the backup was made on (B) and the system it is restored onto (L)
mk() { mkdir -p "$(dirname "$1")" && printf '%s\n' "$2" > "$1"; }
B="$T/backup-src"
mk "$B/usr/local/etc/config/setting" "from the backup"
mk "$B/usr/local/etc/config/only-in-backup" "b"
mk "$B/usr/local/etc/occulite/users.json" "backup users"
mk "$B/usr/local/addons/foo/etc/conf" "foo settings from the backup"
mk "$B/usr/local/addons/foo/bin/.nobackup" ""
mk "$B/usr/local/addons/foo/bin/prog" "foo program on the backup's system"
mk "$B/usr/local/sdcard/.nobackup" ""
mk "$B/usr/local/sdcard/backup/old.sbk" "a backup on the backup's own system"
( cd "$B" && eval "$(printf '%s' "$TARLINE" | sed -e 's#^ *##' -e 's#/bin/tar -C / #tar -C . #' -e 's#"\${TMPDIR}/usr_local.tar.gz"#"$T/usr_local.tar.gz"#' -e 's#"\${BACKUPDIR}"#usr/local/sdcard/backup#' -e 's# 2>/dev/null$##')" )
rc=$?
[ $rc = 0 ] && [ -s "$T/usr_local.tar.gz" ] && ok "the backup is made with createBackup.sh's options" || bad "the backup could not be made (rc $rc)"
tar -tzf "$T/usr_local.tar.gz" > "$T/members"
grep -qx 'usr/local/sdcard/.nobackup' "$T/members" && ! grep -q 'usr/local/sdcard/backup' "$T/members" \
  && ok "the backup carries sdcard/ and its tag, not its contents" || bad "the backup's members: $(tr '\n' ' ' < "$T/members")"

L="$R/usr/local"
setup() {
  rm -rf "$R"
  mk "$L/etc/config/setting" "on the system before the restore"
  mk "$L/etc/config/only-on-system" "s"
  mk "$L/etc/occulite/users.json" "system users"
  mk "$L/etc/occulite/sessions/.nobackup" ""
  mk "$L/etc/occulite/sessions/sessions.json" "sessions"
  mk "$L/etc/occulite/backup-key/.nobackup" ""
  mk "$L/etc/occulite/backup-key/box-identity.txt" "AGE-SECRET-KEY-1..."
  mk "$L/sdcard/.nobackup" ""
  mk "$L/sdcard/backup/.nobackup" ""
  mk "$L/sdcard/backup/nightly-1.sbk.age" "1"
  mk "$L/sdcard/backup/nightly-2.sbk.age" "2"
  mk "$L/sdcard/measurement/x" "m"
  mk "$L/var/.nobackup" ""
  mk "$L/var/log/journal/j" "j"
  mk "$L/addons/foo/etc/conf" "foo settings on the system"
  mk "$L/addons/foo/bin/.nobackup" ""
  mk "$L/addons/foo/bin/prog" "foo program on this system"
  mk "$L/addons/foo/data/d" "d"
  mk "$L/addons/bar/run.sh" "bar, untagged"
  mk "$L/deep/a/b/c/.nobackup" ""
  mk "$L/deep/a/b/c/keep" "k"
  mk "$L/deep/a/b/drop" "x"
  mk "$L/deep/a/drop" "x"
  mk "$L/.hidden-file" "h"
  mk "$L/..odd" "o"
  mk "$L/name with spaces/f" "s"
  mk "$L/lost+found/x" "lf"
  ln -s sdcard "$L/link-to-sdcard"
  ln -s /nonexistent "$L/dangling"
  mkdir -p "$L/tmp" && touch "$L/tmp/.nobackup"
  cp "$T/usr_local.tar.gz" "$L/tmp/usr_local.tar.gz"
  touch "$L/.doBackupRestore"
}

# no restore pending: nothing changes
setup
rm -f "$L/.doBackupRestore"
( cd "$R" && find . | LC_ALL=C sort ) > "$T/before"
out=$($SH "$T/S05" start 2>&1)
( cd "$R" && find . | LC_ALL=C sort ) > "$T/after"
cmp -s "$T/before" "$T/after" && echo "$out" | grep -q "not required" && ok "no marker: nothing restored, nothing removed" || bad "no marker: '$out'"

# the restore
setup
out=$($SH "$T/S05" start 2>&1)
echo "$out" | grep -q "OK: backup successfully restored" && ok "the restore runs ($out)" || bad "the restore: '$out'"
[ ! -e "$L/.doBackupRestore" ] && ok "the marker is removed" || bad "the marker is still there"

c() { cat "$1" 2>/dev/null; }
[ "$(c "$L/sdcard/backup/nightly-1.sbk.age")$(c "$L/sdcard/backup/nightly-2.sbk.age")" = "12" ] \
  && ok "the nightly target's backups survive the restore" || bad "the nightly target's backups are gone"
[ -f "$L/sdcard/backup/.nobackup" ] && ok "the nightly target folder is still there and tagged" || bad "the nightly target folder is gone"
[ ! -e "$L/sdcard/backup/old.sbk" ] && ok "nothing of the backup's own target appears" || bad "the backup's own target files appear"
[ -f "$L/sdcard/measurement/x" ] && [ -f "$L/sdcard/.nobackup" ] && ok "sdcard is kept whole" || bad "sdcard lost contents"
[ -f "$L/var/log/journal/j" ] && ok "the tagged /usr/local/var (logs) is kept" || bad "/usr/local/var was emptied"
[ "$(c "$L/etc/occulite/backup-key/box-identity.txt")" = "AGE-SECRET-KEY-1..." ] && ok "the system's own backup identity (tagged) is kept" || bad "the backup identity is gone"
[ "$(c "$L/addons/foo/bin/prog")" = "foo program on this system" ] && ok "an addon's tagged program directory is kept" || bad "foo/bin: '$(c "$L/addons/foo/bin/prog")'"
[ "$(c "$L/addons/foo/etc/conf")" = "foo settings from the backup" ] && ok "the addon's settings come from the backup" || bad "foo/etc/conf: '$(c "$L/addons/foo/etc/conf")'"
[ ! -e "$L/addons/foo/data" ] && ok "the addon's untagged directories go" || bad "foo/data is still there"
[ ! -e "$L/addons/bar" ] && ok "an untagged addon directory goes" || bad "addons/bar is still there"
[ -f "$L/deep/a/b/c/keep" ] && [ ! -e "$L/deep/a/b/drop" ] && [ ! -e "$L/deep/a/drop" ] \
  && ok "a deep tagged directory is kept, its untagged neighbours go" || bad "deep: $(cd "$L/deep" && find . | tr '\n' ' ')"
[ "$(c "$L/etc/config/setting")" = "from the backup" ] && ok "a file of the backup replaces the system's" || bad "setting: '$(c "$L/etc/config/setting")'"
[ -f "$L/etc/config/only-in-backup" ] && [ ! -e "$L/etc/config/only-on-system" ] && ok "untagged files not in the backup go, the backup's come" || bad "etc/config: $(ls -A "$L/etc/config" | tr '\n' ' ')"
[ "$(c "$L/etc/occulite/users.json")" = "backup users" ] && ok "occulited's users are the backup's" || bad "users.json: '$(c "$L/etc/occulite/users.json")'"
[ ! -e "$L/.hidden-file" ] && [ ! -e "$L/..odd" ] && [ ! -e "$L/name with spaces" ] && ok "dot files and odd names go as before" || bad "odd names left: $(ls -A "$L" | tr '\n' ' ')"
[ ! -e "$L/link-to-sdcard" ] && [ ! -L "$L/dangling" ] && ok "links go, never followed" || bad "a link is left"
[ -f "$L/lost+found/x" ] && [ -f "$L/tmp/usr_local.tar.gz" ] && ok "tmp and lost+found are left alone as before" || bad "tmp or lost+found touched"

# the unit: the session store goes before the script, only when a restore is pending
line=$(sed -n "s#^ExecStartPre=-/bin/sh -c '\(.*sessions.*\)'\$#\1#p" "$UNIT")
[ -n "$line" ] && ok "occu-backup-restore.service clears the session store" || bad "occu-backup-restore.service has no session line"
pre=$(grep -n 'sessions; fi' "$UNIT" | cut -d: -f1); start=$(grep -n '^ExecStart=' "$UNIT" | cut -d: -f1)
[ -n "$pre" ] && [ -n "$start" ] && [ "$pre" -lt "$start" ] && ok "it runs before the restore script" || bad "the session line is not before ExecStart"
run_unit_line() { sh -c "$(printf '%s' "$line" | sed "s#/usr/local#$L#g")"; }
setup; run_unit_line
[ ! -e "$L/etc/occulite/sessions" ] && ok "restore pending: the session store is removed" || bad "restore pending: the sessions are still there"
setup; rm -f "$L/.doBackupRestore"; run_unit_line
[ -f "$L/etc/occulite/sessions/sessions.json" ] && ok "no restore pending: the sessions stay" || bad "no restore pending: the sessions were removed"
setup; rm -f "$L/tmp/usr_local.tar.gz"; run_unit_line
[ -f "$L/etc/occulite/sessions/sessions.json" ] && ok "a marker without the archive: the sessions stay (S05 restores nothing)" || bad "a marker without an archive removed the sessions"

# the unpack at the lowest priority, so PID 1 keeps pinging the watchdog (as occulited's script units)
for prop in IOSchedulingClass=idle Nice=19 CPUWeight=idle MemoryHigh=256M; do
  grep -qx "$prop" "$UNIT" && ok "occu-backup-restore.service: $prop" || bad "occu-backup-restore.service lacks $prop"
done

if [ "$fails" -eq 0 ]; then
  echo "lite-restore-nobackup-test: all passed"
  exit 0
fi
echo "lite-restore-nobackup-test: $fails failed"
exit 1

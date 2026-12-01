#!/bin/sh
# openccu-lite: scripts/lite-script-spelling.sh against fake repository roots - it must fail on
# "Skript" (compounds and any case) and the plural "Scripte", and pass on "Script", "Scripts",
# "Scriptes", "JavaScript", binary files and changelogs. Then the fork itself must pass.
#
# Usage: sh scripts/testcases/lite-script-spelling-test.sh    (from the fork's checkout)
set -u
HERE=$(cd "$(dirname "$0")/../.." && pwd)
GUARD="$HERE/scripts/lite-script-spelling.sh"
[ -f "$GUARD" ] || { echo "lite-script-spelling.sh not found under $HERE"; exit 2; }

T=$(mktemp -d) || exit 2
trap 'rm -rf "$T"' EXIT
fails=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; fails=$((fails+1)); }

clean() {
  rm -rf "$T/root"
  mkdir -p "$T/root/docs" "$T/root/release"
  printf '%s\n' 'Das Update-Script läuft, die Init-Scripts auch.' 'Eines Scriptes wegen; JavaScript.' \
    > "$T/root/docs/a.de.md"
  printf '%s\n' '- 1.0: das alte Skript' > "$T/root/docs/CHANGELOG.md"
  printf 'Skript\000\001\002' > "$T/root/release/blob.bin"
}
passes() { # <what>
  sh "$GUARD" "$T/root" >/dev/null 2>&1 && ok "$1" || fail "$1: the guard refused"
}
refuses() { # <what> <file:line the output must name>
  out=$(sh "$GUARD" "$T/root" 2>&1) && { fail "$1: the guard passed"; return; }
  case $out in *"$2"*) ok "$1" ;; *) fail "$1: '$2' not in: $out" ;; esac
}

clean; passes "Script, Scripts, Scriptes, JavaScript, a changelog and a binary file pass"
clean; echo 'Ein Shell-Skript' >> "$T/root/docs/a.de.md"; refuses "a compound with Skript" "docs/a.de.md:3:"
clean; echo 'die Homematic-Scripte' > "$T/root/README.md"; refuses "the plural Scripte" "README.md:1:"
clean; echo 'das Deinstallationsskript' > "$T/root/release/EULA.de"; refuses "skript inside a word" "release/EULA.de:1:"
clean; echo 'SKRIPTE' > "$T/root/x.txt"; refuses "upper case" "x.txt:1:"

sh "$GUARD" "$HERE" >/dev/null 2>&1 && ok "the fork itself passes" || fail "the fork itself: $(sh "$GUARD" "$HERE" 2>&1)"

[ "$fails" -eq 0 ] && { echo "lite-script-spelling-test: all checks passed"; exit 0; }
echo "lite-script-spelling-test: $fails check(s) failed"; exit 1

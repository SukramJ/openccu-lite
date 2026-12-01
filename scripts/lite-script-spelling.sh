#!/bin/sh
# openccu-lite: German texts write "Script" (plural "Scripts"), never "Skript" and never the plural
# "Scripte" - compounds too ("Update-Script", "Init-Scripts", "HM-Script"); the same rule as
# occulited's scripts/wording-check.py. Checked: every text file of the repository (the docs, the
# readmes, the update package's EULA and preamble, the overlays, the scripts). Exempt: this guard
# and its test, which name the forbidden spelling, and changelogs, whose old entries stay as written.
#
# Usage: scripts/lite-script-spelling.sh [repository root]   exit 1 with file:line: text per finding
set -u

ROOT=${1:-$(cd "$(dirname "$0")/.." && pwd)}
cd "$ROOT" || exit 2

FOUND=$(mktemp) || exit 2
trap 'rm -f "$FOUND"' EXIT

# the tracked files in a checkout (build output and downloads are not the fork's text), every file
# otherwise; grep -I skips binary files; the second pass drops "Scripte" followed by a letter ("Scriptes")
list() {
  if [ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$(pwd -P)" ]; then
    git ls-files
  else
    find . -name .git -prune -o -type f -print | sed 's|^\./||'
  fi
}
list | sort \
  | grep -v -x -e scripts/lite-script-spelling.sh -e scripts/testcases/lite-script-spelling-test.sh \
  | grep -v -i -e '^CHANGELOG' -e '/CHANGELOG' \
  | while IFS= read -r f; do
      grep -n -I -i -e skript -e scripte -- "$f" 2>/dev/null | sed "s|^|$f:|"
    done \
  | perl -CSD -ne 'print if /skript|scripte(?![a-zäöüß])/i' > "$FOUND"

if [ -s "$FOUND" ]; then
  echo "lite-script-spelling: German says \"Script\"/\"Scripts\", never \"Skript\" or \"Scripte\":" >&2
  cat "$FOUND" >&2
  exit 1
fi
echo "lite-script-spelling: no Skript or Scripte"

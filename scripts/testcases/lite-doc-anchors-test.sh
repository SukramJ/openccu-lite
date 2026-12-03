#!/bin/sh
# openccu-lite: the READMEs' tables of contents and the in-page links of the documentation.
#
# - README.md and README.en.md open with a contents line (**Inhalt:** / **Contents:**) that links
#   every `##` chapter, in the order of the headings, and nothing else;
# - every link to an anchor - `(#anchor)` or `(<relative>.md#anchor)` - in the READMEs and in the
#   Markdown files under docs/ names a heading that exists in the target, as GitHub makes anchors
#   (lower case, punctuation dropped, spaces to hyphens, a repeated heading gets -1, -2, ...).
#
# Usage: sh scripts/testcases/lite-doc-anchors-test.sh    (from the fork's checkout)
set -u
HERE=$(cd "$(dirname "$0")/../.." && pwd)
command -v python3 >/dev/null 2>&1 || { echo "python3 not found"; exit 2; }
exec python3 -I - "$HERE" <<'PY'
import os, re, sys, tempfile

root = sys.argv[1]
fails = 0
quiet = False

def ok(m):
    if not quiet:
        print("ok   " + m)
def bad(m):
    global fails
    fails += 1
    if not quiet:
        print("FAIL " + m)

FENCE = re.compile(r'^\s*(```|~~~)')

def body_lines(text):
    """The lines outside code fences."""
    out, fenced = [], False
    for line in text.splitlines():
        if FENCE.match(line):
            fenced = not fenced
            continue
        if not fenced:
            out.append(line)
    return out

def slug(heading):
    h = re.sub(r'\[([^\]]*)\]\([^)]*\)', r'\1', heading)   # a link: its text
    h = re.sub(r'<[^>]+>', '', h).replace('`', '').strip().lower()
    h = re.sub(r'[^\w\- ]', '', h)
    return h.replace(' ', '-')

def headings(text):
    """[(level, text, anchor)] with GitHub's numbering of repeated anchors."""
    seen, out = {}, []
    for line in body_lines(text):
        m = re.match(r'^(#{1,6})\s+(.*?)\s*#*\s*$', line)
        if not m:
            continue
        a = slug(m.group(2))
        n = seen.get(a, 0)
        seen[a] = n + 1
        out.append((len(m.group(1)), m.group(2), a if n == 0 else f'{a}-{n}'))
    return out

def toc(text, label):
    """The links of the contents line (it may wrap over several lines, up to the next blank one)."""
    lines = body_lines(text)
    for i, line in enumerate(lines):
        if line.startswith(label):
            block = []
            for l in lines[i:]:
                if not l.strip():
                    break
                block.append(l)
            return re.findall(r'\]\(#([^)]+)\)', ' '.join(block))
    return None

def check_toc(path, label):
    text = open(path, encoding='utf-8').read()
    want = [a for lvl, _, a in headings(text) if lvl == 2]
    got = toc(text, label)
    name = os.path.relpath(path, root)
    if got is None:
        bad(f'{name}: no contents line starting with {label}')
    elif got != want:
        bad(f'{name}: the contents line {got} is not the ## chapters {want}')
    else:
        ok(f'{name}: the contents line lists the {len(want)} chapters in order')

LINK = re.compile(r'\]\(([^)\s]*)#([^)\s]+)\)')

def check_links(paths):
    cache, n = {}, 0
    for path in paths:
        text = open(path, encoding='utf-8').read()
        for line in body_lines(text):
            for target, anchor in LINK.findall(line):
                if re.match(r'^[a-z]+:', target):
                    continue                      # another site: not ours to check
                if target and not target.endswith('.md'):
                    continue
                dest = path if not target else os.path.normpath(os.path.join(os.path.dirname(path), target))
                name = os.path.relpath(path, root)
                if not os.path.isfile(dest):
                    bad(f'{name}: links {target}#{anchor}, and {target} does not exist')
                    continue
                if dest not in cache:
                    cache[dest] = {a for _, _, a in headings(open(dest, encoding='utf-8').read())}
                n += 1
                if anchor.lower() not in cache[dest]:
                    bad(f'{name}: #{anchor} is no heading of {os.path.relpath(dest, root)}')
    return n

def run(base):
    readmes = [os.path.join(base, f) for f in ('README.md', 'README.en.md')]
    docs = []
    for d, _, files in os.walk(os.path.join(base, 'docs')):
        docs += [os.path.join(d, f) for f in files if f.endswith('.md')]
    return readmes, sorted(docs)

readmes, docs = run(root)
check_toc(readmes[0], '**Inhalt:**')
check_toc(readmes[1], '**Contents:**')
before = fails
n = check_links(readmes + docs)
if fails == before:
    ok(f'{n} anchor links in the READMEs and docs/ name existing headings')

# ---- self-tests: a check that matches nothing cannot pass the fork -------------------------------
assert slug('Wechsel von (Open)CCU zu openccu-lite') == 'wechsel-von-openccu-zu-openccu-lite'
assert slug('Addons: nur das, was gebraucht wird') == 'addons-nur-das-was-gebraucht-wird'
assert slug('Ältere Versionen und Update-Kanäle') == 'ältere-versionen-und-update-kanäle'
assert slug('`occulited update`: the console') == 'occulited-update-the-console'
assert [a for _, _, a in headings('# A\n## B\n```\n## C\n```\n## B\n')] == ['a', 'b', 'b-1']
ok('self-test: anchors as GitHub makes them, headings in code fences ignored')
with tempfile.TemporaryDirectory() as t:
    os.mkdir(os.path.join(t, 'docs'))
    open(os.path.join(t, 'README.md'), 'w').write('x\n\n**Inhalt:** [Zwei](#zwei) · [Eins](#eins)\n\n## Eins\n\n## Zwei\n[a](docs/a.md#nope)\n')
    open(os.path.join(t, 'README.en.md'), 'w').write('x\n\n## One\n')
    open(os.path.join(t, 'docs', 'a.md'), 'w').write('# A\n[b](#a) [c](../README.md#eins)\n')
    saved, quiet = fails, True
    r, d = run(t)
    check_toc(r[0], '**Inhalt:**'); check_toc(r[1], '**Contents:**'); check_links(r + d)
    found = fails - saved
    fails, quiet = saved, False
    if found == 3:
        ok('self-test: a contents line out of order, a missing one and a dead anchor are found')
    else:
        bad(f'self-test: {found} failures found in the broken sample, 3 expected')

print()
if fails:
    print(f'lite-doc-anchors-test: {fails} check(s) failed')
    sys.exit(1)
print('lite-doc-anchors-test: all passed')
PY

#!/bin/bash
# A local used above its declaration is silently a global in Lua. Lists every
# global a file reads that is also a local of that same file. Usage: tests/globals_test.sh
cd "$(dirname "$0")/.." || exit 1
bad=0
for f in Guide/Place.lua Guide/Guide.lua Guide/DungeonMap.lua Guide/Chat.lua Guide/Update.lua Guide/Pages.lua; do
    both=$(comm -12 <(luajit -bl "$f" | grep -oP 'G(GET|SET) .*; "\K[^"]+' | sort -u) \
        <(grep -oP '^local (function )?\K[A-Za-z_][\w, ]*' "$f" | tr -d ' ' | tr ',' '\n' | sort -u))
    [ -n "$both" ] && { echo "$f: used before its local:" $both; bad=1; }
done
# One handler a letter: a second one silently replaces the first (K, 2026-12-31).
twice=$(grep -hoP '^(G\.)?handlers\.\K[A-Z](?= =)' Guide/*.lua | sort | uniq -d)
for k in $twice; do     # fine when the second one keeps and calls the first
    [ $(grep -hcP "^local \w+ = G\.handlers\.$k\s*$" Guide/*.lua | paste -sd+ | bc) -ge 1 ] && twice=$(echo $twice | tr -d "$k")
done
[ -n "${twice// /}" ] && { echo "two handlers for:" $twice; bad=1; }
[ $bad = 0 ] && echo "globals ok"
exit $bad

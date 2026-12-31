#!/bin/bash
# A local used above its declaration is silently a global in Lua. Lists every
# global a file reads that is also a local of that same file. Usage: tests/globals_test.sh
cd "$(dirname "$0")/.." || exit 1
bad=0
for f in Guide/Place.lua Guide/Guide.lua Guide/DungeonMap.lua Guide/Chat.lua Guide/Pages.lua; do
    both=$(comm -12 <(luajit -bl "$f" | grep -oP 'G(GET|SET) .*; "\K[^"]+' | sort -u) \
        <(grep -oP '^local (function )?\K[A-Za-z_][\w, ]*' "$f" | tr -d ' ' | tr ',' '\n' | sort -u))
    [ -n "$both" ] && { echo "$f: used before its local:" $both; bad=1; }
done
[ $bad = 0 ] && echo "globals ok"
exit $bad

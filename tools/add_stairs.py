#!/usr/bin/env python3
"""Put stairs into the existing map data without redrawing the maps.

    python3 tools/add_stairs.py stairs_out.json [--web DIR]

stairs_out.json comes from make_dungeon_maps.stairs() run where the navmesh
is (gmktec - the generator hard-reset the Pi, 2026-12-09); its floors must
match DungeonMaps.lua's (area and height), or that map is skipped.
"""
import json, re, sys, os
here = os.path.dirname(os.path.abspath(__file__))
datafile = os.path.join(here, "..", "Guide", "DungeonMaps.lua")
res = json.load(open(sys.argv[1]))
web = sys.argv[sys.argv.index("--web") + 1] if "--web" in sys.argv else None
lua = open(datafile).read()
for m, v in res.items():
    blk = re.search(r"(?ms)^-- map %s\n(.*?)^-- end %s\n" % (m, m), lua)
    body = blk.group(1)
    old = [(int(a), float(z)) for z, a in re.findall(r"z = ([-0-9.]+), area = (\d+)", body)]
    new = [(f["area"], f["z"]) for f in v["floors"]]
    if len(old) != len(new) or any(abs(a - b) > max(50, 0.01 * a) or abs(z - y) >= 1 for (a, z), (b, y) in zip(old, new)):
        print(f"{m}: floors differ - skipped", file=sys.stderr)
        continue
    rows, wj = [], []
    for s in v["stairs"]:
        for f0, (x, y), f1 in ((s["a"], s["pa"], s["b"]), (s["b"], s["pb"], s["a"])):
            rows.append(f"        {{ {f0}, {x:.1f}, {y:.1f}, {f1} }},")
            wj.append(dict(floor=f0, x=x, y=y, to=f1))
    body = re.sub(r"(?ms)^    stairs = \{\n.*?^    \},\n", "", body)
    body = body.replace("    cell = ", "    stairs = {\n" + "".join(r + "\n" for r in rows) + "    },\n    cell = ", 1)
    lua = lua[:blk.start(1)] + body + lua[blk.end(1):]
    if web:
        p = os.path.join(web, f"{m}.json")
        d = json.load(open(p)); d["stairs"] = wj
        json.dump(d, open(p, "w"), separators=(",", ":"))
    print(f"{m}: {len(v['stairs'])} stairs", file=sys.stderr)
open(datafile, "w").write(lua)

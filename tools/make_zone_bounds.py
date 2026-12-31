#!/usr/bin/env python3
"""Guide/ZoneBounds.lua from the client's own WorldMapArea.dbc: which piece of
the world each zone map shows, by the name GetMapInfo() gives.
    make_zone_bounds.py WorldMapArea.dbc > Guide/ZoneBounds.lua
Open-world maps only (Kalimdor, Eastern Kingdoms, Outland, Northrend)."""
import struct, sys
b = open(sys.argv[1], 'rb').read()
n, cols, size, _ = struct.unpack('<4I', b[4:20])
text = b[20 + n * size:]
print('-- Written by tools/make_zone_bounds.py from WorldMapArea.dbc. Do not edit.')
print('-- map name = { map, west edge, east edge, north edge, south edge }, yards')
print('GuideZoneBounds = {')
seen = {}
for i in range(n):
    row = b[20 + i * size:20 + (i + 1) * size]
    mapid, area, name = struct.unpack('<3I', row[4:16])
    left, right, top, bottom = struct.unpack('<4f', row[16:32])
    name = text[name:text.index(b'\0', name)].decode()
    if mapid not in (0, 1, 530, 571) or left == right or top == bottom:
        continue
    assert name not in seen, name
    seen[name] = 1
    print(f'    ["{name}"] = {{ {mapid}, {left:.3f}, {right:.3f}, {top:.3f}, {bottom:.3f} }},')
print('}')

-- Place.lua outside the game: lua5.1 tests/place_test.lua. A runner in the
-- world, a server that sees them late and in steps, and the star on screen.
local now, facing, speed, N, W = 100, 0, 0, 0, 0
GetTime = function() return now end
GetPlayerFacing = function() return facing end
GetUnitSpeed = function() return speed end
GetNetStats = function() return 0, 0, 60 end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
SetMapToCurrentZone = function() end
dofile("Guide/ZoneBounds.lua"); dofile("Guide/Place.lua")
local P, bad = GuidePlace, 0
local function check(ok, what) print((ok and "ok   " or "FAIL ") .. what); if not ok then bad = bad + 1 end end

-- strafe: way of moving against facing. Returns the worst and the biggest
-- single-frame error of a star standing still, in yards, after the first 2 s.
local function run(map, secs, o)
    P.clear(); N, W, now = o.n, o.w, now + 10
    local sn, sw, st, tell, pack = N, W, now, now, now
    local worst, jump, prev, dots = 0, 0, nil, {}
    local t0 = now
    while now < t0 + secs do
        local dt = 1 / 60; now = now + dt
        facing = (o.turn and math.sin((now - t0) * o.turn) * 2 or 1) % (2 * math.pi)
        speed = (o.stop and (now - t0) % 4 > 3) and 0 or o.speed
        local a = facing + (o.strafe or 0)
        local v = (o.wall and (now - t0) % 10 > 5) and 0 or speed      -- the client still says it runs
        N, W = N + math.cos(a) * v * dt, W + math.sin(a) * v * dt
        if now >= pack then pack = now + (o.packet or 0.5); sn, sw, st = N, W, now end
        if now >= tell then
            tell = now + (o.every or 1)
            P.message({ "K", map, string.format("%.1f", sn), string.format("%.1f", sw), math.floor((now - st) * 1000 + 30),
                speed > 0 and string.format("%.2f", o.strafe or 0) or "-", o.n + 60, o.w + 20, 0, -1, (o.n + 50) .. "," .. (o.w + 10) })
        end
        P.dots(dots)
        if now > t0 + 2 and dots[1] then
            local en, ew = dots[1][1] - (o.n + 50 - N), dots[1][2] - (o.w + 10 - W)
            if o.wall and (now - t0) % 10 > 7 then P.held = math.max(P.held or 0, math.sqrt(en * en + ew * ew)) end
            worst = math.max(worst, math.sqrt(en * en + ew * ew))
            if prev then jump = math.max(jump, math.sqrt((en - prev[1]) ^ 2 + (ew - prev[2]) ^ 2)) end
            prev = { en, ew }
        end
    end
    return worst, jump, P.source
end
local function show(name, w, j, s, maxw, maxj) check(w <= maxw and j <= maxj, string.format("%s: off by at most %.2f yd, biggest step in a frame %.3f yd (%s)", name, w, j, s)) end

local w, j, s = run(429, 20, { n = 0, w = 0, speed = 7 }); show("dungeon, running straight", w, j, s, 1.2, 0.1)
w, j, s = run(429, 20, { n = 0, w = 0, speed = 7, turn = 1.5, stop = true }); show("dungeon, turning and stopping", w, j, s, 2.5, 0.2)
w, j, s = run(429, 20, { n = 0, w = 0, speed = 7, turn = 0.8, strafe = math.pi / 2, every = 0.25 }); show("dungeon, strafing", w, j, s, 1.5, 0.15)
w, j, s = run(429, 20, { n = 0, w = 0, speed = 4.5, strafe = math.pi }); show("dungeon, backing", w, j, s, 1.5, 0.15)
w, j, s = run(429, 30, { n = 0, w = 0, speed = 7, wall = true, every = 0.25 }); show("dungeon, against a wall and off it, corridors", w, j, s, 6, 0.5)
check(P.held < 1, string.format("dungeon, from 2 s into the wall: off by at most %.2f yd", P.held))

local b = GuideZoneBounds.Dustwallow
GetMapInfo = function() return "Dustwallow" end
GetPlayerMapPosition = function() return (W - b[2]) / (b[3] - b[2]), (N - b[4]) / (b[5] - b[4]) end
w, j, s = run(1, 20, { n = -2700, w = -4950, speed = 14, turn = 1.5, stop = true }); show("outdoors, mounted", w, j, s, 0.05, 0.01); check(s == "exact", "outdoors uses the zone map")
GetMapInfo = function() return "Kalimdor" end; local k = GuideZoneBounds.Kalimdor
GetPlayerMapPosition = function() return (W - k[2]) / (k[3] - k[2]), (N - k[4]) / (k[5] - k[4]) end
w, j, s = run(1, 10, { n = -2700, w = -4950, speed = 14 }); show("outdoors, continent map open", w, j, s, 0.05, 0.01)
GetPlayerMapPosition = function() return 0, 0 end
w, j, s = run(1, 10, { n = -2700, w = -4950, speed = 14, turn = 1 }); show("outdoors, another zone's map open", w, j, s, 3.5, 0.3)
GetPlayerMapPosition = function() return 0.5, 0.5 end
w, j, s = run(1, 20, { n = -2700, w = -4950, speed = 7 }); check(s == "guess" and w < 1.5, "a map that disagrees with the server is not used")
GetMapInfo = nil
UnitPosition = function() return N, W, 0, 429 end
w, j, s = run(429, 20, { n = 0, w = 0, speed = 14, turn = 1.5, stop = true }); show("UnitPosition in a dungeon", w, j, s, 0.05, 0.01)
UnitPosition = nil

-- a patrolling target glides; a teleport does not
P.clear(); speed = 0; now = now + 10
local dots, big, before = {}, 0
for i = 0, 300 do
    now = now + 1 / 60
    if i % 60 == 0 then P.message({ "K", 429, 0, 0, 0, "-", 50, 0, 10, 5, (50 + i / 60 * 2.5) .. ",0" }) end
    P.dots(dots); if before then big = math.max(big, math.abs(dots[1][1] - before)) end; before = dots[1][1]
end
check(big < 0.06, string.format("a walking target moves %.3f yd a frame, not 2.5 at once", big))
local h, y, leg = P.aim(); check(math.abs(h) < 1e-6 and y == 60 and leg == 55, "aim: heading, yards, next turn")
P.message({ "K", 429, 500, 0, 0, "-", 550, 0, 0, -1, "" }); now = now + 1 / 60; P.dots(dots)
check(math.abs(P.me() - 500) < 1 and #dots == 0, "a teleport is followed at once; no dots left")
now = now + 6; check(P.me() == nil, "silent for five seconds: not live")
print(bad == 0 and "all ok" or bad .. " failed"); os.exit(bad == 0 and 0 or 1)

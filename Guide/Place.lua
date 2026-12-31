--[[
Place - where you are in the world, every frame.

The server tells once a second (four times in corridors) where you were, what
the arrow points at and where the other targets are, in world yards (K). This
file keeps your own place up to date between those messages, so the arrow and
the minimap stars are worked out anew every frame instead of standing still
and then jumping. In order of preference your place comes from

  1. UnitPosition("player"), in a client that has it: exact, everywhere
  2. your spot on the zone map and the zone's known edges (ZoneBounds.lua):
     exact, outdoors
  3. your speed and the way you face, steered towards what the server says:
     close, for the old dungeons in the original client

World axes: n = north, w = west; angles as GetPlayerFacing: 0 = north,
anticlockwise.
]]

local FAR = 40          -- yards: further off than this is a teleport, not an error to smooth out
local EASE = 0.25       -- seconds an error takes to (mostly) go away
local SAME = 25         -- yards a target can move between messages and still be the same one
local KEEP = 3          -- seconds of your own track kept, to compare like with like
local QUIET = 5         -- seconds without a K: not live

local P = {}
GuidePlace = P

local map               -- the server's map id
local rn, rw            -- your place as worked out here...
local on, ow = 0, 0     -- ...what is added to it to get the place shown...
local tn, tw = 0, 0     -- ...and where that addition is heading
local track = {}        -- { time, n, w } of rn, rw
local going = 0         -- the way you move against the way you face
local last, seen, gap = 0, -100, 1
local aim, rest, legRest = nil, 0, -1
local spots = {}
local nextTry = 0
-- The original client says "running at 7" against a wall too (mele, 2026-12-31).
-- So the server's last two places are held against this file's own: "slip" is
-- how much of the running got anywhere, until you turn away.
local slip, slipFacing = 1, 0
local was               -- { time, n, w } the server's last place

local function hyp(a, b) return math.sqrt(a * a + b * b) end

function P.live() return rn ~= nil and GetTime() - seen <= QUIET end

function P.clear()
    rn, rw, aim, seen = nil, nil, nil, -100
    on, ow, tn, tw = 0, 0, 0, 0
    slip, was = 1, nil
    wipe(track); wipe(spots)
end

-- Your spot on whatever map the client has set. Any map that shows you will
-- do, the continent's too, so a map you are looking at is never changed.
local function fromMap()
    if not GetMapInfo or (GetCurrentMapDungeonLevel and GetCurrentMapDungeonLevel() or 0) > 0 then return nil end
    local b = GuideZoneBounds[GetMapInfo() or ""]
    if not b or b[1] ~= map then return nil end
    local x, y = GetPlayerMapPosition("player")
    if not x or x <= 0 or y <= 0 or x >= 1 or y >= 1 then return nil end
    return b[4] + (b[5] - b[4]) * y, b[2] + (b[3] - b[2]) * x
end

local OUTSIDE = { [0] = true, [1] = true, [530] = true, [571] = true }

local function exact(now)
    if type(UnitPosition) == "function" then
        local n, w, _, m = UnitPosition("player")
        if n and w and (m == nil or m == map) then return n, w end
    end
    if not OUTSIDE[map] then return nil end
    local n, w = fromMap()
    if not n and now >= nextTry and not (WorldMapFrame and WorldMapFrame:IsShown()) then
        nextTry = now + 1
        SetMapToCurrentZone()
        n, w = fromMap()
    end
    -- a map that puts you somewhere else altogether: not believed, until the
    -- server says so too (a teleport)
    if n and hyp(n - rn - on, w - rw - ow) > 100 then return nil end
    return n, w
end

-- Where this file had you at that moment (between two kept points).
local function trackAt(t)
    for i = #track, 1, -1 do
        local a = track[i]
        if a[1] <= t then
            local b = track[i + 1] or { math.max(last, a[1] + 0.001), rn, rw }
            local f = math.min(1, (t - a[1]) / math.max(0.001, b[1] - a[1]))
            return a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f
        end
    end
    if track[1] then return track[1][2], track[1][3] end
    return rn, rw
end

-- Once a frame, however many ask.
function P.update()
    local now = GetTime()
    if not rn or now == last then return end
    local dt = math.min(now - last, 1)
    last = now
    local n, w = exact(now)
    if n then
        -- what is shown stays put and slides over, unless it is far off
        if P.source ~= "exact" then on, ow = rn + on - n, rw + ow - w end
        tn, tw = 0, 0
        rn, rw, P.source = n, w, "exact"
    else
        P.source = "guess"
        local speed = GetUnitSpeed and GetUnitSpeed("player") or 0
        if speed > 0 then
            local facing = GetPlayerFacing() or 0
            if slip < 1 and math.cos(facing - slipFacing) < 0.9 then slip = 1 end
            local a = facing + going
            speed = speed * slip
            rn, rw = rn + math.cos(a) * speed * dt, rw + math.sin(a) * speed * dt
        end
    end
    if hyp(tn - on, tw - ow) > FAR then
        on, ow = tn, tw
    else
        local f = 1 - math.exp(-dt / EASE)
        on, ow = on + (tn - on) * f, ow + (tw - ow) * f
    end
    local t = track[#track]
    if not t or now - t[1] >= 0.05 then
        table.insert(track, { now, rn, rw })
        while track[1][1] < now - KEEP do table.remove(track, 1) end
    end
end

-- A target glides from where it is drawn to where it is now, over the time
-- the next message takes.
local function glide(old, n, w)
    return { fn = old and old.n or n, fw = old and old.w or w, tn = n, tw = w, n = old and old.n or n, w = old and old.w or w }
end

local function moved(s, f)
    s.n, s.w = s.fn + (s.tn - s.fn) * f, s.fw + (s.tw - s.fw) * f
end

-- K <map> <n> <w> <age> <going> <aim n> <aim w> <rest> <leg rest> <n,w;...>
function P.message(f)
    local m, n, w, age = tonumber(f[2]), tonumber(f[3]), tonumber(f[4]), tonumber(f[5])
    local an, aw = tonumber(f[7]), tonumber(f[8])
    if not (m and n and w and age and an and aw) then return end
    local now = GetTime()
    if m ~= map or not P.live() then P.clear(); map = m end
    if not rn then
        rn, rw, last, P.source = n, w, now, "guess"
        gap = 1
    else
        P.update()
        gap = math.max(0.2, math.min(1.2, now - seen))
        local _, _, lag = GetNetStats()
        local at = now - age / 1000 - (lag or 0) / 2000
        local tr, tl = trackAt(at)
        if P.source ~= "exact" then
            tn, tw = n - tr, w - tl
            if was and at - was[1] > 0.2 then
                local facing = GetPlayerFacing() or 0
                local speed = GetUnitSpeed and GetUnitSpeed("player") or 0
                local got, could = hyp(n - was[2], w - was[3]), speed * (at - was[1])
                -- barely moved while running all along: something is in the way
                if speed > 0 and going == tonumber(f[6]) and was[4] and got < could * 0.4 then
                    slip, slipFacing = got / could, facing
                else
                    slip = 1
                end
            end
        end
        if not was or at - was[1] > 0.2 then was = { at, n, w, tonumber(f[6]) ~= nil } end
    end
    seen = now
    going = tonumber(f[6]) or 0
    rest, legRest = tonumber(f[9]) or 0, tonumber(f[10]) or -1
    aim = glide(aim and hyp(aim.n - an, aim.w - aw) < SAME and aim or nil, an, aw)
    local old = spots
    spots = {}
    for a, b in string.gmatch(f[11] or "", "(-?[%d%.]+),(-?[%d%.]+)") do
        a, b = tonumber(a), tonumber(b)
        local best, bd
        for i, s in ipairs(old) do
            local d = hyp(s.n - a, s.w - b)
            if d < (bd or SAME) then best, bd = i, d end
        end
        table.insert(spots, glide(best and table.remove(old, best), a, b))
    end
end

-- Your place now.
function P.me()
    if not P.live() then return nil end
    P.update()
    return rn + on, rw + ow
end

-- Heading to what the arrow points at, yards left, yards to the next turn (0 = none).
function P.aim()
    local n, w = P.me()
    if not n or not aim then return nil end
    moved(aim, math.min(1, (GetTime() - seen) / gap))
    local dn, dw = aim.n - n, aim.w - w
    local d = hyp(dn, dw)
    return math.atan2(dw, dn), d + rest, legRest >= 0 and d + legRest or 0, d
end

-- Fills `dots` with { yards north, yards west } of you.
function P.dots(dots)
    local n, w = P.me()
    if not n then return false end
    local f = math.min(1, (GetTime() - seen) / gap)
    for i, s in ipairs(spots) do
        moved(s, f)
        local d = dots[i]
        if not d then d = {}; dots[i] = d end
        d[1], d[2] = s.n - n, s.w - w
    end
    for i = #dots, #spots + 1, -1 do dots[i] = nil end
    return true
end

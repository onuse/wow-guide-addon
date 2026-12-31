-- The real files in the .toc's order, and messages as the server sends them:
-- lua5.1 tests/wiring_test.lua. Catches what Place.lua's own test cannot.
local any; any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
local frames, now, icon = {}, 50, {}
local function frame()
    local w = { scripts = {}, x = 0, y = 0, shown = true }
    table.insert(frames, w)
    return setmetatable(w, { __index = function(_, k)
        if k == "SetScript" or k == "HookScript" then return function(s, e, f) s.scripts[e] = f end end
        if k == "SetPoint" then return function(s, _, _, _, x, y) s.x, s.y = x, y end end
        if k == "CreateTexture" or k == "CreateFontString" then return function() return frame() end end
        if k == "Show" then return function(s) s.shown = true end end
        if k == "Hide" then return function(s) s.shown = false end end
        if k == "IsShown" then return function(s) return s.shown end end
        if k == "SetText" then return function(s, t) s.txt = t end end
        if k == "SetTexture" then return function(s, t) s.tex = t end end
        if k == "GetZoom" or k == "GetFrameLevel" or k == "GetEffectiveScale" then return function() return 0 end end
        if k == "GetWidth" or k == "GetHeight" then return function() return 140 end end
        if type(k) == "string" and k:match("^[A-Z]") then return function() return 1 end end
    end })
end
CreateFrame = function(_, name) local w = frame(); if name then _G[name] = w end; return w end
Minimap, WorldMapFrame, UIParent, WorldMapButton = frame(), frame(), frame(), frame(); WorldMapFrame.shown = false
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, date, GetTime = table.insert, os.date, function() return now end
GetPlayerFacing, GetUnitSpeed, GetNetStats = function() return 0 end, function() return 7 end, function() return 0, 0, 0 end
GetCVar = function(k) return k == "minimapZoom" and "0" or k == "minimapInsideZoom" and "1" or "0" end
UnitName, GetMapInfo = function() return "Me" end, function() return nil end
SlashCmdList, StaticPopupDialogs, UISpecialFrames = {}, {}, {}
hooksecurefunc = function() end
setmetatable(_G, { __index = function(_, k) if type(k) == "string" and k:match("^[A-Z]") and k ~= "UnitPosition" then return any end end })
for _, f in ipairs({ "DungeonMaps", "ZoneBounds", "Place", "Guide", "DungeonMap" }) do dofile("Guide/" .. f .. ".lua") end
local h, bad = GuideCore.handlers, 0
local function check(ok, what) print((ok and "ok   " or "FAIL ") .. what); if not ok then bad = 1 end end
h.K({ "K", "36" }); check(not GuidePlace.live(), "the short K is the dungeon map's")
h.P({ "P", "0", "50,10" })
h.K({ "K", "36", "0", "0", "0", "0.00", "60", "0", "40", "-1", "50,10" })
h.A({ "A", "100", "0.000", "route", "There", "0" })
check(GuidePlace.live(), "the long K reaches Place.lua")
local function tick() now = now + 0.1; for _, w in ipairs(frames) do if w.scripts.OnUpdate then pcall(w.scripts.OnUpdate, w, 0.1) end end end
local function star() for _, w in ipairs(frames) do if w.tex and tostring(w.tex):find("RaidTargetingIcon_1") then return true end end end
tick(); local y1, yards1 = nil, GuideCore.state.yards
local d = {}; GuidePlace.dots(d); y1 = d[1][1]
for _ = 1, 5 do tick() end
GuidePlace.dots(d)
check(star() and math.abs((y1 - d[1][1]) - 3.5) < 0.1, "half a second of running north: the star comes 3.5 yd nearer without a message")
check(math.abs((yards1 - GuideCore.state.yards) - 3.5) < 0.1, "and so does the arrow's distance")
h.X({ "X", "test" }); check(not GuidePlace.live(), "stopped: nothing left")
-- The server's news of a newer version makes our client look, and the end of a fight brings the line.
local looks, state, lines, fighting = 0, "downloading", {}, true
RustClient_AddonUpdate = function() return state, "99.0.0" end
RustClient_CheckAddonUpdates = function() looks = looks + 1 end
InCombatLockdown = function() return fighting end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) table.insert(lines, t) end }
rawset(_G, "GuideDB", GuideDB or {})
local from = #frames; dofile("Guide/Update.lua")
local function event(...) for i = from + 1, #frames do local f = frames[i].scripts.OnEvent; if f then f(frames[i], ...) end end end
GuideCore.refresh = function() end
h.U({ "U", "99.0.0", "News" })
check(looks == 1 and #lines == 1 and lines[1]:find("fetched by itself", 1, true), "U: the client looks, the news says it is being fetched")
h.U({ "U", "0.0.1", "" }); check(looks == 1 and #lines == 1, "an older version is no news")
state = "ready"; event("RUSTCLIENT_ADDON_UPDATE", "Guide", state, "99.0.0"); check(#lines == 1, "ready in a fight: silent")
fighting = false; event("PLAYER_REGEN_ENABLED"); check(#lines == 2 and lines[2]:find("Type /reload to update.", 1, true), "the fight ends: the line comes")
print(bad == 0 and "all ok" or "failed"); os.exit(bad)

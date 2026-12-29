-- Pages.lua outside the game: lua5.1 tests/pages_test.lua GUIDE_TEXT  (from the repo's root).
-- GUIDE_TEXT is a guide as the server keeps it (monitor/addon_guide.py). Widgets are stubs.
local frames, clock = {}, 1000
local function widget(kind, name)
    local w = { kind = kind, scripts = {}, shown = true, w = 380, h = 420, txt = "" }
    if name then _G[name] = w end
    return setmetatable(w, { __index = function(_, k)
        if k == "SetScript" then return function(s, e, f) s.scripts[e] = f end end
        if k == "HookScript" then return function(s, e, f) local o = s.scripts[e]; s.scripts[e] = function(...) if o then o(...) end f(...) end end end
        if k == "Show" then return function(s) local was = s.shown; s.shown = true; if not was and s.scripts.OnShow then s.scripts.OnShow(s) end end end
        if k == "Hide" then return function(s) local was = s.shown; s.shown = false; if was and s.scripts.OnHide then s.scripts.OnHide(s) end end end
        if k == "IsShown" then return function(s) return s.shown end end
        if k == "SetText" then return function(s, t) s.txt = tostring(t or "") end end
        if k == "SetHeight" then return function(s, h) s.h = h end end
        if k == "SetWidth" then return function(s, x) s.w = x end end
        if k == "GetText" then return function(s) return s.txt end end
        if k == "GetStringWidth" then return function(s) return #s.txt * 7 end end
        if k == "GetStringHeight" then return function(s) return 16 * math.ceil((#s.txt + 1) / 50) end end
        if k == "GetHeight" then return function(s) return s.h end end
        if k == "GetWidth" then return function(s) return s.w end end
        if k == "GetEffectiveScale" then return function() return 1 end end
        if k == "GetTop" then return function() return 700 end end
        if k == "GetBottom" then return function() return 100 end end
        if k == "GetRight" then return function() return 700 end end
        if k == "GetLeft" then return function() return 100 end end
        if k == "GetFrameLevel" then return function() return 1 end end
        if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
        if k == "CreateTexture" then return function() return widget("tex") end end
        if k == "CreateFontString" then return function() return widget("font") end end
        if type(k) == "string" and k:match("^[A-Z]") then return function() end end
    end })
end
CreateFrame = function(kind, name) local f = widget(kind, name); table.insert(frames, f); return f end
UIParent, WorldMapFrame, GuideDungeonOverlay = widget("Frame"), widget("Frame"), widget("Frame")
GuideDungeonOverlay.shown = false
UISpecialFrames, ITEM_QUALITY_COLORS = {}, { [3] = { r = 0, g = 0.4, b = 0.9 } }
RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 1, b = 0 }, MAGE = { r = 0.4, g = 0.8, b = 1 }, WARRIOR = { r = 0.8, g = 0.6, b = 0.4 },
    PALADIN = { r = 1, g = 0.5, b = 0.7 }, SHAMAN = { r = 0, g = 0.4, b = 0.9 } }
STANDARD_TEXT_FONT, CLOSE = "f", "Close"
tinsert, wipe = table.insert, function(t) for k in pairs(t) do t[k] = nil end return t end
UnitName, UnitClass, UnitFactionGroup = function() return "Celebren" end, function() return "Rogue", "ROGUE" end, function() return "Alliance" end
GetTime, GetScreenWidth, GetItemIcon, GetItemInfo = function() return clock end, function() return 1200 end, function() return "i" end, function() end
local log = { { "Egg Freezing", nil, nil, nil, nil, nil, 1, nil, 4734 } }
GetNumQuestLogEntries, GetQuestLogTitle = function() return #log end, function(i) return unpack(log[i], 1, 9) end
local asked; QueryQuestsCompleted = function() asked = true end
GetQuestsCompleted = function(t) t[4726] = true; t[5102] = true end

local sent, guided = {}, nil
SendAddonMessage = function(_, m) table.insert(sent, m) end
GuideDB = {}
local function mk() local f = widget("font"); return f end
WORLDMAP_SETTINGS, WORLDMAP_WINDOWED_SIZE = { size = 1 }, 0.5
GuideCore = { stackTop = function() return 200 end, handlers = {}, PREFIX = "Guide", db = function() return GuideDB end, tooltip = function() return widget("tip") end,
    mapNow = function() return 229 end, guideToBoss = function(b) guided = b.name end,
    mapBoss = function(t) if t:find("The Beast", 1, true) then return { name = "The Beast", dead = true } end end,
    ui = { C = setmetatable({}, { __index = function() return { 1, 1, 1 } end }), FONT = "f", box = function() return function() end end,
        text = mk, height = function(f) return f:GetStringHeight() end,
        textButton = function(_, l, _, _, c) local b = CreateFrame("Button"); b.scripts.OnClick = c; b.label = l; return b end,
        glyph = function() return CreateFrame("Button") end } }
dofile("Guide/Pages.lua")
local G, n = GuideCore, 0
local function ok(cond, what) n = n + 1; if not cond then error("FAILED: " .. what, 2) end end
local function tick() for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.1) end end end
local function find(s) for i, f in ipairs(frames) do if f.shown and f.body and f.body.txt:find(s, 1, true) then return f, i end end end
local J = function(...) G.handlers.J({ "J", ... }) end
local body = assert(io.open(arg[1] or "", "r"), "give it a guide's text"):read("*a")

-- a page of pieces, as Custom/guide_pages.cpp cuts them
local function serve(slug, ver, at)
    for _ = 1, 40 do
        if at >= #body then break end
        local e = math.min(at + 185, #body)
        while e < #body and body:byte(e + 1) >= 128 and body:byte(e + 1) < 192 do e = e - 1 end
        J("b", slug, ver, tostring(at), body:sub(at + 1, e)); at = e
    end
    J(at < #body and "m" or "e", slug, ver, tostring(at))
end
local function answer()
    while #sent > 0 do
        local m = table.remove(sent, 1)
        if m == "J\t?" then J("l", "upper", "229", "aaaa", "Upper Blackrock Spire"); J("l")
        else local s, at = m:match("^J\t(%a+)\t(%d+)$"); serve(s, "aaaa", tonumber(at)) end
    end
end

GuideDungeonOverlay:Show()
ok(sent[1] == "J\t?", "the map asks which guides there are")
G.togglePages(true); tick()
ok(find("Fetching the guide"), "says it is fetching")
answer(); tick()
ok(GuideDB.pages.text.upper.body == body, "the text arrives whole")
local function click(f) f.scripts.OnClick(f, "LeftButton"); tick() end
ok(find("In short") and find("One of you needs the Seal") and find("Getting there") and not find("Meeting Stone"), "In short first, the rest folded")
click(find("Getting there")); ok(find("Meeting Stone"), "a section unfolds")
ok(find("Hall of Binding") and not find("The Incarcerators die first"), "the strategy's steps are folded")
click(find("Hall of Binding")); ok(find("The Incarcerators die first").body.txt:find("|cffffd100Pyroguard Emberseer|r", 1, true), "a step unfolds, names coloured")
local tab = {}
for _, f in ipairs(frames) do if f.line and f.text then tab[f.text.txt] = f end end

local ev for _, f in ipairs(frames) do if f.scripts.OnEvent then ev = f.scripts.OnEvent end end
ok(asked, "asks for finished quests"); ev(nil, "QUEST_QUERY_COMPLETE")
click(tab["Quests"])
ok(find("Egg Collection").body.txt:find("ready to hand in", 1, true) and find("Egg Collection").body.txt:find("1 of 6 done", 1, true), "a chain on the way")
ok(find("General Drakkisath's Demise").body.txt:find("done", 1, true), "a finished quest")
ok(not find("For The Horde!"), "the other side's quests are left out")
ok(not find("Mayara Brightwing"), "folded")
click(find("Delivery to Ridgewell")); ok(find("Mayara Brightwing") and find("Swiftfoot Treads").item == "15861", "unfolds, with its rewards")

click(tab["Bosses"])
ok(find("The Beast|r").body.txt:find("defeated", 1, true) and find("Halls of Ascension"), "the boss list")
click(find("The Beast|r"))
ok(find("Drops") and find("Clear the hall first.") and find("Rogue:|r A wall behind you too."), "a boss's page, and your own line")
ok(not find("Terrifying Roar"), "the long texts are folded")
click(find("What each of you does"))
local _, me = find("You are inside Flamebreak."); local _, tank = find("Back to the wall, so that")
ok(me and tank and me < tank, "your class first")
for _, f in ipairs(frames) do if f.label == "Show the way" then ok(f.shown, "way shown"); click(f) end end
ok(guided == "The Beast", "shows the way")
for _, f in ipairs(frames) do if f.label == ">" then click(f) end end
ok(find("Lord Valthalak"), "the next boss")
G.bossClicked("General Drakkisath"); tick(); ok(find("8. General Drakkisath"), "a click on the map opens the page")
-- every page draws
for rec in body:gmatch("P~(b%d+)~") do local t = body:match("P~" .. rec .. "~%d+%. ([^%^~]+)"); G.bossClicked(t); tick(); ok(find(t), t) end

-- the card
G.bossClicked("The Beast"); tick()
for _, f in ipairs(frames) do if f.label == "Keep on screen" then ok(f.shown, "button shown"); click(f) end end
ok(GuideCard.shown and GuideCard.title.txt == "6. The Beast", "the card stays")
G.cardTarget("Some Orc"); ok(GuideCard.title.txt == "6. The Beast", "not for others")
G.cardTarget("General Drakkisath"); ok(GuideCard.title.txt == "8. General Drakkisath", "turns to the boss you target")
local real = G.mapNow; G.mapNow = function() return 0 end; G.handlers.K({ "K", "0" }); ok(not GuideCard.shown, "gone outside")
G.mapNow = real; G.handlers.K({ "K", "229" }); ok(GuideCard.shown, "back inside")

GuideDungeonOverlay:Hide(); GuideDungeonOverlay:Show(); tick(); ok(GuidePages.shown, "stays when the map changes size")
local function listed() for _, n in ipairs(UISpecialFrames) do if n == "GuidePages" then return true end end end
ok(not listed(), "opening the full map leaves it alone")
GuideDungeonOverlay:Hide(); tick(); ok(listed(), "Escape closes it again"); ok(not GuidePages.shown, "closes with the map")
-- a new version is fetched, the same one is not
G.togglePages(); tick(); ok(#sent == 0, "nothing asked again")
G.togglePages(); clock = clock + 700; G.togglePages(); ok(sent[1] == "J\t?", "asks after a while"); wipe(sent)
J("l", "upper", "229", "bbbb", "Upper Blackrock Spire"); J("l")
ok(sent[1] == "J\tupper\t0", "a new version is fetched")
J("b", "upper", "bbbb", "0", "P~before~x"); J("m", "upper", "cccc", "10")
ok(sent[2] == "J\tupper\t0", "changed on the way: from the start")
clock = clock + 10; tick()
J("l", "maraudon", "349", "dddd", "Maraudon"); J("l"); tick()
ok(not GuideDB.pages.text.upper, "a guide taken away is forgotten")
clock = clock + 10; tick(); ok(find("did not answer"), "says so when nothing comes")
print(n .. " ok")

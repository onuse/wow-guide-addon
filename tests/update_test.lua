-- The "Reload now" card outside the game: lua5.1 tests/update_test.lua (from the repo's root).
local frames = {}
local function widget()
    return setmetatable({ scripts = {}, shown = true, txt = "" }, { __index = function(_, k)
        if k == "SetScript" then return function(s, e, f) s.scripts[e] = f end end
        if k == "Show" then return function(s) s.shown = true end end
        if k == "Hide" then return function(s) s.shown = false end end
        if k == "SetText" then return function(s, t) s.txt = t end end
        if type(k) == "string" and k:match("^[A-Z]") then return function() end end
    end })
end
CreateFrame = function(_, name) local f = widget(); if name then _G[name] = f end; table.insert(frames, f); return f end
UIParent, STANDARD_TEXT_FONT = widget(), "f"
local combat, reloads, checks, n = false, 0, 0, 0
InCombatLockdown, ReloadUI = function() return combat end, function() reloads = reloads + 1 end
local function ok(c, what) n = n + 1; if not c then error("FAILED: " .. what, 2) end end
local db, state, version = {}, nil, nil
local function older(a, b) local function v(s) local x, y, z = s:match("(%d+)%.(%d+)%.(%d+)"); return x * 1e6 + y * 1e3 + z end return v(a) < v(b) end
local fire
local function load(mine)
    frames, GuideUpdateCard = {}, nil
    GuideCore = { db = function() return db end, VERSION = mine, older = older, colors = {},
        box = function() return function() end end, text = widget,
        textButton = function(_, label, _, _, click) local b = widget(); b.txt, b.click = label, click; return b end }
    dofile("Guide/Update.lua")
    for _, f in ipairs(frames) do if f.scripts.OnEvent then local h = f; fire = function(...) h.scripts.OnEvent(h, ...) end end end
    fire("PLAYER_ENTERING_WORLD")
end
local function shown() return GuideUpdateCard and GuideUpdateCard.shown or false end

load("0.12.1"); GuideCore.update.look()
ok(not shown() and GuideCore.update.how():find("Copy the new Guide folder"), "Wow.exe: no card, the old advice")

RustClient_AddonUpdate = function(name) ok(name == "Guide", "asks for Guide"); return state, version end
RustClient_CheckAddonUpdates = function() checks = checks + 1 end
load("0.12.1"); ok(not shown(), "nothing newer: no card")
GuideCore.update.look(); ok(checks == 1, "a new release makes the client look again")
state, version = "downloading", "0.13.0"; fire("RUSTCLIENT_ADDON_UPDATE", "Guide", state, version)
ok(not shown() and GuideCore.update.how():find("fetched by itself"), "downloading: no card yet")
state = "ready"; fire("RUSTCLIENT_ADDON_UPDATE", "Skada", state, version); ok(not shown(), "another add-on's news is not ours")
combat = true; fire("RUSTCLIENT_ADDON_UPDATE", "Guide", state, version); ok(not shown(), "in combat it waits")
combat = false; fire("PLAYER_REGEN_ENABLED"); ok(shown() and GuideUpdateCard.title.txt == "Guide 0.13.0 is ready", "after combat it shows")
fire("PLAYER_REGEN_DISABLED"); ok(not shown(), "combat puts it away"); fire("PLAYER_REGEN_ENABLED"); ok(shown(), "and brings it back")
ok(reloads == 0, "nothing reloaded by itself")
GuideUpdateCard.later.click(); fire("PLAYER_REGEN_ENABLED"); ok(not shown(), "Later holds for this login")
load("0.12.1"); ok(shown(), "the next login offers it again")
GuideUpdateCard.now.click(); ok(reloads == 1 and db.reloadedFor == "0.13.0", "the click reloads")
load("0.12.1"); ok(not shown() and GuideCore.update.how():find("next time you start"), "the swap failed: no loop")
version = "0.13.1"; fire("RUSTCLIENT_ADDON_UPDATE", "Guide", state, version); ok(shown(), "a later version is offered")
state = nil; load("0.13.0"); ok(not shown() and db.reloadedFor == nil, "it arrived: nothing left to say")
for s, words in pairs({ pinned = "keep this version", edited = "by hand", failed = "next time you start" }) do
    state = s; load("0.12.1"); ok(not shown() and GuideCore.update.how():find(words), s)
end
print(n .. " checks passed")

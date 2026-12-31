-- What Guide says about a newer version, outside the game: lua5.1 tests/update_test.lua (from the repo's root).
local combat, checks, n, said, db, state, version, fire = false, 0, 0, {}, {}
InCombatLockdown = function() return combat end
ReloadUI = function() error("nothing may reload by itself") end
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function(s, _, f) fire = function(...) f(s, ...) end end } end
local function ok(c, what) n = n + 1; if not c then error("FAILED: " .. what, 2) end end
local function older(a, b) local function v(s) local x, y, z = s:match("(%d+)%.(%d+)%.(%d+)"); return x * 1e6 + y * 1e3 + z end return v(a) < v(b) end
local function load(mine)
    said, fire = {}, function() end
    GuideCore = { db = function() return db end, VERSION = mine, older = older, say = function(t) table.insert(said, t) end, refresh = function() end }
    dofile("Guide/Update.lua")
    fire("PLAYER_ENTERING_WORLD")
end
local function how(words) return GuideCore.update.how():find(words, 1, true) end
local function news(name) fire("RUSTCLIENT_ADDON_UPDATE", name or "Guide", state, version) end

load("0.12.1"); GuideCore.update.look(); fire("PLAYER_REGEN_ENABLED")
ok(#said == 0 and how("Copy the new Guide folder"), "Wow.exe: the old advice, nothing more")
RustClient_AddonUpdate = function(name) ok(name == "Guide", "asks for Guide"); return state, version end
RustClient_CheckAddonUpdates = function() checks = checks + 1 end
load("0.12.1"); ok(#said == 0, "nothing newer: silent")
GuideCore.update.look(); ok(checks == 1, "a new release makes the client look again")
state, version = "downloading", "0.13.0"; news(); ok(#said == 0 and how("fetched by itself"), "downloading: no /reload yet")
state = "ready"; news("Skada"); ok(#said == 0, "another add-on's news is not ours")
combat = true; news(); ok(#said == 0, "silent in combat")
combat = false; fire("PLAYER_REGEN_ENABLED"); ok(#said == 1 and said[1]:find("0.13.0 is ready.|r Type /reload to update.", 1, true), "said after the fight")
news(); fire("PLAYER_REGEN_ENABLED"); ok(#said == 1, "once a version")
version = "0.13.1"; news(); ok(#said == 2, "a later version again")
load("0.12.1"); said = {}; version = "0.13.2"; ok(how("Type /reload to update."), "ready when the news comes"); news(); ok(#said == 0, "not said twice")
load("0.13.2"); ok(#said == 0, "it arrived: silent")
for s, words in pairs({ pinned = "keep this version", edited = "by hand", failed = "next time you start" }) do
    state = s; load("0.12.1"); news(); ok(#said == 0 and how(words) and not how("/reload"), s)
end
print(n .. " checks passed")

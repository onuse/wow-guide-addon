-- Chat.lua's logic outside the game: lua5.1 tests/chat_test.lua (from the repo's root).
-- Every widget is a stub that remembers its text; layout is not tested here.
local frames, clock, now = {}, 1000, 1798500000
local function widget(kind, name, parent)
    local w = { kind = kind, scripts = {}, shown = true, w = 400, h = 300, txt = "" }
    if name then _G[name] = w end
    return setmetatable(w, { __index = function(_, k)
        if k == "SetScript" then return function(s, e, f) s.scripts[e] = f end end
        if k == "Show" then return function(s) local was = s.shown; s.shown = true; if not was and s.scripts.OnShow then s.scripts.OnShow(s) end end end
        if k == "Hide" then return function(s) local was = s.shown; s.shown = false; if was and s.scripts.OnHide then s.scripts.OnHide(s) end end end
        if k == "IsShown" then return function(s) return s.shown end end
        if k == "SetText" then return function(s, t) s.txt = tostring(t or ""); if s.scripts.OnTextChanged then s.scripts.OnTextChanged(s) end end end
        if k == "GetText" then return function(s) return s.txt end end
        if k == "GetStringWidth" then return function(s) return #s.txt * 7 end end
        if k == "GetStringHeight" or k == "GetHeight" then return function(s) return s.kind == "font" and 14 or s.h end end
        if k == "GetWidth" then return function(s) return s.w end end
        if k == "GetFrameLevel" then return function() return 1 end end
        if k == "GetNormalTexture" then return function() return widget("tex") end end
        if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
        if k == "CreateTexture" then return function() return widget("tex") end end
        if k == "CreateFontString" then return function() local f = widget("font"); table.insert(frames, f); return f end end
        if type(k) == "string" and k:match("^[A-Z]") then return function() end end
    end })
end
CreateFrame = function(kind, name) local f = widget(kind, name); table.insert(frames, f); return f end
UIParent, GuideMinimapButton = widget("Frame"), widget("Button")
UISpecialFrames, StaticPopupDialogs, RAID_CLASS_COLORS, ITEM_QUALITY_COLORS = {}, {}, { ROGUE = { r = 1, g = 1, b = 0 } }, {}
STANDARD_TEXT_FONT, CLOSE, CANCEL, YES, NO = "f", "Close", "Cancel", "Yes", "No"
ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
tinsert, wipe = table.insert, function(t) for k in pairs(t) do t[k] = nil end return t end
date, time = os.date, function(t) return t and os.time(t) or now end
local me, filters, sent = "Celebren", {}, {}
UnitName, GetRealmName = function() return me end, function() return "R" end
GetGuildInfo, IsInGuild, GuildRoster = function() return "Tomtar & Troll" end, function() return true end, function() end
GetNumGuildMembers = function() return 2 end
GetGuildRosterInfo = function(i)
    if i == 1 then return "Tigge", "", 1, 60, "Druid", "", "", "", 1, "", "ROGUE" end
    return "Celebren", "", 1, 60, "Rogue", "", "", "", 1, "", "ROGUE"
end
GetTime, GetPlayerFacing, GetItemIcon, GetItemInfo = function() return clock end, function() return 0 end, function() return "i" end, function() return "Tuber", nil, 1 end
local hooks = {}
hooksecurefunc, ChatFrame_AddMessageEventFilter = function(n, f) hooks[n] = f end, function(e, f) filters[e] = f end
GameTooltip = widget("tip"); local lastMenu; EasyMenu = function(m) lastMenu = m end; CloseDropDownMenus = function() end; SetItemRef = function() end; SendAddonMessage = function() end
local events
SendChatMessage = function(t, kind, _, to) table.insert(sent, { t, kind, to }) end
GuideDB = { notes = { { "26/12 10:00", "An old note" } } }
GuideCore = { handlers = {}, db = function() return GuideDB end, state = {}, guiding = function() return false end,
    guideDetail = function() return "" end, parcels = {}, updateText = function() end, rotate = function() end, tint = function() end,
    PREFIX = "Guide", CLAUDE = "Claude", VERSION = "t", stop = function() end }
dofile("Guide/Chat.lua")
local G = GuideCore
for _, f in ipairs(frames) do if f.scripts.OnEvent then events = f.scripts.OnEvent end end
local function tick() for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.1) end end end
local function visible(s) for _, f in ipairs(frames) do if f.shown and f.txt:find(s, 1, true) then return true end end end
local n = 0
local function ok(cond, what) n = n + 1; if not cond then error("FAILED: " .. what, 2) end end
local function thread(kind, name) for _, t in ipairs(GuideDB.chat.threads) do if t.kind == kind and (not name or t.names[1] == name) then return t end end end

GuidePanel.shown = false
events(nil, "PLAYER_LOGIN"); tick()
local claude = thread("claude")
ok(claude.items[1].text == "An old note", "old notes move in")
G.toggle(); tick()
ok(visible("An old note"), "the note is drawn")

-- Claude's pieces become one message; the signature and the machine's ack go
events(nil, "CHAT_MSG_WHISPER_INFORM", "Where?", "Claude")
events(nil, "CHAT_MSG_WHISPER", "Got it - reading now.", "Claude"); tick()
ok(#claude.items == 2 and visible("Claude is reading"), "reading line")
events(nil, "CHAT_MSG_WHISPER", "One", "Claude"); clock = clock + 1
events(nil, "CHAT_MSG_WHISPER", "two. /Claude", "Claude"); clock = clock + 1
events(nil, "CHAT_MSG_WHISPER", "Another. /Claude", "Claude"); tick()
ok(claude.items[3].text == "One two." and claude.items[4].text == "Another.", "pieces joined, answers kept apart")
ok(not visible("Claude is reading"), "reading line gone")
events(nil, "CHAT_MSG_WHISPER", "Long one.", "Claude")
events(nil, "CHAT_MSG_WHISPER", "/Claude", "Claude")
ok(#claude.items == 5 and claude.items[5].text == "Long one.", "a signature alone adds nothing")

-- people: two characters, one conversation, also after separate whispers
events(nil, "CHAT_MSG_WHISPER", "hej", "Sigrid"); events(nil, "CHAT_MSG_WHISPER", "hej2", "Tigge")
G.handlers.E({ "E", "me", "Celebren,Norim" }); G.handlers.E({ "E", "other", "Tigge,Sigrid" }); G.handlers.E({ "E", "other", "Wera" })
local p = thread("person", "Tigge")
ok(#p.items == 2 and p.unread == 2 and not thread("person", "Sigrid"), "Sigrid and Tigge joined")
ok(thread("person", "Wera"), "a tab for everyone in the guild")
tick()

-- guild: the server's page replaces what was stored, live lines get their number
local addon = {}
SendAddonMessage = function(_, m) table.insert(addon, m) end
local g0 = { kind = "guild", guild = "Tomtar & Troll", unread = 0, items = { { who = "Wera", text = "stale", t = now - 9000, id = 3 } } }
for i, t in ipairs(GuideDB.chat.threads) do if t.kind == "guild" then table.remove(GuideDB.chat.threads, i) break end end
table.insert(GuideDB.chat.threads, g0)
events({ UnregisterEvent = function() end }, "PLAYER_ENTERING_WORLD")
ok(addon[1] == "O\t0", "asks for the newest page")
events(nil, "CHAT_MSG_GUILD", "hello", "Tigge")
local O = function(...) G.handlers.O({ "O", ... }) end
O("100", tostring(now - 500), "Wera", "nm", "first "); O("100", tostring(now - 500), "Wera", "n", "half")
O("101", tostring(now + 5), "Tigge", "", "hello"); O("102", tostring(now + 6), "Tigge", "", "hello")
O("end", "60", "0")
local g = thread("guild")
ok(#g.items == 3 and g.items[1].text == "first half" and g.items[2].id == 101 and g.items[3].id == 102, "page in order, live line once, a repeat kept")
ok(g.unread == 2, "news counts as unread")
tick()
for _, f in ipairs(frames) do if f.thread == g then f.scripts.OnClick(f, "LeftButton") end end
tick(); clock = clock + 20
for _, f in ipairs(frames) do if f.kind == "ScrollFrame" then f.scripts.OnMouseWheel(f, 1) end end
ok(addon[#addon] == "O\t100", "the top asks for older lines")
O("99", tostring(now - 90000), "Wera", "", "older"); O("end", "1", "100"); tick()
ok(g.items[1].text == "older" and g.unread == 0 and visible("older"), "older lines in front, not news")
clock = clock + 20
for _, f in ipairs(frames) do if f.kind == "ScrollFrame" then f.scripts.OnMouseWheel(f, 1) end end
ok(#addon == 3, "a short page was the last")
for _, f in ipairs(frames) do if f.thread == claude then f.scripts.OnClick(f, "LeftButton") end end
events(nil, "CHAT_MSG_GUILD", "mine", "Norim")
ok(g.unread == 0, "own characters' lines are not unread")
events(nil, "CHAT_MSG_GUILD_ACHIEVEMENT", "%s has earned it", "Wera")
ok(g.items[#g.items].text == "Wera has earned it", "achievement line")

-- writing
local link = "|cffffffff|Hitem:11951:0:0:0:0:0:0:0:60|h[Whipper Root Tuber]|h|r"
local long = string.rep("abc ", 58) .. link .. string.rep(" å", 200)
local parts = G.pieces(long)
ok(table.concat(parts, " ") == long, "nothing lost when cut")
for _, x in ipairs(parts) do ok(#x <= 250, "piece fits"); ok(not x:find("|H") or x:find(link, 1, true), "link whole") end
for _, x in ipairs(G.pieces(string.rep("å", 300))) do ok(#x <= 250 and #x % 2 == 0, "letters whole") end
GuideChatEdit:SetText("  hi there "); GuideChatEdit.scripts.OnEnterPressed(GuideChatEdit)
ok(sent[1][1] == "hi there" and sent[1][2] == "WHISPER" and sent[1][3] == "Claude", "sent to Claude")
events(nil, "CHAT_MSG_SYSTEM", "No player named 'Claude' is currently playing."); tick()
ok(claude.items[#claude.items].fail and visible("Not delivered"), "undelivered is shown")
local before, whole = #claude.items, string.rep("word ", 100) .. "end"
GuideChatEdit:SetText(whole); GuideChatEdit.scripts.OnEnterPressed(GuideChatEdit)
for i = 1, 3 do events(nil, "CHAT_MSG_SYSTEM", "No player named 'Claude' is currently playing.") end
ok(#claude.items == before + 1 and claude.items[#claude.items].text == whole, "a long undelivered text is kept whole, once")
ok(filters.CHAT_MSG_WHISPER(nil, "e", "x", "Claude") == false, "normal chat keeps Claude")
GuideDB.chat.quiet = true
ok(filters.CHAT_MSG_WHISPER(nil, "e", "x", "Claude") and not filters.CHAT_MSG_WHISPER(nil, "e", "x", "Tigge"), "quiet hides Claude only")

-- the parcel, then another character
G.parcels[1] = { id = "7", entry = 11951, count = 5 }; G.parcelsChanged(); tick()
ok(visible("5 pieces, waiting for you"), "parcel card")
for i = 2, 10 do G.parcels[i] = { id = tostring(i + 6), entry = 11951, count = i + 10 } end; G.parcelsChanged(); tick()
ok(visible("5 pieces, waiting for you") and visible("20 pieces, waiting for you"), "ten parcel cards")
for i = 10, 2, -1 do G.parcels[i] = nil end; G.parcelsChanged(); tick()
for _, f in ipairs(frames) do if f.id == "7" then f.take.scripts.OnClick(f.take) end end
G.parcels[1] = nil; G.parcelsChanged(); tick()
ok(visible("You took Tuber"), "taking it leaves a line")

-- whispers from the server: what was heard live is not doubled, Claude's pieces join
local W = function(...) G.handlers.W({ "W", ... }) end
ok(addon[2] == "P\t0", "asks for the whispers")
local pn, cn, pu = #p.items, #claude.items, p.unread
W("200", tostring(now), "Tigge", "Celebren", "", "hej2")
W("201", tostring(now - 900), "Celebren", "Sigrid", "om", "long "); W("201", tostring(now - 900), "Celebren", "Sigrid", "o", "one")
W("202", tostring(now - 800), "Tigge", "Norim", "n", "while away")
W("203", tostring(now - 700), "Claude", "Celebren", "", "Part"); W("204", tostring(now - 699), "Claude", "Celebren", "", "whole. /Claude")
W("205", tostring(now - 690), "Claude", "Celebren", "", "Got it - reading now.")
W("end", "6", "")
ok(#p.items == pn + 2 and p.unread == pu + 1, "two new for Tigge, one of them news")
ok(#claude.items == cn + 1, "Claude's two pieces are one")
local joined; for _, x in ipairs(claude.items) do if x.text == "Part whole." then joined = x end end
ok(joined and joined.id == 204, "joined text")
ok(GuideDB.chat.lastWhisper == 205, "remembers where it was")
-- to somebody offline
W("206", tostring(now), "Celebren", "Wera", "ou", "important")
local w = thread("person", "Wera")
ok(w.items[1].wait and GuideDB.chat.lastWhisper == 205, "waits, and does not move the mark")
tick()
for _, f in ipairs(frames) do if f.thread == w then f.scripts.OnClick(f, "LeftButton") end end; tick()
ok(visible("Waiting - Wera"), "says that it waits")
W("end", "0", "206"); ok(w.items[1].wait, "still waiting"); W("end", "0", ""); ok(not w.items[1].wait, "collected")
for _, f in ipairs(frames) do if f.thread == claude then f.scripts.OnClick(f, "LeftButton") end end
me = "Norim"; events(nil, "PLAYER_LOGIN"); events(nil, "CHAT_MSG_WHISPER", "Hi Norim. /Claude", "Claude"); tick()
ok(visible("as Norim") and visible("One two."), "one conversation across characters")
for i = 1, 500 do events(nil, "CHAT_MSG_WHISPER", "l" .. i, "Tigge") end; tick()
ok(#p.items == 400, "a conversation keeps 400 lines")
-- tabs: people only once something was written, the + for the others
G.handlers.E({ "E", "other", "Greta" }); G.toggle(); G.toggle(); tick()
local function tab(name) for _, f in ipairs(frames) do if f.shown and f.thread and f.name and f.name.txt == name then return f end end end
ok(tab("Claude") and tab("Guild") and tab("Tigge") and not tab("Greta"), "tabs")
tab("Tigge").scripts.OnClick(tab("Tigge"), "RightButton")
for _, m in ipairs(lastMenu) do if m.text == "Close this tab" then m.func() end end; tick()
ok(not tab("Tigge") and G.active == claude, "a tab can be closed")
events(nil, "CHAT_MSG_WHISPER", "again", "Tigge"); tick(); ok(tab("Tigge"), "and comes back with a new line")
-- closing: Escape and the cross do, the map and loading screens do not
WorldMapFrame = widget("Frame"); WorldMapFrame.shown = false
GuidePanel:Show(); WorldMapFrame.shown = true; GuidePanel:Hide(); clock = clock + 1; tick()
ok(not GuidePanel.shown, "away under the map"); WorldMapFrame.shown = false; tick()
ok(GuidePanel.shown and GuideDB.chat.open, "back after the map")
GuidePanel:Hide(); hooks.ToggleGameMenu(); clock = clock + 1; tick()
ok(not GuidePanel.shown and not GuideDB.chat.open, "Escape closes")
G.toggle(); G.toggle(); clock = clock + 1; tick(); ok(not GuidePanel.shown, "the button closes")
-- an answer that came as a note too
events(nil, "CHAT_MSG_WHISPER", "Twice. /Claude", "Claude"); local many = #claude.items
G.note(os.date("%d/%m %H:%M", claude.items[many].t), "Twice. /Claude"); ok(#claude.items == many, "not shown twice")
-- the key binding: what Bindings.xml runs, and its two names
local xml = io.open("Guide/Bindings.xml"):read("*a")
local name, head, body = xml:match('name="([%w_]+)" header="([%w_]+)">(.-)</Binding>')
ok(_G["BINDING_NAME_" .. name] and _G["BINDING_HEADER_" .. head], "the binding has its names")
local before = GuidePanel.shown and true or false
assert(loadstring(body))(); clock = clock + 1; tick(); ok((GuidePanel.shown and true or false) ~= before, "the key opens or closes")
assert(loadstring(body))(); clock = clock + 1; tick(); ok((GuidePanel.shown and true or false) == before, "and back")
-- The number on the minimap button is only what can be read (31 Dec 2026).
do
    local T = GuideDB.chat.threads
    for _, t in ipairs(T) do t.unread = 0 end
    local function number() local s = 0; for _, t in ipairs(T) do if t.kind ~= "guild" then s = s + t.unread end end return s end
    table.insert(T, { kind = "person", names = { "Gone" }, unread = 2, items = {} })
    table.insert(T, { kind = "person", names = { "Shut" }, unread = 3, hidden = true, items = { { who = "Shut", text = "x", t = now } } })
    events(nil, "GUILD_ROSTER_UPDATE")
    ok(number() == 0, "an empty or closed conversation has nothing unread")
    for i = 1, 14 do events(nil, "CHAT_MSG_WHISPER", "hi", "Crowd" .. string.char(64 + i)) end; tick()
    ok(number() == 14, "fourteen people wrote")
    local shown = 0
    for _, f in ipairs(frames) do if f.thread and f.shown and f.thread.kind == "person" then shown = shown + f.thread.unread end end
    ok(shown < 14, "not all of them fit")
    local plus; for _, f in ipairs(frames) do if f.txt == "+" then plus = f end end
    local want, seen = 14 - shown, false
    for _, f in ipairs(frames) do if f.kind == "font" and f.shown and f.txt == (want > 9 and "9+" or tostring(want)) then seen = true end end
    ok(seen, "the + carries the rest")
    for _, f in ipairs(frames) do
        if f.scripts.OnClick and not f.thread then lastMenu = nil; pcall(f.scripts.OnClick, f, "LeftButton"); if lastMenu and lastMenu[1].text == "Write to" then break end end
    end
    ok(lastMenu and lastMenu[1].text == "Write to" and lastMenu[2].text:find("(1)", 1, true), "under the +: unread first")
    for _ = 1, 14 do
        for _, f in ipairs(frames) do if f.scripts.OnClick and not f.thread then lastMenu = nil; pcall(f.scripts.OnClick, f, "LeftButton"); if lastMenu and lastMenu[1].text == "Write to" then break end end end
        if lastMenu[2].text:find("(1)", 1, true) then lastMenu[2].func() end
    end
    ok(number() == 0, "all read: the number is gone")
end

print(n .. " checks passed")

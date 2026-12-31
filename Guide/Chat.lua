--[[
Guide's chat window: tabs along the top for Claude, the guild and the people
you write with.

Jonas, 2026-12-28: "Goal is to have this UI be the preferred way to talk to
Claude. It should look similar to a proper text chat app" - and the guild as
a fixed tab, because "you lose all history if you alt-hop".

It is a second view of the game's own chat, never a channel of its own: what
you write goes out as an ordinary whisper or guild line, what comes in is read
from the ordinary chat events, and the normal chat frames keep showing it.
So it works with people who do not run Guide.

What it keeps (GuideDB.chat, one for all characters of the account):
  threads   { kind = "claude" | "guild" | "person", names, guild, unread, items }
  items     { t = unix time, who = sender, text, as = my character then,
              sys = a centred line, fail = it was not delivered, wait = it is
              kept until they log in, note = from .guide note, id = the server's }
A person is an account: the server says which guild characters belong
together (E), so Sigrid and Tigge are one conversation. It says nothing about
who is online; that comes from the game's own guild list.

The guild's lines are kept by the server, for good (Jonas, 2026-12-28: "the
channel IS public"), and read from there a page at a time (O): the same
history on every computer, with what was said while you were away. What is
stored here of the guild only fills the tab until the server has answered.
Whispers, Claude's too, it keeps for 14 days (W); one to somebody offline waits
there until they log in.
]]

local G = GuideCore
local db, CLAUDE = G.db, G.CLAUDE
local ART = "Interface\\AddOns\\Guide\\art\\"
local FONT = "Fonts\\ARIALN.TTF"
local KEEP = 400            -- lines a conversation keeps
local GUILD_MOST = 5000     -- guild lines in one session, scrolling back
local GUILD_PAGE = 60       -- lines the server sends at a time (guide.cpp)
local PAGE = 60             -- lines drawn at first, and more for each scroll to the top
local LIMIT = 250           -- bytes the game takes in one chat line
local SIZES = { { "Small", 13 }, { "Normal", 15 }, { "Large", 17 }, { "Very large", 19 } }

local C = {
    gold = { 0.79, 0.63, 0.29 }, pale = { 0.94, 0.81, 0.49 }, text = { 0.94, 0.94, 0.95 },
    dim = { 0.62, 0.62, 0.65 }, theirs = { 0.165, 0.185, 0.23 }, mine = { 0.36, 0.275, 0.125 },
    well = { 0.045, 0.05, 0.065 }, bar = { 0.135, 0.15, 0.185 }, button = { 0.46, 0.35, 0.13 },
    hot = { 0.6, 0.46, 0.18 }, red = { 1, 0.45, 0.4 }, green = { 0.4, 0.9, 0.4 },
}

-- Store -------------------------------------------------------------------------

local function store()
    local d = db()
    if not d.chat then
        d.chat = { threads = { { kind = "claude", unread = 0, items = {} } }, mine = {}, guildOf = {}, class = {} }
    end
    return d.chat
end

local function claudeThread()
    for _, t in ipairs(store().threads) do if t.kind == "claude" then return t end end
end

local function myKey() return (GetRealmName() or "") .. "-" .. (UnitName("player") or "") end

-- The guild's name is not known the first moments after login; the last one
-- this character was in stands in until it is.
local function guildThread(make)
    local s = store()
    local name = GetGuildInfo("player")
    if name then s.guildOf[myKey()] = name else name = s.guildOf[myKey()] end
    if not name then
        if not make then return nil end
        name = "?"
    end
    local found, waiting
    for _, t in ipairs(s.threads) do
        if t.kind == "guild" and t.guild == name then found = t end
        if t.kind == "guild" and t.guild == "?" then waiting = t end
    end
    if waiting and not found and name ~= "?" then waiting.guild = name; found = waiting end
    if not found and (make or IsInGuild()) then
        found = { kind = "guild", guild = name, unread = 0, items = {} }
        table.insert(s.threads, found)
    end
    return found
end

local function has(list, name)
    for _, n in ipairs(list) do if n == name then return true end end
end

local function personThread(name, make)
    for _, t in ipairs(store().threads) do
        if t.kind == "person" and has(t.names, name) then return t end
    end
    if not make then return nil end
    local t = { kind = "person", names = { name }, unread = 0, items = {} }
    table.insert(store().threads, t)
    return t
end

-- These characters are one person: one conversation, whatever was there before.
local function joinPerson(names)
    local keep
    local threads = store().threads
    for i = #threads, 1, -1 do
        local t = threads[i]
        local match = false
        if t.kind == "person" then
            for _, n in ipairs(names) do if has(t.names, n) then match = true end end
        end
        if match then
            if keep then
                for _, item in ipairs(t.items) do table.insert(keep.items, item) end
                table.sort(keep.items, function(a, b) return a.t < b.t end)
                keep.unread = keep.unread + t.unread
                keep.last = keep.last or t.last
                if G.active == t then G.active = keep end
                table.remove(threads, i)
            else
                keep = t
            end
        end
    end
    if not keep then
        keep = { kind = "person", unread = 0, items = {} }
        table.insert(threads, keep)
    end
    keep.member = true
    for _, n in ipairs(keep.names or {}) do if not has(names, n) then table.insert(names, n) end end
    keep.names = names
end

-- Who is online: the game's guild list, asked for while the window is open.
local online = {}

local function readRoster()
    wipe(online)
    local class = store().class
    for i = 1, GetNumGuildMembers(true) or 0 do
        local name, _, _, _, _, _, _, _, on, _, file = GetGuildRosterInfo(i)
        if name then
            if on then online[name] = true end
            if file then class[name] = file end
        end
    end
end

-- The character to write to: the one online, else the one last heard from.
local function target(t)
    for _, n in ipairs(t.names) do if online[n] then return n end end
    return t.last or t.names[1]
end

local function threadName(t)
    if t.kind == "claude" then return CLAUDE end
    if t.kind == "guild" then return "Guild" end
    return target(t)
end

-- Lines in ------------------------------------------------------------------------

local win, dirty, stick = nil, false, true
local shownLines = PAGE
local refreshList

local function isActive(t) return win:IsShown() and G.active == t end

local function add(t, item, quiet)
    local items = t.items
    -- a new line is the last one, also when this PC's clock is behind the server's
    item.t = item.t or math.max(time(), items[#items] and items[#items].t or 0)
    t.hidden = nil              -- a closed tab opens again with a new line
    -- almost always last; a line from the server's keeping may belong earlier
    local at = #items + 1
    while at > 1 and items[at - 1].t > item.t do at = at - 1 end
    table.insert(items, at, item)
    while #items > (t.kind == "guild" and GUILD_MOST or KEEP) do table.remove(items, 1) end
    if not quiet and not isActive(t) then t.unread = (t.unread or 0) + 1 end
    dirty = true
    return item
end

-- Claude's answers come as several whispers of up to 240 bytes, the last one
-- signed "/Claude". Here they are one message again. "Got it - reading now."
-- is a machine saying the whisper arrived; it becomes the "reading" line.
local piece, reading = nil, nil

local function fromClaude(text)
    local t = claudeThread()
    if string.find(text, "^Got it %- reading now") then
        reading = GetTime(); dirty = true
        return
    end
    reading = nil
    local body = string.gsub(text, "%s*/Claude%s*$", "")
    local signed = body ~= text
    if piece and not piece.signed and GetTime() - piece.at < 10 and t.items[#t.items] == piece.item then
        if body ~= "" then piece.item.text = piece.item.text .. " " .. body end
        piece.at, piece.signed = GetTime(), signed
        dirty = true
        return
    end
    if body == "" then return end
    piece = { item = add(t, { who = CLAUDE, text = body, as = UnitName("player") }), at = GetTime(), signed = signed }
end

-- A note from Claude ("dd/mm HH:MM"), written when you may have been away.
local function stampTime(stamp)
    local d, m, h, min = string.match(stamp or "", "^(%d+)/(%d+) (%d+):(%d+)$")
    if not d then return time() end
    local now = date("*t")
    local at = time({ year = now.year, month = tonumber(m), day = tonumber(d), hour = tonumber(h), min = tonumber(min) })
    if at > time() + 86400 then
        at = time({ year = now.year - 1, month = tonumber(m), day = tonumber(d), hour = tonumber(h), min = tonumber(min) })
    end
    return at
end

-- Before 0.10.0 every answer also came as a note, cut at 240 bytes: true when
-- the whisper itself is here.
local function sameAnswer(t, text, at)
    local head = string.sub(text, 1, 150)
    for _, x in ipairs(t.items) do
        if x.who == CLAUDE and not x.note and math.abs(x.t - at) < 180 and string.sub(x.text, 1, #head) == head then return true end
    end
end

local function unsigned(text) return (string.gsub(text, "%s*/Claude%s*$", "")) end

G.note = function(stamp, text)
    text = unsigned(text)
    local t, at = claudeThread(), stampTime(stamp)
    if not sameAnswer(t, text, at) then add(t, { who = CLAUDE, text = text, t = at, note = true }) end
end

local lastSent          -- { thread, to, text, at }: to mark what did not arrive

local function noteClass(who, guid)
    if not who or not guid or not GetPlayerInfoByGUID then return end
    local ok, _, file = pcall(GetPlayerInfoByGUID, guid)
    if ok and file and RAID_CLASS_COLORS[file] then store().class[who] = file end
end

local function pattern(global)
    if not global then return nil end
    local p = string.gsub(global, "([%^%$%(%)%.%[%]%*%+%-%?])", "%%%1")
    return "^" .. string.gsub(p, "%%s", "(.+)") .. "$"
end
local NOT_FOUND = pattern(ERR_CHAT_PLAYER_NOT_FOUND_S)

local onEvent = {}

onEvent.CHAT_MSG_WHISPER = function(text, who, _, _, _, _, _, _, _, _, _, guid)
    if who == CLAUDE then fromClaude(text); return end
    noteClass(who, guid)
    local t = personThread(who, true)
    t.last = who
    add(t, { who = who, text = text, as = UnitName("player") })
end

onEvent.CHAT_MSG_WHISPER_INFORM = function(text, who)
    local me = UnitName("player")
    if who == CLAUDE then
        piece = nil
        add(claudeThread(), { who = me, text = text, as = me }, true)
        return
    end
    local t = personThread(who, true)
    t.last = who
    add(t, { who = me, text = text, as = me }, true)
end

onEvent.CHAT_MSG_GUILD = function(text, who, _, _, _, _, _, _, _, _, _, guid)
    noteClass(who, guid)
    add(guildThread(true), { who = who, text = text }, store().mine[who])
end

onEvent.CHAT_MSG_GUILD_ACHIEVEMENT = function(text, who)
    add(guildThread(true), { sys = true, text = string.gsub(text, "%%s", who) }, true)
end

onEvent.CHAT_MSG_SYSTEM = function(text)
    if not (NOT_FOUND and lastSent and GetTime() - lastSent.at < 5) then return end
    local who = string.match(text, NOT_FOUND)
    if who and string.lower(who) == string.lower(lastSent.to) then
        add(lastSent.thread, { who = UnitName("player"), text = lastSent.text, as = UnitName("player"), fail = true }, true)
        lastSent = nil
    end
end

onEvent.GUILD_ROSTER_UPDATE = function() readRoster(); refreshList(); G.refresh() end
onEvent.PLAYER_GUILD_UPDATE = function() guildThread(); dirty = true end

-- Who is who (E).
G.handlers.E = function(f)
    local names = {}
    for n in string.gmatch(f[3] or "", "[^,]+") do table.insert(names, n) end
    if #names == 0 then return end
    if f[2] == "me" then
        for _, n in ipairs(names) do store().mine[n] = true end
    else
        joinPerson(names)
    end
    dirty = true
end

-- Guild history: O <id> <unix> <name> <flags> <text>, then O end <lines> <before>.
local part, asking, allRead, fresh = "", nil, false, false
local started = time()

local function askGuild(before)
    asking = GetTime()
    SendAddonMessage(G.PREFIX, "O\t" .. before, "WHISPER", UnitName("player"))
end

local function olderGuild(t)
    if t.kind ~= "guild" or allRead or (asking and GetTime() - asking < 10) then return end
    local first
    for _, item in ipairs(t.items) do
        if item.id and (not first or item.id < first) then first = item.id end
    end
    if first then askGuild(first) end
end

G.handlers.O = function(f)
    if f[2] == "end" then
        asking = nil
        local lines, before = tonumber(f[3]) or 0, tonumber(f[4]) or 0
        allRead = lines < GUILD_PAGE
        if before > 0 then
            shownLines = shownLines + lines
            G.keepBottom = true         -- stay at the line being read
        end
        fresh = false
        dirty = true
        return
    end
    local id, at, who, flags = tonumber(f[2]), tonumber(f[3]), f[4], f[5] or ""
    part = part .. (f[6] or "")
    if string.find(flags, "m", 1, true) then return end
    local text = part
    part = ""
    if not id or not at or not who then return end
    local t = guildThread(true)
    if fresh then
        -- the newest page: what was stored here makes way, but for lines heard
        -- since the start and the achievements, which the server does not keep
        fresh = false
        for i = #t.items, 1, -1 do
            if not t.items[i].sys and t.items[i].t < started then table.remove(t.items, i) end
        end
    end
    for i = #t.items, 1, -1 do
        local item = t.items[i]
        if item.id == id then return end
        -- heard live, without its number (both clocks are close, not equal)
        if not item.id and item.who == who and item.text == text and math.abs(item.t - at) < 120 then
            item.id = id
            return
        end
    end
    add(t, { who = who, text = text, t = at, id = id }, store().mine[who] or not string.find(flags, "n", 1, true))
end

-- Whispers the server kept: W <id> <unix> <from> <to> <flags> <text>, W end
-- <lines> <ids still waiting>. At login: everything since the last login, which
-- replaces what this computer heard live meanwhile (that has no numbers). During
-- play: only what you just wrote to somebody offline.
local wPart, catching, wFresh, hist = "", false, false, nil

local function askWhispers()
    catching, wFresh = true, true
    SendAddonMessage(G.PREFIX, "P\t" .. (store().lastWhisper or 0), "WHISPER", UnitName("player"))
end

local function makeWay(from)
    for _, t in ipairs(store().threads) do
        for i = #t.items, 1, -1 do
            local x = t.items[i]
            if t.kind ~= "guild" and not (x.id or x.sys or x.note or x.fail) and x.t < started and x.t > from - 120 then
                table.remove(t.items, i)
            end
        end
    end
end

G.handlers.W = function(f)
    if f[2] == "end" then
        local waiting = "," .. (f[4] or "") .. ","
        for _, t in ipairs(store().threads) do
            for _, x in ipairs(t.items) do
                if x.wait and not string.find(waiting, "," .. x.id .. ",", 1, true) then x.wait = nil end
            end
        end
        catching, wFresh, hist, dirty = false, false, nil, true
        local c = claudeThread()
        for i = #c.items, 1, -1 do
            local x = c.items[i]
            if x.note and sameAnswer(c, x.text, x.t) then table.remove(c.items, i) end
        end
        return
    end
    local id, at, from, to, flags = tonumber(f[2]), tonumber(f[3]), f[4], f[5], f[6] or ""
    wPart = wPart .. (f[7] or "")
    if string.find(flags, "m", 1, true) then return end
    local text = wPart
    wPart = ""
    if not id or not at or not from or not to then return end
    local function flag(c) return string.find(flags, c, 1, true) and true or nil end
    local s = store()
    if catching then s.lastWhisper = math.max(s.lastWhisper or 0, id) end
    if wFresh then wFresh = false; makeWay(at) end

    local out = flag("o")
    local other = out and to or from
    s.mine[out and from or to] = true       -- also a character outside the guild
    local claude = other == CLAUDE
    local t = claude and claudeThread() or personThread(other, true)
    if at <= (t.cleared or 0) then return end
    t.last = other
    local signed
    if claude and not out then
        if string.find(text, "^Got it %- reading now") then return end
        local body = string.gsub(text, "%s*/Claude%s*$", "")
        signed = body ~= text
        text = body
    end
    for i = #t.items, 1, -1 do
        local x = t.items[i]
        if x.id == id then x.wait = flag("u"); return end
        if not x.id and x.who == from and math.abs(x.t - at) < 120 and not x.note and not x.fail
            and (x.text == text or (claude and not out and string.find(x.text, text, 1, true))) then
            x.id = id
            return
        end
    end
    if claude then
        if out then
            hist = nil
        elseif hist and not hist.signed and at - hist.at <= 10 then
            if text ~= "" then hist.item.text = hist.item.text .. " " .. text end
            hist.item.id, hist.at, hist.signed = id, at, signed
            return
        end
        if text == "" then return end
    end
    local item = add(t, { who = from, text = text, t = at, id = id, as = out and from or to, wait = flag("u") }, not flag("n"))
    if claude and not out then hist = { item = item, at = at, signed = signed } end
end

-- Lines out -----------------------------------------------------------------------

-- Cut at a space, never inside an item link; a word too long for one line is
-- cut between letters.
local function pieces(text)
    local safe = string.gsub(text, "|c%x+|H.-|h.-|h|r", function(l) return (string.gsub(l, " ", "\1")) end)
    local out, line = {}, ""
    for word in string.gmatch(safe, "%S+") do
        while #word > LIMIT and not string.find(word, "|H", 1, true) do
            local cut = LIMIT
            while cut > 1 and string.byte(word, cut + 1) >= 128 and string.byte(word, cut + 1) < 192 do cut = cut - 1 end
            if line ~= "" then table.insert(out, line); line = "" end
            table.insert(out, string.sub(word, 1, cut))
            word = string.sub(word, cut + 1)
        end
        if line == "" then line = word
        elseif #line + 1 + #word <= LIMIT then line = line .. " " .. word
        else table.insert(out, line); line = word end
    end
    if line ~= "" then table.insert(out, line) end
    for i, l in ipairs(out) do out[i] = string.gsub(l, "\1", " ") end
    return out
end
G.pieces = pieces

local function send(t, text)
    for _, line in ipairs(pieces(text)) do
        if t.kind == "guild" then
            SendChatMessage(line, "GUILD")
        else
            local to = t.kind == "claude" and CLAUDE or target(t)
            lastSent = { thread = t, to = to, text = text, at = GetTime() }     -- all of it, however many lines
            SendChatMessage(line, "WHISPER", nil, to)
        end
    end
    stick = true
end

-- Drawing helpers -------------------------------------------------------------------

-- A box from one texture: corners as drawn, edges and middle stretched.
-- `cut` = the corner's share of the texture, `size` = its size on screen.
local function box(frame, file, size, cut, layer)
    local parts = {}
    local edge = { 0, cut, 1 - cut, 1 }
    for row = 1, 3 do
        for col = 1, 3 do
            local x = frame:CreateTexture(nil, layer or "BACKGROUND")
            x:SetTexture(ART .. file)
            x:SetTexCoord(edge[col], edge[col + 1], edge[row], edge[row + 1])
            x:SetPoint("TOPLEFT", frame, (row == 3 and "BOTTOM" or "TOP") .. (col == 3 and "RIGHT" or "LEFT"),
                col == 1 and 0 or col == 2 and size or -size, row == 1 and 0 or row == 2 and -size or size)
            x:SetPoint("BOTTOMRIGHT", frame, (row == 1 and "TOP" or "BOTTOM") .. (col == 1 and "LEFT" or "RIGHT"),
                col == 1 and size or col == 2 and -size or 0, row == 1 and -size or row == 2 and size or 0)
            table.insert(parts, x)
        end
    end
    return function(c, a) for _, x in ipairs(parts) do x:SetVertexColor(c[1], c[2], c[3], a or 1) end end
end

local function text(parent, size, color, font)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(font or FONT, size)
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetJustifyH("LEFT")
    return fs
end

local function textButton(parent, label, width, height, click)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(width); b:SetHeight(height)
    local paint = box(b, "bubble", 7, 0.375)
    paint(C.button)
    b.label = text(b, 14, { 1, 0.93, 0.74 }, STANDARD_TEXT_FONT)
    b.label:SetPoint("CENTER", 0, 0); b.label:SetText(label)
    b:SetScript("OnEnter", function() paint(C.hot) end)
    b:SetScript("OnLeave", function() paint(C.button) end)
    b:SetScript("OnClick", click)
    return b
end

local function glyph(parent, file, tip, click)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(20); b:SetHeight(20)
    local x = b:CreateTexture(nil, "ARTWORK")
    x:SetPoint("CENTER"); x:SetWidth(16); x:SetHeight(16)
    x:SetTexture(ART .. file)
    x:SetVertexColor(unpack(C.dim))
    b:SetScript("OnEnter", function(self)
        x:SetVertexColor(unpack(C.pale))
        GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(tip); GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() x:SetVertexColor(unpack(C.dim)); GameTooltip:Hide() end)
    b:SetScript("OnClick", click)
    return b
end

local function classColor(name)
    local c = RAID_CLASS_COLORS[store().class[name] or ""]
    if c then return c.r, c.g, c.b end
    return C.pale[1], C.pale[2], C.pale[3]
end

local function setIcon(tex, t)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if t.kind == "claude" then tex:SetTexture("Interface\\Icons\\INV_Misc_Book_11"); return end
    if t.kind == "guild" then tex:SetTexture("Interface\\Icons\\INV_Shirt_GuildTabard_01"); return end
    local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[store().class[threadName(t)] or ""]
    if c then
        tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        tex:SetTexCoord(c[1] + 0.02, c[2] - 0.02, c[3] + 0.02, c[4] - 0.02)
    else
        tex:SetTexture("Interface\\Icons\\INV_Misc_GroupLooking")
    end
end

-- For Pages.lua: one look for both windows.
G.ui = { C = C, FONT = FONT, box = box, text = text, textButton = textButton, glyph = glyph,
         height = function(fs) return fs.GetStringHeight and fs:GetStringHeight() or fs:GetHeight() end }

-- The window -------------------------------------------------------------------------

win = CreateFrame("Frame", "GuidePanel", UIParent)
win:SetWidth(470); win:SetHeight(460)
win:SetPoint("RIGHT", UIParent, "RIGHT", -60, 20)
win:SetFrameStrata("MEDIUM"); win:SetToplevel(true)
win:SetMovable(true); win:SetResizable(true); win:SetClampedToScreen(true)
win:SetMinResize(380, 280); win:SetMaxResize(1000, 900)
win:EnableMouse(true); win:RegisterForDrag("LeftButton")
win:Hide()
tinsert(UISpecialFrames, "GuidePanel")          -- Escape closes it
box(win, "frame", 40, 0.3125)({ 1, 1, 1 })

local function savePlace()
    win:StopMovingOrSizing()
    local s = store()
    local p, _, rp, x, y = win:GetPoint()
    s.place = { p, rp, x, y, win:GetWidth(), win:GetHeight() }
    dirty = true
end
win:SetScript("OnDragStart", win.StartMoving)
win:SetScript("OnDragStop", savePlace)

-- The tabs, along the top (Jonas, 2026-12-28: "we will never have many of them
-- anyway. So Claude, Guild, and then any personal chats?")
local TAB_H = 26
local tabs = CreateFrame("Frame", nil, win)
tabs:SetPoint("TOPLEFT", 22, -19); tabs:SetPoint("TOPRIGHT", -72, -19); tabs:SetHeight(TAB_H)
local divider = win:CreateTexture(nil, "BORDER")
divider:SetTexture(C.gold[1], C.gold[2], C.gold[3], 0.35)
divider:SetHeight(1)
divider:SetPoint("TOPLEFT", 14, -50); divider:SetPoint("TOPRIGHT", -14, -50)

local rows = {}
local select, tabMenu, peopleMenu

local function row(i)
    if rows[i] then return rows[i] end
    local b = CreateFrame("Button", nil, tabs)
    b:SetHeight(TAB_H)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.paint = box(b, "bubble", 7, 0.375)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetWidth(20); b.icon:SetHeight(20); b.icon:SetPoint("LEFT", 5, 0)
    b.dot = b:CreateTexture(nil, "OVERLAY")
    b.dot:SetTexture(ART .. "dot"); b.dot:SetWidth(8); b.dot:SetHeight(8)
    b.dot:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 3, -3)
    b.dot:SetVertexColor(unpack(C.green))
    b.name = text(b, 15, C.text)
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
    b.badge = b:CreateTexture(nil, "ARTWORK")
    b.badge:SetTexture(ART .. "dot"); b.badge:SetWidth(19); b.badge:SetHeight(19)
    b.badge:SetPoint("RIGHT", -4, 0); b.badge:SetVertexColor(unpack(C.gold))
    b.count = text(b, 12, { 0.08, 0.07, 0.04 })
    b.count:SetPoint("CENTER", b.badge, "CENTER", 0, 0)
    b:SetScript("OnEnter", function(self)
        if G.active ~= self.thread then self.paint(C.bar, 0.9) end
        if self.short then
            GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(threadName(self.thread)); GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        if G.active ~= self.thread then self.paint(C.bar, 0) end
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self, which)
        select(self.thread)
        if which == "RightButton" then tabMenu(self.thread) end
    end)
    rows[i] = b
    return b
end

-- Somebody else in the guild
local plus = CreateFrame("Button", nil, tabs)
plus:SetWidth(24); plus:SetHeight(TAB_H)
local plusText = text(plus, 20, C.dim)
plusText:SetPoint("CENTER", 0, 1); plusText:SetText("+")
plus:SetScript("OnEnter", function(self)
    plusText:SetTextColor(unpack(C.pale))
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText("Write to somebody"); GameTooltip:Show()
end)
plus:SetScript("OnLeave", function() plusText:SetTextColor(unpack(C.dim)); GameTooltip:Hide() end)
plus:SetScript("OnClick", function() GameTooltip:Hide(); peopleMenu() end)
local plusDot = plus:CreateTexture(nil, "ARTWORK")      -- unread in a tab there is no room for
plusDot:SetTexture(ART .. "dot"); plusDot:SetWidth(16); plusDot:SetHeight(16)
plusDot:SetPoint("TOPRIGHT", 5, 1); plusDot:SetVertexColor(unpack(C.gold)); plusDot:Hide()
local plusCount = text(plus, 11, { 0.08, 0.07, 0.04 })
plusCount:SetPoint("CENTER", plusDot, "CENTER", 0, 0); plusCount:Hide()

-- Claude, the guild, then the people written with, in an order that stays put.
local function ordered()
    local out = { claudeThread() }
    local guild = guildThread()
    if guild and (IsInGuild() or #guild.items > 0) then table.insert(out, guild) end
    for _, t in ipairs(store().threads) do
        if t.kind == "person" and (G.active == t or (#t.items > 0 and not t.hidden)) then table.insert(out, t) end
    end
    return out
end

local function isOnline(t)
    for _, n in ipairs(t.names) do if online[n] then return true end end
    return false
end

-- The number on the minimap button: messages to you. The guild's are counted
-- on its own tab only.
local badge = CreateFrame("Frame", nil, GuideMinimapButton)
badge:SetWidth(17); badge:SetHeight(17)
badge:SetPoint("TOPRIGHT", 3, 3); badge:SetFrameLevel(GuideMinimapButton:GetFrameLevel() + 2)
local badgeDot = badge:CreateTexture(nil, "ARTWORK")
badgeDot:SetAllPoints(); badgeDot:SetTexture(ART .. "dot"); badgeDot:SetVertexColor(0.85, 0.2, 0.15)
local badgeText = text(badge, 11, { 1, 1, 1 })
badgeText:SetPoint("CENTER", 0, 0)
badge:Hide()

refreshList = function()
    local direct = 0
    for _, t in ipairs(store().threads) do
        if t.kind ~= "guild" then
            -- never more than can be read: lines may have made way for the
            -- server's, and a closed tab shows none (Jonas, 2026-12-31: a "2"
            -- that no tab could clear)
            t.unread = t.hidden and 0 or math.min(t.unread or 0, #t.items)
            direct = direct + t.unread
        end
    end
    if direct > 0 then badgeText:SetText(direct > 9 and "9+" or direct); badge:Show() else badge:Hide() end
    if not win:IsShown() then return end

    local all = ordered()
    local room = tabs:GetWidth() - 26
    local widths, total = {}, 0
    for i, t in ipairs(all) do
        local b = row(i)
        b.thread, b.short = t, nil
        setIcon(b.icon, t)
        b.name:SetText(threadName(t)); b.name:Show()
        local on = t.kind == "person" and isOnline(t)
        if on then b.dot:Show() else b.dot:Hide() end
        local extra = 0
        if (t.unread or 0) > 0 then
            b.count:SetText(t.unread > 99 and "99" or t.unread); b.badge:Show(); b.count:Show()
            extra = 20
        else
            b.badge:Hide(); b.count:Hide()
        end
        b.paint(G.active == t and C.mine or C.bar, G.active == t and 0.8 or 0)
        local c = G.active == t and C.pale or (t.kind ~= "person" or on or (t.unread or 0) > 0) and C.text or C.dim
        b.name:SetTextColor(c[1], c[2], c[3])
        widths[i] = { math.ceil(b.name:GetStringWidth()) + 37 + extra, 30 + extra }
        total = total + widths[i][1] + 3
    end
    -- too narrow for all the names: people show as their class icon, last ones first
    for i = #all, 1, -1 do
        if total > room and all[i].kind == "person" and G.active ~= all[i] then
            total = total - widths[i][1] + widths[i][2]
            widths[i][1] = widths[i][2]
            rows[i].short = true; rows[i].name:Hide()
        end
    end
    local x, over = 0, 0
    for i = 1, #rows do
        local b = rows[i]
        if all[i] and (x + widths[i][1] <= room or G.active == all[i]) then
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, 0)
            b:SetWidth(widths[i][1]); b:Show()
            x = x + widths[i][1] + 3
        else
            b:Hide()        -- still there under the +
            over = over + (all[i] and all[i].unread or 0)
        end
    end
    plus:ClearAllPoints(); plus:SetPoint("TOPLEFT", x, 0)
    if IsInGuild() or over > 0 then plus:Show() else plus:Hide() end
    if over > 0 then
        plusCount:SetText(over > 9 and "9+" or over); plusDot:Show(); plusCount:Show()
    else
        plusDot:Hide(); plusCount:Hide()
    end
end

-- Below: a line about who it is, the guidance bar, the messages, the writing line
local pane = CreateFrame("Frame", nil, win)
pane:SetPoint("TOPLEFT", 22, -56); pane:SetPoint("BOTTOMRIGHT", -20, 20)

local status = text(pane, 13, C.dim)
status:SetPoint("TOPLEFT", 2, 0); status:SetPoint("RIGHT", pane, "RIGHT", 0, 0)

local closeButton = glyph(win, "close", CLOSE, function() G.toggle() end)
closeButton:SetPoint("TOPRIGHT", -22, -22)
local gearButton = glyph(win, "gear", "Settings", function() tabMenu(G.active, true) end)
gearButton:SetPoint("RIGHT", closeButton, "LEFT", -4, 0)

local bar = CreateFrame("Frame", nil, pane)
bar:SetPoint("TOPLEFT", 0, -20); bar:SetPoint("RIGHT"); bar:SetHeight(40)
box(bar, "bubble", 8, 0.375)(C.bar)
local barArrow = bar:CreateTexture(nil, "ARTWORK")
barArrow:SetTexture("Interface\\Minimap\\MinimapArrow")
barArrow:SetWidth(30); barArrow:SetHeight(30); barArrow:SetPoint("LEFT", 6, 0)
local barStop = textButton(bar, "Stop", 54, 26, function() G.stop() end)
barStop:SetPoint("RIGHT", -7, 0)
local barName = text(bar, 14, C.text)
barName:SetPoint("TOPLEFT", 42, -5); barName:SetPoint("RIGHT", barStop, "LEFT", -8, 0); barName:SetHeight(15)
local barLine = text(bar, 12, C.dim)
barLine:SetPoint("TOPLEFT", 42, -21); barLine:SetPoint("RIGHT", barStop, "LEFT", -8, 0); barLine:SetHeight(14)
bar:SetScript("OnUpdate", function()
    if not G.state.heading then return end
    local rel = G.state.heading - (GetPlayerFacing() or 0)
    rel = math.fmod(rel + 3 * math.pi, 2 * math.pi) - math.pi
    G.rotate(barArrow, rel); G.tint(barArrow, G.state.mode, math.abs(rel))
end)

-- Writing
local well = CreateFrame("Frame", nil, pane)
well:SetPoint("BOTTOMLEFT", 0, 0); well:SetPoint("BOTTOMRIGHT", -72, 0); well:SetHeight(32)
box(well, "bubble", 8, 0.375)(C.well)
local wellEdge = box(well, "line", 8, 0.375, "BORDER")
wellEdge(C.gold, 0.35)
local edit = CreateFrame("EditBox", "GuideChatEdit", well)
edit:SetPoint("TOPLEFT", 11, -2); edit:SetPoint("BOTTOMRIGHT", -10, 2)
edit:SetAutoFocus(false); edit:SetMaxLetters(700)
edit:SetFont(FONT, 14); edit:SetTextColor(unpack(C.text))
local hint = text(well, 14, C.dim)
hint:SetPoint("LEFT", 12, 0)

local function submit()
    local s = string.gsub(string.gsub(edit:GetText(), "^%s+", ""), "%s+$", "")
    edit:SetText("")
    -- like the game's own line: sending lets go of the keyboard, so you can walk on
    edit:ClearFocus()
    if s ~= "" and G.active then send(G.active, s) end
end
edit:SetScript("OnEnterPressed", submit)
edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
local function showHint(self)
    if self:GetText() == "" and not self.focused then hint:Show() else hint:Hide() end
end
edit:SetScript("OnEditFocusGained", function(self) self.focused = true; wellEdge(C.gold, 0.9); showHint(self) end)
edit:SetScript("OnEditFocusLost", function(self) self.focused = false; wellEdge(C.gold, 0.35); showHint(self) end)
edit:SetScript("OnTextChanged", function(self) if G.active then G.active.draft = self:GetText() end; showHint(self) end)
local sendButton = textButton(pane, "Send", 64, 32, submit)
sendButton:SetPoint("BOTTOMRIGHT", 0, 0)

-- Shift-click an item, a quest, a spell: into this line while it has the keyboard.
hooksecurefunc("ChatEdit_InsertLink", function(link)
    if link and edit.focused then edit:Insert(link) end
end)

-- Messages
local scroll = CreateFrame("ScrollFrame", nil, pane)
scroll:SetPoint("BOTTOMRIGHT", -8, 42)
scroll:EnableMouseWheel(true)
local page = CreateFrame("Frame", nil, scroll)
page:SetWidth(100); page:SetHeight(10)
scroll:SetScrollChild(page)
local track = pane:CreateTexture(nil, "ARTWORK")
track:SetTexture(C.gold[1], C.gold[2], C.gold[3], 0.55); track:SetWidth(3)

local newest = textButton(pane, "Newest", 76, 24, function() stick = true; dirty = true end)
newest:SetPoint("BOTTOM", scroll, "BOTTOM", 0, 6); newest:SetFrameLevel(scroll:GetFrameLevel() + 8)
newest:Hide()

local bubbles, dividers, cards = {}, {}, {}

local function linkButton(b, i)
    local l = b.links[i]
    if l then return l end
    l = CreateFrame("Button", nil, b)
    l:SetWidth(24); l:SetHeight(24)
    l.icon = l:CreateTexture(nil, "ARTWORK"); l.icon:SetAllPoints()
    l:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    l:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.link); GameTooltip:Show()
    end)
    l:SetScript("OnLeave", function() GameTooltip:Hide() end)
    l:SetScript("OnClick", function(self, which) SetItemRef(self.link, self.full, which) end)
    b.links[i] = l
    return l
end

local function bubble(i)
    if bubbles[i] then return bubbles[i] end
    local b = CreateFrame("Frame", nil, page)
    b.paint = box(b, "bubble", 9, 0.375)
    b.text = text(b, 14, C.text)
    b.text:SetPoint("TOPLEFT", 11, -7)
    b.who = text(page, 13, C.pale)
    b.who:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 4, 2)
    b.when = text(page, 11, C.dim)
    b.links = {}
    bubbles[i] = b
    return b
end

local function dividerLine(i)
    if not dividers[i] then
        dividers[i] = text(page, 12, C.dim)
        dividers[i]:SetJustifyH("CENTER")
    end
    return dividers[i]
end

local function card(i)
    if cards[i] then return cards[i] end
    local c = CreateFrame("Frame", nil, page)
    c:SetHeight(50); c:EnableMouse(true)
    box(c, "bubble", 9, 0.375)(C.theirs)
    box(c, "line", 9, 0.375, "BORDER")(C.gold, 0.6)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetWidth(34); c.icon:SetHeight(34); c.icon:SetPoint("LEFT", 9, 0)
    c.take = textButton(c, "Take", 58, 28, function()
        c.take.asked = c.id
        SendAddonMessage(G.PREFIX, "B\t" .. c.id, "WHISPER", UnitName("player"))
    end)
    c.take:SetPoint("RIGHT", -9, 0)
    c.name = text(c, 14, C.text)
    c.name:SetPoint("TOPLEFT", 52, -9); c.name:SetPoint("RIGHT", c.take, "LEFT", -6, 0); c.name:SetHeight(16)
    c.line = text(c, 12, C.dim)
    c.line:SetPoint("TOPLEFT", 52, -27)
    c:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink("item:" .. self.entry); GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cards[i] = c
    return c
end

local function dayName(t)
    local d = date("%Y%j", t)
    if d == date("%Y%j") then return "Today" end
    if d == date("%Y%j", time() - 86400) then return "Yesterday" end
    return date("%d %B", t)
end

local function height(fs) return fs.GetStringHeight and fs:GetStringHeight() or fs:GetHeight() end

local pageHeight, position = 10, 0

local function place(at)
    local room = scroll:GetHeight()
    local max = math.max(0, pageHeight - room)
    position = math.max(0, math.min(at, max))
    scroll:SetVerticalScroll(position)
    if max > 0 then
        local h = math.max(24, room * room / pageHeight)
        track:ClearAllPoints()
        track:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 8, -(room - h) * position / max)
        track:SetHeight(h); track:Show()
    else
        track:Hide()
    end
    stick = position >= max - 4
    if stick then newest:Hide() else newest:Show() end
end

local function draw()
    local t = G.active
    if not t or not win:IsShown() then return end
    local size = store().size or 15
    local width = scroll:GetWidth()
    if width < 50 then return end
    page:SetWidth(width)
    local most = math.floor(width * 0.8) - 22
    local mine = store().mine
    mine[UnitName("player")] = true

    local nb, nd, y = 0, 0, 6
    local function line(s, color)
        nd = nd + 1
        local d = dividerLine(nd)
        color = color or C.dim
        d:SetFont(FONT, math.max(12, size - 2)); d:SetTextColor(color[1], color[2], color[3])
        d:ClearAllPoints(); d:SetPoint("TOP", page, "TOP", 0, -y); d:SetWidth(width - 20)
        d:SetText(s); d:Show()
        y = y + height(d) + 9
    end

    local items = t.items
    local first = math.max(1, #items - shownLines + 1)
    local prev, playing
    for i = first, #items do
        local item = items[i]
        local day = not prev or date("%Y%j", prev.t) ~= date("%Y%j", item.t)
        if day then y = y + 4; line(dayName(item.t)) end
        -- one conversation for all your characters: say when it changes
        if t.kind ~= "guild" and item.as then
            if playing and item.as ~= playing then line("as " .. item.as); day = true end
            playing = item.as
        end
        if item.sys then
            line(item.text)
        else
            local own = mine[item.who]
            local follows = prev and not day and not prev.sys and prev.who == item.who and item.t - prev.t < 300
            local nextOne = items[i + 1]
            local ends = not nextOne or nextOne.sys or nextOne.who ~= item.who or nextOne.t - item.t >= 300
                or date("%Y%j", nextOne.t) ~= date("%Y%j", item.t)
            nb = nb + 1
            local b = bubble(nb)
            if not follows and prev and not day then y = y + 5 end
            -- in the guild, a name above; your own only when it is another character
            if t.kind == "guild" and not follows and (not own or item.who ~= UnitName("player")) then
                b.who:SetFont(FONT, math.max(12, size - 1))
                b.who:SetText(item.who); b.who:SetTextColor(classColor(item.who))
                b.who:ClearAllPoints()
                if own then b.who:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", -4, 2) else b.who:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 4, 2) end
                b.who:Show()
                y = y + size + 3
            else
                b.who:Hide()
            end
            b.text:SetFont(FONT, size); b.text:SetSpacing(2)
            b.text:SetWidth(0)
            b.text:SetText(item.text)
            local w = b.text:GetStringWidth()
            if w > most then w = most end
            w = math.ceil(w) + 1
            b.text:SetWidth(w)
            local h = height(b.text) + 14

            local n = 0
            for full, link in string.gmatch(item.text, "(|c%x+|H(item:[^|]+)|h.-|h|r)") do
                if n < 6 then
                    n = n + 1
                    local l = linkButton(b, n)
                    l.link, l.full = link, full
                    l.icon:SetTexture(GetItemIcon(tonumber(string.match(link, "^item:(%d+)"))) or "Interface\\Icons\\INV_Misc_QuestionMark")
                    l:ClearAllPoints(); l:SetPoint("BOTTOMLEFT", 11 + (n - 1) * 29, 8)
                    l:Show()
                end
            end
            for k = n + 1, #b.links do b.links[k]:Hide() end
            if n > 0 then h = h + 29; w = math.max(w, n * 29 - 5) end

            b:SetWidth(w + 22); b:SetHeight(h)
            b:ClearAllPoints()
            b.when:ClearAllPoints()
            if own then
                b:SetPoint("TOPRIGHT", page, "TOPRIGHT", -2, -y)
                b.when:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", -6, 3)
            else
                b:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
                b.when:SetPoint("BOTTOMLEFT", b, "BOTTOMRIGHT", 6, 3)
            end
            b.paint(own and C.mine or C.theirs, item.fail and 0.45 or 1)
            if ends then b.when:SetText(date("%H:%M", item.t)); b.when:Show() else b.when:Hide() end
            b:Show()
            y = y + h + 4
            if item.fail then line("Not delivered - " .. (t.kind == "claude" and CLAUDE or threadName(t)) .. " is not online", C.red) end
            if item.wait then line("Waiting - " .. threadName(t) .. " sees it at the next login") end
        end
        prev = item
    end
    for k = nb + 1, #bubbles do bubbles[k]:Hide(); bubbles[k].who:Hide(); bubbles[k].when:Hide() end

    if #items == 0 then
        y = y + 20
        line(t.kind == "claude" and "Ask Claude about anything in the game: where to go, what to do next, what to wear."
            or t.kind == "guild" and "What the guild writes shows here."
            or ("Nothing written with " .. threadName(t) .. " yet."))
    end

    -- Items waiting, and "reading", under the last message
    local nc = 0
    if t.kind == "claude" then
        for i, p in ipairs(G.parcels) do
            nc = i
            local c = card(i)
            c.id, c.entry = p.id, p.entry
            local name, _, quality = GetItemInfo(p.entry)
            c.icon:SetTexture(GetItemIcon(p.entry) or "Interface\\Icons\\INV_Misc_QuestionMark")
            c.name:SetText(name or "An item from Claude")
            local q = ITEM_QUALITY_COLORS[quality or 1]
            if q then c.name:SetTextColor(q.r, q.g, q.b) end
            c.line:SetText(p.count > 1 and (p.count .. " pieces, waiting for you") or "Waiting for you")
            c:ClearAllPoints(); c:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y - 3)
            c:SetWidth(math.min(width, 300)); c:Show()
            y = y + 57
            if not name then G.askAgain = GetTime() + 1 end     -- the item's name is on its way
        end
        if reading then
            nd = nd + 1
            local d = dividerLine(nd)
            d:SetFont(FONT, size); d:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
            d:ClearAllPoints(); d:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -y - 4); d:SetWidth(0)
            d:SetText("Claude is reading..."); d:Show()
            y = y + size + 12
        end
    end
    for k = nc + 1, #cards do cards[k]:Hide() end
    for k = nd + 1, #dividers do dividers[k]:Hide() end

    local grew = y - pageHeight
    pageHeight = y + 2
    page:SetHeight(pageHeight)
    scroll:UpdateScrollChildRect()
    if stick then place(pageHeight) elseif G.keepBottom then place(position + grew) else place(position) end
    G.keepBottom = nil
end

scroll:SetScript("OnMouseWheel", function(_, d)
    place(position - d * 60)
    if d > 0 and position == 0 and G.active and shownLines < #G.active.items then
        shownLines = shownLines + PAGE
        G.keepBottom = true
        draw()
    elseif d > 0 and position == 0 and G.active then
        olderGuild(G.active)
    end
end)

G.refresh = function()
    local t = G.active
    if not win:IsShown() or not t then return end
    local update = t.kind == "claude" and G.updateText()
    if update then
        status:SetText(update); status:SetTextColor(1, 0.55, 0.3)
    else
        status:SetTextColor(unpack(C.dim))
        if t.kind == "guild" then
            local n = 0
            for _ in pairs(online) do n = n + 1 end
            status:SetText((t.guild ~= "?" and t.guild or "") .. (n > 0 and (", " .. n .. " online") or ""))
        elseif t.kind == "claude" then
            status:SetText("Questions, directions and help")
        else
            local on = isOnline(t)
            local others = {}
            for _, n in ipairs(t.names) do if n ~= threadName(t) and #others < 4 then table.insert(others, n) end end
            status:SetText((on and "Online" or "Not online") .. (#others > 0 and (", also " .. table.concat(others, ", ")) or ""))
        end
    end
    local guide = t.kind == "claude" and G.guiding()
    if guide then
        barName:SetText(G.state.label ~= "" and G.state.label or "Showing the way")
        barLine:SetText(G.guideDetail())
        bar:Show()
    else
        bar:Hide()
    end
    if G.barShown ~= (guide and true or false) then
        G.barShown = guide and true or false
        scroll:SetPoint("TOPLEFT", 0, guide and -66 or -20)
        dirty = true
    end
    hint:SetText("Write to " .. (t.kind == "guild" and "the guild" or threadName(t)))
end

select = function(t)
    if not t then return end
    G.active = t
    t.unread = 0
    shownLines, stick = PAGE, true
    edit:SetText(t.draft or "")
    G.refresh(); refreshList()
    dirty = true
end

-- The clock: draws once a frame at most, however many lines came.
local ticker, roster, wide = CreateFrame("Frame"), 0, 0
local comeBack
ticker:SetScript("OnUpdate", function(_, passed)
    comeBack()
    if reading and GetTime() - reading > 300 then reading = nil; dirty = true end
    if G.askAgain and GetTime() > G.askAgain then G.askAgain = nil; dirty = true end
    if win:IsShown() then
        roster = roster - passed
        if roster <= 0 then roster = 12; if IsInGuild() then GuildRoster() end end
        local w = scroll:GetWidth() * 10000 + scroll:GetHeight()
        if w ~= wide then wide = w; dirty = true end
    end
    if dirty then
        dirty = false
        refreshList(); draw()
    end
end)

win:SetScript("OnShow", function()
    store().open = true
    roster = 0
    readRoster()
    select(G.active or claudeThread())
end)
-- Escape closes it, through UISpecialFrames. But so do the full-screen map and
-- every loading screen, and those are not you closing it (mele's test): then it
-- comes back. ToggleGameMenu is what the Escape key runs.
local hiddenAt
win:SetScript("OnHide", function(self)
    edit:ClearFocus()
    if not self:IsShown() then hiddenAt = GetTime() end     -- else hidden with the whole interface
end)

local function closed() hiddenAt = nil; store().open = false end
hooksecurefunc("ToggleGameMenu", function() if hiddenAt == GetTime() then closed() end end)

comeBack = function()
    if hiddenAt and GetTime() > hiddenAt and not (WorldMapFrame and WorldMapFrame:IsShown()) then
        hiddenAt = nil
        win:Show()
    end
end

-- The line on the game's Key Bindings page (Bindings.xml). It has no key of
-- its own: G and the rest are taken, and nobody's keys are ours to change.
BINDING_HEADER_GUIDE = "Guide"
BINDING_NAME_GUIDE_TOGGLE = "Open or close Guide"

G.toggle = function()
    if win:IsShown() then win:Hide(); closed() else hiddenAt = nil; win:Show() end
end

G.parcelsChanged = function()
    -- one you took is gone from the list: that belongs in the conversation
    for _, c in ipairs(cards) do
        if c.take.asked then
            local still = false
            for _, p in ipairs(G.parcels) do if p.id == c.take.asked then still = true end end
            if not still then
                add(claudeThread(), { sys = true, text = "You took " .. (c.name:GetText() or "an item") }, true)
            end
            c.take.asked = nil
        end
    end
    dirty = true
end

-- Resizing, bottom right
local grip = CreateFrame("Button", nil, win)
grip:SetWidth(18); grip:SetHeight(18); grip:SetPoint("BOTTOMRIGHT", -4, 4)
grip:SetFrameLevel(win:GetFrameLevel() + 6)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:GetNormalTexture():SetVertexColor(1, 0.86, 0.5)
grip:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText("Drag to resize"); GameTooltip:Show() end)
grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
grip:SetScript("OnMouseUp", savePlace)

-- Settings (the gear) and what a right-click on a tab offers
local menu = CreateFrame("Frame", "GuideChatMenu", UIParent, "UIDropDownMenuTemplate")

StaticPopupDialogs["GUIDE_CLEAR_CHAT"] = {
    text = "Clear the conversation with %s? This cannot be undone.",
    button1 = YES, button2 = NO,
    OnAccept = function(self, t)
        if not t then return end
        wipe(t.items); t.unread = 0; t.cleared = time(); dirty = true
    end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

tabMenu = function(t, settings)
    local items = { { text = settings and "Chat window" or threadName(t), isTitle = true, notCheckable = true } }
    if settings then
        for _, s in ipairs(SIZES) do
            table.insert(items, { text = s[1] .. " text", checked = (store().size or 15) == s[2],
                func = function() store().size = s[2]; edit:SetFont(FONT, math.min(16, s[2])); dirty = true end })
        end
        table.insert(items, { text = "Claude also in the normal chat", checked = not store().quiet,
            func = function() store().quiet = not store().quiet end })
    end
    if t.kind ~= "guild" then       -- the guild's is everyone's, and the server's
        table.insert(items, { text = "Clear this conversation...", notCheckable = true, func = function()
            local d = StaticPopup_Show("GUIDE_CLEAR_CHAT", threadName(t))
            if d then d.data = t end
        end })
    end
    if t.kind == "person" and not settings then
        table.insert(items, { text = "Close this tab", notCheckable = true, func = function()
            t.hidden = true
            if G.active == t then select(claudeThread()) else refreshList() end
        end })
    end
    table.insert(items, { text = CANCEL, notCheckable = true, func = function() CloseDropDownMenus() end })
    EasyMenu(items, menu, "cursor", 0, 0, "MENU")
end

-- Everybody in the guild: unread first, then those online
peopleMenu = function()
    local people = {}
    for _, t in ipairs(store().threads) do
        if t.kind == "person" and (t.member or #t.items > 0) then table.insert(people, t) end
    end
    table.sort(people, function(a, b)
        local x, y = (a.unread or 0) > 0, (b.unread or 0) > 0       -- what waits to be read first
        if x ~= y then return x end
        x, y = isOnline(a), isOnline(b)
        if x ~= y then return x end
        return threadName(a) < threadName(b)
    end)
    local items = { { text = "Write to", isTitle = true, notCheckable = true } }
    for _, t in ipairs(people) do
        local name = threadName(t)
        if isOnline(t) then name = "|cff66e666" .. name .. "|r" end
        if (t.unread or 0) > 0 then name = name .. " (" .. t.unread .. ")" end
        table.insert(items, { text = name, notCheckable = true, func = function() t.hidden = nil; select(t); edit:SetFocus() end })
    end
    table.insert(items, { text = CANCEL, notCheckable = true, func = function() CloseDropDownMenus() end })
    EasyMenu(items, menu, "cursor", 0, 0, "MENU")
end

-- Claude's whispers can be kept out of the normal chat (a menu choice, off).
local function quietFilter(_, _, _, who)
    return (GuideDB and GuideDB.chat and GuideDB.chat.quiet and who == CLAUDE) and true or false
end
ChatFrame_AddMessageEventFilter("CHAT_MSG_WHISPER", quietFilter)
ChatFrame_AddMessageEventFilter("CHAT_MSG_WHISPER_INFORM", quietFilter)

-- Start ------------------------------------------------------------------------------

local events = CreateFrame("Frame")
for e in pairs(onEvent) do events:RegisterEvent(e) end
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        fresh = true
        askGuild(0)
        askWhispers()
        return
    end
    if event ~= "PLAYER_LOGIN" then onEvent[event](...); return end
    local s = store()
    s.mine[UnitName("player")] = true
    for _, t in ipairs(s.threads) do
        while #t.items > KEEP do table.remove(t.items, 1) end
    end
    -- what the old panel kept
    if not s.notesMoved then
        s.notesMoved = true
        for _, n in ipairs(db().notes) do add(claudeThread(), { who = CLAUDE, text = unsigned(n[2]), t = stampTime(n[1]), note = true }, true) end
    end
    local p = s.place
    if p then
        win:ClearAllPoints(); win:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        win:SetWidth(p[5]); win:SetHeight(p[6])
    end
    edit:SetFont(FONT, math.min(16, s.size or 15))
    G.active = claudeThread()
    if s.open then win:Show() end
    dirty = true
end)

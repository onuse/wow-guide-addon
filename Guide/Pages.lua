--[[
Guide's pages: the realm's dungeon guides, to read in the game.

Jonas, 2026-12-29: a version of the web site's guide pages "formatted to fit
somewhere in the Guide addon ... strip it of all the bling and flair", from
"the same central source". Nothing is written here: the server sends the text
(J), made from the same files as the web pages, and it is kept in
GuideDB.pages until the server has a newer version of it.

Where it is: beside the dungeon map (the "Dungeon guide" button under the map's
name), from the minimap button's menu, or /guide pages. With the panel open, a
click on a boss on the map also opens that boss's page.

And the card (Jonas, the same day: "a 'for dummies' section ... shorter and
fitting to have on screen"): "Keep on screen" on a boss's page leaves a small
see-through card with only the "In short" lines and the one for your class. It
shows in that dungeon only, and turns to a boss when you target it.

Your own class comes first in what each role does, quests are those your side
and class can take, and each says how far you are.

Wire format (prefix "Guide", tab-separated):
  to the server:   J ?                   which guides are there?
                   J <slug> <from>       the text of one, from this byte
  from the server: J l <slug> <map> <ver> <title>, J l alone = all named
                   J b <slug> <ver> <at> <text>    a piece, starting at byte <at>
                   J m <slug> <ver> <next>         more: ask from <next>
                   J e <slug> <ver> <length>       that was the end
The text: records joined by "^", fields by "~"; the kinds are listed at the
drawing functions below.
]]

local G = GuideCore
local U = G.ui
local C, text, height = U.C, U.text, U.height
local ME = UnitName("player")

local BACK = 600            -- seconds before the list of guides is asked for again
local WAIT = 6              -- seconds without an answer before saying so

local function store()
    local d = G.db()
    d.pages = d.pages or { list = {}, text = {} }
    return d.pages
end

local function send(msg) SendAddonMessage(G.PREFIX, "J\t" .. msg, "WHISPER", ME) end

-- What is being read --------------------------------------------------------

local win, dirty
local slug, key = nil, "before"     -- the guide and the page of it
local parsed = {}                   -- slug -> { ver, pages (in order), by key }
local offsets = {}                  -- slug .. key -> how far it was scrolled
local open = {}                     -- folds the reader has turned: id -> true (open) / false
local viaMap = false                -- opened from the map: closes with it

local function listed(s)
    for _, e in ipairs(store().list) do if e.slug == s then return e end end
end

local function forMap(map)
    for _, e in ipairs(store().list) do if e.map == map then return e end end
end

local function splitOn(s, sep)
    local t = {}
    for part in string.gmatch(s .. sep, "([^%" .. sep .. "]*)%" .. sep) do table.insert(t, part) end
    return t
end

local function guide(s)
    local kept = s and store().text[s]
    if not kept then return nil end
    local p = parsed[s]
    if p and p.ver == kept.ver then return p end
    p = { ver = kept.ver, pages = {}, by = {} }
    local page
    for _, rec in ipairs(splitOn(kept.body, "^")) do
        local f = splitOn(rec, "~")
        if f[1] == "P" then
            page = { key = f[2], title = f[3], recs = {}, x = tonumber(f[4]), y = tonumber(f[5]), z = tonumber(f[6]) }
            table.insert(p.pages, page)
            p.by[f[2]] = page
        elseif page then
            table.insert(page.recs, f)
        end
    end
    parsed[s] = p
    return p
end

-- Asking the server -----------------------------------------------------------

local askedList, askedAt            -- when the list was asked for; when anything was
local incoming                      -- the list arriving
local part                          -- the text arriving: { slug, ver, at, bits }

local function wantText()
    local e = slug and listed(slug)
    if not e then return end
    local kept = store().text[slug]
    if kept and kept.ver == e.ver then return end
    if part and part.slug == slug and askedAt and GetTime() - askedAt < WAIT then return end
    part = { slug = slug, at = 0, bits = {} }
    askedAt = GetTime()
    send(slug .. "\t0")
end

local function wantList()
    if askedList and GetTime() - askedList < (#store().list > 0 and BACK or 30) then return end
    askedList, askedAt = GetTime(), GetTime()
    incoming = {}
    send("?")
end

local function pick()
    if slug and listed(slug) then return end
    local e = forMap(G.mapNow and G.mapNow()) or listed(store().last) or store().list[1]
    slug, key = e and e.slug, "before"
end

G.handlers.J = function(f)
    local what, s, ver = f[2], f[3], f[4]
    if what == "l" then
        incoming = incoming or {}
        if s and s ~= "" then
            table.insert(incoming, { slug = s, map = tonumber(ver), ver = f[5], title = f[6] or s })
            return
        end
        local d = store()
        d.list, incoming, askedAt = incoming, nil, nil
        for old in pairs(d.text) do if not listed(old) then d.text[old] = nil end end
        if win:IsShown() then pick(); wantText() end
        if G.pagesChanged then G.pagesChanged() end
        dirty = true
        return
    end
    if not part or part.slug ~= s then return end
    askedAt = GetTime()
    if what == "b" then
        if tonumber(f[5]) == 0 then part.ver, part.at, part.bits = ver, 0, {} end
        if ver ~= part.ver or tonumber(f[5]) ~= part.at then return end
        table.insert(part.bits, f[6])
        part.at = part.at + #f[6]
    elseif ver ~= part.ver or tonumber(f[5]) ~= part.at then
        part = nil              -- it changed on the way, or a piece was lost: from the start
        wantText()
    elseif what == "m" then
        send(s .. "\t" .. part.at)
    elseif what == "e" then
        store().text[s] = { ver = ver, body = table.concat(part.bits) }
        local e = listed(s)
        if e then e.ver = ver end
        part, askedAt = nil, nil
        dirty = true
    end
end

-- Your quests -------------------------------------------------------------------

local inLog, doneQuests, askedDone = {}, {}, nil

local function readLog()
    wipe(inLog)
    for i = 1, GetNumQuestLogEntries() or 0 do
        local _, _, _, _, header, _, complete, _, id = GetQuestLogTitle(i)
        if id and not header then inLog[id] = complete == 1 and "ready" or "going" end
    end
end

local function askDone()
    if not QueryQuestsCompleted or (askedDone and GetTime() - askedDone < 60) then return end
    askedDone = GetTime()
    QueryQuestsCompleted()
end

local function questState(mains, every)
    local all, steps, done, going, ready = true, 0, 0, false, false
    for id in string.gmatch(mains, "%d+") do if not doneQuests[tonumber(id)] then all = false end end
    if all then return "|cff66dd66done|r" end
    for id in string.gmatch(every, "%d+") do
        id = tonumber(id)
        steps = steps + 1
        if doneQuests[id] then done = done + 1 end
        if inLog[id] == "ready" then ready = true elseif inLog[id] then going = true end
    end
    local t = ready and "|cffffd100ready to hand in|r" or going and "|cffffd100in your log|r" or nil
    if done > 0 then t = (t and t .. ", " or "") .. "|cff9e9ea6" .. done .. " of " .. steps .. " done|r" end
    return t
end

-- The window --------------------------------------------------------------------------

win = CreateFrame("Frame", "GuidePages", UIParent)
win:SetWidth(400); win:SetHeight(500)
win:SetPoint("LEFT", UIParent, "LEFT", 60, 20)
win:SetFrameStrata("MEDIUM"); win:SetToplevel(true)
win:SetMovable(true); win:SetClampedToScreen(true)
win:EnableMouse(true); win:RegisterForDrag("LeftButton")
win:Hide()
-- Escape closes it. Not in the list while it is on the map: opening the
-- full-screen map closes every window in it, and Escape closes the map anyway.
local function escapes(on)
    for i = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[i] == "GuidePages" then table.remove(UISpecialFrames, i) end
    end
    if on then tinsert(UISpecialFrames, "GuidePages") end
end
escapes(true)
U.box(win, "frame", 40, 0.3125)({ 1, 1, 1 })

-- Where it was dragged to, apart for the small map, the full-screen map and
-- no map: the left and top edge, counted from the screen's bottom left.
local onMap = false
local function mode()
    if not onMap then return "own" end
    return WORLDMAP_SETTINGS.size == WORLDMAP_WINDOWED_SIZE and "small" or "full"
end
local function startMoving() win:StartMoving() end
local function stopMoving()
    win:StopMovingOrSizing()
    local d = store()
    d.places = d.places or {}
    d.places[mode()] = { win:GetLeft(), win:GetTop() }
end
win:SetScript("OnDragStart", startMoving)
win:SetScript("OnDragStop", stopMoving)

local heading = CreateFrame("Button", nil, win)
heading:SetPoint("TOPLEFT", 20, -14); heading:SetPoint("TOPRIGHT", -44, -14); heading:SetHeight(20)
heading:RegisterForDrag("LeftButton")
heading:SetScript("OnDragStart", startMoving); heading:SetScript("OnDragStop", stopMoving)
heading.text = text(heading, 16, C.pale, STANDARD_TEXT_FONT)
heading.text:SetPoint("LEFT", 0, 0); heading.text:SetPoint("RIGHT", 0, 0)
local close = U.glyph(win, "close", CLOSE, function() win:Hide() end)
close:SetPoint("TOPRIGHT", -16, -14)

local TABS = { { "before", "Before you go" }, { "quests", "Quests" }, { "bosses", "Bosses" } }
local tabButtons = {}
local show
for i, t in ipairs(TABS) do
    local b = CreateFrame("Button", nil, win)
    b:SetHeight(22)
    b.text = text(b, 14, C.dim, STANDARD_TEXT_FONT)
    b.text:SetPoint("CENTER", 0, 0); b.text:SetText(t[2])
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetTexture(C.gold[1], C.gold[2], C.gold[3], 0.9); b.line:SetHeight(2)
    b.line:SetPoint("BOTTOMLEFT", 4, -1); b.line:SetPoint("BOTTOMRIGHT", -4, -1)
    b:SetWidth(b.text:GetStringWidth() + 20)
    if i == 1 then b:SetPoint("TOPLEFT", 12, -38) else b:SetPoint("LEFT", tabButtons[i - 1], "RIGHT", 2, 0) end
    b:SetScript("OnClick", function() show(slug, t[1]) end)
    tabButtons[i] = b
end
local rule = win:CreateTexture(nil, "BORDER")
rule:SetTexture(C.gold[1], C.gold[2], C.gold[3], 0.35); rule:SetHeight(1)
rule:SetPoint("TOPLEFT", 14, -61); rule:SetPoint("TOPRIGHT", -14, -61)

-- On a boss's page: the one before, the one after, and the way there.
local before = U.textButton(win, "<", 30, 22, function() show(slug, win.prevKey) end)
local after = U.textButton(win, ">", 30, 22, function() show(slug, win.nextKey) end)
local way = U.textButton(win, "Show the way", 116, 22, function() if win.boss then G.guideToBoss(win.boss) end end)
local pin = U.textButton(win, "Keep on screen", 124, 22, function() G.card(slug, key) end)
before:SetPoint("BOTTOMLEFT", 16, 14); after:SetPoint("LEFT", before, "RIGHT", 6, 0)
way:SetPoint("BOTTOMRIGHT", -16, 14); pin:SetPoint("RIGHT", way, "LEFT", -6, 0)

local scroll = CreateFrame("ScrollFrame", nil, win)
scroll:SetPoint("TOPLEFT", 18, -68); scroll:SetPoint("BOTTOMRIGHT", -20, 16)
scroll:EnableMouseWheel(true)
local page = CreateFrame("Frame", nil, scroll)
page:SetWidth(100); page:SetHeight(10)
scroll:SetScrollChild(page)
local track = win:CreateTexture(nil, "ARTWORK")
track:SetTexture(C.gold[1], C.gold[2], C.gold[3], 0.55); track:SetWidth(3)

local function where() return (slug or "") .. key end

local function scrollTo(y)
    local view, whole = scroll:GetHeight(), page:GetHeight()
    y = math.max(0, math.min(y, whole - view))
    scroll:SetVerticalScroll(y)
    offsets[where()] = y
    if whole <= view + 1 then track:Hide(); return end
    local h = math.max(24, view * view / whole)
    track:SetHeight(h)
    track:ClearAllPoints()
    track:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 9, -(view - h) * y / (whole - view))
    track:Show()
end
scroll:SetScript("OnMouseWheel", function(_, d) scrollTo((offsets[where()] or 0) - d * 60) end)

-- Drawing -----------------------------------------------------------------------------------
-- One row for each record. A row is a button with room for an icon, a mark
-- (bullet, number, arrow) and a wrapped text; what it does is set when drawn.

local rows, used, y = {}, 0, 0

local function hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end
local PALE, DIM = hex(C.pale), hex(C.dim)

-- {Somebody} and [Something], as the plan files mark them
local function marks(s)
    s = string.gsub(s or "", "{(.-)}", "|cffffd100%1|r")
    return (string.gsub(s, "%[(.-)%]", "|cffffffff[%1]|r"))
end

local function classNames(list)
    local out = {}
    for c in string.gmatch(list or "", "[A-Z]+") do
        local col = RAID_CLASS_COLORS[c]
        local name = (LOCALIZED_CLASS_NAMES_MALE or {})[c] or c
        table.insert(out, col and hex({ col.r, col.g, col.b }) .. name .. "|r" or name)
    end
    return table.concat(out, ", ")
end

local function row()
    used = used + 1
    local b = rows[used]
    if not b then
        b = CreateFrame("Button", nil, page)
        b.glow = b:CreateTexture(nil, "BACKGROUND")
        b.glow:SetAllPoints(); b.glow:SetTexture(1, 0.86, 0.5, 0.08); b.glow:Hide()
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetWidth(18); b.icon:SetHeight(18); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:SetPoint("TOPLEFT", 6, -1)
        b.mark = text(b, 14, C.gold)
        b.body = text(b, 14, C.text)
        b.body:SetJustifyV("TOP")
        b:SetScript("OnEnter", function(self)
            if self.click then self.glow:Show() end
            if self.item then
                local tt = G.tooltip()
                tt:SetOwner(self, "ANCHOR_RIGHT")
                tt:SetHyperlink("item:" .. self.item)
                tt:Show()
            end
        end)
        b:SetScript("OnLeave", function(self) self.glow:Hide(); if self.item then G.tooltip():Hide() end end)
        b:SetScript("OnClick", function(self) if self.click then self.click() end end)
        rows[used] = b
    end
    b.click, b.item = nil, nil
    b.glow:Hide(); b.icon:Hide(); b.mark:SetText("")
    b.mark:ClearAllPoints()
    return b
end

-- Lay a row out: text at `indent`, `gap` above it.
local function put(b, s, indent, gap, size, color)
    y = y + gap
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
    b:SetWidth(page:GetWidth())
    b.body:SetFont(U.FONT, size); b.mark:SetFont(U.FONT, size)
    b.body:SetTextColor(color[1], color[2], color[3])
    b.body:ClearAllPoints()
    b.body:SetPoint("TOPLEFT", b, "TOPLEFT", indent, -1)
    b.body:SetWidth(page:GetWidth() - indent - 2)
    b.body:SetText(s)
    b.mark:SetPoint("TOPRIGHT", b, "TOPLEFT", indent - 5, -1)
    local h = math.max(height(b.body), b.icon:IsShown() and 18 or 0) + 3
    b:SetHeight(h)
    if b.click or b.item then b:EnableMouse(true) else b:EnableMouse(false) end
    b:Show()
    y = y + h
    return b
end

local draw = {}
local size = 15

local function fold(id, starts, s, indent, gap, sz, color)
    local on = open[id]
    if on == nil then on = starts end
    local b = row()
    b.mark:SetText(on and "-" or "+")
    b.click = function() open[id] = not on; dirty = true end
    put(b, s, indent, gap, sz, color)
    return on
end

draw.T = function(f, inset) put(row(), marks(f[2]), inset + 2, 3, size, C.text) end
draw.U = function(f, inset)
    local b = row(); b.mark:SetText("-")
    put(b, marks(f[2]), inset + 14, 3, size, C.text)
end
draw.N = function(f, inset)
    put(row(), PALE .. marks(f[2]) .. ((f[3] or "") ~= "" and ".|r " .. marks(f[3]) or "|r"), inset + 2, 5, size, C.text)
end
local function roleColor(class)
    local c = RAID_CLASS_COLORS[class]
    return c and { c.r, c.g, c.b } or C.pale
end
draw.C = function(f, inset) put(row(), f[2], inset + 2, 8, size, roleColor(f[3])) end
draw.I = function(f, inset)
    local b = row()
    b.item = f[2]
    b.icon:SetTexture(GetItemIcon(tonumber(f[2])) or "Interface\\Icons\\INV_Misc_QuestionMark")
    b.icon:SetPoint("TOPLEFT", inset + 4, -1); b.icon:Show()
    b.click = function()
        local _, link = GetItemInfo(tonumber(f[2]))
        if link and HandleModifiedItemClick then HandleModifiedItemClick(link) end
    end
    local q = ITEM_QUALITY_COLORS[tonumber(f[3])]
    local s = (q and hex({ q.r, q.g, q.b }) or "|cffffffff") .. f[4] .. "|r"
    if f[5] ~= "" then s = s .. "  " .. DIM .. f[5] .. "|r" end
    if (f[6] or "") ~= "" then s = s .. "\n" .. classNames(f[6]) end
    put(b, s, inset + 28, 4, size - 1, C.text)
end
draw.A = function(f)
    put(row(), f[2] .. (f[3] ~= "" and "  " .. DIM .. "levels " .. f[3] .. "|r" or ""), 2, 12, size + 1, C.gold)
end
draw.L = function(f)
    local b = row()
    b.mark:SetText(f[3])
    b.click = function() show(slug, "b" .. f[2]) end
    local boss = G.mapBoss and G.mapBoss(f[4])
    local s = (boss and boss.dead and DIM .. f[4] .. "|r" or PALE .. f[4] .. "|r") .. "  " .. DIM .. f[5]
        .. (f[6] ~= "" and ", " .. f[6] or "") .. (boss and boss.dead and ", defeated" or "") .. "|r"
    put(b, s, 26, 3, size, C.text)
end

-- What each role does: your own class first, whatever the order in the text.
local function mineFirst(recs)
    local _, class = UnitClass("player")
    local out, at, i = {}, nil, 1
    while i <= #recs do
        local r = recs[i]
        if r[1] == "C" then
            local block = { r }
            while recs[i + 1] and recs[i + 1][1] == "U" do i = i + 1; table.insert(block, recs[i]) end
            at = at or #out + 1
            if r[3] == class then
                for k, b in ipairs(block) do table.insert(out, at + k - 1, b) end
                at = at + #block
            else
                for _, b in ipairs(block) do table.insert(out, b) end
            end
        else
            table.insert(out, r)
        end
        i = i + 1
    end
    return out
end

local function drawQuests(recs)
    local side = string.lower(UnitFactionGroup("player") or "")
    local _, class = UnitClass("player")
    local mine, shown, n = false, false, 0
    for _, f in ipairs(recs) do
        if f[1] == "Q" then
            mine = (f[6] == "both" or f[6] == side) and (f[7] == "" or string.find("," .. f[7] .. ",", "," .. class .. ",", 1, true))
            if mine then
                n = n + 1
                local state = questState(f[2], f[3])
                shown = fold(f[2], false, PALE .. f[4] .. "|r  " .. DIM .. "level " .. f[5] .. "|r"
                    .. (state and "\n" .. state or ""), 18, 7, size, C.text)
            end
        elseif mine and shown then
            draw[f[1]](f, 16)
        end
    end
    if n == 0 then put(row(), "No quests here for your side and class.", 2, 6, size, C.dim) end
end

-- The lines for your class, in a boss's "In short" (one for each role it has).
local function yourLines(recs)
    local _, class = UnitClass("player")
    local out = {}
    for _, f in ipairs(recs) do
        if f[1] == "C" and f[3] == class and (f[4] or "") ~= "" then table.insert(out, { f[2], f[4], roleColor(class) }) end
    end
    return out
end

-- Sections (H), points folded inside them (F), and what is in both.
local function drawSections(p)
    local recs = mineFirst(p.recs)
    local shown, inner, inShort = true, true, false
    local function yours()
        if not inShort then return end
        inShort = false
        for _, l in ipairs(yourLines(recs)) do put(row(), hex(l[3]) .. l[1] .. ":|r " .. marks(l[2]), 16, 5, size, C.text) end
    end
    for _, f in ipairs(recs) do
        if f[1] == "H" then
            yours()
            inner, inShort = true, f[2] == "In short"
            if inShort then
                shown = true
                put(row(), f[2], 2, 10, size + 1, C.gold)
            else
                shown = fold(p.key .. "/" .. f[2], f[3] == "1", f[2], 16, 9, size + 1, C.gold)
            end
        elseif f[1] == "F" then
            if shown then inner = fold(p.key .. "/F/" .. f[2], false, PALE .. f[2] .. "|r", 30, 4, size, C.text) end
        elseif shown and inner and draw[f[1]] then
            draw[f[1]](f, 14)
        end
    end
    yours()
end

local function drawGuides()
    for _, e in ipairs(store().list) do
        local b = row()
        b.click = function() show(e.slug, "before") end
        put(b, PALE .. e.title .. "|r", 8, 6, size, C.text)
    end
end

local function render()
    size = (G.db().chat or {}).size or 15
    page:SetWidth(math.max(120, scroll:GetWidth()))
    used, y = 0, 0
    local g, e = guide(slug), slug and listed(slug)
    local many = #store().list > 1
    heading.text:SetText(key == "guides" and "Dungeon guides" or (many and "< " or "") .. (e and e.title or "Dungeon guides"))
    local boss = string.sub(key, 1, 1) == "b" and tonumber(string.sub(key, 2)) and key
    for i, t in ipairs(TABS) do
        local b = tabButtons[i]
        local on = t[1] == key or (boss and t[1] == "bosses")
        b.text:SetTextColor(unpack(on and C.pale or C.dim))
        if on then b.line:Show() else b.line:Hide() end
        if g and g.by[t[1]] and key ~= "guides" then b:Show() else b:Hide() end
    end
    local p = g and (g.by[key] or g.by.before)
    win.boss, win.prevKey, win.nextKey = nil, nil, nil
    if key == "guides" then
        drawGuides()
    elseif not p then
        local late = askedAt and GetTime() - askedAt > WAIT
        local none = askedList and not askedAt and #store().list == 0
        put(row(), none and "There are no guides here yet." or late and "The realm did not answer. Try again in a little while."
            or "Fetching the guide...", 2, 6, size, C.dim)
    elseif key == "quests" then
        drawQuests(p.recs)
    else
        if boss then
            put(row(), p.title, 2, 2, size + 3, C.pale)
            for i, q in ipairs(g.pages) do
                if q == p then
                    local function isBoss(r) return r and string.find(r.key, "^b%d") and r.key end
                    win.prevKey, win.nextKey = isBoss(g.pages[i - 1]), isBoss(g.pages[i + 1])
                end
            end
            if p.x and G.mapNow and e and G.mapNow() == e.map then
                win.boss = { name = string.gsub(p.title, "^%d+%. ", ""), x = p.x, y = p.y, z = p.z }
            end
        end
        if key == "bosses" then
            for _, f in ipairs(p.recs) do if draw[f[1]] then draw[f[1]](f, 0) end end
        else
            drawSections(p)
        end
    end
    for i = used + 1, #rows do rows[i]:Hide() end
    if boss and p then
        scroll:SetPoint("BOTTOMRIGHT", -20, 42)
        before:Show(); after:Show()
        before:SetAlpha(win.prevKey and 1 or 0.35); after:SetAlpha(win.nextKey and 1 or 0.35)
        if win.prevKey then before:Enable() else before:Disable() end
        if win.nextKey then after:Enable() else after:Disable() end
        if win.boss then way:Show() else way:Hide() end
        pin:ClearAllPoints()
        if win.boss then pin:SetPoint("RIGHT", way, "LEFT", -6, 0) else pin:SetPoint("BOTTOMRIGHT", -16, 14) end
        pin:Show()
    else
        scroll:SetPoint("BOTTOMRIGHT", -20, 16)
        before:Hide(); after:Hide(); way:Hide(); pin:Hide()
    end
    page:SetHeight(y + 10)
    scrollTo(offsets[where()] or 0)
end

show = function(s, k)
    if not s or not k then return end
    slug, key = s, k
    store().last = s
    dirty = true
    wantText()
end
heading:SetScript("OnClick", function() if #store().list > 1 then show(slug or "", "guides") end end)

-- On the map or on its own ------------------------------------------------------------
-- The full-screen map hides the whole interface, so while a dungeon map is up
-- the panel belongs to the map: beside it when there is room, else over its
-- right edge.

local overlay = GuideDungeonOverlay
local button

-- In screen pixels throughout: the map, its picture and the panel each have a
-- scale of their own.
local function place()
    local s = win:GetEffectiveScale()
    local where = mode()
    local tall = 500
    local own = store().places and store().places[where]
    local left, top
    if onMap then
        local os, ms = overlay:GetEffectiveScale(), WorldMapFrame:GetEffectiveScale()
        local screen = GetScreenWidth() * UIParent:GetEffectiveScale()
        top = overlay:GetTop() * os - 6
        if where == "full" then
            -- the right edge of the screen: beside the map on a wide one,
            -- and above the floor picker
            left = screen - (win:GetWidth() + 6) * s
            tall = (top - ((G.stackTop() or overlay:GetBottom() * os) + 8)) / s
        else
            local right = WorldMapFrame:GetRight() * ms
            left = right + 4
            if left + win:GetWidth() * s > screen then left = math.max(0, WorldMapFrame:GetLeft() * ms - win:GetWidth() * s - 4) end
            tall = (top - 110) / s                  -- down to the action bars
        end
        tall = math.max(300, math.min(620, tall))
        left, top = left / s, top / s
    end
    if own then left, top = own[1], own[2] end
    win:SetHeight(tall)
    win:ClearAllPoints()
    if left then win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    else win:SetPoint("LEFT", UIParent, "LEFT", 60, 20) end
end

local placed                -- what it was last placed for
local function attach()
    if onMap or not overlay or not overlay:IsShown() then return end
    onMap, placed = true, nil
    escapes(false)
    win:SetParent(WorldMapFrame)
    win:SetFrameStrata("FULLSCREEN_DIALOG")
end

local function detach()
    if not onMap then return end
    onMap = false
    escapes(true)
    if viaMap then win:Hide(); viaMap = false end
    win:SetParent(UIParent)
    win:SetFrameStrata("MEDIUM")
    place()
end

-- Every frame: the map changes size by closing and opening in one go, so what
-- counts is whether it is up once that is over.
local function follow()
    if overlay and overlay:IsShown() then attach() else detach() end
    if not onMap then return end
    local now = table.concat({ mode(), overlay:GetWidth(), overlay:GetEffectiveScale(), G.stackTop() or 0 }, ":")
    if now ~= placed then placed = now; place() end
end

G.togglePages = function(fromMap)
    if win:IsShown() then win:Hide(); return end
    viaMap = fromMap and true or false
    if fromMap then
        local e = forMap(G.mapNow())
        if e and e.slug ~= slug then slug, key = e.slug, "before" end
    end
    win:Show()
    follow()
end

win:SetScript("OnShow", function()
    readLog(); askDone()
    wantList(); pick(); wantText()
    dirty = true
    if button then button:SetText("Close guide") end
end)
win:SetScript("OnHide", function() if button then button:SetText("Dungeon guide") end end)

if overlay then
    button = CreateFrame("Button", nil, overlay, "UIPanelButtonTemplate")
    button:SetWidth(120); button:SetHeight(22)
    button:SetFrameLevel(overlay:GetFrameLevel() + 24)
    button:SetPoint("TOP", overlay, "TOP", 0, -30)
    button:SetText("Dungeon guide")
    button:SetScript("OnClick", function() G.togglePages(true) end)
    button:Hide()
    G.pagesChanged = function() if forMap(G.mapNow()) then button:Show() else button:Hide() end end
    overlay:HookScript("OnShow", function() wantList(); G.pagesChanged() end)
end

-- A boss clicked on the map: its page too, if the panel is up.
G.bossClicked = function(name)
    if not win:IsShown() then return end
    local g = guide(slug)
    if not g then return end
    for _, p in ipairs(g.pages) do
        if string.find(p.key, "^b%d") and string.find(p.title, name, 1, true) then show(slug, p.key); return end
    end
end

-- The card ---------------------------------------------------------------------------------
-- store().card = { slug, key, x, y (its left and top edge), off = closed }

local card = CreateFrame("Frame", "GuideCard", UIParent)
card:SetWidth(270); card:SetHeight(60)
card:SetFrameStrata("LOW"); card:SetClampedToScreen(true)
card:SetMovable(true); card:EnableMouse(true); card:RegisterForDrag("LeftButton")
card:Hide()
local back = card:CreateTexture(nil, "BACKGROUND")
back:SetAllPoints(); back:SetTexture(0.03, 0.035, 0.05, 0.62)
local edge = card:CreateTexture(nil, "BORDER")
edge:SetTexture(C.gold[1], C.gold[2], C.gold[3], 0.8); edge:SetWidth(2)
edge:SetPoint("TOPLEFT"); edge:SetPoint("BOTTOMLEFT")
card.title = text(card, 15, C.pale, STANDARD_TEXT_FONT)
card.title:SetPoint("TOPLEFT", 11, -8)
local lines = {}

local function turn(step)
    local d = store().card
    local g = d and guide(d.slug)
    if not g then return end
    for i, p in ipairs(g.pages) do
        if p.key == d.key then
            local q = g.pages[i + step]
            if q and string.find(q.key, "^b%d") then d.key = q.key; G.cardDraw() end
            return
        end
    end
end
local shut = U.glyph(card, "close", "Close the card", function() store().card.off = true; card:Hide() end)
shut:SetPoint("TOPRIGHT", -4, -5)
local onward = U.textButton(card, ">", 22, 18, function() turn(1) end)
local backward = U.textButton(card, "<", 22, 18, function() turn(-1) end)
onward:SetPoint("RIGHT", shut, "LEFT", -2, 0); backward:SetPoint("RIGHT", onward, "LEFT", -3, 0)
card.title:SetWidth(176)            -- a long name takes two lines
card:SetScript("OnDragStart", function(self) self:StartMoving() end)
card:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    store().card.x, store().card.y = self:GetLeft(), self:GetTop()
    G.cardWhere()       -- held by its top edge, so < and > stay under the mouse
end)
-- a click opens the whole page
card:SetScript("OnMouseUp", function(_, which)
    if which ~= "RightButton" then return end
    show(store().card.slug, store().card.key)
    win:Show()
end)

G.cardDraw = function()
    local d = store().card
    local e, g = d and listed(d.slug), d and guide(d.slug)
    local p = g and g.by[d.key]
    if not p or d.off or not e or not G.mapNow or G.mapNow() ~= e.map then card:Hide(); return end
    card.title:SetText(p.title)
    local at, n = math.max(32, height(card.title) + 16), 0
    local function line(s, color)
        n = n + 1
        local fs = lines[n]
        if not fs then fs = text(card, 14, C.text); lines[n] = fs end
        fs:SetFont(U.FONT, (G.db().chat or {}).size or 15)
        fs:SetTextColor(color[1], color[2], color[3])
        fs:SetWidth(250)
        fs:ClearAllPoints(); fs:SetPoint("TOPLEFT", 11, -at)
        fs:SetText(s); fs:Show()
        at = at + height(fs) + 4
    end
    local inShort = false
    for _, f in ipairs(p.recs) do
        if f[1] == "H" then inShort = f[2] == "In short" elseif inShort and f[1] == "U" then line(marks(f[2]), C.text) end
    end
    for _, l in ipairs(yourLines(p.recs)) do line(marks(l[2]), l[3]) end
    for i = n + 1, #lines do lines[i]:Hide() end
    card:SetHeight(at + 5)
    card:Show()
end

G.cardWhere = function()
    local d = store().card
    card:ClearAllPoints()
    if d and d.x then card:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", d.x, d.y)
    else card:SetPoint("TOPRIGHT", UIParent, "RIGHT", -40, 120) end
    G.cardDraw()
end

G.card = function(s, k)
    local d = store()
    d.card = d.card or {}
    d.card.slug, d.card.key, d.card.off = s, k, nil
    G.cardWhere()
end

-- Targeting a boss of the guide turns the card to it.
G.cardTarget = function(name)
    local d = store().card
    local g = name and d and not d.off and card:IsShown() and guide(d.slug)
    if not g then return end
    for _, p in ipairs(g.pages) do
        if string.find(p.key, "^b%d") and string.find(p.title, name, 1, true) then
            if p.key ~= d.key then d.key = p.key; G.cardDraw() end
            return
        end
    end
end

-- Which dungeon you are in comes from the server a moment after the loading screen.
local hereK = G.handlers.K
G.handlers.K = function(f) if hereK then hereK(f) end; if not f[4] then G.cardDraw() end end

local wide = 0
local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function()
    if not win:IsShown() then return end
    follow()
    if not win:IsShown() then return end
    if askedAt and win.late ~= askedAt and GetTime() - askedAt > WAIT then win.late = askedAt; dirty = true end
    if scroll:GetWidth() ~= wide then wide = scroll:GetWidth(); dirty = true end
    if dirty then dirty = false; render() end
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("QUEST_LOG_UPDATE")
ev:RegisterEvent("QUEST_QUERY_COMPLETE")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        place()
        G.cardWhere()
    elseif event == "PLAYER_TARGET_CHANGED" then
        G.cardTarget(UnitName("target"))
    elseif event == "QUEST_QUERY_COMPLETE" then
        wipe(doneQuests)
        GetQuestsCompleted(doneQuests)
        dirty = true
    elseif win:IsShown() then
        readLog()
        dirty = true
    end
end)

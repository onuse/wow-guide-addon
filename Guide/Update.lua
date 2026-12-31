--[[ A newer Guide: the "Reload now" card.

Our own client fetches a new Guide by itself and can put it in place while the
interface reloads (Jonas, 2026-12-31: "a nice Reload now button so whatever
flicker on screen shows up is expected"). When the client says the new version
is ready, a small card offers it; nothing ever reloads without the click.

The client's part, all absent in Wow.exe, where the chat line keeps telling
how to copy the folder by hand:
  RustClient_CheckAddonUpdates()          look again (rate-limited there)
  RustClient_AddonUpdate("Guide")         -> state, version
  RUSTCLIENT_ADDON_UPDATE name, state, version
states: ready, downloading, failed, pinned, edited, or nil

"Later" is enough for this login: the client puts the version in place at the
next Enter World anyway. In combat the card waits. ]]

local G = GuideCore
local U = {}
G.update = U

local later = false         -- put aside until the next login
local card

local function client() return type(RustClient_AddonUpdate) == "function" end

local function ready()
    if not client() then return nil end
    local state, version = RustClient_AddonUpdate("Guide")
    -- Clicked for this one already and still here: the swap did not work.
    -- It comes at the next start; the same button again would be a loop.
    if state == "ready" and version and G.older(G.VERSION, version) and G.db().reloadedFor ~= version then
        return version
    end
end

-- What to do about a newer version, for the chat line under the news.
function U.how()
    if not client() then return "Copy the new Guide folder into Interface\\AddOns, then /reload." end
    local state = RustClient_AddonUpdate("Guide")
    if state == "pinned" then return "You chose to keep this version in the add-on list." end
    if state == "edited" then return "Your copy has been changed by hand, so it is left alone." end
    if state == "failed" or G.db().reloadedFor then return "It is put in place the next time you start the game." end
    return "It is fetched by itself."
end

function U.look()
    if client() and type(RustClient_CheckAddonUpdates) == "function" then RustClient_CheckAddonUpdates() end
end

local function build()
    card = CreateFrame("Frame", "GuideUpdateCard", UIParent)
    card:SetWidth(330); card:SetHeight(112)
    card:SetPoint("TOP", UIParent, "TOP", 0, -150)
    card:SetFrameStrata("HIGH"); card:EnableMouse(true); card:SetClampedToScreen(true)
    G.box(card, "bubble", 9, 0.375)(G.colors.gold)
    local inner = CreateFrame("Frame", nil, card)
    inner:SetPoint("TOPLEFT", 2, -2); inner:SetPoint("BOTTOMRIGHT", -2, 2)
    G.box(inner, "bubble", 9, 0.375)(G.colors.bar)
    card.title = G.text(inner, 16, G.colors.pale)
    card.title:SetPoint("TOP", 0, -14)
    card.line = G.text(inner, 13, G.colors.text, STANDARD_TEXT_FONT)
    card.line:SetPoint("TOP", card.title, "BOTTOM", 0, -7)
    card.line:SetText("The screen goes dark for a moment.")
    card.now = G.textButton(inner, "Reload now", 130, 28, function()
        G.db().reloadedFor = card.version
        ReloadUI()
    end)
    card.now:SetPoint("BOTTOMRIGHT", inner, "BOTTOM", -5, 13)
    card.later = G.textButton(inner, "Later", 90, 28, function() later = true; card:Hide() end)
    card.later:SetPoint("BOTTOMLEFT", inner, "BOTTOM", 25, 13)
end

function U.refresh()
    local version = ready()
    if version and not later and not InCombatLockdown() then
        if not card then build() end
        card.version = version
        card.title:SetText("Guide " .. version .. " is ready")
        card:Show()
    elseif card then
        card:Hide()
    end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do events:RegisterEvent(e) end
if client() then events:RegisterEvent("RUSTCLIENT_ADDON_UPDATE") end
events:SetScript("OnEvent", function(_, event, name)
    if event == "RUSTCLIENT_ADDON_UPDATE" and name ~= "Guide" then return end
    if event == "PLAYER_REGEN_DISABLED" then        -- the lockdown starts just after this event
        if card then card:Hide() end
        return
    end
    local tried = G.db().reloadedFor
    if tried and not G.older(G.VERSION, tried) then G.db().reloadedFor = nil end   -- it arrived
    U.refresh()
end)

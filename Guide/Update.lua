--[[ A newer Guide: what to do about it, in one chat line.

Our own client fetches a new Guide by itself and can put it in place while the
interface reloads. When it says the new version is ready, Guide says so once:
"type /reload to update" (Jonas, 2026-12-31: a line rather than a button on the
screen). Nothing ever reloads by itself from here.

The client's part, all absent in Wow.exe, where the line keeps telling how to
copy the folder by hand:
  RustClient_CheckAddonUpdates()          look again (rate-limited there)
  RustClient_AddonUpdate("Guide")         -> state, version
  RUSTCLIENT_ADDON_UPDATE name, state, version
states: ready, downloading, failed, pinned, edited, or nil ]]

local G = GuideCore
local U = {}
G.update = U

local told                  -- the version the /reload line was said for

local function client() return type(RustClient_AddonUpdate) == "function" end

local function ready()
    if not client() then return nil end
    local state, version = RustClient_AddonUpdate("Guide")
    if state == "ready" and version and G.older(G.VERSION, version) then return version end
end

-- What to do about a newer version: follows the news in chat and in the window.
function U.how()
    if not client() then return "Copy the new Guide folder into Interface\\AddOns, then /reload." end
    local version = ready()
    if version then
        told = version
        return "Type /reload to update."
    end
    local state = RustClient_AddonUpdate("Guide")
    if state == "pinned" then return "You chose to keep this version in the add-on list." end
    if state == "edited" then return "Your copy has been changed by hand, so it is left alone." end
    if state == "failed" then return "It is put in place the next time you start the game." end
    return "It is fetched by itself."
end

function U.look()
    if client() and type(RustClient_CheckAddonUpdates) == "function" then RustClient_CheckAddonUpdates() end
end

-- Once a version, and after the fight rather than in it.
function U.tell()
    local version = ready()
    if not version or version == told or InCombatLockdown() then return end
    told = version
    G.say("|cffff8040version " .. version .. " is ready.|r Type /reload to update.")
    G.refresh()
end

if client() then
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("RUSTCLIENT_ADDON_UPDATE")
    events:SetScript("OnEvent", function(_, event, name)
        if event ~= "RUSTCLIENT_ADDON_UPDATE" or name == "Guide" then U.tell() end
    end)
end

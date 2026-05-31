-- =============================================================================
-- FlightTimer - Core.lua
-- Addon namespace, shared utilities, and central event dispatcher.
-- All other modules attach to the FlightTimer table.
-- =============================================================================

FlightTimer = FlightTimer or {}
FlightTimer.version = "1.0.0"
FlightTimer.debug   = false

-- Session stats — in-memory only, reset each login.
FlightTimer.Session = {
    flights = 0,      -- flights completed this session
    airtime = 0,      -- total seconds in the air this session
}

-- ---------------------------------------------------------------------------
-- Central event frame & dispatcher
-- Modules call FlightTimer:RegisterEvent(event, callback) instead of creating
-- their own frames, keeping resource usage minimal.
-- ---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame", "FlightTimerEventFrame", UIParent)
FlightTimer.eventFrame = eventFrame

local _handlers = {}   -- [event] = { callback, ... }

function FlightTimer:RegisterEvent(event, callback)
    eventFrame:RegisterEvent(event)
    _handlers[event] = _handlers[event] or {}
    table.insert(_handlers[event], callback)
end

eventFrame:SetScript("OnEvent", function(self, event, ...)
    local list = _handlers[event]
    if list then
        for i = 1, #list do
            list[i](...)
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Lightweight one-shot timer (C_Timer does not exist in WotLK 3.3.5a)
-- ---------------------------------------------------------------------------
function FlightTimer:After(delay, callback)
    local elapsed = 0
    local f = CreateFrame("Frame")
    f:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        if elapsed >= delay then
            self:SetScript("OnUpdate", nil)
            callback()
        end
    end)
end

-- ---------------------------------------------------------------------------
-- Output helpers
-- ---------------------------------------------------------------------------
function FlightTimer:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cFF33CCFFFlightTimer:|r " .. tostring(msg))
end

function FlightTimer:Debug(msg)
    if self.debug then
        DEFAULT_CHAT_FRAME:AddMessage("|cFFFFAA00[FT Debug]|r " .. tostring(msg))
    end
end

-- ---------------------------------------------------------------------------
-- Formatting helpers
-- ---------------------------------------------------------------------------

-- Seconds → "M:SS"
function FlightTimer:FormatTime(seconds)
    if not seconds then return "?:??" end
    seconds = math.max(0, math.floor(seconds))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- Copper → "Xg Xs Xc" with colour codes, omitting zero denominations
function FlightTimer:FormatMoney(copper)
    if not copper or copper <= 0 then return "Free" end
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "|cFFFFD700g|r" end
    if s > 0 then parts[#parts + 1] = s .. "|cFFC0C0C0s|r" end
    if c > 0 then parts[#parts + 1] = c .. "|cFFCD7F32c|r" end
    if #parts == 0 then return "Free" end
    return table.concat(parts, " ")
end

-- Trim leading/trailing whitespace from a string
function FlightTimer:Trim(s)
    return s and s:match("^%s*(.-)%s*$") or ""
end

-- ---------------------------------------------------------------------------
-- Three-stage initialisation
--
--  Stage 1 – ADDON_LOADED
--    SavedVariables are now guaranteed to be populated.
--    Safe to initialise the database and slash commands.
--    NOT safe to touch UI widgets that depend on other addons, or to query
--    game-world state (the player object may not be fully ready yet).
--
--  Stage 2 – PLAYER_LOGIN
--    Fires once per session after all addons have loaded and the character
--    is fully set up.  Safe to initialise everything that reads game state
--    (money, taxi frames, unit info).  Still fires before the world is
--    actually rendered, so avoid frame anchoring that needs world geometry.
--
--  Stage 3 – PLAYER_ENTERING_WORLD
--    Fires on first login AND on every UI reload / loading screen exit.
--    Used for anything that must re-run when the world becomes visible again
--    (e.g. re-checking in-flight state after a /reload mid-flight, restoring
--    UI positions that reference world-relative anchors).
--    We guard with a flag so expensive one-time work only runs once.
-- ---------------------------------------------------------------------------

local _initStage = 0   -- tracks highest completed stage; guards re-entry

FlightTimer:RegisterEvent("ADDON_LOADED", function(name)
    if name ~= "FlightTimer" then return end
    if _initStage >= 1 then return end
    _initStage = 1

    -- SavedVariables are live – init the DB and commands straight away.
    FlightTimer.DB:Initialize()
    FlightTimer.Commands:Initialize()

    FlightTimer:Debug("Stage 1 complete (ADDON_LOADED).")
end)

FlightTimer:RegisterEvent("PLAYER_LOGIN", function()
    if _initStage >= 2 then return end
    -- Guard: ADDON_LOADED should always precede PLAYER_LOGIN, but be safe.
    if _initStage < 1 then
        FlightTimer.DB:Initialize()
        FlightTimer.Commands:Initialize()
    end
    _initStage = 2

    FlightTimer.DB:OnLogin()   -- resets session spend counter

    -- Reset in-memory session stats.
    FlightTimer.Session.flights = 0
    FlightTimer.Session.airtime = 0

    -- Game state is available – init tracking hooks, UI and tooltip now.
    FlightTimer.Tracker:Initialize()
    FlightTimer.UI:Initialize()
    FlightTimer.Tooltip:Initialize()
    FlightTimer.RouteUI:Initialize()
    FlightTimer.MinimapButton:Initialize()
    FlightTimer.TaxiOverlay:Initialize()

    FlightTimer:Print("v" .. FlightTimer.version .. " loaded.  |cFFFFFF00/ft help|r for commands.")
    FlightTimer:Debug("Stage 2 complete (PLAYER_LOGIN).")
end)

FlightTimer:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    -- Stage 3 runs every time the world loads (login + reloads).
    -- Modules that need to re-check world state register their own
    -- PLAYER_ENTERING_WORLD handler via FlightTimer:RegisterEvent; this
    -- block just ensures the core is up in the unlikely case both earlier
    -- events were missed (e.g. heavily delayed addon load on some cores).
    if _initStage < 2 then
        FlightTimer:Debug("Stage 3 catch-up: running missed init stages.")
        if _initStage < 1 then
            FlightTimer.DB:Initialize()
            FlightTimer.Commands:Initialize()
        end
        FlightTimer.Tracker:Initialize()
        FlightTimer.UI:Initialize()
        FlightTimer.Tooltip:Initialize()
        _initStage = 2
        FlightTimer:Print("v" .. FlightTimer.version .. " loaded (late).  |cFFFFFF00/ft help|r for commands.")
    end

    FlightTimer:Debug("Stage 3 fired (PLAYER_ENTERING_WORLD).")
end)
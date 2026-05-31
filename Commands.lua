-- =============================================================================
-- FlightTimer - Commands.lua
-- Slash commands:  /ft  or  /flighttimer
--
-- /ft (no args)              – open / close the Route Browser window
-- /ft route <from>|<to>      – per-faction details for a specific route
-- /ft delete <from>|<to> [h/a] – delete route (optionally one faction only)
-- /ft reset                  – wipe all saved data
-- /ft status                 – current flight info
-- /ft debug                  – toggle verbose debug output
-- /ft help                   – print command list
-- =============================================================================

FlightTimer.Commands = {}
local CMD = FlightTimer.Commands

-- ---------------------------------------------------------------------------
-- Help text
-- ---------------------------------------------------------------------------

local HELP = {
    { cmd = "/ft",                         desc = "Open / close the Route Browser" },
    { cmd = "/ft demo",                    desc = "Toggle demo/config mode for the flight bar" },
    { cmd = "/ft stats",                   desc = "Print session stats to chat" },
    { cmd = "/ft route <from>|<to>",       desc = "Details for a route  (| as separator)" },
    { cmd = "/ft delete <from>|<to> [h/a]",desc = "Delete route (h=Horde, a=Alliance, blank=both)" },
    { cmd = "/ft reset",                   desc = "Wipe ALL saved route data" },
    { cmd = "/ft status",                  desc = "Show current flight state" },
    { cmd = "/ft debug",                   desc = "Toggle debug output" },
    { cmd = "/ft help",                    desc = "Show this message" },
}

-- ---------------------------------------------------------------------------
-- Colour constants
-- ---------------------------------------------------------------------------
local COL = {
    Horde    = "|cFFFF4444",
    Alliance = "|cFF4488FF",
    reset    = "|r",
    unknown  = "|cFFAAAAAA",
    gold     = "|cFFFFFF00",
    green    = "|cFF00FF00",
    sep      = "|cFF444444",
    header   = "|cFF33CCFF",
}

-- ---------------------------------------------------------------------------
-- Initialisation
-- ---------------------------------------------------------------------------

function CMD:Initialize()
    SLASH_FLIGHTTIMER1 = "/ft"
    SLASH_FLIGHTTIMER2 = "/flighttimer"
    SlashCmdList["FLIGHTTIMER"] = function(input)
        CMD:Dispatch(input)
    end
end

-- ---------------------------------------------------------------------------
-- Dispatcher
-- ---------------------------------------------------------------------------

function CMD:Dispatch(input)
    input = FlightTimer:Trim(input or "")
    local cmd, args = input:match("^(%S+)%s*(.*)$")
    cmd  = cmd  and cmd:lower() or ""
    args = args and FlightTimer:Trim(args) or ""

    if cmd == "" then
        FlightTimer.RouteUI:Toggle()
    elseif cmd == "help" then
        self:CmdHelp()
    elseif cmd == "demo" then
        FlightTimer.UI:ToggleDemo()
    elseif cmd == "stats" then
        self:CmdStats()
    elseif cmd == "route" then
        self:CmdRoute(args)
    elseif cmd == "delete" then
        self:CmdDelete(args)
    elseif cmd == "reset" then
        self:CmdReset()
    elseif cmd == "status" then
        self:CmdStatus()
    elseif cmd == "debug" then
        self:CmdDebug()
    else
        FlightTimer:Print("Unknown command '"
            .. COL.unknown .. cmd .. COL.reset
            .. "'. Type |cFFFFFF00/ft help|r.")
    end
end

-- ---------------------------------------------------------------------------
-- Shared formatting helpers
-- ---------------------------------------------------------------------------

local SEP = COL.sep .. string.rep("-", 52) .. COL.reset

local function printSep()   DEFAULT_CHAT_FRAME:AddMessage(SEP) end
local function printLine(s) DEFAULT_CHAT_FRAME:AddMessage(s)   end

local function header(text)
    printSep()
    printLine(COL.header .. text .. COL.reset)
end

-- Splits "from|to" into trimmed (from, to); returns nil, nil on failure.
local function splitPipe(args)
    local a, b = args:match("^(.+)|(.+)$")
    if not a then return nil, nil end
    return FlightTimer:Trim(a), FlightTimer:Trim(b)
end

-- Splits "from|to [h/a]" → from, to, factionKey|nil
local function splitPipeWithFaction(args)
    local routePart, factionHint = args:match("^(.+)%s+([hHaA])$")
    if not routePart then routePart = args end
    local from, to = splitPipe(routePart)
    local faction
    if factionHint then
        faction = (factionHint:lower() == "h") and "Horde" or "Alliance"
    end
    return from, to, faction
end

-- ---------------------------------------------------------------------------
-- Command handlers
-- ---------------------------------------------------------------------------

function CMD:CmdHelp()
    header("FlightTimer v" .. FlightTimer.version .. " – Commands")
    for _, entry in ipairs(HELP) do
        printLine(string.format("  " .. COL.gold .. "%-34s" .. COL.reset .. "%s",
            entry.cmd, entry.desc))
    end
    printSep()
end

function CMD:CmdRoute(args)
    local from, to = splitPipe(args)
    if not from then
        FlightTimer:Print("Usage: |cFFFFFF00/ft route <from>|<to>|r  (| as separator)")
        return
    end

    local entry = FlightTimer.DB:GetRoute(from, to)
    header("Route: " .. from .. " -> " .. to)

    if not entry then
        printLine("  " .. COL.unknown .. "(not yet recorded for either faction)" .. COL.reset)
    else
        local anyPrinted = false

        for _, faction in ipairs({ "Horde", "Alliance" }) do
            local d = entry[faction]
            -- Skip factions with no data at all
            if d and (d.duration or d.cost) then
                anyPrinted = true
                printLine("  " .. COL[faction] .. faction .. COL.reset)
                printLine("    Duration  : "
                    .. (d.duration
                        and (COL.green .. FlightTimer:FormatTime(d.duration) .. COL.reset)
                        or  (COL.unknown .. "Not yet flown" .. COL.reset)))
                printLine("    Cost      : "
                    .. (d.cost and FlightTimer:FormatMoney(d.cost)
                                or (COL.unknown .. "Unknown" .. COL.reset)))
                if d.lastSeen then
                    printLine("    Last seen : " .. date("%Y-%m-%d %H:%M", d.lastSeen))
                end
            end
        end

        if not anyPrinted then
            printLine("  " .. COL.unknown .. "(entry exists but contains no usable data)" .. COL.reset)
        end

        if entry._migrated then
            printLine("  " .. COL.unknown
                .. "(migrated from v1 DB – both factions share this data until re-flown)"
                .. COL.reset)
        end
    end
    printSep()
end

function CMD:CmdDelete(args)
    local from, to, faction = splitPipeWithFaction(args)
    if not from then
        FlightTimer:Print("Usage: |cFFFFFF00/ft delete <from>|<to> [h/a]|r")
        return
    end

    FlightTimer.DB:DeleteRoute(from, to, faction)

    local factionLabel = faction
        and (" [" .. (faction == "Horde" and COL.Horde .. "H" or COL.Alliance .. "A")
             .. COL.reset .. "]")
        or " [both factions]"

    FlightTimer:Print("Deleted: " .. COL.gold .. from .. " -> " .. to
        .. COL.reset .. factionLabel)
end

function CMD:CmdReset()
    FlightTimer.DB:Reset()
    -- If the browser is open, refresh it to reflect the empty DB.
    if FlightTimer.RouteUI.frame and FlightTimer.RouteUI.frame:IsShown() then
        FlightTimer.RouteUI:Refresh()
    end
    FlightTimer:Print("|cFFFF4444All route data has been wiped.|r")
end

function CMD:CmdStats()
    local S     = FlightTimer.Session
    local spend = FlightTimer.DB:GetSpend()
    local routes, h, a = FlightTimer.DB:Count()

    local SEP2 = COL.sep .. string.rep("-", 52) .. COL.reset
    DEFAULT_CHAT_FRAME:AddMessage(SEP2)
    DEFAULT_CHAT_FRAME:AddMessage(COL.header .. "FlightTimer — Session Stats" .. COL.reset)
    DEFAULT_CHAT_FRAME:AddMessage(string.format(
        "  Flights this session : |cFFFFFF00%d|r", S.flights))
    DEFAULT_CHAT_FRAME:AddMessage(string.format(
        "  Total airtime        : |cFF00FF00%s|r", FlightTimer:FormatTime(S.airtime)))
    DEFAULT_CHAT_FRAME:AddMessage(string.format(
        "  Spent (session)      : %s", FlightTimer:FormatMoney(spend.session)))
    DEFAULT_CHAT_FRAME:AddMessage(string.format(
        "  Spent (all-time)     : %s", FlightTimer:FormatMoney(spend.allTime)))
    DEFAULT_CHAT_FRAME:AddMessage(string.format(
        "  Routes in DB         : %d  (%s%dH|r / %s%dA|r)",
        routes, COL.Horde, h, COL.Alliance, a))
    DEFAULT_CHAT_FRAME:AddMessage(SEP2)
end

function CMD:CmdStatus()
    local Tr = FlightTimer.Tracker
    if Tr.inFlight then
        local elapsed = Tr:GetElapsed()
        local exp     = Tr:GetExpectedDuration()
        local expStr  = exp and ("  / " .. FlightTimer:FormatTime(exp)) or ""
        local faction = Tr.currentFaction or "?"
        local fCol    = COL[faction] or ""
        FlightTimer:Print(string.format(
            "[%s%s%s] %s → %s  elapsed: %s%s%s%s",
            fCol, faction, COL.reset,
            COL.gold .. (Tr.currentFrom or "?") .. COL.reset,
            COL.gold .. (Tr.currentTo   or "?") .. COL.reset,
            COL.green, FlightTimer:FormatTime(elapsed), expStr, COL.reset
        ))
    else
        local routes, h, a = FlightTimer.DB:Count()
        FlightTimer:Print(string.format(
            "Not in flight.  DB: %d routes  (%s%d H%s / %s%d A%s)",
            routes,
            COL.Horde, h, COL.reset,
            COL.Alliance, a, COL.reset
        ))
    end
end

function CMD:CmdDebug()
    local newVal = not FlightTimer.DB:GetSetting("debug")
    FlightTimer.DB:SetSetting("debug", newVal)
    -- Sync checkbox if the browser window is open
    if FlightTimer.RouteUI.frame and FlightTimer.RouteUI.frame:IsShown() then
        FlightTimer.RouteUI.cbDebug:SetChecked(newVal)
    end
    FlightTimer:Print("Debug mode: "
        .. (newVal and "|cFF00FF00ON" or "|cFFFF4444OFF")
        .. "|r")
end
-- =============================================================================
-- FlightTimer - FlightTracker.lua
-- Detects flight start / end, captures origin + destination, records data.
--
-- WotLK 3.3.5a taxi API (verified from official function listing):
--   NumTaxiNodes()              – number of nodes on the currently open taxi map
--   TaxiNodeName(index)         – name of a flight point
--   TaxiNodeGetType(index)      – type of a flight point ("current"|"reachable"|"unreachable")
--   TaxiNodeCost(index)         – cost in copper to fly to a given node
--   GetNumRoutes(index)         – number of hops from current location to a node
--   TakeTaxiNode(index)         – embarks on a flight (protected; hook via hooksecurefunc)
--   UnitOnTaxi("player")        – true while riding a flight path
--   UnitFactionGroup("player")  – "Horde" | "Alliance"
-- =============================================================================

FlightTimer.Tracker = {}
local T = FlightTimer.Tracker

-- ---------------------------------------------------------------------------
-- Constants
-- ---------------------------------------------------------------------------

-- If hops decrease between flights we have a definitive route-change signal.
-- We still keep a timing fallback for the case where GetNumRoutes returned 0
-- or was unavailable during the previous recording.
local EARLY_THRESHOLD = 15   -- seconds; used only when hop data is absent

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------
T.inFlight       = false   -- are we currently on a taxi?
T.currentFrom    = nil     -- origin node name
T.currentTo      = nil     -- destination node name
T.currentFaction = nil     -- "Horde" | "Alliance" captured at boarding time
T.startTime      = nil     -- GetTime() when we boarded
T.currentCost    = nil     -- TaxiNodeCost() at selection time (copper)
T.currentHops    = nil     -- GetNumRoutes() at selection time
T.expectedDur    = nil     -- stored expected duration at boarding time (may be nil)
T.expectedHops   = nil     -- stored hop count at boarding time (may be nil)

-- Pending values set while the taxi map is open, committed on flight start.
T._pendingFrom   = nil
T._pendingTo     = nil
T._pendingCost   = nil
T._pendingHops   = nil

-- ---------------------------------------------------------------------------
-- Initialisation
-- ---------------------------------------------------------------------------

function T:Initialize()
    -- ---- Taxi map opened --------------------------------------------------
    FlightTimer:RegisterEvent("TAXIMAP_OPENED", function()
        T:OnTaxiMapOpened()
    end)

    -- ---- Destination selected + origin fallback ---------------------------
    -- hooksecurefunc runs after the protected call. We also scan for origin
    -- here as a fallback for servers that do not fire TAXIMAP_OPENED.
    hooksecurefunc("TakeTaxiNode", function(index)
        T:OnTakeTaxiNode(index)
    end)

    -- ---- Reload / relog while airborne ------------------------------------
    FlightTimer:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        T:OnEnteringWorld()
    end)
end

-- ---------------------------------------------------------------------------
-- Event handlers
-- ---------------------------------------------------------------------------

function T:OnTaxiMapOpened()
    self._pendingFrom  = nil
    self._pendingTo    = nil
    self._pendingCost  = nil
    self._pendingHops  = nil

    FlightTimer:Debug("Taxi Map opened.")

    local numNodes = NumTaxiNodes()
    for i = 1, numNodes do
        local nodeType = TaxiNodeGetType(i)
        local nodeName = TaxiNodeName(i)
        FlightTimer:Debug("Checking node " .. i .. ": " .. tostring(nodeType) .. " - " .. tostring(nodeName))
        if string.lower(tostring(nodeType)) == "current" then
            self._pendingFrom = nodeName
            FlightTimer:Debug("Taxi origin detected: " .. tostring(self._pendingFrom))
            break
        end
    end

    -- Pre-populate DB with cost/hop data for all reachable nodes so the
    -- tooltip can show live cost even before a route has been flown.
    FlightTimer:Debug("Scanning reachable nodes for DB pre-population...")
    local faction = UnitFactionGroup("player")
    for i = 1, numNodes do
        local nodeType = TaxiNodeGetType(i)
        local nodeName = TaxiNodeName(i)
        if string.lower(tostring(nodeType)) == "reachable" then
            local stored = FlightTimer.DB:GetRoute(self._pendingFrom, nodeName, faction)
            if not stored then
                local cost = TaxiNodeCost(i)
                local hops = GetNumRoutes(i)
                FlightTimer:Debug(string.format(
                    "New route [%s] %s -> %s | hops=%s cost=%s — pre-populating.",
                    faction, tostring(self._pendingFrom), nodeName, tostring(hops), tostring(cost)
                ))
                FlightTimer.DB:SaveRoute(
                    self._pendingFrom, nodeName,
                    nil, cost, hops, faction
                )
            end
        end
    end
end

function T:OnTakeTaxiNode(index)
    -- Origin fallback: scan nodes if TAXIMAP_OPENED never fired.
    if not T._pendingFrom then
        local numNodes = NumTaxiNodes and NumTaxiNodes() or 0
        for i = 1, numNodes do
            if string.lower(tostring(TaxiNodeGetType(i))) == "current" then
                T._pendingFrom = TaxiNodeName(i)
                FlightTimer:Debug("Origin (TakeTaxiNode fallback): " .. tostring(T._pendingFrom))
                break
            end
        end
    end

    local currentFrom = T._pendingFrom
    local currentTo   = TaxiNodeName(index)
    local currentCost = TaxiNodeCost(index)
    local currentHops = GetNumRoutes(index)
    local faction     = UnitFactionGroup("player")
    local stored      = FlightTimer.DB:GetRoute(currentFrom, currentTo, faction)

    T.inFlight        = true
    T.currentFrom     = currentFrom
    T.currentTo       = currentTo
    T.currentCost     = currentCost
    T.currentHops     = currentHops
    T.currentFaction  = faction
    T.startTime       = GetTime()
    T.expectedDur     = stored and stored.duration or nil
    T.expectedHops    = stored and stored.hops     or nil

    FlightTimer:Debug(string.format(
        "Flight started [%s]: %s -> %s | expected=%s | hops(now=%s prev=%s)",
        faction, tostring(T.currentFrom), tostring(T.currentTo),
        T.expectedDur and (T.expectedDur .. "s") or "unknown",
        tostring(T.currentHops),
        tostring(T.expectedHops)
    ))

    FlightTimer.UI:StartFlight(T.currentFrom, T.currentTo)
    T:StartTaxiWatcher()
end

function T:OnTaxiEnded()
    local duration = GetTime() - T.startTime

    FlightTimer:Debug(string.format(
        "Flight ended: %s -> %s (%.1fs)",
        tostring(T.currentFrom), tostring(T.currentTo), duration
    ))

    local cost = T.currentCost or 0

    -- Route-change detection.
    local routeChanged = false
    local changeReason = nil

    if T.expectedHops and T.currentHops and T.currentHops < T.expectedHops then
        routeChanged = true
        changeReason = string.format("hops reduced from %d to %d",
            T.expectedHops, T.currentHops)
    elseif not T.expectedHops and T.expectedDur then
        local earlyBy = T.expectedDur - duration
        if earlyBy >= EARLY_THRESHOLD then
            routeChanged = true
            changeReason = string.format("arrived %s early (no hop data to confirm)",
                FlightTimer:FormatTime(math.floor(earlyBy)))
        end
    end

    FlightTimer.DB:SaveRoute(
        T.currentFrom, T.currentTo,
        duration, cost, T.currentHops, T.currentFaction
    )

    -- Character-scoped tracking.
    FlightTimer.DB:LogFlight(T.currentFrom, T.currentTo, duration, cost, T.currentFaction)
    FlightTimer.DB:AddSpend(cost)

    -- In-memory session stats.
    FlightTimer.Session.flights = FlightTimer.Session.flights + 1
    FlightTimer.Session.airtime = FlightTimer.Session.airtime + duration

    FlightTimer.Messages:ShowArrival(T.currentTo, duration, cost)
    if FlightTimer.DB:GetSetting("soundCueThreshold") == "landing" then
        FlightTimer.UI:PlayCue()
    end

    if routeChanged then
        T:_AnnounceRouteChange(changeReason, duration)
    end

    FlightTimer.UI:StopFlight()
    T:_ClearState()
end

function T:OnEnteringWorld()
    if UnitOnTaxi("player") and not self.inFlight then
        self.inFlight       = true
        self.currentFaction = UnitFactionGroup("player")
        self.startTime      = GetTime()
        FlightTimer.UI:StartFlight(nil, nil)
        FlightTimer:Debug("Resumed in-flight tracking after reload/relog.")
    end
end

-- ---------------------------------------------------------------------------
-- In-flight watcher
-- Poll UnitOnTaxi every 0.25 s — avoids relying on PLAYER_CONTROL_GAINED
-- which does not fire reliably on all 3.3.5a server builds.
-- ---------------------------------------------------------------------------

local watcher = CreateFrame("Frame")
watcher.elapsed = 0
watcher.running = false

function T:StartTaxiWatcher()
    watcher.elapsed = 0
    watcher.running = true
end

function T:StopTaxiWatcher()
    watcher.running = false
end

watcher:SetScript("OnUpdate", function(self, elapsed)
    if not self.running then return end
    self.elapsed = self.elapsed + elapsed
    if self.elapsed < 0.25 then return end
    self.elapsed = 0
    if not UnitOnTaxi("player") then
        self.running = false
        T:OnTaxiEnded()
    end
end)

-- ---------------------------------------------------------------------------
-- Internal helpers
-- ---------------------------------------------------------------------------

function T:_ClearState()
    self.inFlight       = false
    self.currentFrom    = nil
    self.currentTo      = nil
    self.currentFaction = nil
    self.startTime      = nil
    self.currentCost    = nil
    self.currentHops    = nil
    self.expectedDur    = nil
    self.expectedHops   = nil
end

function T:_AnnounceRouteChange(reason, actualDuration)
    DEFAULT_CHAT_FRAME:AddMessage(
        "|cFF33CCFFFlightTimer:|r  |cFFFFAA00Route change detected!|r  "
        .. string.format("%s → %s  (%s)",
            self.currentFrom or "?", self.currentTo or "?", reason)
    )
    DEFAULT_CHAT_FRAME:AddMessage(
        "|cFFAAAAAA  A new intermediate flight master was likely discovered, "
        .. "shortening the route. New duration ("
        .. FlightTimer:FormatTime(math.floor(actualDuration))
        .. ") has been saved.|r"
    )
end

-- ---------------------------------------------------------------------------
-- Public helpers (used by UI / Commands)
-- ---------------------------------------------------------------------------

function T:GetExpectedDuration()
    if self.currentFrom and self.currentTo and self.currentFaction then
        local data = FlightTimer.DB:GetRoute(
            self.currentFrom, self.currentTo, self.currentFaction)
        return data and data.duration
    end
    return nil
end

function T:GetElapsed()
    if self.inFlight and self.startTime then
        return GetTime() - self.startTime
    end
    return 0
end
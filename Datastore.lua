-- =============================================================================
-- FlightTimer - DataStore.lua
-- Manages the SavedVariables database (FlightTimerDB).
--
-- Schema:
--   FlightTimerDB.routes["Orgrimmar -> Thunder Bluff"] = {
--       Horde    = { duration=<n>, cost=<n>, hops=<n>, lastSeen=<n> },
--       Alliance = { duration=<n>, cost=<n>, hops=<n>, lastSeen=<n> },
--   }
--
--   hops: result of GetNumRoutes(destIndex) at the time the destination was
--   selected. A decrease in hops on a subsequent flight is a definitive
--   indicator that a new intermediate flight master was discovered, shortening
--   the path. Stored so FlightTracker can distinguish a genuine route change
--   from normal timing variance.
--
-- Design rationale:
--   * Faction-split: some routes are shared geography but served by different
--     flight masters with different costs. Reputation discounts also differ per
--     faction. Horde/Alliance are the only two factions that can take taxi
--     flights in WotLK 3.3.5a.
--
--   * Latest-wins (no averaging): duration and cost are NOT averaged across
--     sessions. The actual path between two nodes is determined by which
--     intermediate flight masters the player has discovered. Discovering a new
--     node can shorten a previously known route substantially, making any
--     historical average actively misleading. We always store the most recent
--     observation, which reflects the player's current discovery state.
-- =============================================================================

FlightTimer.DB = {}
local DB = FlightTimer.DB

-- Valid faction keys. UnitFactionGroup("player") returns these strings.
DB.FACTIONS = { "Horde", "Alliance" }

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function DB:Initialize()
    FlightTimerDB          = FlightTimerDB          or {}
    FlightTimerDB.routes   = FlightTimerDB.routes   or {}
    FlightTimerDB.chars    = FlightTimerDB.chars    or {}
    FlightTimerDB.version  = FlightTimerDB.version  or 2
    FlightTimerDB.settings = FlightTimerDB.settings or {}

    -- Setting defaults (only written if not already saved)
    local s = FlightTimerDB.settings
    if s.debug             == nil then s.debug             = false end
    if s.funnyMessages     == nil then s.funnyMessages     = true  end
    if s.minimapAngle      == nil then s.minimapAngle      = 45    end
    if s.soundCueEnabled   == nil then s.soundCueEnabled   = true         end
    if s.soundCueThreshold == nil then s.soundCueThreshold = 30           end
    if s.soundCueSound     == nil then s.soundCueSound     = "ReadyCheck" end
    -- soundCueThreshold can be 10, 30, 60, or the string "landing"
    if s.showMissingRoutes == nil then s.showMissingRoutes = true         end

    -- Apply saved settings to runtime flags
    FlightTimer.debug = s.debug

    self:_MigrateV1()
end

-- Called at PLAYER_LOGIN (after Initialize) so session spend always starts at 0.
function DB:OnLogin()
    self:ResetSessionSpend()
end

-- Gets a setting value by key.
function DB:GetSetting(key)
    return FlightTimerDB.settings[key]
end

-- Sets a setting value and syncs any related runtime flags.
function DB:SetSetting(key, value)
    FlightTimerDB.settings[key] = value
    if key == "debug" then
        FlightTimer.debug = value
    end
end

-- Silently upgrades old flat records. We cannot know which faction they
-- belonged to, so we copy the data into both factions and let future flights
-- overwrite with correct values.
function DB:_MigrateV1()
    for key, data in pairs(FlightTimerDB.routes) do
        if data.duration and not data.Horde and not data.Alliance then
            local migrated = {
                duration = data.duration,
                cost     = data.cost,
                lastSeen = data.lastSeen,
            }
            FlightTimerDB.routes[key] = {
                Horde     = migrated,
                Alliance  = migrated,
                _migrated = true,   -- flag so we can warn the user if needed
            }
            FlightTimer:Debug("Migrated v1 route: " .. key)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Key helpers
-- ---------------------------------------------------------------------------

function DB:Key(from, to)
    return from .. " -> " .. to
end

-- Splits a key back into (from, to); returns nil, nil on failure.
function DB:SplitKey(key)
    local from, to = key:match("^(.+) %-> (.+)$")
    return from, to
end

-- ---------------------------------------------------------------------------
-- CRUD
-- ---------------------------------------------------------------------------

-- Returns route data.
--   GetRoute(from, to)            -> entire entry { Horde={…}, Alliance={…} }
--   GetRoute(from, to, faction)   -> just that faction's table { duration, cost, … }
function DB:GetRoute(from, to, faction)
    if not from or not to then return nil end
    local entry = FlightTimerDB.routes[self:Key(from, to)]
    if not entry then return nil end
    if faction then return entry[faction] end
    return entry
end

-- Convenience: returns (factionData, factionName) for the current player.
function DB:GetRouteForPlayer(from, to)
    local faction = UnitFactionGroup("player")
    return self:GetRoute(from, to, faction), faction
end

-- Saves route data for the given faction.
--
-- duration may be nil (e.g. when a route is discovered at the flight master
-- before it has been flown). In that case cost/hops are still persisted so
-- the tooltip can show live cost data immediately.
--
-- Rules:
--   • duration = nil  → never stored; existing duration is preserved.
--   • duration = <n>  → always overwrites (latest-wins; see schema rationale).
--   • cost / hops     → always overwrite when provided and > 0.
--
-- Returns (previousDuration, previousHops).
function DB:SaveRoute(from, to, duration, cost, hops, faction)
    if not from or not to or not faction then return nil, nil end

    local key      = self:Key(from, to)
    local entry    = FlightTimerDB.routes[key] or {}
    entry[faction] = entry[faction] or {}

    local prevDuration = entry[faction].duration
    local prevHops     = entry[faction].hops

    -- Duration: only write when we actually have a measured value.
    if duration then
        entry[faction].duration = math.floor(duration)
        entry[faction].lastSeen = time()
    end

    -- Cost and hops: overwrite whenever a fresh value is supplied.
    if cost and cost > 0 then
        entry[faction].cost = cost
    end
    if hops and hops > 0 then
        entry[faction].hops = hops
    end

    -- Ensure the entry exists in the DB even for nil-duration discoveries.
    if not entry[faction].lastSeen then
        entry[faction].lastSeen = time()
    end

    FlightTimerDB.routes[key] = entry

    -- Debug log.
    local durStr = duration and (math.floor(duration) .. "s") or "nil (preserved="
        .. tostring(entry[faction].duration) .. ")"
    local changeNote = ""
    if duration and prevDuration and prevDuration ~= math.floor(duration) then
        changeNote = string.format(" (prev=%ds Δ%+d)", prevDuration, math.floor(duration) - prevDuration)
    end
    FlightTimer:Debug(string.format("[%s] Saved %s | dur=%s%s | cost=%s | hops=%s",
        faction, key, durStr, changeNote,
        tostring(entry[faction].cost), tostring(entry[faction].hops)))

    return prevDuration, prevHops
end

-- Returns the full routes table (read-only intent).
function DB:GetAllRoutes()
    return FlightTimerDB.routes
end

-- Returns routes whose origin matches (case-insensitive, plain substring).
-- faction: if given, value is that faction's sub-table; otherwise the full entry.
function DB:GetRoutesFrom(origin, faction)
    local lower   = origin:lower()
    local results = {}
    for key, entry in pairs(FlightTimerDB.routes) do
        local from = key:match("^(.+) %-> .+$")
        if from and from:lower():find(lower, 1, true) then
            results[key] = faction and entry[faction] or entry
        end
    end
    return results
end

-- Removes data for one faction on a route, or the entire route entry.
function DB:DeleteRoute(from, to, faction)
    local key   = self:Key(from, to)
    local entry = FlightTimerDB.routes[key]
    if not entry then return end

    if faction then
        entry[faction] = nil
        -- Clean up empty entry so we don't leave ghost keys.
        if not entry.Horde and not entry.Alliance then
            FlightTimerDB.routes[key] = nil
        end
    else
        FlightTimerDB.routes[key] = nil
    end
end

-- Wipes all saved data. Pass true to also wipe character log/spend data.
function DB:Reset(includeCharData)
    FlightTimerDB.routes = {}
    if includeCharData then
        FlightTimerDB.chars = {}
    end
end

-- Returns total route entries and per-faction counts.
function DB:Count()
    local routes, horde, alliance = 0, 0, 0
    for _, entry in pairs(FlightTimerDB.routes) do
        routes   = routes   + 1
        if entry.Horde    then horde    = horde    + 1 end
        if entry.Alliance then alliance = alliance + 1 end
    end
    return routes, horde, alliance
end

-- =============================================================================
-- Character-scoped data (flight log + spend tracking)
-- =============================================================================
--
-- Schema:
--   FlightTimerDB.chars["Name-Realm"] = {
--       log = {
--           [1] = { from, to, duration, cost, faction, timestamp },
--           ...  (capped at LOG_MAX entries, newest first)
--       },
--       spend = {
--           session  = <copper>,   -- resets each login
--           allTime  = <copper>,
--       },
--   }

local LOG_MAX = 200

-- Returns the character key for the current player.
function DB:CharKey()
    return UnitName("player") .. "-" .. GetRealmName()
end

-- Returns (or creates) the data table for a character key.
function DB:_CharData(key)
    FlightTimerDB.chars       = FlightTimerDB.chars       or {}
    FlightTimerDB.chars[key]  = FlightTimerDB.chars[key]  or {}
    local c = FlightTimerDB.chars[key]
    c.log   = c.log   or {}
    c.spend = c.spend or { session = 0, allTime = 0 }
    return c
end

-- Resets the session spend counter for the current character.
-- Called once at PLAYER_LOGIN.
function DB:ResetSessionSpend()
    local c = self:_CharData(self:CharKey())
    c.spend.session = 0
end

-- ---------------------------------------------------------------------------
-- Flight log
-- ---------------------------------------------------------------------------

-- Appends a flight to the current character's log.
function DB:LogFlight(from, to, duration, cost, faction)
    local c = self:_CharData(self:CharKey())
    table.insert(c.log, 1, {
        from      = from,
        to        = to,
        duration  = duration,
        cost      = cost,
        faction   = faction,
        timestamp = time(),
    })
    -- Trim to cap
    while #c.log > LOG_MAX do
        table.remove(c.log)
    end
end

-- Returns the log table for a character key (defaults to current player).
function DB:GetLog(charKey)
    charKey = charKey or self:CharKey()
    local c = FlightTimerDB.chars and FlightTimerDB.chars[charKey]
    return c and c.log or {}
end

-- ---------------------------------------------------------------------------
-- Spend tracking
-- ---------------------------------------------------------------------------

-- Adds copper to both session and all-time totals for the current character.
function DB:AddSpend(copper)
    if not copper or copper <= 0 then return end
    local c = self:_CharData(self:CharKey())
    c.spend.session = (c.spend.session or 0) + copper
    c.spend.allTime = (c.spend.allTime or 0) + copper
end

-- Returns { session, allTime } for a character key (defaults to current player).
function DB:GetSpend(charKey)
    charKey = charKey or self:CharKey()
    local c = FlightTimerDB.chars and FlightTimerDB.chars[charKey]
    if not c or not c.spend then return { session = 0, allTime = 0 } end
    return c.spend
end

-- Returns a table of all known character keys.
function DB:GetAllCharKeys()
    if not FlightTimerDB.chars then return {} end
    local keys = {}
    for k in pairs(FlightTimerDB.chars) do keys[#keys + 1] = k end
    table.sort(keys)
    return keys
end

-- Wipes character-scoped data for one key, or all if key is nil.
function DB:ResetCharData(charKey)
    if not FlightTimerDB.chars then return end
    if charKey then
        FlightTimerDB.chars[charKey] = nil
    else
        FlightTimerDB.chars = {}
    end
end
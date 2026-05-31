-- =============================================================================
-- FlightTimer - TaxiOverlay.lua
-- Draws a coloured halo behind unflown taxi nodes by:
--   1. Reading the node's actual texture from TaxiButton[i]:GetNormalTexture()
--   2. Rendering a slightly enlarged copy of that texture behind the button
--      at frame level 0 (below everything else in the same strata)
--   3. Colouring it red (unflown) or amber (route changed)
--
-- Architecture: self-contained, no other files modified at runtime.
-- =============================================================================

FlightTimer.TaxiOverlay = {}
local OV = FlightTimer.TaxiOverlay

-- ---------------------------------------------------------------------------
-- Constants
-- ---------------------------------------------------------------------------

-- How many pixels larger than the node button the halo should be (total).
-- e.g. 4 means 2px peeking out on each side.
local HALO_PADDING = 2
local HALO_ALPHA   = 0.9

local MISSING_R,  MISSING_G,  MISSING_B  = 1.0,  0.20, 0.20   -- red
local CHANGED_R,  CHANGED_G,  CHANGED_B  = 1.0,  0.75, 0.00   -- amber

-- Fallback size if we can't read the button dimensions.
local FALLBACK_SIZE = 16

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------
OV._pool   = {}
OV._active = {}

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function OV:Initialize()
    FlightTimer:RegisterEvent("TAXIMAP_OPENED", function()
        OV:OnMapOpened()
    end)
    FlightTimer:RegisterEvent("TAXIMAP_CLOSED", function()
        OV:HideAll()
    end)
    if TaxiFrame then
        TaxiFrame:HookScript("OnHide", function() OV:HideAll() end)
    end
end

-- ---------------------------------------------------------------------------
-- Main
-- ---------------------------------------------------------------------------

function OV:OnMapOpened()
    self:HideAll()
    if not FlightTimer.DB:GetSetting("showMissingRoutes") then return end

    local origin  = FlightTimer.Tracker._pendingFrom
    local faction = UnitFactionGroup("player")
    if not origin then return end

    local mapFrame = TaxiRouteMap
    if not mapFrame then return end

    local mapW = mapFrame:GetWidth()
    local mapH = mapFrame:GetHeight()
    local shown = 0

    for i = 1, NumTaxiNodes() do
        if string.lower(tostring(TaxiNodeGetType(i))) == "reachable" then
            local name    = TaxiNodeName(i)
            local nx, ny  = TaxiNodePosition(i)
            if nx and ny then
                local route    = FlightTimer.DB:GetRoute(origin, name, faction)
                local liveHops = GetNumRoutes(i)

                local r, g, b
                if route and route.duration then
                    if route.hops and liveHops and liveHops < route.hops then
                        r, g, b = CHANGED_R, CHANGED_G, CHANGED_B
                    end
                else
                    r, g, b = MISSING_R, MISSING_G, MISSING_B
                end

                if r then
                    shown = shown + 1
                    local px =  nx * mapW
                    local py = (1 - ny) * mapH
                    self:_ShowHalo(shown, mapFrame, i, px, py, r, g, b)
                end
            end
        end
    end

    FlightTimer:Debug(string.format("TaxiOverlay: %d halo(s) shown.", shown))
end

-- ---------------------------------------------------------------------------
-- Halo frame pool
-- ---------------------------------------------------------------------------

function OV:_GetOrCreate(index, mapFrame)
    if not self._pool[index] then
        local f = CreateFrame("Frame", nil, mapFrame)
        -- Frame level just above TaxiRouteMap's own level so we render on top
        -- of the map background texture, but below node buttons which sit higher.
        f:SetFrameLevel(mapFrame:GetFrameLevel() + 1)
        local tex = f:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints(f)
        f.tex = tex
        f:Hide()
        self._pool[index] = f
    end
    return self._pool[index]
end

function OV:_ShowHalo(index, mapFrame, nodeIndex, px, py, r, g, b)
    local f = self:_GetOrCreate(index, mapFrame)

    -- Try to grab the exact texture from the corresponding TaxiButton.
    local btn     = _G["TaxiButton" .. nodeIndex]
    local texPath = nil
    local btnW, btnH = FALLBACK_SIZE, FALLBACK_SIZE

    if btn then
        local nt = btn:GetNormalTexture()
        if nt then
            texPath = nt:GetTexture()
        end
        btnW = btn:GetWidth()  or FALLBACK_SIZE
        btnH = btn:GetHeight() or FALLBACK_SIZE
    end

    local haloW = btnW + HALO_PADDING
    local haloH = btnH + HALO_PADDING

    f:SetWidth(haloW)
    f:SetHeight(haloH)
    f:ClearAllPoints()
    f:SetPoint("CENTER", mapFrame, "TOPLEFT", px, -py)

    if texPath then
        f.tex:SetTexture(texPath)
    else
        f.tex:SetTexture(1, 1, 1, 1)
    end
    f.tex:SetVertexColor(r, g, b, HALO_ALPHA)
    f:Show()

    self._active[#self._active + 1] = f

    FlightTimer:Debug(string.format(
        "TaxiOverlay: halo %d tex=%s size=%.0fx%.0f",
        index, tostring(texPath), haloW, haloH))
end

function OV:HideAll()
    for _, f in ipairs(self._active) do f:Hide() end
    self._active = {}
end
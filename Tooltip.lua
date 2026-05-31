-- =============================================================================
-- FlightTimer - Tooltip.lua
-- Appends flight duration, live cost, and hop count to taxi node tooltips.
--
-- Approach:
--   TaxiButton1..N are created lazily when TaxiFrame first renders.
--   We cannot hook them at addon load time -- they don't exist yet.
--   Instead we listen for TAXIMAP_OPENED (which FlightTracker already
--   confirms fires correctly) and at that point walk TaxiButton1..N,
--   attaching a :HookScript("OnEnter") to any button we haven't seen yet.
--   A "seen" table prevents double-hooking on subsequent map opens.
-- =============================================================================

FlightTimer.Tooltip = {}
local TT = FlightTimer.Tooltip

local currentOrigin

-- ---------------------------------------------------------------------------
-- Initialisation
-- ---------------------------------------------------------------------------

function TT:Initialize()
    FlightTimer:RegisterEvent("TAXIMAP_OPENED", function()
        TT:HookButtons()
    end)
end

-- ---------------------------------------------------------------------------
-- Hook all currently existing TaxiButton frames.
-- Called every time the taxi map opens; safe to call multiple times.
-- ---------------------------------------------------------------------------

function TT:HookButtons()
    local numNodes = NumTaxiNodes()
    local count = 0
    for i = 1, numNodes do
        local btn = _G["TaxiButton" .. i]
        if not btn then 
            FlightTimer:Debug("Button for node " .. i .. " not found.")
            return
        end

        local type = TaxiNodeGetType(i)
        if string.lower(type) == "current" then
            currentOrigin = TaxiNodeName(i)
        end
        

        if not btn.FlightTimerHooked then

            FlightTimer:Debug("Button for node " .. i .. " found, attempting hook.")
            btn:HookScript("OnEnter", function(self)
                TT:OnButtonEnter(self)
            end)
            
            btn.FlightTimerHooked = true
            FlightTimer:Debug("Hooked TaxiButton" .. i)
            count = count + 1
        end
    end
    FlightTimer:Debug("TT:HookButtons done, scanned " .. count .. " buttons.")
end

-- ---------------------------------------------------------------------------
-- OnEnter handler -- confirms hook is working, prints node info to chat.
-- ---------------------------------------------------------------------------

function TT:OnButtonEnter(button)
    local index = button:GetID()
    local name  = TaxiNodeName(index) or "?"
    local ntype = TaxiNodeGetType(index) or "?"
    FlightTimer:Debug(string.format(
        "Node hovered: [%d] %s (%s)", index, name, ntype
    ))

    if string.lower(ntype) == "current" then return end

    local faction = UnitFactionGroup("player")

    local route = FlightTimer.DB:GetRoute(currentOrigin, name, faction)

    local duration
    if route.duration then
        duration = FlightTimer:FormatTime(route.duration)
    else
         duration = "?:?? (not yet flown)"
    end

    -- Add custom text to the existing tooltip
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Duration: " .. duration)
    GameTooltip:Show()
    button.FlightTimerTooltipAdded = true
end
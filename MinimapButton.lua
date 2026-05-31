-- =============================================================================
-- FlightTimer - MinimapButton.lua
-- Draggable minimap button.
--   Left-click  → toggle Route Browser
--   Right-click → quick-access dropdown (debug, quips, reset)
--
-- Positioning:
--   The button is anchored to the Minimap frame using an angle (degrees).
--   Dragging updates the angle which is saved in FlightTimerDB.settings so
--   the button remembers its position across sessions.
--
-- Texture:
--   Uses the flight master tracking icon that the minimap itself uses for
--   nearby flight masters — Interface\Minimap\Tracking\FlightMaster
-- =============================================================================

FlightTimer.MinimapButton = {}
local MMB = FlightTimer.MinimapButton

local BUTTON_SIZE  = 32
local RADIUS       = 80   -- distance from minimap center to button center
local DEFAULT_ANGLE = 45  -- degrees, clockwise from top

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function MMB:Initialize()
    self:_BuildButton()
    self:_BuildDropdown()
    self:_RestorePosition()
    self.button:Show()
end

-- ---------------------------------------------------------------------------
-- Angle ↔ position helpers
-- ---------------------------------------------------------------------------

-- Converts an angle in degrees to an (x, y) offset from minimap center.
-- 0° = top, clockwise.
local function angleToOffset(angle)
    local rad = math.rad(angle)
    return RADIUS * math.sin(rad), RADIUS * math.cos(rad)
end

function MMB:SetAngle(angle)
    angle = angle % 360
    FlightTimer.DB:SetSetting("minimapAngle", angle)
    local x, y = angleToOffset(angle)
    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", Minimap, "CENTER", x, y)
    self._angle = angle
end

function MMB:GetAngle()
    return self._angle or FlightTimer.DB:GetSetting("minimapAngle") or DEFAULT_ANGLE
end

-- ---------------------------------------------------------------------------
-- Drag logic — converts mouse position relative to minimap into an angle
-- ---------------------------------------------------------------------------

function MMB:_OnDragStart()
    self.button:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale  = UIParent:GetEffectiveScale()
        cx, cy = cx / scale, cy / scale
        local angle  = math.deg(math.atan2(cx - mx, cy - my)) % 360
        MMB:SetAngle(angle)
    end)
end

function MMB:_OnDragStop()
    self.button:SetScript("OnUpdate", nil)
end

-- ---------------------------------------------------------------------------
-- Frame construction
-- ---------------------------------------------------------------------------

function MMB:_BuildButton()
    local btn = CreateFrame("Button", "FlightTimerMinimapButton", Minimap)
    btn:SetWidth(BUTTON_SIZE)
    btn:SetHeight(BUTTON_SIZE)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)

    -- Circular backdrop matching standard minimap button style
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    bg:SetAllPoints(btn)

    -- Flight master icon
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Minimap\\Tracking\\FlightMaster")
    icon:SetPoint("TOPLEFT",  btn, "TOPLEFT",   4,  -4)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -4, 4)

    -- Highlight on hover
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    hl:SetAllPoints(btn)
    hl:SetBlendMode("ADD")

    -- Click handlers
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetMovable(true)

    btn:SetScript("OnClick", function(self, button)
        if button == "LeftButton" then
            FlightTimer.RouteUI:Toggle()
        elseif button == "RightButton" then
            MMB:ShowDropdown()
        end
    end)

    btn:SetScript("OnDragStart", function() MMB:_OnDragStart() end)
    btn:SetScript("OnDragStop",  function() MMB:_OnDragStop()  end)

    btn:SetScript("OnEnter", function(self)
        local S     = FlightTimer.Session
        local spend = FlightTimer.DB:GetSpend()

        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("|cFF33CCFFFlightTimer|r", 1, 1, 1)
        GameTooltip:AddLine("Left-click to open Route Browser", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right-click for quick options",    0.8, 0.8, 0.8)
        GameTooltip:AddLine("Drag to reposition",               0.5, 0.5, 0.5)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cFFFFAA00Session Stats|r", 1, 1, 1)
        GameTooltip:AddDoubleLine("Flights:",
            tostring(S.flights), 0.7,0.7,0.7, 1,1,1)
        GameTooltip:AddDoubleLine("Airtime:",
            FlightTimer:FormatTime(S.airtime), 0.7,0.7,0.7, 0.4,1.0,0.4)
        GameTooltip:AddDoubleLine("Spent (session):",
            FlightTimer:FormatMoney(spend.session), 0.7,0.7,0.7, 1,1,1)
        GameTooltip:AddDoubleLine("Spent (all-time):",
            FlightTimer:FormatMoney(spend.allTime), 0.7,0.7,0.7, 1,1,1)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    self.button = btn
end

-- ---------------------------------------------------------------------------
-- Right-click dropdown
-- Uses WotLK UIDropDownMenu / EasyMenu API
-- ---------------------------------------------------------------------------

function MMB:_BuildDropdown()
    -- EasyMenu needs a frame to anchor to
    self.dropdown = CreateFrame("Frame", "FlightTimerMinimapDropdown", UIParent,
        "UIDropDownMenuTemplate")
end

function MMB:ShowDropdown()
    local menuList = {
        {
            text      = "|cFF33CCFFFlightTimer|r Options",
            isTitle   = true,
            notCheckable = true,
        },
        {
            text    = "Open Route Browser",
            notCheckable = true,
            func    = function()
                CloseDropDownMenus()
                FlightTimer.RouteUI:Toggle()
            end,
        },
        {
            text    = "Print session stats",
            notCheckable = true,
            func    = function()
                CloseDropDownMenus()
                FlightTimer.Commands:CmdStats()
            end,
        },
        {
            text    = "Demo flight bar",
            notCheckable = true,
            func    = function()
                CloseDropDownMenus()
                FlightTimer.UI:ToggleDemo()
            end,
        },
        { text = "", notCheckable = true, disabled = true },  -- spacer
        {
            text    = "Arrival quips",
            checked = FlightTimer.DB:GetSetting("funnyMessages"),
            isNotRadio = true,
            func    = function()
                local val = not FlightTimer.DB:GetSetting("funnyMessages")
                FlightTimer.DB:SetSetting("funnyMessages", val)
                -- Sync checkbox in RouteUI if open
                if FlightTimer.RouteUI.frame and FlightTimer.RouteUI.frame:IsShown() then
                    FlightTimer.RouteUI.cbFunny:SetChecked(val)
                end
            end,
        },
        {
            text    = "Debug mode",
            checked = FlightTimer.DB:GetSetting("debug"),
            isNotRadio = true,
            func    = function()
                local val = not FlightTimer.DB:GetSetting("debug")
                FlightTimer.DB:SetSetting("debug", val)
                if FlightTimer.RouteUI.frame and FlightTimer.RouteUI.frame:IsShown() then
                    FlightTimer.RouteUI.cbDebug:SetChecked(val)
                end
                FlightTimer:Print("Debug mode: "
                    .. (val and "|cFF00FF00ON|r" or "|cFFFF4444OFF|r"))
            end,
        },
        { text = "", notCheckable = true, disabled = true },  -- spacer
        {
            text         = "|cFFFF4444Reset all route data|r",
            notCheckable = true,
            func         = function()
                CloseDropDownMenus()
                FlightTimer.DB:Reset()
                if FlightTimer.RouteUI.frame and FlightTimer.RouteUI.frame:IsShown() then
                    FlightTimer.RouteUI:Refresh()
                end
                FlightTimer:Print("|cFFFF4444All route data has been wiped.|r")
            end,
        },
    }

    EasyMenu(menuList, self.dropdown, self.button, 0, 0, "MENU")
end

-- ---------------------------------------------------------------------------
-- Position persistence
-- ---------------------------------------------------------------------------

function MMB:_RestorePosition()
    local angle = FlightTimer.DB:GetSetting("minimapAngle") or DEFAULT_ANGLE
    self:SetAngle(angle)
end
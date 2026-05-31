-- =============================================================================
-- FlightTimer - UI.lua
-- Draggable progress-bar overlay displayed while the player is on a flight path.
--
-- Layout (300 × 44 px):
--   ┌─────────────────────────────────┐
--   │  Orgrimmar  →  Thunder Bluff    │  ← route label
--   │  [██████████████░░░░░] 1:23 rem │  ← progress bar + time text
--   └─────────────────────────────────┘
--
-- When duration is unknown the bar animates as an indeterminate pulse and
-- shows elapsed time instead of remaining.
-- =============================================================================

FlightTimer.UI = {}
local UI = FlightTimer.UI

-- ---------------------------------------------------------------------------
-- Constants
-- ---------------------------------------------------------------------------
local W, H     = 300, 44
local PAD      = 8
local BAR_H    = 16
local BAR_CLR  = { 0.20, 0.72, 1.00, 0.92 }   -- flight-blue
local BG_CLR   = { 0.08, 0.08, 0.08, 0.80 }

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------
UI.active        = false
UI.demo          = false    -- true while in config/demo mode
UI.elapsed       = 0
UI.expected      = nil      -- nil = unknown
UI.soundCueFired = false    -- true once the landing cue has played this flight

-- ---------------------------------------------------------------------------
-- Initialisation
-- ---------------------------------------------------------------------------

function UI:Initialize()
    self:_BuildFrame()
    self:_BuildDemoPanel()
    self:_RestorePosition()
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

-- Called by FlightTracker when a flight begins.
-- from / to may be nil if from/to are unknown (reload mid-flight).
function UI:StartFlight(from, to)
    self.active        = true
    self.elapsed       = 0
    self.soundCueFired = false

    -- Look up expected duration for the player's current faction (may be nil).
    self.expected = nil
    if from and to then
        local data = FlightTimer.DB:GetRouteForPlayer(from, to)
        self.expected = data and data.duration
    end

    -- Route label
    local labelText
    if from and to then
        labelText = from .. "  |cFFFFFF00→|r  " .. to
    else
        labelText = "In Flight..."
    end
    self.frame.label:SetText(labelText)

    self.frame.bar:SetValue(0)
    self.frame.barText:SetText("")
    self.frame:Show()
end

-- Called by FlightTracker when the flight ends.
function UI:StopFlight()
    if self.demo then return end   -- demo takes precedence, don't hide
    self.active = false
    self.frame:Hide()
end

-- ---------------------------------------------------------------------------
-- Demo / config mode
-- Shows the bar with a fake animated route so the player can position it.
-- ---------------------------------------------------------------------------

function UI:StartDemo()
    if self.active then return end   -- real flight in progress, leave it alone
    self.demo    = true
    self.active  = true
    self.elapsed = 0
    self.expected = 180   -- pretend it's a 3-minute flight

    self.frame.label:SetText(
        "|cFFAAAAAA[Demo]|r  Orgrimmar  |cFFFFFF00→|r  Thunder Bluff")
    self.frame.bar:SetValue(0)
    self.frame.barText:SetText("")
    self.frame:Show()
    self.demoPanel:Show()
    self:_UpdateDemoCoords()
    FlightTimer:Print("Demo mode |cFF00FF00ON|r — position it, then "
        .. "|cFFFFFF00/ft demo|r or click Done to save and exit.")
end

function UI:StopDemo()
    self.demo   = false
    self.active = false
    self.frame:Hide()
    self.demoPanel:Hide()
    self:_SavePosition()
    FlightTimer:Print("Demo mode |cFFFF4444OFF|r — position saved.")
end

function UI:ToggleDemo()
    if self.demo then
        self:StopDemo()
    else
        self:StartDemo()
    end
end

-- Reads the flight bar's current CENTER offset from UIParent CENTER and
-- refreshes the coordinate label on the demo panel.
function UI:_UpdateDemoCoords()
    if not self.demo then return end
    local f  = self.frame
    local cx = UIParent:GetWidth()  / 2
    local cy = UIParent:GetHeight() / 2
    local fx, fy = f:GetCenter()
    if not fx then return end
    local ox = math.floor(fx - cx)
    local oy = math.floor(fy - cy)
    self.demoPanel.coords:SetText(string.format("x: %d  y: %d", ox, oy))
end

-- Moves the flight bar by (dx, dy) pixels, saves, and refreshes coords.
function UI:_NudgeFrame(dx, dy)
    local step = self._nudgeStep or 1
    local f = self.frame
    local cx = UIParent:GetWidth()  / 2
    local cy = UIParent:GetHeight() / 2
    local fx, fy = f:GetCenter()
    if not fx then return end
    local nx = (fx - cx) + dx * step
    local ny = (fy - cy) + dy * step
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", nx, ny)
    self:_SavePosition()
    self:_UpdateDemoCoords()
end

-- ---------------------------------------------------------------------------
-- Demo control panel
-- ---------------------------------------------------------------------------

function UI:_BuildDemoPanel()
    -- Explicit pixel layout — all positions verified to fit within the panel.
    --
    --  Panel: 170 × 150 px
    --
    --  y offsets from TOPLEFT (negative = down):
    --   -8   Title
    --  -22   Coords
    --
    --  Arrow cluster (AS=24 wide, AH=22 tall, GAP=4 between rows):
    --  -40   Up      (x=46)               bottom=-62
    --  -66   Lt/Rt   (x=20 / x=72)        bottom=-88
    --  -92   Dn      (x=46)               bottom=-114
    --
    --  Step column (x=106, buttons 30×20):
    --  -40   "Step:" label
    --  -54   [1 ]     bottom=-74
    --  -78   [5 ]     bottom=-98
    -- -102   [10]     bottom=-122
    --
    --  [Done] BOTTOMRIGHT(-8, 8)  top=-(150-28)=-122   no overlap
    --  Panel inner bottom: -(150-8)=-142   all buttons clear

    local PW, PH = 170, 150
    local AS, AH = 24, 22    -- arrow button width / height
    local AX     = 46        -- x of Up/Down from panel TOPLEFT
    local GAP    = 4         -- vertical gap between arrow rows

    local p = CreateFrame("Frame", "FlightTimerDemoPanel", UIParent)
    p:SetWidth(PW)
    p:SetHeight(PH)
    p:SetFrameStrata("HIGH")
    p:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    p:SetBackdropColor(0.05, 0.05, 0.08, 0.97)
    p:SetBackdropBorderColor(1.0, 0.8, 0.2, 0.9)
    p:SetPoint("TOP", self.frame, "BOTTOM", 0, -8)
    p:Hide()

    -- Title
    local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -8)
    title:SetText("|cFFFFAA00Demo Mode|r")

    -- Coords
    local coords = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    coords:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -22)
    coords:SetText("x: 0  y: 0")
    coords:SetTextColor(0.4, 1.0, 0.4)
    p.coords = coords

    -- Button factory
    local function makeBtn(label, w, h)
        local b = CreateFrame("Button", nil, p)
        b:SetWidth(w)
        b:SetHeight(h)
        b:SetNormalFontObject(GameFontNormalSmall)
        b:SetText(label)
        b:SetBackdrop({
            bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 8,
            insets = { left=2, right=2, top=2, bottom=2 },
        })
        b:SetBackdropColor(0.12, 0.18, 0.32, 1)
        b:SetBackdropBorderColor(0.4, 0.6, 1.0, 0.8)
        b:SetScript("OnEnter", function(self) self:SetBackdropColor(0.22, 0.32, 0.55, 1) end)
        b:SetScript("OnLeave", function(self) self:SetBackdropColor(0.12, 0.18, 0.32, 1) end)
        return b
    end

    -- Arrow buttons
    local rowUp  = -40
    local rowMid = rowUp  - AH - GAP   -- -66
    local rowDn  = rowMid - AH - GAP   -- -92

    local btnUp    = makeBtn("Up", AS, AH)
    local btnLeft  = makeBtn("Lt", AS, AH)
    local btnRight = makeBtn("Rt", AS, AH)
    local btnDown  = makeBtn("Dn", AS, AH)

    btnUp:SetPoint(   "TOPLEFT", p, "TOPLEFT", AX,          rowUp)
    btnLeft:SetPoint( "TOPLEFT", p, "TOPLEFT", AX - AS - 2, rowMid)
    btnRight:SetPoint("TOPLEFT", p, "TOPLEFT", AX + AS + 2, rowMid)
    btnDown:SetPoint( "TOPLEFT", p, "TOPLEFT", AX,          rowDn)

    btnUp:SetScript(   "OnClick", function() UI:_NudgeFrame( 0,  1) end)
    btnLeft:SetScript( "OnClick", function() UI:_NudgeFrame(-1,  0) end)
    btnRight:SetScript("OnClick", function() UI:_NudgeFrame( 1,  0) end)
    btnDown:SetScript( "OnClick", function() UI:_NudgeFrame( 0, -1) end)

    -- Step selector
    local SX = 106
    local stepLabel = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    stepLabel:SetPoint("TOPLEFT", p, "TOPLEFT", SX, -40)
    stepLabel:SetText("Step:")
    stepLabel:SetTextColor(0.7, 0.7, 0.7)

    self._nudgeStep = 1
    local stepBtns = {}
    local stepDefs = { { n=1, y=-54 }, { n=5, y=-78 }, { n=10, y=-102 } }

    for i, def in ipairs(stepDefs) do
        local b = makeBtn(tostring(def.n), 30, 20)
        b:SetPoint("TOPLEFT", p, "TOPLEFT", SX, def.y)
        b:SetScript("OnClick", function()
            UI._nudgeStep = def.n
            for _, sb in ipairs(stepBtns) do
                sb:SetBackdropBorderColor(0.4, 0.6, 1.0, 0.8)
            end
            b:SetBackdropBorderColor(1.0, 0.8, 0.2, 1.0)
        end)
        stepBtns[i] = b
    end
    stepBtns[1]:SetBackdropBorderColor(1.0, 0.8, 0.2, 1.0)

    -- Done button
    local done = makeBtn("Done", 44, 20)
    done:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -8, 8)
    done:SetBackdropColor(0.10, 0.28, 0.10, 1)
    done:SetBackdropBorderColor(0.3, 0.8, 0.3, 0.9)
    done:SetScript("OnEnter", function(self) self:SetBackdropColor(0.18, 0.42, 0.18, 1) end)
    done:SetScript("OnLeave", function(self) self:SetBackdropColor(0.10, 0.28, 0.10, 1) end)
    done:SetScript("OnClick", function() UI:StopDemo() end)

    self.demoPanel = p
end


-- ---------------------------------------------------------------------------
-- Sound cue
-- ---------------------------------------------------------------------------

-- Sound cues use PlaySound(id) with verified WotLK 3.3.5a integer IDs.
-- PlaySoundFile paths are fragile (server-dependent file layout); integer
-- IDs are embedded in the client and always work.
--
-- To use a CUSTOM sound instead, replace PlaySound(sound) in PlayCue()
-- with PlaySoundFile("Interface\\AddOns\\FlightTimer\\Sounds\\file.wav")
UI.SOUNDS = {
    ReadyCheck  = 8960,   -- the /readycheck ping
    LevelUp     = 569,    -- level-up fanfare
    OrcYell     = 8454,   -- "Lok'tar!"
    BellToll    = 3337,   -- single deep bell toll
}

function UI:PlayCue()
    if not FlightTimer.DB:GetSetting("soundCueEnabled") then return end
    if self.demo then return end
    local sound = self.SOUNDS[FlightTimer.DB:GetSetting("soundCueSound") or "ReadyCheck"]
        or self.SOUNDS.ReadyCheck
    PlaySound(sound)
    FlightTimer:Debug("Sound cue fired: id=" .. tostring(sound))
end

-- ---------------------------------------------------------------------------
-- Per-frame update (driven by the frame's OnUpdate)
-- ---------------------------------------------------------------------------

function UI:OnUpdate(dt)
    if not self.active then return end

    self.elapsed = self.elapsed + dt
    local t   = self.elapsed
    local exp = self.expected

    if exp and exp > 0 then
        -- Known duration: count down and fill the bar.
        local progress  = math.min(t / exp, 1.0)
        local remaining = math.max(0, exp - t)
        self.frame.bar:SetValue(progress)
        self.frame.barText:SetText(FlightTimer:FormatTime(remaining) .. " remaining")

        -- Colour shifts from blue → green as we approach landing.
        local g = 0.20 + 0.50 * progress
        local b = 1.00 - 0.80 * progress
        self.frame.bar:SetStatusBarColor(0.20, g, b, 0.92)

        -- Sound cue when remaining time crosses the configured threshold.
        -- Skip if threshold is "landing" — that fires from FlightTracker instead.
        if not self.soundCueFired then
            local threshold = FlightTimer.DB:GetSetting("soundCueThreshold")
            if type(threshold) == "number" and remaining <= threshold then
                self.soundCueFired = true
                self:PlayCue()
            end
        end
    else
        -- Unknown duration: indeterminate ping-pong fill (10 s cycle).
        local cycle = t % 10
        local pct   = (cycle < 5) and (cycle / 5) or ((10 - cycle) / 5)
        self.frame.bar:SetValue(pct)
        self.frame.barText:SetText(FlightTimer:FormatTime(t) .. " elapsed")
        self.frame.bar:SetStatusBarColor(BAR_CLR[1], BAR_CLR[2], BAR_CLR[3], BAR_CLR[4])
    end
end

-- ---------------------------------------------------------------------------
-- Frame construction
-- ---------------------------------------------------------------------------

function UI:_BuildFrame()
    local f = CreateFrame("Frame", "FlightTimerProgressFrame", UIParent)
    f:SetWidth(W)
    f:SetHeight(H)
    f:SetPoint("TOP", UIParent, "TOP", 0, -180)
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        UI:_SavePosition()
        UI:_UpdateDemoCoords()
    end)
    f:Hide()

    -- Backdrop (WotLK-style panel)
    f:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile     = true, tileSize = 16, edgeSize = 12,
        insets   = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f:SetBackdropColor(BG_CLR[1], BG_CLR[2], BG_CLR[3], BG_CLR[4])
    f:SetBackdropBorderColor(0.4, 0.8, 1.0, 0.8)

    -- Route label (top of frame)
    local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT",  f, "TOPLEFT",  PAD, -5)
    label:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -5)
    label:SetJustifyH("CENTER")
    label:SetText("In Flight...")
    f.label = label

    -- Track background: a plain coloured Texture so it never competes with
    -- the StatusBar draw order. Two StatusBars at the same position sharing
    -- the same texture path have undefined draw order in WotLK 3.3.5a,
    -- which caused the dark track to render on top of the fill bar.
    local trackBG = f:CreateTexture(nil, "BACKGROUND")
    trackBG:SetPoint("BOTTOMLEFT",  f, "BOTTOMLEFT",  PAD,  5)
    trackBG:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 5)
    trackBG:SetHeight(BAR_H)
    trackBG:SetTexture(0.08, 0.08, 0.08, 0.95)

    -- The single StatusBar that fills left-to-right as the flight progresses.
    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetPoint("BOTTOMLEFT",  f, "BOTTOMLEFT",  PAD,  5)
    bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -PAD, 5)
    bar:SetHeight(BAR_H)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(BAR_CLR[1], BAR_CLR[2], BAR_CLR[3], BAR_CLR[4])
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)

    -- Thin highlight stripe on top edge of the bar (cosmetic, OVERLAY so it's
    -- always above the StatusBar texture).
    local shine = bar:CreateTexture(nil, "OVERLAY")
    shine:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    shine:SetPoint("TOPLEFT",  bar, "TOPLEFT",  0,  0)
    shine:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, -BAR_H * 0.5)
    shine:SetAlpha(0.25)

    -- Timer text: parented to bar in OVERLAY so it renders above the StatusBar
    -- fill texture (ARTWORK layer) but stays inside the bar frame's bounds.
    -- Must NOT be parented to f, because child frames always draw over their
    -- parent's fontstrings regardless of layer.
    local barText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    barText:SetAllPoints(bar)
    barText:SetJustifyH("CENTER")
    barText:SetJustifyV("MIDDLE")
    barText:SetText("")

    f.bar     = bar
    f.barText = barText

    -- Wire OnUpdate
    f:SetScript("OnUpdate", function(self, dt)
        UI:OnUpdate(dt)
    end)

    -- Tooltip hint on the frame border
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("FlightTimer", 0.2, 0.8, 1.0)
        GameTooltip:AddLine("Drag to move.", 1, 1, 1)
        if UI.demo then
            GameTooltip:AddLine("|cFFFFAA00Demo mode — /ft demo to exit & save.|r", 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    self.frame = f
end

-- ---------------------------------------------------------------------------
-- Position persistence
-- ---------------------------------------------------------------------------

function UI:_SavePosition()
    local f  = self.frame
    local cx = UIParent:GetWidth()  / 2
    local cy = UIParent:GetHeight() / 2
    local fx, fy = f:GetCenter()
    if not fx then return end
    local ox = math.floor(fx - cx)
    local oy = math.floor(fy - cy)
    FlightTimerDB.uiPos = { x = ox, y = oy }
end

function UI:_RestorePosition()
    local pos = FlightTimerDB and FlightTimerDB.uiPos
    if not pos then return end
    self.frame:ClearAllPoints()
    self.frame:SetPoint("CENTER", UIParent, "CENTER", pos.x, pos.y)
end
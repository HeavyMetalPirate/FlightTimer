-- =============================================================================
-- FlightTimer - RouteUI.lua
-- Two-tab window: Routes browser and Flight Log.
--   Tab 1 – Routes: filterable, scrollable list of known routes
--   Tab 2 – Log:    per-character flight history with character selector
--                   and spend totals in the footer
-- =============================================================================

FlightTimer.RouteUI = {}
local RUI = FlightTimer.RouteUI

-- ---------------------------------------------------------------------------
-- Layout constants
-- ---------------------------------------------------------------------------
local W           = 500
local H           = 520
local TITLE_H     = 24
local FILTER_H    = 32
local TAB_H       = 22
local SCROLLBAR_W = 16
local ROW_PAD     = 6
local LINE_H      = 16
local SETTINGS_H  = 86   -- two settings rows + footer

-- Colours
local FAC_COL = {
    Horde    = { 1.0,  0.27, 0.27 },
    Alliance = { 0.27, 0.53, 1.0  },
}
local ROUTE_COL = { 1.0, 1.0, 0.40 }
local DIM_COL   = { 0.55, 0.55, 0.55 }
local LOG_COL   = { 0.7,  0.85, 1.0  }   -- log entry route colour

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------
RUI.rows    = {}     -- route row pool
RUI.logRows = {}     -- log row pool
RUI.activeTab = 1    -- 1 = Routes, 2 = Log
RUI.logCharKey = nil -- nil = current player

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function RUI:Initialize()
    self:_BuildFrame()
end

function RUI:Toggle()
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self:_ShowTab(self.activeTab)
        self.frame:Show()
    end
end

-- ---------------------------------------------------------------------------
-- Tab switching
-- ---------------------------------------------------------------------------

function RUI:_ShowTab(tab)
    self.activeTab = tab
    if tab == 1 then
        self.routeArea:Show()
        self.logArea:Hide()
        self.filterRow:Show()
        self.tabRoutes:SetBackdropColor(0.20, 0.30, 0.50, 1)
        self.tabLog:SetBackdropColor(0.10, 0.15, 0.28, 1)
        self:Refresh()
    else
        self.routeArea:Hide()
        self.logArea:Show()
        self.filterRow:Hide()
        self.tabRoutes:SetBackdropColor(0.10, 0.15, 0.28, 1)
        self.tabLog:SetBackdropColor(0.20, 0.30, 0.50, 1)
        self:RefreshLog()
    end
end

-- ---------------------------------------------------------------------------
-- Routes tab – data helpers
-- ---------------------------------------------------------------------------

local function filteredRoutes(fromFilter, toFilter)
    local fl = fromFilter and fromFilter:lower() or ""
    local tl = toFilter   and toFilter:lower()   or ""
    local out = {}
    for key, entry in pairs(FlightTimer.DB:GetAllRoutes()) do
        local from, to = FlightTimer.DB:SplitKey(key)
        local hasData = from
            and ((entry.Horde    and (entry.Horde.duration    or entry.Horde.cost))
              or (entry.Alliance and (entry.Alliance.duration or entry.Alliance.cost)))
        local fromOk = fl == "" or (from and from:lower():find(fl, 1, true))
        local toOk   = tl == "" or (to   and to:lower():find(tl, 1, true))
        if hasData and fromOk and toOk then
            out[#out + 1] = { key = key, entry = entry, from = from, to = to }
        end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

local function countFactionLines(entry)
    local n = 0
    if entry.Horde    and (entry.Horde.duration    or entry.Horde.cost)   then n = n + 1 end
    if entry.Alliance and (entry.Alliance.duration or entry.Alliance.cost) then n = n + 1 end
    return n
end

local function blockHeight(entry)
    return ROW_PAD + LINE_H + countFactionLines(entry) * LINE_H + ROW_PAD
end

-- ---------------------------------------------------------------------------
-- Routes tab – Refresh
-- ---------------------------------------------------------------------------

function RUI:Refresh()
    if self.activeTab ~= 1 then return end
    local fromFilter = FlightTimer:Trim(self.fromBox:GetText())
    local toFilter   = FlightTimer:Trim(self.toBox:GetText())
    local routes     = filteredRoutes(fromFilter, toFilter)

    for _, row in ipairs(self.rows) do row.frame:Hide() end

    local totalH = 0
    for _, r in ipairs(routes) do totalH = totalH + blockHeight(r.entry) end
    totalH = math.max(totalH, self.routeScrollFrame:GetHeight())
    self.routeContent:SetHeight(totalH)

    local scrollRange = math.max(0, totalH - self.routeScrollFrame:GetHeight())
    self.routeScrollBar:SetMinMaxValues(0, scrollRange)
    if self.routeScrollBar:GetValue() > scrollRange then
        self.routeScrollBar:SetValue(scrollRange)
    end

    local y = 0
    for i, r in ipairs(routes) do
        local row = self:_GetRouteRow(i)
        self:_FillRouteRow(row, r.key, r.entry, y)
        y = y + blockHeight(r.entry)
    end

    local _, h, a = FlightTimer.DB:Count()
    self.footer:SetText(string.format("%d route(s)  |cFFFF4444%dH|r  |cFF4488FF%dA|r", #routes, h, a))
end

-- ---------------------------------------------------------------------------
-- Routes tab – row pool
-- ---------------------------------------------------------------------------

function RUI:_GetRouteRow(index)
    if not self.rows[index] then self.rows[index] = self:_BuildRouteRow(index) end
    return self.rows[index]
end

function RUI:_BuildRouteRow(index)
    local f = CreateFrame("Frame", nil, self.routeContent)
    f:SetPoint("TOPLEFT",  self.routeContent, "TOPLEFT",  0, 0)
    f:SetPoint("TOPRIGHT", self.routeContent, "TOPRIGHT", 0, 0)
    f:SetHeight(60)

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if index % 2 == 0 then bg:SetTexture(0.10, 0.10, 0.14, 0.85)
    else                    bg:SetTexture(0.07, 0.07, 0.10, 0.85) end

    local sep = f:CreateTexture(nil, "BORDER")
    sep:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    sep:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    sep:SetHeight(1)
    sep:SetTexture(0.25, 0.25, 0.35, 0.8)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -ROW_PAD)
    title:SetJustifyH("LEFT")
    title:SetTextColor(ROUTE_COL[1], ROUTE_COL[2], ROUTE_COL[3])

    local fLines = {}
    for j = 1, 2 do
        local fl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fl:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -(ROW_PAD + LINE_H * j))
        fl:SetJustifyH("LEFT")
        fl:Hide()
        fLines[j] = fl
    end

    f:Hide()
    return { frame = f, title = title, fLines = fLines }
end

local function factionText(data)
    local dur = data.duration and FlightTimer:FormatTime(data.duration) or "?:??  (not yet flown)"
    local cost = "?"
    if data.cost then
        local g = math.floor(data.cost / 10000)
        local s = math.floor((data.cost % 10000) / 100)
        local c = data.cost % 100
        local parts = {}
        if g > 0 then parts[#parts+1] = g.."g" end
        if s > 0 then parts[#parts+1] = s.."s" end
        if c > 0 then parts[#parts+1] = c.."c" end
        cost = #parts > 0 and table.concat(parts, " ") or "Free"
    end
    local age = data.lastSeen and ("  "..date("(%m-%d)", data.lastSeen)) or ""
    return dur.."  •  "..cost..age
end

function RUI:_FillRouteRow(row, key, entry, yOffset)
    local h = blockHeight(entry)
    local f = row.frame
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",  self.routeContent, "TOPLEFT",  0, -yOffset)
    f:SetPoint("TOPRIGHT", self.routeContent, "TOPRIGHT", 0, -yOffset)
    f:SetHeight(h)
    row.title:SetText(key)

    local lineIdx = 0
    for _, faction in ipairs({ "Horde", "Alliance" }) do
        local d = entry[faction]
        if d and (d.duration or d.cost) then
            lineIdx = lineIdx + 1
            local fl  = row.fLines[lineIdx]
            local col = FAC_COL[faction]
            fl:SetText("["..faction:sub(1,1).."]  "..factionText(d))
            fl:SetTextColor(col[1], col[2], col[3])
            fl:Show()
        end
    end
    for j = lineIdx + 1, 2 do row.fLines[j]:Hide() end
    f:Show()
end

-- ---------------------------------------------------------------------------
-- Log tab – Refresh
-- ---------------------------------------------------------------------------

function RUI:RefreshLog()
    if self.activeTab ~= 2 then return end

    local charKey = self.logCharKey or FlightTimer.DB:CharKey()
    local log     = FlightTimer.DB:GetLog(charKey)
    local spend   = FlightTimer.DB:GetSpend(charKey)

    -- Update character label
    self.logCharLabel:SetText("|cFFFFFF00"..charKey.."|r")

    -- Spend footer
    self.footer:SetText(string.format(
        "Session: %s  |  All-time: %s",
        FlightTimer:FormatMoney(spend.session),
        FlightTimer:FormatMoney(spend.allTime)
    ))

    for _, row in ipairs(self.logRows) do row.frame:Hide() end

    local LOG_ROW_H = ROW_PAD + LINE_H * 2 + ROW_PAD
    local totalH = math.max(#log * LOG_ROW_H, self.logScrollFrame:GetHeight())
    self.logContent:SetHeight(totalH)

    local scrollRange = math.max(0, totalH - self.logScrollFrame:GetHeight())
    self.logScrollBar:SetMinMaxValues(0, scrollRange)
    if self.logScrollBar:GetValue() > scrollRange then
        self.logScrollBar:SetValue(scrollRange)
    end

    for i, entry in ipairs(log) do
        local row = self:_GetLogRow(i)
        self:_FillLogRow(row, entry, (i-1) * LOG_ROW_H)
    end
end

-- ---------------------------------------------------------------------------
-- Log tab – row pool
-- ---------------------------------------------------------------------------

function RUI:_GetLogRow(index)
    if not self.logRows[index] then self.logRows[index] = self:_BuildLogRow(index) end
    return self.logRows[index]
end

function RUI:_BuildLogRow(index)
    local f = CreateFrame("Frame", nil, self.logContent)
    f:SetPoint("TOPLEFT",  self.logContent, "TOPLEFT",  0, 0)
    f:SetPoint("TOPRIGHT", self.logContent, "TOPRIGHT", 0, 0)
    f:SetHeight(40)

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    if index % 2 == 0 then bg:SetTexture(0.10, 0.10, 0.14, 0.85)
    else                    bg:SetTexture(0.07, 0.07, 0.10, 0.85) end

    local sep = f:CreateTexture(nil, "BORDER")
    sep:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    sep:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    sep:SetHeight(1)
    sep:SetTexture(0.20, 0.20, 0.30, 0.8)

    -- Line 1: route name + faction tag
    local route = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    route:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -ROW_PAD)
    route:SetJustifyH("LEFT")
    route:SetTextColor(LOG_COL[1], LOG_COL[2], LOG_COL[3])

    -- Line 2: duration, cost, timestamp
    local detail = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    detail:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -(ROW_PAD + LINE_H))
    detail:SetJustifyH("LEFT")
    detail:SetTextColor(0.75, 0.75, 0.75)

    f:Hide()
    return { frame = f, route = route, detail = detail }
end

function RUI:_FillLogRow(row, entry, yOffset)
    local LOG_ROW_H = ROW_PAD + LINE_H * 2 + ROW_PAD
    local f = row.frame
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT",  self.logContent, "TOPLEFT",  0, -yOffset)
    f:SetPoint("TOPRIGHT", self.logContent, "TOPRIGHT", 0, -yOffset)
    f:SetHeight(LOG_ROW_H)

    local facCol = FAC_COL[entry.faction] or { 0.8, 0.8, 0.8 }
    local facTag = entry.faction and ("|cFF"
        ..string.format("%02X%02X%02X",
            math.floor(facCol[1]*255),
            math.floor(facCol[2]*255),
            math.floor(facCol[3]*255))
        .."["..entry.faction:sub(1,1).."]|r  ") or ""

    row.route:SetText(facTag..(entry.from or "?").." -> "..(entry.to or "?"))

    local durStr  = FlightTimer:FormatTime(entry.duration)
    local costStr = FlightTimer:FormatMoney(entry.cost)
    local tsStr   = entry.timestamp and date("%m-%d %H:%M", entry.timestamp) or "?"
    row.detail:SetText(durStr.."  •  "..costStr.."  •  "..tsStr)

    f:Show()
end

-- ---------------------------------------------------------------------------
-- Frame construction
-- ---------------------------------------------------------------------------

function RUI:_BuildFrame()
    local f = CreateFrame("Frame", "FlightTimerRouteFrame", UIParent)
    f:SetWidth(W)
    f:SetHeight(H)
    f:SetPoint("CENTER", UIParent, "CENTER")
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop",  f.StopMovingOrSizing)
    f:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
    f:SetBackdropBorderColor(0.4, 0.6, 1.0, 0.9)
    f:Hide()
    self.frame = f

    -- ---- Title bar -------------------------------------------------------
    local titleBar = f:CreateTexture(nil, "BACKGROUND")
    titleBar:SetPoint("TOPLEFT",  f, "TOPLEFT",  5, -5)
    titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5, -5)
    titleBar:SetHeight(TITLE_H)
    titleBar:SetTexture(0.15, 0.25, 0.45, 0.9)

    local titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    titleText:SetText("|cFF33CCFFFlightTimer|r  -  Route Browser")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", 2, 2)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- ---- Tab buttons -----------------------------------------------------
    local tabY = -(TITLE_H + 6)

    local tabRoutes = self:_MakeButton(f, "Routes", 80, TAB_H)
    tabRoutes:SetPoint("TOPLEFT", f, "TOPLEFT", 8, tabY)
    tabRoutes:SetScript("OnClick", function() RUI:_ShowTab(1) end)
    tabRoutes:SetBackdropColor(0.20, 0.30, 0.50, 1)   -- active by default
    self.tabRoutes = tabRoutes

    local tabLog = self:_MakeButton(f, "Flight Log", 80, TAB_H)
    tabLog:SetPoint("LEFT", tabRoutes, "RIGHT", 4, 0)
    tabLog:SetScript("OnClick", function() RUI:_ShowTab(2) end)
    self.tabLog = tabLog

    -- ---- Filter row (Routes tab only) ------------------------------------
    local filterRow = CreateFrame("Frame", nil, f)
    filterRow:SetPoint("TOPLEFT",  f, "TOPLEFT",  8,  tabY - TAB_H - 4)
    filterRow:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, tabY - TAB_H - 4)
    filterRow:SetHeight(FILTER_H)
    self.filterRow = filterRow

    local fromLabel = filterRow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fromLabel:SetPoint("LEFT", filterRow, "LEFT", 0, 0)
    fromLabel:SetText("From:")
    fromLabel:SetTextColor(0.8, 0.8, 0.8)

    local fromBox = self:_MakeEditBox(filterRow, 150, 20)
    fromBox:SetPoint("LEFT", fromLabel, "RIGHT", 6, 0)
    fromBox:SetScript("OnTextChanged", function() RUI:Refresh() end)
    self.fromBox = fromBox

    local toLabel = filterRow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    toLabel:SetPoint("LEFT", fromBox, "RIGHT", 14, 0)
    toLabel:SetText("To:")
    toLabel:SetTextColor(0.8, 0.8, 0.8)

    local toBox = self:_MakeEditBox(filterRow, 150, 20)
    toBox:SetPoint("LEFT", toLabel, "RIGHT", 6, 0)
    toBox:SetScript("OnTextChanged", function() RUI:Refresh() end)
    self.toBox = toBox

    local clearBtn = self:_MakeButton(filterRow, "Clear", 48, 20)
    clearBtn:SetPoint("LEFT", toBox, "RIGHT", 8, 0)
    clearBtn:SetScript("OnClick", function()
        fromBox:SetText("")
        toBox:SetText("")
        fromBox:ClearFocus()
        toBox:ClearFocus()
        RUI:Refresh()
    end)

    -- ---- Shared content area top/bottom ----------------------------------
    -- Both tabs share the same vertical region; each has its own ScrollFrame.
    local contentTop    = tabY - TAB_H - FILTER_H - 6
    local contentBottom = SETTINGS_H

    -- ---- Routes scrollable area ------------------------------------------
    local routeArea = CreateFrame("Frame", nil, f)
    routeArea:SetPoint("TOPLEFT",     f, "TOPLEFT",  5,                     contentTop)
    routeArea:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(5 + SCROLLBAR_W + 4), contentBottom)
    self.routeArea = routeArea

    local routeScrollFrame = CreateFrame("ScrollFrame", nil, routeArea)
    routeScrollFrame:SetAllPoints(routeArea)
    self.routeScrollFrame = routeScrollFrame

    local routeContent = CreateFrame("Frame", nil, routeScrollFrame)
    routeContent:SetWidth(routeScrollFrame:GetWidth())
    routeContent:SetHeight(400)
    routeScrollFrame:SetScrollChild(routeContent)
    self.routeContent = routeContent

    local routeScrollBar = self:_MakeScrollBar(f, routeScrollFrame, contentTop, contentBottom)
    self.routeScrollBar = routeScrollBar

    routeScrollFrame:EnableMouseWheel(true)
    routeScrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local cur = routeScrollBar:GetValue()
        local mn, mx = routeScrollBar:GetMinMaxValues()
        routeScrollBar:SetValue(math.max(mn, math.min(mx, cur - delta * LINE_H * 3)))
    end)

    -- ---- Log scrollable area ---------------------------------------------
    local logArea = CreateFrame("Frame", nil, f)
    logArea:SetPoint("TOPLEFT",     f, "TOPLEFT",  5,                     contentTop)
    logArea:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(5 + SCROLLBAR_W + 4), contentBottom)
    logArea:Hide()
    self.logArea = logArea

    -- Character selector row inside log area
    local charRow = CreateFrame("Frame", nil, logArea)
    charRow:SetPoint("TOPLEFT",  logArea, "TOPLEFT",  0,  0)
    charRow:SetPoint("TOPRIGHT", logArea, "TOPRIGHT", 0,  0)
    charRow:SetHeight(20)

    local charLabelStatic = charRow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    charLabelStatic:SetPoint("LEFT", charRow, "LEFT", 4, 0)
    charLabelStatic:SetText("Char:")
    charLabelStatic:SetTextColor(0.7, 0.7, 0.7)

    local charLabel = charRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    charLabel:SetPoint("LEFT", charLabelStatic, "RIGHT", 6, 0)
    charLabel:SetText("")
    self.logCharLabel = charLabel

    local prevBtn = self:_MakeButton(charRow, "<", 20, 18)
    prevBtn:SetPoint("RIGHT", charRow, "RIGHT", -28, 0)
    prevBtn:SetScript("OnClick", function() RUI:_CycleLogChar(-1) end)

    local nextBtn = self:_MakeButton(charRow, ">", 20, 18)
    nextBtn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
    nextBtn:SetScript("OnClick", function() RUI:_CycleLogChar(1) end)

    local logScrollFrame = CreateFrame("ScrollFrame", nil, logArea)
    logScrollFrame:SetPoint("TOPLEFT",     logArea, "TOPLEFT",  0,  -22)
    logScrollFrame:SetPoint("BOTTOMRIGHT", logArea, "BOTTOMRIGHT", 0, 0)
    self.logScrollFrame = logScrollFrame

    local logContent = CreateFrame("Frame", nil, logScrollFrame)
    logContent:SetWidth(logScrollFrame:GetWidth())
    logContent:SetHeight(400)
    logScrollFrame:SetScrollChild(logContent)
    self.logContent = logContent

    local logScrollBar = self:_MakeScrollBar(f, logScrollFrame, contentTop + 22, contentBottom)
    self.logScrollBar = logScrollBar

    logScrollFrame:EnableMouseWheel(true)
    logScrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local cur = logScrollBar:GetValue()
        local mn, mx = logScrollBar:GetMinMaxValues()
        logScrollBar:SetValue(math.max(mn, math.min(mx, cur - delta * LINE_H * 3)))
    end)

    -- ---- Settings section ------------------------------------------------
    -- All controls anchored absolutely from BOTTOMLEFT of the frame.
    -- UICheckButtonTemplate is 26px tall; anchoring at S1/S2 aligns their
    -- bottoms with the row baseline, which visually centres them next to
    -- 18-20px tall buttons.
    --
    --  Divider                               y = contentBottom - 2
    --
    --  Row 1  baseline = contentBottom - 24
    --    x=10   "Settings:"
    --    x=66   [cb] Debug mode        right ≈ 158
    --    x=172  [cb] Arrival quips     right ≈ 270
    --    x=284  [Demo bar] 68px        right ≈ 352
    --
    --  Row 2  baseline = contentBottom - 52
    --    x=10   [cb] Sound cue         right ≈ 88
    --    x=95   "at:"
    --    x=117  [10s]=34  [30s]=34  [60s]=34  [Land]=44  (3px gaps)
    --           ends at x=271
    --    x=282  "Sound:"              right ≈ 324
    --    x=328  ReadyCheck display    right ≈ 400
    --    x=404  [<] 20px  x=428 [>]  right ≈ 448  ✓

    local S1 = contentBottom - 24
    local S2 = contentBottom - 52

    local settingsDiv = f:CreateTexture(nil, "BORDER")
    settingsDiv:SetPoint("BOTTOMLEFT",  f, "BOTTOMLEFT",  5, contentBottom - 2)
    settingsDiv:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -5, contentBottom - 2)
    settingsDiv:SetHeight(1)
    settingsDiv:SetTexture(0.3, 0.5, 0.8, 0.4)

    -- Row 1 ----------------------------------------------------------------
    local settingsLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    settingsLabel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, S1 + 5)
    settingsLabel:SetText("Settings:")
    settingsLabel:SetTextColor(DIM_COL[1], DIM_COL[2], DIM_COL[3])

    local cbDebug = self:_MakeCheckbox(f, "Debug mode",
        FlightTimer.DB:GetSetting("debug"),
        function(v) FlightTimer.DB:SetSetting("debug", v) end)
    cbDebug:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 66, S1)
    self.cbDebug = cbDebug

    local cbFunny = self:_MakeCheckbox(f, "Arrival quips",
        FlightTimer.DB:GetSetting("funnyMessages"),
        function(v) FlightTimer.DB:SetSetting("funnyMessages", v) end)
    cbFunny:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 172, S1)
    self.cbFunny = cbFunny

    local demoBtn = self:_MakeButton(f, "Demo bar", 68, 20)
    demoBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 284, S1)
    demoBtn:SetScript("OnClick", function() FlightTimer.UI:ToggleDemo() end)
    demoBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Demo / Config mode", 1, 1, 1)
        GameTooltip:AddLine("Shows the flight bar with fake data so you can position it.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    demoBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.demoBtn = demoBtn

    local cbMissing = self:_MakeCheckbox(f, "Show missing",
        FlightTimer.DB:GetSetting("showMissingRoutes"),
        function(v) FlightTimer.DB:SetSetting("showMissingRoutes", v) end)
    cbMissing:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 362, S1)
    self.cbMissing = cbMissing

    -- Row 2 ----------------------------------------------------------------
    local cbSound = self:_MakeCheckbox(f, "Sound cue",
        FlightTimer.DB:GetSetting("soundCueEnabled"),
        function(v) FlightTimer.DB:SetSetting("soundCueEnabled", v) end)
    cbSound:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, S2)
    self.cbSound = cbSound

    local threshLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    threshLabel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 95, S2 + 5)
    threshLabel:SetText("at:")
    threshLabel:SetTextColor(0.7, 0.7, 0.7)

    -- 10s / 30s / 60s / Land are mutually exclusive timing options.
    local threshBtns = {}
    local threshDefs = {
        { n=10,        label="10s",  w=34, x=117 },
        { n=30,        label="30s",  w=34, x=155 },
        { n=60,        label="60s",  w=34, x=193 },
        { n="landing", label="Land", w=44, x=231 },
    }

    local function updateThreshHighlight()
        local cur = FlightTimer.DB:GetSetting("soundCueThreshold")
        for _, tb in ipairs(threshBtns) do
            local active = (tb.n == cur)
            tb.btn:SetBackdropBorderColor(
                active and 1.0 or 0.4,
                active and 0.8 or 0.6,
                active and 0.2 or 1.0,
                1.0)
        end
    end

    for _, def in ipairs(threshDefs) do
        local b = self:_MakeButton(f, def.label, def.w, 18)
        b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", def.x, S2)
        local n = def.n
        b:SetScript("OnClick", function()
            FlightTimer.DB:SetSetting("soundCueThreshold", n)
            updateThreshHighlight()
        end)
        threshBtns[#threshBtns + 1] = { btn = b, n = n }
    end
    updateThreshHighlight()

    local soundLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    soundLabel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 282, S2 + 5)
    soundLabel:SetText("Sound:")
    soundLabel:SetTextColor(0.7, 0.7, 0.7)

    local soundNames = { "ReadyCheck", "LevelUp", "OrcYell", "BellToll" }
    local soundDisplay = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    soundDisplay:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 328, S2 + 5)
    soundDisplay:SetText(FlightTimer.DB:GetSetting("soundCueSound") or "ReadyCheck")
    soundDisplay:SetTextColor(0.4, 1.0, 0.4)
    self.soundDisplay = soundDisplay

    local soundPrev = self:_MakeButton(f, "<", 20, 18)
    soundPrev:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 404, S2)
    local soundNext = self:_MakeButton(f, ">", 20, 18)
    soundNext:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 428, S2)

    local function cycleSound(dir)
        local cur = FlightTimer.DB:GetSetting("soundCueSound") or "ReadyCheck"
        local idx = 1
        for i, n in ipairs(soundNames) do if n == cur then idx = i break end end
        idx = ((idx - 1 + dir) % #soundNames) + 1
        local newName = soundNames[idx]
        FlightTimer.DB:SetSetting("soundCueSound", newName)
        soundDisplay:SetText(newName)
        FlightTimer.UI:PlayCue()
    end

    soundPrev:SetScript("OnClick", function() cycleSound(-1) end)
    soundNext:SetScript("OnClick", function() cycleSound( 1) end)

    -- ---- Footer ----------------------------------------------------------
    local footer = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 8)
    footer:SetTextColor(DIM_COL[1], DIM_COL[2], DIM_COL[3])
    footer:SetText("")
    self.footer = footer

    f:SetScript("OnShow", function()
        RUI.cbDebug:SetChecked(FlightTimer.DB:GetSetting("debug"))
        RUI.cbFunny:SetChecked(FlightTimer.DB:GetSetting("funnyMessages"))
        RUI.cbSound:SetChecked(FlightTimer.DB:GetSetting("soundCueEnabled"))
        RUI.cbMissing:SetChecked(FlightTimer.DB:GetSetting("showMissingRoutes"))
        RUI.soundDisplay:SetText(FlightTimer.DB:GetSetting("soundCueSound") or "ReadyCheck")
        updateThreshHighlight()
        RUI:_ShowTab(RUI.activeTab)
    end)
end


-- ---------------------------------------------------------------------------
-- Character cycling for log tab
-- ---------------------------------------------------------------------------

function RUI:_CycleLogChar(dir)
    local keys    = FlightTimer.DB:GetAllCharKeys()
    if #keys == 0 then return end
    local current = self.logCharKey or FlightTimer.DB:CharKey()
    local idx     = 1
    for i, k in ipairs(keys) do
        if k == current then idx = i break end
    end
    idx = ((idx - 1 + dir) % #keys) + 1
    self.logCharKey = keys[idx]
    self:RefreshLog()
end

-- ---------------------------------------------------------------------------
-- Shared scrollbar builder
-- ---------------------------------------------------------------------------

function RUI:_MakeScrollBar(parent, scrollFrame, topY, bottomY)
    local sb = CreateFrame("Slider", nil, parent)
    sb:SetPoint("TOPLEFT",    scrollFrame, "TOPRIGHT",    4, -16)
    sb:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", 4,  16)
    sb:SetWidth(SCROLLBAR_W)
    sb:SetOrientation("VERTICAL")
    sb:SetMinMaxValues(0, 0)
    sb:SetValueStep(LINE_H)
    sb:SetValue(0)

    local track = sb:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(sb)
    track:SetTexture("Interface\\Buttons\\UI-SliderBar-Background")
    track:SetTexCoord(0, 0.5, 0, 1)

    local thumb = sb:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Vertical")
    thumb:SetWidth(SCROLLBAR_W + 4)
    thumb:SetHeight(24)
    sb:SetThumbTexture(thumb)

    sb:SetScript("OnValueChanged", function(self, val)
        scrollFrame:SetVerticalScroll(val)
    end)
    return sb
end

-- ---------------------------------------------------------------------------
-- Widget helpers
-- ---------------------------------------------------------------------------

function RUI:_MakeEditBox(parent, width, height)
    local eb = CreateFrame("EditBox", nil, parent)
    eb:SetWidth(width)
    eb:SetHeight(height)
    eb:SetAutoFocus(false)
    eb:SetFontObject(GameFontHighlightSmall)
    eb:SetMaxLetters(64)
    eb:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        RUI:Refresh()
    end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb:SetBackdrop({
        bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    eb:SetBackdropColor(0.06, 0.06, 0.09, 0.95)
    eb:SetBackdropBorderColor(0.4, 0.6, 1.0, 0.7)
    eb:SetTextInsets(4, 4, 2, 2)
    return eb
end

function RUI:_MakeButton(parent, text, width, height)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetWidth(width)
    btn:SetHeight(height)
    btn:SetNormalFontObject(GameFontNormalSmall)
    btn:SetText(text)
    btn:SetBackdrop({
        bgFile   = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    btn:SetBackdropColor(0.10, 0.15, 0.28, 1)
    btn:SetBackdropBorderColor(0.4, 0.6, 1.0, 0.7)
    btn:SetScript("OnEnter", function(self) self:SetBackdropColor(0.20, 0.30, 0.50, 0.95) end)
    btn:SetScript("OnLeave", function(self) self:SetBackdropColor(0.10, 0.15, 0.28, 1) end)
    return btn
end

function RUI:_MakeCheckbox(parent, label, initialValue, onChange)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetWidth(20)
    cb:SetHeight(20)
    cb:SetChecked(initialValue and true or false)
    cb:SetScript("OnClick", function(self)
        onChange(self:GetChecked() and true or false)
    end)
    local lbl = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    lbl:SetText(label)
    lbl:SetTextColor(0.85, 0.85, 0.85)
    cb:SetHitRectInsets(0, -(lbl:GetStringWidth() + 2), 0, 0)
    return cb
end
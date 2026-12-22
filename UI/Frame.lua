local _, ns = ...
local Compat, Data, UI = ns.Compat, ns.Data, ns.UI
local C, Tint = UI.C, UI.Tint

-- The main window, with tabs along the bottom, and the helpers the tabs share. Each tab file
-- registers itself with UI:AddTab. How it all looks is in Theme.lua.

local WIDTH, HEIGHT = 800, 542
local MARGIN, HEADER = 20, 66
local TAB_HEIGHT, TAB_GAP = 34, 5
UI.CONTENT_WIDTH = WIDTH - 2 * MARGIN
UI.CONTENT_HEIGHT = HEIGHT - HEADER - MARGIN
local tabs = {}               -- { label, icon, build = fn(content), refresh = fn(content), count = fn(), content, button }
local frame
local currentTab

------------------------------------------------------------------------
-- Shared helpers for the tabs
------------------------------------------------------------------------

UI.CROWN = UI.Glyph("crown")

local function Dot(r, g, b)
    return ("|T%sdisc:8:8:0:0:64:64:0:64:0:64:%d:%d:%d|t"):format(UI.ART, r, g, b)
end
UI.ONLINE_DOT = Dot(90, 220, 100)
UI.OFFLINE_DOT = Dot(84, 78, 74)
UI.STAR = ("|T%sstar:9:9:0:0:32:32:0:32:0:32:255:216:120|t"):format(UI.ART) -- our own characters

-- Data:King() looks through every member, and a refresh draws dozens of names: work it out
-- once per frame.
local king, kingFrame
local function CurrentKing()
    local now = GetTime()
    if kingFrame ~= now then king, kingFrame = Data:King(), now end
    return king
end

-- Class-coloured name, with the crown for the King of the Hill and a star for our own characters.
function UI.Name(key, plain)
    local text = Compat.ClassColorCode(Data:ClassOf(key)) .. Compat.DisplayName(key) .. "|r"
    if plain then return text end
    if CurrentKing() == key then text = UI.CROWN .. " " .. text end
    if Data.db.myChars[key] then text = text .. " " .. UI.STAR end
    return text
end

function UI.Record(w, l)
    return Tint(w, "good") .. Tint(" - ", "faint") .. Tint(l, "bad")
end

function UI.WinPct(e)
    local total = e.w + e.l
    return total > 0 and e.w / total or 0
end

function UI.PctText(e)
    if e.w + e.l == 0 then return "-" end
    return ("%d%%"):format(math.floor(UI.WinPct(e) * 100 + 0.5))
end

function UI.StreakText(streak)
    if streak > 0 then return Tint("W" .. streak, "good") end
    if streak < 0 then return Tint("L" .. -streak, "bad") end
    return Tint("-", "faint")
end

function UI.Ago(t)
    if not t or t == 0 then return "never" end
    local s = math.max(0, Compat.Now() - t)
    if s < 60 then return "just now" end
    if s < 3600 then return ("%d min ago"):format(math.floor(s / 60)) end
    if s < 86400 then return ("%d h ago"):format(math.floor(s / 3600)) end
    local days = math.floor(s / 86400)
    return ("%d day%s ago"):format(days, days == 1 and "" or "s")
end

-- Nemesis (beats you most), victim (you beat most) and rival (fought most), as
-- { key, w, l } or nil. Ties go by name, so they don't swap places between refreshes.
function UI.Rivals(e)
    local opponents = {}
    for opp in pairs(e.h2h) do opponents[#opponents + 1] = opp end
    table.sort(opponents)
    local nemesis, victim, rival
    for _, opp in ipairs(opponents) do
        local r = e.h2h[opp]
        local item = { key = opp, w = r.w, l = r.l }
        if r.l > 0 and (not nemesis or r.l > nemesis.l or (r.l == nemesis.l and r.w < nemesis.w)) then nemesis = item end
        if r.w > 0 and (not victim or r.w > victim.w or (r.w == victim.w and r.l < victim.l)) then victim = item end
        if not rival or r.w + r.l > rival.w + rival.l then rival = item end
    end
    return nemesis, victim, rival
end

local function SortValue(item, sortKey)
    local e = item.e
    if sortKey == "pct" then return UI.WinPct(e) end
    if sortKey == "name" then return item.key end
    if sortKey == "badges" then return ns.Badges.Count(e) end
    return e[sortKey] or 0
end

-- Members with the addon, sorted. Uses the ladder's sort unless one is given.
function UI:BuildList(sortKey, desc)
    local list = {}
    local entries = Data:Entries()
    for _, key in ipairs(Data:Members()) do
        list[#list + 1] = { key = key, e = entries[key] }
    end
    if not sortKey then
        sortKey, desc = Data.settings.sortKey, Data.settings.sortDesc
    end
    table.sort(list, function(a, b)
        local va, vb = SortValue(a, sortKey), SortValue(b, sortKey)
        if va ~= vb then
            if desc then return va > vb end
            return va < vb
        end
        if a.e.rating ~= b.e.rating then return a.e.rating > b.e.rating end
        if a.e.w ~= b.e.w then return a.e.w > b.e.w end
        return a.key < b.key
    end)
    return list
end

-- Quiet status line at the bottom of a tab.
function UI.CreateFooter(content, y)
    local footer = UI.Text(content, "GameFontHighlightSmall", C.muted)
    footer:SetPoint("BOTTOMLEFT", 2, y or 2)
    footer:SetPoint("BOTTOMRIGHT", -2, y or 2)
    return footer
end

-- Hover text for the buttons that settle a bet, in the Bets and Tournament tabs.
UI.PAY_TIP = "Fills in a trade if they're next to you, or a mail if you're at a mailbox. You still click Trade or Send yourself."
UI.GOT_IT_TIP = "Click once they've paid you. It marks the payment as done for everyone."

-- What a bet's status looks like, in the Bets and Tournament tabs: text and colour.
UI.BET_STATUS = {
    pay       = { "To pay", C.warn },
    incoming  = { "Incoming", C.good },
    challenge = { "Challenge", C.ember },
    accepted  = { "Accepted", C.info },
    declined  = { "Declined", C.muted },
    cancelled = { "Cancelled", C.muted },
    open      = { "Open", C.bone },
    locked    = { "Live", C.info },
    waiting   = { "Waiting", C.muted },
    settled   = { "Unpaid", C.warn },
    paid      = { "Paid", C.good },
    void      = { "Void", C.muted },
    expired   = { "Expired", C.muted },
}

-- Which button style an action on a bet gets (iron if it's not here).
UI.ACTION_STYLE = { Accept = "blood", Pay = "blood", ["Got it"] = "blood", Bet = "blood" }

-- Adds a status label and an action button to every row of a table with "status" and "action"
-- columns. row.pill:Set(...) and row.button.
function UI.AddBetWidgets(tbl, onClick)
    local cols = {}
    for _, col in ipairs(tbl.columns) do cols[col.key] = col end
    for _, row in ipairs(tbl.rows) do
        UI.SetColor(row.selectedTex, C.blood, 0.36) -- several can be marked at once here
        if cols.status then
            row.pill = UI.Pill(row, cols.status.width - 4)
            row.pill:SetPoint("LEFT", cols.status.x, 0)
        end
        row.button = UI.Button(row, "", cols.action.width, function(self)
            local item = self:GetParent().item
            if item then onClick(item) end
        end)
        row.button:SetHeight(20)
        row.button:SetPoint("LEFT", cols.action.x, 0)
    end
end

-- Shows errors from an action in chat.
function UI.Report(ok, err)
    if not ok and err then ns.Print("|cffff4040" .. err .. "|r") end
    return ok
end

------------------------------------------------------------------------
-- Window and tabs
------------------------------------------------------------------------

-- icon is a white glyph in Art\. count, if given, returns how many things on the tab are
-- waiting on us; the tab shows it.
function UI:AddTab(label, icon, build, refresh, count)
    table.insert(tabs, { label = label, icon = icon, build = build, refresh = refresh, count = count })
end

local function UpdateTabCounts()
    for _, tab in ipairs(tabs) do
        local n = (tab.count and Data.guild) and tab.count() or 0
        if tab.button then
            tab.button.count:SetText(n > 99 and "99" or n)
            tab.button.bubble:SetShown(n > 0)
        end
    end
end

local function PaintTab(button)
    local on, hot = button.selected, button.hover
    UI.SetColor(button.fill, on and { 0.62, 0.11, 0.085 } or hot and { 0.42, 0.37, 0.34 } or { 0.29, 0.26, 0.25 })
    UI.SetColor(button.edge, on and { 0.95, 0.45, 0.34 } or C.iron, on and 0.9 or 0.7)
    local color = (on or hot) and C.bone or C.muted
    button.label:SetTextColor(unpack(color))
    UI.SetColor(button.icon, color)
end

local function CreateTab(i, tab, width)
    local button = CreateFrame("Button", "DuelLadderFrameTab" .. i, frame)
    button:SetSize(width, TAB_HEIGHT)
    button:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", MARGIN + (i - 1) * (width + TAB_GAP), 3)
    button.fill = UI.Texture(button, "BACKGROUND", "tab")
    button.edge = UI.Texture(button, "BORDER", "tab_edge")
    for _, tex in ipairs({ button.fill, button.edge }) do
        tex:SetAllPoints()
        if i % 2 == 0 then tex:SetTexCoord(1, 0, 0, 1) end -- mirrored, so the tears aren't all the same
    end

    button.label = UI.Text(button, "GameFontNormal", nil, "CENTER")
    button.label:SetPoint("CENTER", 11, -1)
    button:SetFontString(button.label)
    button:SetText(tab.label)
    button.icon = UI.Texture(button, "ARTWORK", tab.icon, C.muted)
    button.icon:SetSize(18, 18)
    button.icon:SetPoint("RIGHT", button.label, "LEFT", -6, 0)

    -- How many things there are waiting on us.
    button.bubble = CreateFrame("Frame", nil, button)
    button.bubble:SetSize(18, 18)
    button.bubble:SetPoint("LEFT", button.label, "RIGHT", 5, 0)
    local splat = UI.Texture(button.bubble, "BACKGROUND", "splat", { 0.85, 0.10, 0.07 })
    splat:SetPoint("TOPLEFT", -8, 8)
    splat:SetPoint("BOTTOMRIGHT", 8, -8)
    button.count = UI.Text(button.bubble, "GameFontHighlightSmall", C.white, "CENTER")
    button.count:SetPoint("CENTER", 0, 0)
    button.bubble:Hide()

    button:SetScript("OnEnter", function(self) self.hover = true; PaintTab(self) end)
    button:SetScript("OnLeave", function(self) self.hover = false; PaintTab(self) end)
    button:SetScript("OnClick", function()
        Compat.PlaySound("IG_CHARACTER_INFO_TAB")
        UI:SelectTab(i)
    end)
    tab.button = button
    PaintTab(button)
end

local function SavePosition()
    local point, _, relPoint, x, y = frame:GetPoint()
    Data.settings.window = { point = point, relPoint = relPoint, x = x, y = y }
end

local function RestorePosition()
    local pos = Data.settings.window
    frame:ClearAllPoints()
    if pos then
        frame:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
    else
        frame:SetPoint("CENTER")
    end
end

function UI:SelectTab(index)
    local switched = currentTab ~= index
    currentTab = index
    Data.settings.lastTab = index
    if switched then UI.CloseModals() end
    UpdateTabCounts()
    for i, tab in ipairs(tabs) do
        tab.button.selected = i == index
        PaintTab(tab.button)
        if i == index then
            if not tab.content then
                tab.content = CreateFrame("Frame", nil, frame)
                tab.content:SetPoint("TOPLEFT", MARGIN, -HEADER)
                tab.content:SetPoint("BOTTOMRIGHT", -MARGIN, MARGIN)
                tab.build(tab.content)
            end
            tab.content:Show()
            if tab.refresh then tab.refresh(tab.content) end
            if switched then UI.FadeIn(tab.content, 0.15) end
        elseif tab.content then
            tab.content:Hide()
        end
    end
end

local function CreateMainFrame()
    frame = CreateFrame("Frame", "DuelLadderFrame", UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetClampRectInsets(-20, 20, 24, -TAB_HEIGHT) -- the spikes, the skull and the tabs stick out
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    frame:SetScript("OnShow", function()
        Compat.RequestGuildRoster()
        Compat.PlaySound("IG_CHARACTER_INFO_OPEN")
        UI.FadeIn(frame, 0.15)
    end)
    frame:SetScript("OnHide", function() Compat.PlaySound("IG_CHARACTER_INFO_CLOSE") end)
    RestorePosition()
    UI.frame = frame

    UI.Slices(frame, "shadow", { corner = 40, part = 0.375, outset = 28, level = -8 }):SetColor(C.ink, 0.9)
    UI.Texture(frame, "BACKGROUND", "background", nil, nil, -6):SetAllPoints()

    -- The rim and the skull are above the tabs, which hang out from behind the rim. The rim is
    -- drawn for exactly this size of window, 20 bigger on every side.
    local trim = CreateFrame("Frame", nil, frame)
    trim:SetAllPoints()
    trim:SetFrameLevel((frame:GetFrameLevel() or 0) + 12)
    UI.trim = trim
    local rim = UI.Texture(trim, "ARTWORK", "frame")
    rim:SetPoint("TOPLEFT", -20, 20)
    rim:SetPoint("BOTTOMRIGHT", 20, -20)
    rim:SetTexCoord(0, 1, 0, 710 / 1024)
    local crest = UI.Texture(trim, "OVERLAY", "crest", nil, nil, 2)
    crest:SetSize(104, 104)
    crest:SetPoint("TOPLEFT", -30, 34)

    UI.title = frame:CreateFontString(nil, "OVERLAY", UI.FONT_TITLE)
    UI.title:SetPoint("LEFT", frame, "TOPLEFT", 82, -33)
    UI.title:SetText("DuelLadder")
    UI.guildName = UI.Text(frame, "GameFontHighlight", C.muted)
    UI.guildName:SetPoint("BOTTOMLEFT", UI.title, "BOTTOMRIGHT", 12, 3)
    local rule = UI.Rule(frame, 11)
    rule:SetPoint("TOPLEFT", 72, -47)
    rule:SetPoint("TOPRIGHT", -MARGIN, -47)

    local close = CreateFrame("Button", nil, frame)
    close:SetSize(26, 26)
    close:SetPoint("TOPRIGHT", -20, -18)
    local cross = UI.Texture(close, "ARTWORK", "close", C.bone)
    cross:SetSize(16, 16)
    cross:SetPoint("CENTER")
    close:SetScript("OnEnter", function() UI.SetColor(cross, C.fresh) end)
    close:SetScript("OnLeave", function() UI.SetColor(cross, C.bone) end)
    close:SetScript("OnClick", function() frame:Hide() end)

    table.insert(UISpecialFrames, "DuelLadderFrame") -- Escape closes it

    local width = math.floor((UI.CONTENT_WIDTH - TAB_GAP * (#tabs - 1)) / #tabs)
    for i, tab in ipairs(tabs) do CreateTab(i, tab, width) end

    frame:Hide()
    UI:SelectTab(math.min(Data.settings.lastTab or 1, #tabs))
end

local function UpdateTitle()
    if not UI.guildName then return end
    UI.guildName:SetText(Data.guildKey and Data.guildKey:match("/(.+)$") or "")
end

function UI:Toggle()
    if not Data.db then return end
    if not frame then CreateMainFrame() end
    if frame:IsShown() then
        frame:Hide()
    else
        UpdateTitle()
        frame:Show()
        UI:SelectTab(currentTab)
    end
end

-- Opens the window on the tab with this label.
function UI:ShowTab(label)
    if not Data.db then return end
    if not frame then CreateMainFrame() end
    UpdateTitle()
    if not frame:IsShown() then frame:Show() end
    for i, tab in ipairs(tabs) do
        if tab.label == label then
            UI:SelectTab(i)
            return tab.content
        end
    end
end

-- Refreshes the visible tab right away (scrolling).
function UI:RefreshNow()
    local tab = tabs[currentTab]
    if frame and frame:IsShown() and tab and tab.refresh and tab.content then
        tab.refresh(tab.content)
    end
end

-- Refreshes the visible tab when data changes. Bursts of changes become one refresh.
local refreshPending = false
function UI:RequestRefresh()
    if not frame or not frame:IsShown() or refreshPending then return end
    refreshPending = true
    C_Timer.After(0.3, function()
        refreshPending = false
        UpdateTitle()
        UpdateTabCounts()
        UI:RefreshNow()
    end)
end

ns:On("DATA_CHANGED", function() UI:RequestRefresh() end)
ns:On("BETS_CHANGED", function() UI:RequestRefresh() end)

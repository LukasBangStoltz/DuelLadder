local _, ns = ...
local Compat, Data, UI = ns.Compat, ns.Data, ns.UI
local C, Tint = UI.C, UI.Tint

-- Badges tab: your own badge collection. Earned badges in colour with how many times,
-- the rest greyed out with how to earn them (and your progress where it can be counted).
-- Other people's badges are on their profile in the Members tab.

local COLS = 3
local GAP = 7
local CELL_W, CELL_H = (UI.CONTENT_WIDTH - (COLS - 1) * GAP) / COLS, 53
local TOP = 30
local cells = {}
local header, total, footer

local function BuildCell(content, i, badge)
    local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
    local c = UI.Panel(content)
    c:SetSize(CELL_W, CELL_H)
    c:SetPoint("TOPLEFT", col * (CELL_W + GAP), -TOP - row * (CELL_H + 5))
    c.smear = UI.Texture(c, "BORDER", "smear", C.blood, 0.3, -1)
    c.smear:SetPoint("TOPLEFT", 4, -5)
    c.smear:SetPoint("BOTTOMRIGHT", -4, 5)

    c.art = UI.Icon(c, 38)
    c.art:SetPoint("LEFT", 8, 0)
    c.art.icon:SetTexture(badge.texture)

    c.name = UI.Text(c, "GameFontNormal", C.bone)
    c.name:SetPoint("TOPLEFT", 54, -7)
    c.name:SetText(badge.name)
    c.count = UI.Text(c, "GameFontNormal", C.good, "RIGHT")
    c.count:SetPoint("TOPRIGHT", -10, -7)

    c.desc = UI.Text(c, "GameFontHighlightSmall", C.muted)
    c.desc:SetPoint("TOPLEFT", 54, -22)
    c.desc:SetWidth(CELL_W - 62)
    c.desc:SetJustifyV("TOP")
    c.desc:SetText(badge.desc)

    c.bar = UI.Bar(c, CELL_W - 64, 3)
    c.bar:SetPoint("BOTTOMLEFT", 54, 5)
    c.badge = badge
    cells[i] = c
end

local function Build(content)
    header = UI.Text(content, "GameFontHighlight", C.text)
    header:SetPoint("TOPLEFT", 2, -4)
    total = UI.Bar(content, 260, 6)
    total:SetPoint("TOPRIGHT", 0, -8)
    for i, badge in ipairs(ns.Badges.LIST) do BuildCell(content, i, badge) end
    footer = UI.CreateFooter(content, 0)
    footer:SetText("Other members' badges are on their profile in Members.")
end

local function Refresh()
    local e = Data:MyEntry()
    local earned = 0
    for _, c in ipairs(cells) do
        local badge = c.badge
        local n = e and e.badges[badge.id]
        c.art.icon:SetDesaturated(not n)
        c.art.icon:SetAlpha(n and 1 or 0.45)
        UI.SetColor(c.art.frame, n and C.bone or C.faint)
        c.name:SetTextColor(unpack(n and C.bone or C.muted))
        c.desc:SetTextColor(unpack(n and C.text or C.faint))
        c.edge:SetColor(C.iron, n and 1 or 0.4)
        c.fill:SetColor(n and C.raised or C.panel, n and 0.85 or 0.6)
        c.smear:SetShown(n ~= nil)
        c.bar:Hide()
        if n then
            earned = earned + 1
            c.count:SetText(n > 1 and "x" .. n or UI.Glyph("check"))
        elseif e and badge.progress then
            local cur, goal, unit = badge.progress(e)
            cur = math.min(cur, goal)
            c.count:SetText(Tint(cur .. " / " .. goal, "muted"))
            c.bar:Set(cur / goal, C.iron)
            c.bar:Show()
            UI.SetTooltip(c, badge.name, ("Progress: %d / %d %s"):format(cur, goal, unit))
        else
            c.count:SetText("")
            UI.SetTooltip(c, badge.name, "Not earned yet")
        end
        if n then UI.SetTooltip(c, badge.name, n > 1 and ("Earned %d times"):format(n) or "Earned") end
    end

    total:SetShown(e ~= nil)
    if e then
        header:SetText(("Your badges: %s has earned %s of %d"):format(
            UI.Name(Compat.PlayerKey(), true), Tint(earned, "bone"), #cells))
        total:Set(earned / #cells)
    else
        header:SetText("You need to be in a guild to earn badges.")
    end
end

UI:AddTab("Badges", "skull", Build, Refresh)

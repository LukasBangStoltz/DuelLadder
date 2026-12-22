local _, ns = ...
local Data, UI, Compat = ns.Data, ns.UI, ns.Compat
local C, Tint = UI.C, UI.Tint

-- Ladder tab: everyone with the addon, ranked. Click a column to sort, a row to open the profile.

local ROWS = 18

local COLUMNS = {
    { key = "rank",   label = "#",      width = 30,  align = "CENTER", sortable = false },
    { key = "name",   label = "Name",   width = 168, indent = 4 },
    { key = "title",  label = "Title",  width = 78,  sortKey = "rating" },
    { key = "rating", label = "Rating", width = 50,  align = "RIGHT", font = "GameFontNormal", color = C.bone },
    { key = "w",      label = "Wins",   width = 44,  align = "RIGHT" },
    { key = "l",      label = "Losses", width = 46,  align = "RIGHT" },
    { key = "pct",    label = "Win %",  width = 82,  align = "RIGHT" },
    { key = "streak", label = "Streak", width = 48,  align = "RIGHT" },
    { key = "best",   label = "Best",   width = 38,  align = "RIGHT" },
    { key = "fled",   label = "Fled",   width = 36,  align = "RIGHT" },
    { key = "badges", label = "Badges", width = 48,  align = "RIGHT" },
}

local MEDALS = { { 0.86, 0.64, 0.26 }, { 0.68, 0.68, 0.68 }, { 0.66, 0.38, 0.20 } } -- gold, silver, bronze

local tbl, status, guildOnlyBox, announceBox

local function SortBy(key)
    local s = Data.settings
    if s.sortKey == key then
        s.sortDesc = not s.sortDesc
    else
        s.sortKey = key
        s.sortDesc = key ~= "name"
    end
    tbl.offset = 0
    UI:RefreshNow()
end

-- Quick look when hovering a row.
local function ShowTooltip(row, item)
    local e = item.e
    local _, title = Data.Title(e)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(UI.Name(item.key))
    GameTooltip:AddDoubleLine(title, ("Rating %d"):format(e.rating), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("Record", UI.Record(e.w, e.l) .. "  (" .. UI.PctText(e) .. ")", 1, 0.82, 0)
    local nemesis = UI.Rivals(e)
    if nemesis then
        GameTooltip:AddDoubleLine("Nemesis", UI.Name(nemesis.key, true) .. "  " .. UI.Record(nemesis.w, nemesis.l), 1, 0.82, 0)
    end
    if Data:King() == item.key then
        GameTooltip:AddLine(UI.CROWN .. " King of the Hill", 1, 0.82, 0)
    end
    GameTooltip:AddLine("Click to open profile", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function Build(content)
    tbl = UI.CreateTable(content, COLUMNS, ROWS, {
        onHeaderClick = SortBy,
        onClick = function(item) UI:ShowProfile(item.key) end,
        onEnter = ShowTooltip,
    })
    local rank, pct
    for _, col in ipairs(COLUMNS) do
        if col.key == "rank" then rank = col elseif col.key == "pct" then pct = col end
    end
    for _, row in ipairs(tbl.rows) do
        -- A rough coin behind the top three, a line in the class colour, and the king in ember.
        row.medal = UI.Texture(row, "ARTWORK", "disc", C.iron)
        row.medal:SetSize(18, 18)
        row.medal:SetPoint("CENTER", row, "LEFT", rank.x + rank.width / 2, 0)
        row.accent = UI.Texture(row, "ARTWORK", nil, C.white)
        row.accent:SetSize(2, 13)
        row.accent:SetPoint("LEFT", rank.x + rank.width + 3, 0)
        row.royal = UI.Texture(row, "BACKGROUND", "smear", { 0.75, 0.36, 0.10 }, 0.38, -1)
        row.royal:SetAllPoints()
        row.bar = UI.Bar(row, 42, 5)
        row.bar:SetPoint("LEFT", pct.x + 6, 0)
    end

    status = UI.CreateFooter(content, 32)

    guildOnlyBox = UI.CheckBox(content, "Guild duels only",
        function() return Data.settings.guildOnly end,
        function(v) Data.settings.guildOnly = v end,
        "Only count duels against members of your guild. Duels against anyone else don't change your stats.")
    guildOnlyBox:SetPoint("BOTTOMLEFT", 2, 4)

    announceBox = UI.CheckBox(content, "Announce my wins in guild chat",
        function() return Data.settings.announce end,
        function(v) Data.settings.announce = v end,
        "Post a line in guild chat when you win a duel or take the crown.")
    announceBox:SetPoint("LEFT", guildOnlyBox.label, "RIGHT", 22, 0)

    local sync = UI.Button(content, "Sync", 90, function(self)
        ns.Sync:Request()
        self:Disable()
        C_Timer.After(15, function() self:Enable() end)
    end)
    sync:SetPoint("BOTTOMRIGHT", 0, 0)
    UI.SetTooltip(sync, "Sync", "Ask the guild for fresh stats. This normally happens by itself.")
end

local function Refresh()
    local list = UI:BuildList()
    local s = Data.settings
    local ranked = s.sortKey == "rating" and s.sortDesc -- otherwise # is just the row number
    local king = Data:King()
    tbl:Fill(list, function(row, item, index)
        local e, c = item.e, row.cells
        local played = e.w + e.l > 0
        local _, title = Data.Title(e)
        local medal = ranked and played and MEDALS[index]
        row.medal:SetShown(medal and true or false)
        if medal then UI.SetColor(row.medal, medal) end
        c.rank:SetText(index)
        c.rank:SetTextColor(unpack(medal and C.ink or C.muted))
        c.rank:SetShadowOffset(medal and 0 or 1, medal and 0 or -1)
        UI.SetColor(row.accent, { Compat.ClassColor(Data:ClassOf(item.key)) }, 0.9)
        row.royal:SetShown(item.key == king)
        c.name:SetText(UI.Name(item.key))
        c.title:SetText(title)
        c.rating:SetText(e.rating)
        c.w:SetText(e.w)
        c.l:SetText(e.l)
        c.pct:SetText(UI.PctText(e))
        local pct = UI.WinPct(e)
        row.bar:Set(pct, pct >= 0.5 and C.good or C.bad)
        row.bar:SetShown(played)
        c.streak:SetText(UI.StreakText(e.streak))
        c.best:SetText(e.best)
        c.fled:SetText(e.fled)
        c.badges:SetText(ns.Badges.Count(e))
        row:SetAlpha(played and 1 or 0.5)
    end)
    tbl:MarkSort(s.sortKey, s.sortDesc)

    if Data.guild then
        status:SetText(("%s duelist%s      %s King of the Hill      %s Your characters"):format(
            Tint(#list, "text"), #list == 1 and "" or "s", UI.CROWN, UI.STAR))
    else
        status:SetText("You need to be in a guild to use DuelLadder.")
    end
    guildOnlyBox:Update()
    announceBox:Update()
end

UI:AddTab("Ladder", "swords", Build, Refresh)

local _, ns = ...
local Compat, Data, UI = ns.Compat, ns.Data, ns.UI
local C, Tint = UI.C, UI.Tint

-- Members tab: everyone with the addon on the left, the selected member's full profile on
-- the right: rating, title, crown, record, nemesis, badges and their record against every
-- other member. You can challenge them to a gold duel from here.

local LIST_ROWS = 20
local PANEL_X = 214
local PANEL_W = UI.CONTENT_WIDTH - PANEL_X
local VS_LINES = 10
local BADGE_SIZE, BADGE_STEP = 23, 26

local selected
local list
local w = {} -- widgets

function UI:ShowProfile(key)
    selected = key
    UI:ShowTab("Members")
end

local function ChallengeClicked()
    local copper = w.money:GetCopper()
    if not selected or copper < ns.Bets.MIN_COPPER then
        ns.Print("Enter how much gold and silver the duel is for.")
        return
    end
    w.money:ClearFocus()
    local opponent = selected
    UI.Confirm(("Challenge %s to a duel for %s?\n\nIt's just the two of you: if they accept, they put in the same amount and the winner of your next duel takes it all. You can cancel until the duel starts."):format(
        Compat.DisplayName(opponent), Compat.MoneyText(copper)), function()
        local id, err = ns.Bets:Challenge(opponent, copper)
        if UI.Report(id, err) then
            ns.Print(("Challenge sent to %s. You can see it in the Bets tab."):format(Compat.DisplayName(opponent)))
        end
    end)
end

-- The banner at the top: class icon, name, title and rating, over a smear of the class colour.
local function BuildBanner(panel)
    local banner = UI.Panel(panel, C.raised, 0.8, C.iron, 0.9)
    banner:SetPoint("TOPLEFT")
    banner:SetSize(PANEL_W, 80)
    w.banner = banner
    w.paint = UI.Texture(banner, "BORDER", "smear", C.white, 0.2, -1)
    w.paint:SetPoint("TOPLEFT", 4, -6)
    w.paint:SetPoint("BOTTOMRIGHT", -90, 6)
    w.class = UI.Icon(banner, 58)
    w.class:SetPoint("LEFT", 11, 0)

    w.name = UI.Text(banner, "GameFontNormalHuge", C.text)
    w.name:SetPoint("TOPLEFT", 82, -11)
    w.title = UI.Pill(banner, 78)
    w.title:SetPoint("LEFT", w.name, "RIGHT", 12, -1)
    w.sub = UI.Text(banner, "GameFontHighlightSmall", C.text)
    w.sub:SetPoint("TOPLEFT", 82, -38)
    w.crown = UI.Text(banner, "GameFontHighlightSmall", C.ember)
    w.crown:SetPoint("TOPLEFT", 82, -56)

    w.rating = UI.Text(banner, "GameFontNormalHuge", C.bone, "CENTER")
    w.rating:SetPoint("TOP", banner, "TOPRIGHT", -46, -21)
    local label = UI.Text(banner, "GameFontNormalSmall", C.muted, "CENTER")
    label:SetPoint("TOP", w.rating, "BOTTOM", 0, -4)
    label:SetText("Rating")
end

local function BuildBadges(panel)
    UI.Heading(panel, "Badges"):SetPoint("TOPLEFT", 0, -192)
    w.badges = {}
    for i = 1, #ns.Badges.LIST do
        local b = UI.Icon(panel, BADGE_SIZE, "Button")
        b:SetPoint("TOPLEFT", (i - 1) * BADGE_STEP, -213)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall", 2)
        b.count:SetPoint("BOTTOMRIGHT", 2, -2)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.badge.name)
            GameTooltip:AddLine(self.badge.desc, 1, 1, 1, true)
            if self.n and self.n > 1 then GameTooltip:AddLine(("Earned %d times"):format(self.n), 0.6, 0.6, 0.6) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        w.badges[i] = b
    end
    w.noBadges = UI.Text(panel, "GameFontHighlightSmall", C.faint)
    w.noBadges:SetPoint("TOPLEFT", 0, -218)
    w.noBadges:SetText("No badges yet.")
end

local function BuildChallenge(panel)
    w.challenge = UI.Panel(panel, { 0.21, 0.06, 0.05 }, 0.85, C.iron, 0.9)
    w.challenge:SetPoint("BOTTOMLEFT")
    w.challenge:SetSize(PANEL_W, 36)
    local icon = UI.Texture(w.challenge, "ARTWORK", "swords", C.bone)
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", 12, 0)
    w.challengeText = UI.Text(w.challenge, "GameFontHighlight", C.text)
    w.challengeText:SetPoint("LEFT", icon, "RIGHT", 9, 0)
    local button = UI.Button(w.challenge, "Challenge", 110, ChallengeClicked, "blood")
    button:SetPoint("RIGHT", -7, 0)
    UI.SetTooltip(button, "Challenge", "If they accept, they put in the same amount and the winner of your next duel "
        .. "takes it all. You can cancel until the duel starts. Find it in the Bets tab.")
    w.money = UI.MoneyBox(w.challenge)
    w.money:SetPoint("RIGHT", button, "LEFT", -12, 0)
    w.money:SetCopper(10 * 10000)
end

local function Build(content)
    list = UI.CreateTable(content, { { key = "name", label = "Members with DuelLadder", width = 184, indent = 6 } }, LIST_ROWS, {
        onClick = function(key) -- the list's items are the member keys themselves
            selected = key
            UI:RefreshNow()
        end,
    })

    w.empty = UI.Text(content, "GameFontHighlight", C.muted)
    w.empty:SetPoint("TOPLEFT", PANEL_X, -30)
    w.empty:SetText("Pick a member on the left.")

    local panel = CreateFrame("Frame", nil, content)
    panel:SetPoint("TOPLEFT", PANEL_X, 0)
    panel:SetPoint("BOTTOMRIGHT")
    w.panel = panel
    BuildBanner(panel)

    w.stats = {}
    local gap = 6
    local width = (PANEL_W - 4 * gap) / 5
    for i, stat in ipairs({ "Wins - losses", "Win rate", "Streak", "Best streak", "Times fled" }) do
        local tile = UI.StatTile(panel, width, 42, stat)
        tile:SetPoint("TOPLEFT", (i - 1) * (width + gap), -87)
        w.stats[i] = tile
    end
    w.rivals = {}
    width = (PANEL_W - 2 * gap) / 3
    for i, rival in ipairs({ "Nemesis", "Favourite victim", "Biggest rival" }) do
        local tile = UI.StatTile(panel, width, 44, rival)
        tile:SetPoint("TOPLEFT", (i - 1) * (width + gap), -135)
        tile.value:SetFontObject("GameFontHighlightSmall")
        tile.value:SetWidth(width - 12)
        tile.value:SetWordWrap(false)
        w.rivals[i] = tile
    end
    UI.SetTooltip(w.rivals[1], "Nemesis", "Who has beaten them the most.")
    UI.SetTooltip(w.rivals[2], "Favourite victim", "Who they've beaten the most.")
    UI.SetTooltip(w.rivals[3], "Biggest rival", "Who they've fought the most.")

    BuildBadges(panel)

    UI.Heading(panel, "Against other members"):SetPoint("TOPLEFT", 0, -245)
    w.vs = {}
    for i = 1, 2 do
        local fs = UI.Text(panel, "GameFontHighlightSmall", C.text)
        fs:SetPoint("TOPLEFT", (i - 1) * PANEL_W / 2, -266)
        fs:SetWidth(PANEL_W / 2 - 8)
        fs:SetJustifyV("TOP")
        fs:SetSpacing(3)
        w.vs[i] = fs
    end
    BuildChallenge(panel)
end

-- Everyone this member has a record against, members first, most duels first.
local function Opponents(key, e)
    local out, seen = {}, {}
    local entries = Data:Entries()
    local function Add(opp, wins, losses)
        if opp == key or seen[opp] then return end
        seen[opp] = true
        out[#out + 1] = { key = opp, w = wins, l = losses, member = entries[opp] ~= nil }
    end
    for opp, r in pairs(e.h2h) do Add(opp, r.w, r.l) end
    -- Members who recorded duels against them, in case this member's own copy is behind.
    for _, other in ipairs(Data:Members()) do
        local r = entries[other].h2h[key]
        if r then Add(other, r.l, r.w) else Add(other, 0, 0) end
    end
    table.sort(out, function(a, b)
        if a.member ~= b.member then return a.member end
        if a.w + a.l ~= b.w + b.l then return a.w + a.l > b.w + b.l end
        return a.key < b.key
    end)
    return out
end

local function RefreshBanner(e)
    local class = { Compat.ClassColor(e.class) }
    UI.SetColor(w.paint, class, 0.2)
    w.class:SetShown(Compat.SetClassIcon(w.class.icon, e.class))
    w.name:SetText(UI.Name(selected))
    local title, _, color = Data.Title(e)
    w.title:Set(title, color)

    local sub = { ("Level %d %s"):format(e.level or 0, Compat.ClassName(e.class)) }
    sub[#sub + 1] = Data:IsOnline(selected) and (UI.ONLINE_DOT .. " Online") or (UI.OFFLINE_DOT .. " Offline")
    sub[#sub + 1] = "Last duel " .. UI.Ago(e.last)
    sub[#sub + 1] = Tint("DuelLadder " .. (e.ver ~= "" and e.ver or "?"), "muted")
    w.sub:SetText(table.concat(sub, Tint("   |   ", "faint")))

    local king, since = Data:King()
    w.crown:SetText(king == selected and ("%s King of the Hill since %s, %d successful defense%s"):format(
        UI.CROWN, UI.Ago(since), e.defenses, e.defenses == 1 and "" or "s") or "")
    w.rating:SetText(e.rating)
end

local function RefreshStats(e)
    local played = e.w + e.l > 0
    w.stats[1]:Set(UI.Record(e.w, e.l))
    w.stats[2]:Set(UI.PctText(e), played and (UI.WinPct(e) >= 0.5 and C.good or C.bad) or C.faint)
    w.stats[3]:Set(UI.StreakText(e.streak))
    w.stats[4]:Set(e.best)
    w.stats[5]:Set(e.fled)

    local hints = { "nobody has beaten them", "no wins yet", "no duels yet" }
    local rivals = { UI.Rivals(e) }
    for i, tile in ipairs(w.rivals) do
        local r = rivals[i]
        tile:Set(r and (UI.Name(r.key, true) .. "   " .. UI.Record(r.w, r.l)) or Tint(hints[i], "faint"))
    end
end

local function RefreshBadges(e)
    local shown = 0
    for _, badge in ipairs(ns.Badges.LIST) do
        local n = e.badges[badge.id]
        if n then
            shown = shown + 1
            local b = w.badges[shown]
            b.badge, b.n = badge, n
            b.icon:SetTexture(badge.texture)
            b.count:SetText(n > 1 and n or "")
            b:Show()
        end
    end
    for i = shown + 1, #w.badges do w.badges[i]:Hide() end
    w.noBadges:SetShown(shown == 0)
end

local function RefreshOpponents(e)
    local opponents = Opponents(selected, e)
    local cols = { {}, {} }
    for i, o in ipairs(opponents) do
        if i > VS_LINES * 2 then break end
        local record = o.w + o.l == 0 and Tint("no duels", "faint") or UI.Record(o.w, o.l)
        local text = UI.Name(o.key, true) .. "   " .. record
        if not o.member then text = text .. Tint("  (no addon)", "faint") end
        table.insert(cols[i <= VS_LINES and 1 or 2], text)
    end
    if #opponents > VS_LINES * 2 then
        cols[2][VS_LINES] = Tint(("...and %d more"):format(#opponents - VS_LINES * 2 + 1), "muted")
    end
    w.vs[1]:SetText(#cols[1] > 0 and table.concat(cols[1], "\n") or Tint("Nobody else has DuelLadder yet.", "faint"))
    w.vs[2]:SetText(table.concat(cols[2], "\n"))
end

local function Refresh()
    local members = Data:Members()
    table.sort(members, function(a, b)
        local oa, ob = Data:IsOnline(a), Data:IsOnline(b)
        if oa ~= ob then return oa end
        return Compat.DisplayName(a) < Compat.DisplayName(b)
    end)
    if not selected or not Data:Entries()[selected] then selected = Compat.PlayerKey() end

    list:Fill(members, function(row, key)
        local dot = Data:IsOnline(key) and UI.ONLINE_DOT or UI.OFFLINE_DOT
        row.cells.name:SetText(dot .. "  " .. UI.Name(key))
        row.selectedTex:SetShown(key == selected)
    end)

    local e = Data:Entries()[selected]
    w.panel:SetShown(e ~= nil)
    w.empty:SetShown(e == nil)
    if not e then return end
    RefreshBanner(e)
    RefreshStats(e)
    RefreshBadges(e)
    RefreshOpponents(e)

    local canChallenge = Data.guild ~= nil and selected ~= Compat.PlayerKey()
    w.challenge:SetShown(canChallenge)
    if canChallenge then
        w.challengeText:SetText("Challenge " .. Compat.DisplayName(selected) .. " for")
    end
end

UI:AddTab("Members", "helm", Build, Refresh)

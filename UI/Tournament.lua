local _, ns = ...
local Compat, Data, UI = ns.Compat, ns.Data, ns.UI
local T, Bets = ns.Tournament, ns.Bets
local C, Tint = UI.C, UI.Tint

-- Tournament tab. During sign-ups: who's in, in seed order (by rating), with the champion
-- pot. Once it has started, two views under the header: the bracket, drawn like a sports
-- bracket with the winners moving right towards the champion, and "Bets", every pot in the
-- tournament with what you have riding on it and any payments.

local W = UI.CONTENT_WIDTH
local TOP = 50                -- below the header (sign-ups)
local VIEWS_Y = 44            -- the Bracket / Bets switch, once it has started
local VIEWS_HEIGHT = 22
local VIEWS_TOP = VIEWS_Y + VIEWS_HEIGHT + 10 -- below the switch
local FOOTER = 18             -- room for the line at the bottom
local BRACKET_HEIGHT = UI.CONTENT_HEIGHT - VIEWS_TOP - FOOTER - 20 -- without the round names
local BOX_HEIGHT = 35
local LINE = 2
local SIGNUP_ROWS = 16
local BET_ROWS = 14

local Money = Compat.MoneyText
local function Short(key) return Compat.DisplayName(key) end

local shownId                 -- tournament on screen; nil = the latest
local mode = "bracket"        -- "bracket" or "bets", once it has started
local title, sub, footer, empty
local actionButtons = {}
local views = {}              -- the Bracket / Bets switch: buttons, plus the line under them
local signup, bracket, betsView
local signupTable, betsTable
local boxes, lines, champBox = {}, {}, nil
local popup

local function Current()
    local all = T:All()
    return (shownId and all[shownId]) or T:Latest()
end

-- "Anna 10g  -  Bo 5g" for a match, "40g" for the champion pot.
local function PotText(view)
    local sides = T.Sides(view)
    local total, count = 0, 0
    for _, x in pairs(sides) do total, count = total + x.amt, count + x.count end
    if count == 0 then return Tint("no bets", "faint") end
    local m = view.match
    if not m then return Money(total) end
    local function Side(key) return Short(key) .. " " .. Money(sides[key] and sides[key].amt or 0) end
    return Side(m.a) .. "  -  " .. Side(m.b)
end

------------------------------------------------------------------------
-- Bet popup
------------------------------------------------------------------------

local function UpdatePreview()
    if not popup or not popup.pick then return end
    local t = T:All()[popup.tid]
    local copper = popup.money:GetCopper()
    if not t or copper < Bets.MIN_COPPER then
        popup.preview:SetText("")
        return
    end
    local profit = T.PreviewReturn(T.Pot(t, popup.mid), popup.pick, copper) - copper
    if profit > 0 then
        popup.preview:SetText(("If %s wins: "):format(Short(popup.pick)) .. Tint("+" .. Money(profit), "good"))
    else
        popup.preview:SetText("Nobody has bet against them yet.")
    end
end

local function SetPick(key)
    popup.pick = key
    for _, b in ipairs({ popup.backA, popup.backB }) do
        local picked = b.key == key
        b:SetStyle(picked and "blood" or "iron")
        b:SetSelected(picked)
    end
    UpdatePreview()
end

local function PlaceBet()
    local copper = popup.money:GetCopper()
    if copper < Bets.MIN_COPPER then
        ns.Print("Enter how much gold and silver to bet.")
        return
    end
    popup.money:ClearFocus()
    local tid, mid, pick = popup.tid, popup.mid, popup.pick
    local what = mid == T.CHAMPION and ("%s to win the tournament"):format(Short(pick)) or ("%s to win this match"):format(Short(pick))
    UI.Confirm(("Bet %s on %s?"):format(Money(copper), what), function()
        if UI.Report(T:Bet(tid, mid, pick, copper)) then
            ns.Print("Bet placed.")
            popup:Hide()
        end
    end)
end

local function CancelBet()
    if UI.Report(T:CancelBet(popup.tid, popup.mid)) then
        ns.Print("Your bet is cancelled.")
        popup:Hide()
    end
end

local function CreatePopup()
    popup = UI.Modal("DuelLadderTourneyBetPopup", 400, 250, 10)
    local card = popup.card

    local function Line(parent, font, color, y)
        local fs = UI.Text(parent, font, color, "CENTER")
        fs:SetPoint("TOP", card, "TOP", 0, y)
        fs:SetWidth(360)
        return fs
    end
    popup.title = Line(card, "GameFontNormalLarge", C.bone, -20)
    popup.title:SetWordWrap(false)
    popup.hint = Line(card, "GameFontHighlightSmall", C.muted, -44)
    popup.pot = Line(card, "GameFontHighlightSmall", C.text, -62)

    popup.place = CreateFrame("Frame", nil, card)
    popup.place:SetAllPoints()
    popup.backA = UI.Button(popup.place, "", 160, function(self) if self:IsEnabled() then SetPick(self.key) end end)
    popup.backB = UI.Button(popup.place, "", 160, function(self) if self:IsEnabled() then SetPick(self.key) end end)
    popup.backA:SetHeight(30)
    popup.backB:SetHeight(30)
    popup.backB:SetPoint("TOPLEFT", card, "TOP", 5, -84)
    popup.money = UI.MoneyBox(popup.place)
    popup.money:SetPoint("TOP", card, "TOP", 0, -126)
    popup.money:SetCopper(10 * 10000)
    popup.money:SetOnChange(UpdatePreview)
    popup.preview = Line(popup.place, "GameFontHighlightSmall", C.text, -157)
    popup.note = Line(popup.place, "GameFontHighlightSmall", C.muted, -175)
    UI.Button(popup.place, "Place bet", 120, PlaceBet, "blood"):SetPoint("BOTTOMRIGHT", card, "BOTTOM", -5, 18)
    UI.Button(popup.place, "Close", 120, function() popup:Hide() end):SetPoint("BOTTOMLEFT", card, "BOTTOM", 5, 18)

    popup.mine = CreateFrame("Frame", nil, card)
    popup.mine:SetAllPoints()
    popup.mineText = Line(popup.mine, "GameFontHighlight", C.text, -108)
    popup.mineNote = Line(popup.mine, "GameFontHighlightSmall", C.muted, -134)
    popup.cancel = UI.Button(popup.mine, "Cancel my bet", 130, CancelBet)
    popup.cancel:SetPoint("BOTTOMRIGHT", card, "BOTTOM", -5, 18)
    popup.close = UI.Button(popup.mine, "Close", 130, function() popup:Hide() end)
end

-- Opens the popup for a pot. For the champion pot, `side` is who you'd be backing.
local function OpenPopup(t, mid, side)
    if not popup then CreatePopup() end
    local me = Compat.PlayerKey()
    local view = T.Pot(t, mid)
    popup.tid, popup.mid = t.id, mid
    popup.pot:SetText("Pot:  " .. PotText(view))

    local a, b
    if mid == T.CHAMPION then
        popup.title:SetText("Bet on the champion of " .. t.name)
        popup.hint:SetText("Betting closes when the host presses Start.")
        a = side
    else
        local m = view.match
        local rounds = T.Bracket(t).rounds
        popup.title:SetText(("Bet on %s vs %s"):format(Short(m.a), Short(m.b)))
        popup.hint:SetText(T.RoundName(m.r, rounds) .. (m.need > 1 and " (best of three)" or "")
            .. " - betting closes when they start dueling.")
        a, b = m.a, m.b
    end

    local stake = t.pots[mid] and t.pots[mid].stakes[me]
    if stake then
        popup.place:Hide()
        popup.mine:Show()
        popup.mineText:SetText(stake.cancel and "You cancelled your bet on this."
            or ("You have %s on %s."):format(Money(stake.amt), Short(stake.side)))
        local open = view.state == "open"
        local canCancel = open and not stake.cancel
        popup.cancel:SetShown(canCancel)
        popup.close:ClearAllPoints()
        popup.close:SetPoint(canCancel and "BOTTOMLEFT" or "BOTTOM", popup.card, "BOTTOM", canCancel and 5 or 0, 18)
        popup.mineNote:SetText(open and "" or "Betting has closed.")
        popup:Show()
        return
    end
    popup.mine:Hide()
    popup.place:Show()

    popup.backA.key, popup.backB.key = a, b
    popup.backA:SetText(Short(a))
    popup.backA:ClearAllPoints()
    if b then
        popup.backA:SetPoint("TOPRIGHT", popup.card, "TOP", -5, -84)
        popup.backB:SetText(Short(b))
        popup.backB:Show()
    else
        popup.backA:SetPoint("TOP", popup.card, "TOP", 0, -84)
        popup.backB:Hide()
    end
    local playing = me == a or me == b or (mid == T.CHAMPION and T.IsIn(t, me))
    popup.backA:SetEnabled(not playing or me == a)
    popup.backB:SetEnabled(not playing or me == b)
    popup.note:SetText(playing and "You're playing, so you can only bet on yourself." or "")
    SetPick((playing and me) or a)
    popup:Show()
end

------------------------------------------------------------------------
-- Header actions
------------------------------------------------------------------------

local function New()
    UI.Prompt("Name your tournament:", "Create", 32, function(name)
        local id, err = T:Create(name)
        if UI.Report(id, err) then
            shownId = id
            ns.Print("Tournament created. Press Start when everyone has joined.")
        end
    end)
end

local function ShowList(owner)
    local list = {}
    for _, t in pairs(T:All()) do list[#list + 1] = t end
    table.sort(list, function(x, y) return x.t > y.t end)
    local items = { { text = "Tournaments", isTitle = true } }
    for _, t in ipairs(list) do
        local status = T.Status(t)
        local pending = T.Started(t) and T.Pending(t) or 0
        local text = ("%s |cff888888(%s, %s)|r"):format(t.name, status, UI.Ago(t.t))
        if pending > 0 then text = text .. (" |cffff8000%d to settle|r"):format(pending) end
        items[#items + 1] = { text = text, func = function()
            shownId = t.id
            UI:RequestRefresh()
        end }
    end
    Compat.ContextMenu(owner, items)
end

-- The buttons in the top right for this tournament, right to left.
local function Actions(t, status)
    local me = Compat.PlayerKey()
    local list = {}
    local count = 0
    for _ in pairs(T:All()) do count = count + 1 end
    if count > 1 then
        list[#list + 1] = { text = "Tournaments", width = 108, fn = ShowList, tip = "Look at another tournament." }
    end
    local latest = T:Latest()
    local latestStatus = latest and T.Status(latest)
    if latestStatus ~= "signup" and latestStatus ~= "running" then
        list[#list + 1] = { text = "New tournament", width = 130, fn = New, style = "blood",
            tip = "Host a knockout tournament for up to 16 players. The bracket fills in by itself as people duel." }
    end
    if not t then return list end
    if t.host == me and (status == "signup" or status == "running") then
        list[#list + 1] = { text = "Cancel", width = 74, tip = "Call the tournament off. Undecided bets are void.", fn = function()
            UI.Confirm(("Cancel %s? Undecided bets are void."):format(t.name), function()
                UI.Report(T:Cancel(t.id))
            end)
        end }
    end
    if status == "signup" then
        if t.host == me then
            list[#list + 1] = { text = "Start", width = 74, style = "blood",
                tip = "Seed the bracket by ladder rating (the top seeds get the byes) and lock it. The champion pot closes.", fn = function()
                local n = #T.Entrants(t)
                UI.Confirm(("Start %s with %d players?"):format(t.name, n), function() UI.Report(T:Start(t.id)) end)
            end }
        end
        local j = t.joins[me]
        if j and not j.out then
            list[#list + 1] = { text = "Leave", width = 74, tip = "Drop out. You can join again until it starts.",
                fn = function() UI.Report(T:Leave(t.id)) end }
        else
            list[#list + 1] = { text = "Join", width = 74, style = "blood",
                tip = "Sign up. When the host presses Start, the bracket is seeded by ladder rating.",
                fn = function() UI.Report(T:Join(t.id)) end }
        end
    end
    return list
end

local function LayoutActions(list)
    local x = 0
    for i, button in ipairs(actionButtons) do
        local spec = list[i]
        if spec then
            button.fn = spec.fn
            button:SetText(spec.text)
            button:SetWidth(spec.width)
            button:SetStyle(spec.style)
            UI.SetTooltip(button, spec.text, spec.tip)
            button:ClearAllPoints()
            button:SetPoint("TOPRIGHT", -x, 0)
            button:Show()
            x = x + spec.width + 6
        else
            button:Hide()
        end
    end
end

------------------------------------------------------------------------
-- Sign-ups
------------------------------------------------------------------------

local SIGNUP_COLUMNS = {
    { key = "seed",   label = "Seed",         width = 34, align = "CENTER", color = C.muted },
    { key = "name",   label = "Player",       width = 230, indent = 4 },
    { key = "rating", label = "Rating",       width = 60, align = "RIGHT", font = "GameFontNormal", color = C.bone },
    { key = "pot",    label = "Bets on them", width = 144, align = "RIGHT" },
    { key = "you",    label = "Your bet",     width = 144, align = "RIGHT", color = C.ember },
    { key = "action", label = "",             width = 90 },
}

local function SignupAction(item)
    local t = Current()
    if t then OpenPopup(t, T.CHAMPION, item.key) end
end

local function RefreshSignup(t)
    local me = Compat.PlayerKey()
    local entrants, waiting = T.Entrants(t)
    local view = T.Pot(t, T.CHAMPION)
    local sides = T.Sides(view)
    local stake = t.pots[T.CHAMPION] and t.pots[T.CHAMPION].stakes[me]
    local items = {}
    for _, key in ipairs(entrants) do items[#items + 1] = { key = key } end
    table.sort(items, function(x, y)
        local rx, ry = T.Rating(x.key), T.Rating(y.key)
        if rx ~= ry then return rx > ry end
        return x.key < y.key
    end)
    for i, item in ipairs(items) do item.seed = i end
    for _, key in ipairs(waiting) do items[#items + 1] = { key = key, waiting = true } end

    signupTable:Fill(items, function(row, item)
        local c = row.cells
        local side = sides[item.key]
        c.seed:SetText(item.seed or "-")
        c.name:SetText(item.waiting and Tint(Short(item.key) .. " (waiting list)", "faint") or UI.Name(item.key))
        c.rating:SetText(T.Rating(item.key))
        c.pot:SetText(side and Money(side.amt) or Tint("-", "faint"))
        local mine = stake and not stake.cancel and stake.side == item.key
        c.you:SetText(mine and Money(stake.amt) or "")
        local canBet = not item.waiting and not stake and (not T.IsIn(t, me) or item.key == me)
        row.button:SetShown(canBet or mine)
        row.button:SetText(mine and "Cancel" or "Bet")
        row.button:SetStyle(not mine and "blood" or nil)
        UI.SetTooltip(row.button, mine and "Cancel" or "Bet", mine and "Take your bet back. You can until the host presses Start."
            or ("Bet on %s to win the tournament. Betting closes when the host presses Start."):format(Short(item.key)))
    end)
    empty:Set(#items == 0 and "Nobody has joined yet. Click Join to be the first.")
    footer:SetText("")
end

------------------------------------------------------------------------
-- The bracket
------------------------------------------------------------------------

local LIT, DIM = C.blood, { 0.30, 0.27, 0.25 } -- a line someone has come through, and one still empty

local nextLine
local function Line(x, y, w, h, color)
    local tex = lines[nextLine]
    if not tex then
        tex = UI.Texture(bracket, "ARTWORK")
        lines[nextLine] = tex
    end
    nextLine = nextLine + 1
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", x, -y)
    tex:SetSize(math.max(w, LINE), math.max(h, LINE))
    UI.SetColor(tex, color, 0.9)
    tex:Show()
end

local function BoxEnter(self)
    local t, m = Current(), self.match
    if not t or not m or not m.open or m.bye then return end
    local view = T.Pot(t, m.id)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(UI.Name(m.a, true) .. "  vs  " .. UI.Name(m.b, true))
    if m.need > 1 then GameTooltip:AddLine("Best of three", 0.6, 0.6, 0.6) end
    if m.winner then
        GameTooltip:AddLine(Short(m.winner) .. " won" .. (m.walkover and " (walkover)" or ""), 0.2, 1, 0.2)
    end
    GameTooltip:AddLine("Pot: " .. PotText(view), 1, 1, 1)
    local stake = t.pots[m.id] and t.pots[m.id].stakes[Compat.PlayerKey()]
    if stake and not stake.cancel then
        GameTooltip:AddLine(("Your bet: %s on %s"):format(Money(stake.amt), Short(stake.side)), 1, 0.82, 0)
    end
    if view.state == "open" then GameTooltip:AddLine("Click to bet", 0.6, 0.6, 0.6) end
    if m.live and t.host == Compat.PlayerKey() then GameTooltip:AddLine("Right-click for a walkover", 0.6, 0.6, 0.6) end
    GameTooltip:Show()
end

local function BoxClick(self, button)
    local t, m = Current(), self.match
    if not t or not m or not m.open then return end
    if button == "RightButton" then
        if not m.live or t.host ~= Compat.PlayerKey() then return end
        local items = { { text = "Walkover: who goes through?", isTitle = true } }
        for _, key in ipairs({ m.a, m.b }) do
            items[#items + 1] = { text = Short(key), func = function()
                UI.Confirm(("Give %s a walkover? %s is out without a duel, and bets on this match are void."):format(
                    Short(key), Short(key == m.a and m.b or m.a)), function()
                    UI.Report(T:Walkover(t.id, m.id, key))
                end)
            end }
        end
        Compat.ContextMenu(self, items)
        return
    end
    local view = T.Pot(t, m.id)
    local stake = t.pots[m.id] and t.pots[m.id].stakes[Compat.PlayerKey()]
    if view.state == "open" or stake then OpenPopup(t, m.id) end
end

local function CreateBox()
    local box = CreateFrame("Button", nil, bracket)
    box:SetHeight(BOX_HEIGHT)
    box:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    box:SetFrameLevel((bracket:GetFrameLevel() or 0) + 2)
    UI.Plate(box, C.raised, 1, C.iron, 1, 9)
    -- Your own match glows until it's been fought.
    box.glow = CreateFrame("Frame", nil, box)
    box.glow:SetAllPoints()
    box.glow:SetFrameLevel((box:GetFrameLevel() or 1) - 1) -- behind the box
    UI.Slices(box.glow, "shadow", { corner = 18, part = 0.375, outset = 11 }):SetColor(C.fresh, 1)
    UI.Pulse(box.glow)
    box.glow:Hide()
    local hover = UI.Texture(box, "HIGHLIGHT", "smear", C.fresh, 0.4)
    hover:SetBlendMode("ADD") -- it's drawn over the text: light it up, don't cover it
    hover:SetPoint("TOPLEFT", 3, -3)
    hover:SetPoint("BOTTOMRIGHT", -3, 3)
    box.names, box.scores = {}, {}
    for i = 1, 2 do
        local name = UI.Text(box, "GameFontHighlightSmall", C.text)
        name:SetPoint("TOPLEFT", 8, -5 - (i - 1) * 14)
        name:SetWordWrap(false)
        box.names[i] = name
        local score = UI.Text(box, "GameFontNormalSmall", C.bone, "RIGHT")
        score:SetPoint("TOPRIGHT", -8, -5 - (i - 1) * 14)
        box.scores[i] = score
    end
    box:SetScript("OnEnter", BoxEnter)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    box:SetScript("OnClick", BoxClick)
    return box
end

-- One player's line in a match box: seed, name and wins.
local function PlayerLine(box, i, m, key, seed, wins)
    local me = Compat.PlayerKey()
    if not key then
        box.names[i]:SetText(Tint(m.bye and "bye" or "-", "faint"))
        box.scores[i]:SetText("")
        return
    end
    local name = Short(key)
    local seedText = Tint(seed or 0, "muted") .. " "
    if m.winner and m.winner ~= key then
        box.names[i]:SetText(seedText .. Tint(name, "faint"))
    else
        box.names[i]:SetText(seedText .. UI.Name(key, true) .. (key == me and " " .. UI.STAR or ""))
    end
    local score = ""
    if m.walkover then
        score = m.winner == key and Tint("wo", "good") or ""
    elseif m.open and not m.bye and (m.winner or m.wa + m.wb > 0) then
        score = Tint(wins, m.winner == key and "bone" or "faint")
    end
    box.scores[i]:SetText(score)
end

local function FillBox(box, m, x, y, width)
    box.match = m
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", x, -(y - BOX_HEIGHT / 2))
    box:SetWidth(width)
    for i = 1, 2 do box.names[i]:SetWidth(width - 32) end
    local me = Compat.PlayerKey()
    local over = m.winner and not m.bye
    box.fill:SetColor(m.live and { 0.27, 0.10, 0.085 } or over and C.raised or C.panel, (m.live or over) and 1 or 0.8)
    box.edge:SetColor(m.live and C.fresh or C.iron, (m.live or over) and 1 or 0.45)
    box.glow:SetShown(m.live and (m.a == me or m.b == me) or false)
    PlayerLine(box, 1, m, m.a, m.seedA, m.wa)
    PlayerLine(box, 2, m, m.b, m.seedB, m.wb)
    box:Show()
end

local function RefreshBracket(t)
    local b = T.Bracket(t)
    local cols = b.rounds + 1
    local colW = math.floor(W / cols)
    local boxW = math.min(176, colW - 26)
    local slot = BRACKET_HEIGHT / (b.size / 2)
    local function X(r) return (r - 1) * colW end
    local function Y(r, i) return 20 + slot * 2 ^ (r - 1) * (i - 0.5) end

    nextLine = 1
    local n = 0
    for r = 1, b.rounds do
        local label = bracket.labels[r]
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", X(r) + 2, 0)
        label:SetText(T.RoundName(r, b.rounds))
        label:Show()
        for i, m in ipairs(b.rows[r]) do
            n = n + 1
            boxes[n] = boxes[n] or CreateBox()
            FillBox(boxes[n], m, X(r), Y(r, i), boxW)
            if r > 1 then
                local x1, x2 = X(r - 1) + boxW, X(r) - math.floor((colW - boxW) / 2)
                local y1, y2 = Y(r - 1, 2 * i - 1), Y(r - 1, 2 * i)
                Line(x1, y1, x2 - x1, LINE, m.a and LIT or DIM)
                Line(x1, y2, x2 - x1, LINE, m.b and LIT or DIM)
                Line(x2, y1, LINE, y2 - y1 + LINE, DIM)
                Line(x2, Y(r, i), X(r) - x2, LINE, (m.a and m.b) and LIT or DIM)
            end
        end
    end
    for i = n + 1, #boxes do boxes[i]:Hide() end
    for r = b.rounds + 1, #bracket.labels do bracket.labels[r]:Hide() end

    -- Champion
    local cx, cy = X(b.rounds + 1), Y(b.rounds, 1)
    Line(X(b.rounds) + boxW, cy, cx - X(b.rounds) - boxW, LINE, b.champion and LIT or DIM)
    champBox:ClearAllPoints()
    champBox:SetPoint("TOPLEFT", cx, -(cy - BOX_HEIGHT / 2))
    champBox:SetWidth(boxW)
    champBox.fill:SetColor(b.champion and { 0.40, 0.09, 0.07 } or C.panel, b.champion and 1 or 0.8)
    champBox.edge:SetColor(b.champion and C.bone or C.iron, b.champion and 1 or 0.45)
    champBox.names[1]:SetText(UI.CROWN .. " " .. Tint("Champion", b.champion and "bone" or "muted"))
    champBox.names[2]:SetText(b.champion and UI.Name(b.champion, true) or Tint("?", "faint"))
    for i = nextLine, #lines do lines[i]:Hide() end

    local status = T.Status(t, b)
    if status == "cancelled" then
        footer:SetText(Tint("Cancelled.", "bad") .. " Undecided bets are void.")
    elseif status == "expired" then
        footer:SetText(Tint("Expired:", "bad") .. (" nobody has played for %d days. Undecided bets are void."):format(T.STALE_DAYS))
    elseif status == "finished" then
        footer:SetText(("%s won the tournament."):format(Short(b.champion)))
    else
        footer:SetText("")
    end
end

------------------------------------------------------------------------
-- Bets
------------------------------------------------------------------------

local BET_COLUMNS = {
    { key = "status", label = "Status", width = 78 },
    { key = "what",   label = "Match",  width = 230 },
    { key = "pot",    label = "Pot",    width = 218, color = C.muted },
    { key = "you",    label = "You",    width = 104 },
    { key = "action", label = "",       width = 88 },
}

local BET_TIPS = {
    Bet = "Pick a side and an amount. Betting closes when they start dueling.",
    Cancel = "Take your bet back. Betting closes when they start dueling.",
    Pay = UI.PAY_TIP,
    ["Got it"] = UI.GOT_IT_TIP,
}

local function BetAction(item)
    local t = Current()
    if not t then return end
    if item.action == "Bet" or item.action == "Cancel" then
        OpenPopup(t, item.view.mid)
    elseif item.action == "Pay" then
        T:Pay(t.id, item.view.mid, item.transfer.to)
    elseif item.action == "Got it" then
        local x = item.transfer
        UI.Confirm(("Did %s pay you %s?"):format(Short(x.from), Money(x.copper)), function()
            UI.Report(T:MarkPaid(t.id, item.view.mid, x.from))
        end)
    end
end

local function RefreshBets(t)
    local me = Compat.PlayerKey()
    local b = T.Bracket(t)
    local items = {}
    for _, view in ipairs(T.Pots(t)) do
        local m = view.match
        local what = m and ("%s: %s vs %s"):format(T.RoundName(m.r, b.rounds), UI.Name(m.a, true), UI.Name(m.b, true))
            or "Champion of " .. t.name
        local raw = t.pots[view.mid]
        local stake = raw and raw.stakes[me]
        local item = { view = view, what = what, pot = PotText(view), status = view.state, priority = 4 }
        if view.state == "open" then
            item.priority = 2
            if stake and not stake.cancel then
                item.action = "Cancel"
            elseif not stake then
                item.action = "Bet"
            end
        end
        if stake and not stake.cancel then
            item.you = ("%s on %s"):format(Money(stake.amt), Short(stake.side))
        end
        local net = Bets.Payouts(view)
        if net and net[me] then
            item.you = net[me] > 0 and Tint("+" .. Money(net[me]), "good") or Tint("-" .. Money(-net[me]), "bad")
        end
        for _, x in ipairs(Bets.Transfers(view)) do
            if not x.paid and (x.from == me or x.to == me) then
                local payer = x.from == me
                items[#items + 1] = {
                    view = view, transfer = x, priority = 1, status = payer and "pay" or "incoming",
                    what = payer and ("You owe %s"):format(UI.Name(x.to, true)) or ("%s owes you"):format(UI.Name(x.from, true)),
                    pot = what, you = Money(x.copper), action = payer and "Pay" or "Got it",
                }
            end
        end
        if view.state ~= "waiting" and (raw and next(raw.stakes) or view.state == "open") then
            items[#items + 1] = item
        end
    end
    table.sort(items, function(x, y)
        if x.priority ~= y.priority then return x.priority < y.priority end
        return x.what < y.what
    end)
    betsTable:Fill(items, function(row, item)
        local c = row.cells
        row.pill:Set(unpack(UI.BET_STATUS[item.status]))
        c.what:SetText(item.what)
        c.pot:SetText(item.pot)
        c.you:SetText(item.you or "-")
        row.button:SetShown(item.action ~= nil)
        if item.action then
            row.button:SetText(item.action)
            row.button:SetStyle(UI.ACTION_STYLE[item.action])
            UI.SetTooltip(row.button, item.action, BET_TIPS[item.action])
        end
        row.selectedTex:SetShown(item.priority == 1)
    end)
    empty:Set(#items == 0 and "No bets yet. Click a match in the bracket to bet on it.")
    footer:SetText("")
end

------------------------------------------------------------------------
-- Bracket / Bets switch
------------------------------------------------------------------------

local function PaintView(b)
    local on = b.mode == mode
    b.label:SetTextColor(unpack((on or b.hover) and C.bone or C.muted))
    b.smear:SetShown(on)
end

local function ViewButton(content, label, which, tip)
    local b = CreateFrame("Button", nil, content)
    b:SetHeight(VIEWS_HEIGHT)
    b.mode = which
    b.smear = UI.Texture(b, "BACKGROUND", "smear", C.blood, 0.9)
    b.smear:SetAllPoints()
    b.label = UI.Text(b, "GameFontNormal", nil, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    b:SetScript("OnEnter", function(self) self.hover = true; PaintView(self) end)
    b:SetScript("OnLeave", function(self) self.hover = false; PaintView(self) end)
    b:SetScript("OnClick", function(self)
        if mode == self.mode then return end
        Compat.PlaySound("IG_CHARACTER_INFO_TAB")
        mode = self.mode
        UI:RefreshNow()
    end)
    UI.SetTooltip(b, label, tip)
    return b
end

local function UpdateViews(t)
    local pending = T.Pending(t)
    views.bets.label:SetText(pending > 0 and "Bets " .. Tint(("(%d)"):format(pending), "warn") or "Bets")
    for _, b in ipairs({ views.bracket, views.bets }) do
        b:SetWidth(math.ceil(b.label:GetStringWidth()) + 34)
        PaintView(b)
        b:Show()
    end
    views.line:Show()
end

------------------------------------------------------------------------
-- Tab
------------------------------------------------------------------------

local function Build(content)
    title = UI.Text(content, "GameFontNormalLarge", C.bone)
    title:SetPoint("TOPLEFT", 2, -2)
    sub = UI.Text(content, "GameFontHighlightSmall", C.muted)
    sub:SetPoint("TOPLEFT", 2, -25)
    sub:SetWidth(W - 4)
    sub:SetWordWrap(false)
    for i = 1, 6 do
        actionButtons[i] = UI.Button(content, "", 80, function(self) if self.fn then self.fn(self) end end)
    end

    views.bracket = ViewButton(content, "Bracket", "bracket", "Who plays whom. Click a match to bet on it.")
    views.bracket:SetPoint("TOPLEFT", 0, -VIEWS_Y)
    views.bets = ViewButton(content, "Bets", "bets", "Every pot in this tournament, what you have on it, and who pays whom.")
    views.bets:SetPoint("LEFT", views.bracket, "RIGHT", 4, 0)
    views.line = UI.Rule(content, 6)
    views.line:SetPoint("TOPLEFT", 0, -(VIEWS_Y + VIEWS_HEIGHT))
    views.line:SetPoint("TOPRIGHT", 0, -(VIEWS_Y + VIEWS_HEIGHT))

    local function Body(top)
        local f = CreateFrame("Frame", nil, content)
        f:SetPoint("TOPLEFT", 0, -top)
        f:SetPoint("BOTTOMRIGHT", 0, FOOTER)
        return f
    end
    signup = Body(TOP)
    signupTable = UI.CreateTable(signup, SIGNUP_COLUMNS, SIGNUP_ROWS, { rowHeight = 22 })
    UI.AddBetWidgets(signupTable, SignupAction)

    bracket = Body(VIEWS_TOP)
    bracket.labels = {}
    for r = 1, 4 do
        bracket.labels[r] = UI.Heading(bracket, "")
    end
    champBox = CreateBox()
    champBox:SetScript("OnEnter", nil)
    champBox:SetScript("OnClick", nil)

    betsView = Body(VIEWS_TOP)
    betsTable = UI.CreateTable(betsView, BET_COLUMNS, BET_ROWS, { rowHeight = 23 })
    UI.AddBetWidgets(betsTable, BetAction)

    empty = UI.CreateEmpty(content, "banner", -130)
    footer = UI.CreateFooter(content, 0)
    footer:SetWordWrap(true)
end

local function Refresh()
    local t = Current()
    local status = t and T.Status(t)
    LayoutActions(Actions(t, status))
    signup:Hide()
    bracket:Hide()
    betsView:Hide()
    empty:Set(nil)
    views.bracket:Hide()
    views.bets:Hide()
    views.line:Hide()

    if not Data.guild then
        title:SetText("Tournament")
        sub:SetText("You need to be in a guild to play in tournaments.")
        footer:SetText("")
        return
    end
    if not t then
        title:SetText("Tournament")
        sub:SetText("No tournament yet.")
        empty:Set("Click New tournament to host one.\nThe bracket fills in by itself as people duel.")
        footer:SetText("")
        return
    end

    title:SetText(t.name)
    local parts = { "Hosted by " .. UI.Name(t.host, true) }
    if status == "signup" then
        parts[#parts + 1] = ("sign-ups open: %d / %d players"):format(#T.Entrants(t), T.MAX_PLAYERS)
        local total = 0
        for _, x in pairs(T.Sides(T.Pot(t, T.CHAMPION))) do total = total + x.amt end
        if total > 0 then parts[#parts + 1] = "champion pot " .. Money(total) end
        mode = "bracket"
        signup:Show()
        RefreshSignup(t)
    else
        local b = T.Bracket(t)
        parts[#parts + 1] = #t.seeds .. " players"
        if status == "cancelled" then
            parts[#parts + 1] = Tint("cancelled", "bad")
        elseif status == "expired" then
            parts[#parts + 1] = Tint("expired", "bad")
        elseif status == "finished" then
            parts[#parts + 1] = "champion: " .. UI.Name(b.champion, true)
        else
            local m = T.CurrentMatch(b, Compat.PlayerKey())
            if m then
                local opp = m.a == Compat.PlayerKey() and m.b or m.a
                parts[#parts + 1] = Tint(("your %s: vs %s"):format(T.RoundName(m.r, b.rounds):lower(), Short(opp)), "ember")
            end
        end
        UpdateViews(t)
        if mode == "bets" then
            betsView:Show()
            RefreshBets(t)
        else
            bracket:Show()
            RefreshBracket(t)
        end
    end
    sub:SetText(table.concat(parts, Tint("   |   ", "faint")))
end

UI:AddTab("Tournament", "banner", Build, Refresh, function() return T:ActionCount() end)

ns:On("TOURNEY_CHANGED", function() UI:RequestRefresh() end)

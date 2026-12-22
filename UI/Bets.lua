local _, ns = ...
local Compat, Data, UI = ns.Compat, ns.Data, ns.UI
local Bets = ns.Bets
local C, Tint = UI.C, UI.Tint

-- Bets tab: payments and challenges waiting on you first, then every challenge: who's on whom,
-- how much, and what you have riding on it. Cancel until the duel starts; pay or confirm
-- payments once it's decided. Public pots can't be started any more, but ones made by older
-- versions still show here so they can be cancelled and paid.

local ROWS = 16
local ROW_HEIGHT = 23
local SHOW_FINISHED_DAYS = 3 -- finished pots and challenges stay in the list this long

local COLUMNS = {
    { key = "status", label = "Status", width = 78 },
    { key = "what",   label = "Duel",   width = 256 },
    { key = "pot",    label = "Pot",    width = 184, color = C.muted },
    { key = "you",    label = "You",    width = 112 },
    { key = "action", label = "",       width = 88 },
}

-- Hover text for the row buttons.
local ACTION_TIPS = {
    Accept = "Put in the same amount. Whoever wins your next duel against them takes it all. You can cancel until the duel starts.",
    Decline = "Turn the challenge down. Nobody owes anything.",
    Cancel = "Take your bet back. Once the duel has started, it still counts.",
    Pay = UI.PAY_TIP,
    ["Got it"] = UI.GOT_IT_TIP,
}

local tbl, empty
local tiles = {} -- the totals along the top

local function Name(key) return UI.Name(key, true) end
local Money = Compat.MoneyText

local function Versus(pool)
    return ("%s vs %s"):format(Name(pool.a), Name(pool.b))
end

local function PotText(pool)
    local ta, ca, tb, cb = Bets.Pot(pool)
    if ca + cb == 0 then return Tint("nothing in it", "faint") end
    if pool.challenge then return Money(ta + tb) .. " total" end
    return ("%s %s (%d)  -  %s %s (%d)"):format(Compat.DisplayName(pool.a), Money(ta), ca, Compat.DisplayName(pool.b), Money(tb), cb)
end

-- An open challenge as seen by us.
local function DescribeChallenge(pool, item, me)
    local challenger, challenged = Bets.Challenger(pool), pool.challenge
    local theirs = pool.stakes[challenger]
    local amount = theirs and Money(theirs.amt) or "?"
    item.what = ("%s challenges %s for %s"):format(Name(challenger), Name(challenged), amount)
    item.status = "challenge"
    local answer = pool.stakes[challenged]

    if theirs and theirs.cancel then
        item.status, item.priority = "cancelled", 6
        -- We had accepted: our bet is still in there until we take it back.
        if challenged == me and answer and not answer.cancel then item.action, item.priority = "Cancel", 3 end
    elseif Bets.Declined(pool) or (answer and answer.cancel) then -- declined, or accepted then withdrew
        item.status, item.priority = "declined", 5
        if challenger == me then item.action = "Cancel" end
    elseif answer and not answer.cancel then
        item.status = "accepted"
        if me == challenger or me == challenged then item.action = "Cancel" end
    elseif challenged == me then
        item.what = ("%s challenges you for %s"):format(Name(challenger), amount)
        item.action, item.action2, item.priority = "Accept", "Decline", 1
    elseif challenger == me then
        item.action = "Cancel"
    end
    local mine = Bets.MyStake(pool)
    item.you = mine and Money(mine.amt) or "-"
end

-- The rows for one pool: its own row, plus a row per payment that involves us.
local function Describe(pool, items)
    local me = Compat.PlayerKey()
    local state = Bets.State(pool)
    local stake = pool.stakes[me]
    local mine = Bets.MyStake(pool)
    local item = { pool = pool, state = state, priority = 6, pot = PotText(pool) }

    if state == "open" then
        item.priority = 3
        if pool.challenge then
            DescribeChallenge(pool, item, me)
        else
            item.what = Versus(pool)
            item.you = mine and ("%s on %s"):format(Money(mine.amt), Compat.DisplayName(mine.side))
                or (stake and Tint("cancelled", "faint") or "-")
            if mine then item.action = "Cancel" end
        end
    else
        local net = Bets.Payouts(pool)
        local kind = pool.challenge and "challenge" or "pot"
        if state == "expired" then
            item.what = Versus(pool) .. Tint(" - no duel", "faint")
        elseif state == "void" then
            local why = pool.challenge and "not accepted" or "one-sided"
            item.what = ("%s beat %s"):format(Name(pool.res), Name(Bets.Other(pool, pool.res))) .. Tint(" - " .. why .. ", no payout", "faint")
        else
            item.what = ("%s beat %s"):format(Name(pool.res), Name(Bets.Other(pool, pool.res))) .. Tint(" (" .. kind .. ")", "faint")
            item.priority = state == "settled" and 4 or 5
        end
        local result = net and net[me]
        if result and result > 0 then
            item.you = Tint("+" .. Money(result), "good")
        elseif result and result < 0 then
            item.you = Tint("-" .. Money(-result), "bad")
        else
            item.you = "-"
        end

        for _, t in ipairs(Bets.Transfers(pool)) do
            if not t.paid and (t.from == me or t.to == me) then
                local payer = t.from == me
                items[#items + 1] = {
                    pool = pool, transfer = t, priority = 1,
                    status = payer and "pay" or "incoming",
                    what = payer and ("You owe %s"):format(Name(t.to)) or ("%s owes you"):format(Name(t.from)),
                    pot = ("%s beat %s"):format(Compat.DisplayName(pool.res), Compat.DisplayName(Bets.Other(pool, pool.res))),
                    you = Money(t.copper),
                    action = payer and "Pay" or "Got it",
                }
            end
        end
    end
    item.status = item.status or state
    items[#items + 1] = item
end

local function DoAction(item, which)
    local pool = item.pool
    local action = which == 2 and item.action2 or item.action
    if action == "Accept" then
        local theirs = pool.stakes[Bets.Challenger(pool)]
        if not theirs then return end
        UI.Confirm(("Accept %s's challenge for %s?\n\nYou put in the same amount, and whoever wins your next duel takes it all. You can cancel until the duel starts."):format(
            Compat.DisplayName(Bets.Challenger(pool)), Money(theirs.amt)), function()
            UI.Report(Bets:Accept(pool.id))
        end)
    elseif action == "Decline" then
        UI.Report(Bets:Decline(pool.id))
    elseif action == "Cancel" then
        local mine = Bets.MyStake(pool)
        if not mine then return end -- cancelled meanwhile; the list catches up in a moment
        local text = pool.challenge and ("Cancel your %s challenge?"):format(Money(mine.amt))
            or ("Cancel your %s bet on %s?"):format(Money(mine.amt), Compat.DisplayName(mine.side))
        UI.Confirm(text .. "\n\nIf the duel has already started, your bet still counts.",
            function() UI.Report(Bets:Cancel(pool.id)) end)
    elseif action == "Pay" then
        Bets:Pay(pool.id, item.transfer.to)
    elseif action == "Got it" then
        local t = item.transfer
        UI.Confirm(("Did %s pay you %s?"):format(Compat.DisplayName(t.from), Money(t.copper)), function()
            UI.Report(Bets:MarkPaid(pool.id, t.from))
        end)
    end
end

local function Build(content)
    local gap = 8
    local width = (UI.CONTENT_WIDTH - 4 * gap) / 5
    for i, tile in ipairs({
        { "Your betting total", "Won minus lost, over every bet that's been decided." },
        { "Owed to you", "Press Got it when someone has paid you." },
        { "You owe", "Press Pay when you're next to them, or at a mailbox." },
        { "Reserved", "Riding on bets that aren't decided yet, tournaments included, plus what you owe from tournaments." },
        { "Free to bet", "Your gold, minus what's reserved and what you owe." },
    }) do
        tiles[i] = UI.StatTile(content, width, 44, tile[1])
        tiles[i]:SetPoint("TOPLEFT", (i - 1) * (width + gap), 0)
        UI.SetTooltip(tiles[i], tile[1], tile[2])
    end

    tbl = UI.CreateTable(content, COLUMNS, ROWS, { top = 58, rowHeight = ROW_HEIGHT })
    UI.AddBetWidgets(tbl, function(item) DoAction(item, 1) end)
    local youCol = COLUMNS[#COLUMNS - 1]
    for _, row in ipairs(tbl.rows) do
        -- Second button (Decline) sits in the "You" column, which is empty for those rows.
        row.button2 = UI.Button(row, "", 88, function(self)
            if self:GetParent().item then DoAction(self:GetParent().item, 2) end
        end)
        row.button2:SetHeight(20)
        row.button2:SetPoint("RIGHT", row, "LEFT", youCol.x + youCol.width, 0)
    end
    empty = UI.CreateEmpty(content, "coins", -170)
end

local function SetButton(button, action)
    button:SetShown(action ~= nil)
    if not action then return end
    button:SetText(action)
    button:SetStyle(UI.ACTION_STYLE[action])
    UI.SetTooltip(button, action, ACTION_TIPS[action])
end

-- Should this pool be in the list? Finished ones stay for a few days after they were decided
-- or ran out; ones that ran out with nothing in them (cancelled, declined) don't matter.
local function IsListed(pool)
    local state = Bets.State(pool)
    if state == "open" or state == "settled" then return true end
    if state == "expired" and (Bets.Declined(pool) or #Bets.ValidStakes(pool) == 0) then return false end
    local ended = pool.rs or (pool.t + Bets.OPEN_DAYS * 86400)
    return ended > Compat.Now() - SHOW_FINISHED_DAYS * 86400
end

local function Refresh()
    local items = {}
    for _, pool in pairs(Bets:All()) do
        if IsListed(pool) then Describe(pool, items) end
    end
    table.sort(items, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        if a.pool.t ~= b.pool.t then return a.pool.t > b.pool.t end
        return a.pool.id < b.pool.id
    end)

    tbl:Fill(items, function(row, item)
        local c = row.cells
        row.pill:Set(unpack(UI.BET_STATUS[item.status]))
        c.what:SetText(item.what)
        c.pot:SetText(item.pot)
        c.you:SetText(item.action2 and "" or item.you)
        SetButton(row.button, item.action)
        SetButton(row.button2, item.action2)
        row.selectedTex:SetShown(item.priority == 1)
    end)

    for _, tile in ipairs(tiles) do tile:SetShown(Data.guild ~= nil) end
    if not Data.guild then
        empty:Set("You need to be in a guild to bet.")
        return
    end
    empty:Set(#items == 0 and "Nothing yet. Challenge someone from Members.")
    local total, owedToMe, iOwe = Bets:Balance()
    tiles[1]:Set((total < 0 and "-" or total > 0 and "+" or "") .. Money(math.abs(total)), total < 0 and C.bad or total > 0 and C.good or C.text)
    tiles[2]:Set(Money(owedToMe), owedToMe > 0 and C.good or C.faint)
    tiles[3]:Set(Money(iOwe), iOwe > 0 and C.warn or C.faint)
    local reserved = Bets:Committed() - iOwe
    tiles[4]:Set(Money(reserved), reserved > 0 and C.ember or C.faint)
    tiles[5]:Set(Money(Bets:Available()), C.text)
end

UI:AddTab("Bets", "coins", Build, Refresh, function() return Bets:ActionCount() end)

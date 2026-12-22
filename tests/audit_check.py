"""Regression checks for the bugs found while going through the whole addon for 0.10.1."""
import os
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "sim.py"), encoding="utf-8").read()
exec(src.split("# --- 1. Login and sync")[0])   # only the harness, not the scenarios

DAY = 86400
def reset():
    clients.clear()
def later(seconds):
    for x in online(): x.run(f"SERVER_TIME = SERVER_TIME + {seconds}")
def roster(c, names):
    c.run("ROSTER = {" + ",".join(f'{{"{K(n)}","WARRIOR",70}}' for n in names) + "}; FIRE('GUILD_ROSTER_UPDATE')")
def challenge(c, who, gold):
    return c.eval(f'(NS.Bets:Challenge("{K(who)}", {gold * 10000}))')

# 1. A king who leaves the guild doesn't take the crown with them.
a, b, c = login("Anna", "WARRIOR", 70), login("Bo", "MAGE", 70), login("Carl", "WARRIOR", 70)
pump(20)
duel("Carl", "Bo")
check(a.king() == K("Carl"), "Carl is the king")
logout("Carl")
for x in online(): roster(x, ["Anna", "Bo"])
check(a.king() is None, "the crown is free once the king has left the guild")
duel("Anna", "Bo")
check(a.king() == K("Anna") and b.king() == K("Anna"), "the next winner takes it")

# 2. A challenge made while nobody else is online reaches them when both are on again,
#    even if they logged in first (their request found nobody).
reset()
a = login("Anna", "WARRIOR", 70)
pump(20)
bid = challenge(a, "Bo", 5)
pump(10)
saved = logout("Anna")
b = login("Bo", "MAGE", 70)
pump(30)
a = login("Anna", "WARRIOR", 70, saved)
pump(60)
check(b.bet_state(bid) == "open", "Bo gets the challenge Anna made while he was offline")

# 3. Gold isn't stuck in a challenge the other side backed out of.
reset()
a, b = login("Anna", "WARRIOR", 70), login("Bo", "MAGE", 70)
pump(20)
bid = challenge(a, "Bo", 5); pump(10)
b.run(f'NS.Bets:Accept("{bid}")'); pump(10)
a.run(f'NS.Bets:Cancel("{bid}")'); pump(10)
check(b.eval("NS.Bets:Committed()") == 50000, "right after the cancel the duel may still be on, so Bo's gold stays reserved")
b.run('NS.UI:ShowTab("Bets"); ADVANCE(1)')
check(b.eval('(function() local r = FINDTEXT("Cancel"); return r ~= nil and r.shown end)()'), "Bo can take his bet back too")
pump(5); later(700)
check(b.eval("NS.Bets:Committed()") == 0, "Bo's gold is free again after a cancelled challenge")
bid = challenge(a, "Bo", 5); pump(10)
b.run(f'NS.Bets:Decline("{bid}")'); pump(10)
check(a.eval("NS.Bets:Committed()") == 0, "a declined challenge doesn't hold Anna's gold")
check(challenge(a, "Bo", 3) is not None, "Anna can challenge Bo again after he declined")

# 4. News is per character: an alt seeing a result first doesn't hide it from the main.
reset()
a, b = login("Anna", "WARRIOR", 70), login("Bo", "MAGE", 70)
pump(20)
bid = challenge(a, "Bo", 5); pump(10)
b.run(f'NS.Bets:Accept("{bid}")'); pump(10)
saved = logout("Anna")
# The result (from Bo's side) reaches Anna's account while she's on her alt.
b.run('FIRE("PLAYER_REGEN_DISABLED")'); pump(20)
b.L.globals().FIRE("CHAT_MSG_SYSTEM", "Anna has defeated Bo in a duel"); pump(8)
alt = login("Annalt", "MAGE", 20, saved); pump(40)
check(alt.bet_state(bid) == "settled", "the alt has the result")
saved = logout("Annalt")
a = login("Anna", "WARRIOR", 70, saved); pump(20)
check("You won" in a.prints(), "Anna is still told she won")
saved = logout("Anna")
a = login("Anna", "WARRIOR", 70, saved); pump(20)
check("You won" not in a.prints(), "but only once")

# 5. An old finished tournament stays forgotten when someone else still has it.
reset()
a, b = login("Anna", "WARRIOR", 70), login("Bo", "MAGE", 70)
pump(20)
tid = a.eval('(NS.Tournament:Create("Old Cup"))'); pump(5)
a.run(f'NS.Tournament:Cancel("{tid}")'); pump(10)
later(40 * DAY)
a.run("NS.Tournament:Prune()")
has = lambda x: x.eval(f'NS.Tournament:All()["{tid}"] ~= nil')
check(not has(a) and has(b), "Anna forgot it, Bo hasn't yet")
a.run("NS.Sync:Request()"); pump(40)
check(not has(a), "Bo's copy doesn't bring it back")

# 6. Long items arrive even when they take longer than a minute to send.
reset()
a, b = login("Anna", "WARRIOR", 70), login("Bo", "MAGE", 70)
pump(20)
a.run('''local e = NS.Data:MyEntry()
  for i = 1, 600 do e.h2h[("Stranger%03d-Spineshatter"):format(i)] = { w = 1, l = 0 } end
  e.rev = e.rev + 1; NS.Sync:SendOwn()''')
pump(200)
check(b.eval(f'(function() local n = 0 for _ in pairs(NS.Data:Entries()["{K("Anna")}"].h2h) do n = n + 1 end return n end)()') == 600,
      "a record against 600 people syncs")

# 7. Guild info that goes missing for a moment (loading screens) doesn't drop the guild.
a.run('local real = GetGuildInfo; GetGuildInfo = function() end; FIRE("PLAYER_GUILD_UPDATE", "player"); GetGuildInfo = real')
check(a.eval("NS.Data.guild ~= nil"), "the guild is kept while its name is loading")
a.run('PLAYER.guild = nil; FIRE("PLAYER_GUILD_UPDATE", "player")')
check(a.eval("NS.Data.guild == nil"), "leaving the guild still counts")

# 8. High Roller keeps counting after old bets are forgotten.
reset()
a, b = login("Anna", "WARRIOR", 70), login("Bo", "MAGE", 70)
pump(20)
def big_win():
    bid = challenge(a, "Bo", 60); pump(8)
    b.run(f'NS.Bets:Accept("{bid}")'); pump(8)
    duel("Anna", "Bo")
    a.run(f'NS.Bets:MarkPaid("{bid}", "{K("Bo")}")'); pump(8)
big_win(); big_win()
check(a.badge("Anna", "hr") == 2, "two big wins")
later(40 * DAY)
for x in online(): x.run("NS.Bets:Prune()")
check(a.eval("BETCOUNT()") == 0, "the old bets are forgotten")
big_win()
check(a.badge("Anna", "hr") == 3, "the third big win counts too")

# 9. An expired challenge is listed as expired for a few days instead of vanishing.
bid = challenge(a, "Bo", 5); pump(8)
later(8 * DAY)
a.run('NS.UI:ShowTab("Bets"); ADVANCE(1)')
check("Expired" in a.eval("ALLTEXT()"), "the Bets tab shows the expired challenge")

# 10. Two different copies of one person's tournament bet settle on one, instead of being
#     sent back and forth forever.
reset()
a, b, c = login("Anna", "WARRIOR", 70), login("Bo", "MAGE", 70), login("Carl", "WARRIOR", 70)
pump(20)
tid = a.eval('(NS.Tournament:Create("Cup"))'); pump(5)
for x in online(): x.run(f'NS.Tournament:Join("{tid}")'); pump(5)
a.run(f'NS.Tournament:Bet("{tid}", "W", "{K("Anna")}", 10000)'); pump(10)
a.run(f'local s = NS.Tournament:All()["{tid}"].pots.W.stakes["{K("Anna")}"]; s.amt = 20000; s.t = s.t + 5; NS.Sync:SendTourney("{tid}", true)')
pump(30)
all_agree(lambda x: x.eval(f'NS.Tournament:All()["{tid}"].pots.W.stakes["{K("Anna")}"].amt'), "the bet is the same everywhere")
before = len(sent_log); pump(60)
check(len(sent_log) - before == 0, "and nobody keeps resending it")

# 11. Messages stay within the 255-byte limit with long Cyrillic names (2 bytes a letter).
reset()
a = login("Anna", "WARRIOR", 70); pump(20)
name = "Ы" * 12 + "-" + "Ы" * 24
a.run(f'''local e = NS.Data.Deserialize(NS.Data.Serialize(NS.Data:MyEntry())); e.rev = 1234567
  for i = 1, 30 do e.h2h[("Foe%d-Spineshatter"):format(i)] = {{ w = 1, l = 1 }} end
  NS.Data:Entries()["{name}"] = e; ERRORS = {{}}
  FIRE("CHAT_MSG_ADDON", "DuelLadder", "Q^1", "GUILD", "Bo-Spineshatter")''')
try:
    pump(60); ok = True
except Exception as err:
    ok = False
check(ok, "no message is over 255 bytes")

# 12. A tournament whose host disappeared doesn't block new ones or hold gold forever.
reset()
a, b, c = login("Anna", "WARRIOR", 70), login("Bo", "MAGE", 70), login("Carl", "WARRIOR", 70)
pump(20)
tid = a.eval('(NS.Tournament:Create("Ghost Cup"))'); pump(5)
for x in online(): x.run(f'NS.Tournament:Join("{tid}")'); pump(5)
b.run(f'NS.Tournament:Bet("{tid}", "W", "{K("Bo")}", 50000)'); pump(5)
a.run(f'NS.Tournament:Start("{tid}")'); pump(10)
check(b.eval("NS.Bets:Committed()") == 50000, "Bo's champion bet is riding")
logout("Anna")
later(10 * DAY)
check(b.eval('(NS.Tournament:Create("New Cup"))') is None, "after 10 quiet days it still counts as running")
later(5 * DAY)
check(b.eval(f'NS.Tournament.Status(NS.Tournament:All()["{tid}"])') == "expired", "after 15 it has expired")
check(b.eval("NS.Bets:Committed()") == 0, "Bo's gold is free again")
check(b.eval('(NS.Tournament:Create("New Cup"))') is not None, "and Bo can host a new one")

# 13. A tournament isn't forgotten right after a late final just because it started long ago.
reset()
a, b, c = login("Anna", "WARRIOR", 70), login("Bo", "MAGE", 70), login("Carl", "WARRIOR", 70)
pump(20)
tid = a.eval('(NS.Tournament:Create("Slow Cup"))'); pump(5)
for x in online(): x.run(f'NS.Tournament:Join("{tid}")'); pump(5)
a.run(f'NS.Tournament:Start("{tid}")'); pump(10)
for days in (12, 12, 12):
    later(days * DAY)
    m = a.eval(f'(function() for _, m in pairs(NS.Tournament.Bracket(NS.Tournament:All()["{tid}"]).byId) do if m.live then return m.a .. " " .. m.b end end end)()')
    if m: duel(*[k.split("-")[0] for k in m.split()])
check(a.eval(f'NS.Tournament.Status(NS.Tournament:All()["{tid}"])') == "finished", "a slow tournament finishes after 36 days")
a.run("NS.Tournament:Prune()")
check(a.eval(f'NS.Tournament:All()["{tid}"] ~= nil'), "and is still there to look at")

print()
print(f"{failures} failure(s)")

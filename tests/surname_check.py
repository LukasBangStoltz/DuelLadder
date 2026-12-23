"""Checks for WoW Forever's names: no realm, and UnitName returns first name and surname while the
guild roster, addon messages and duel results say "First Surname"."""
import os
HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "sim.py"), encoding="utf-8").read().split("# --- 1. Login and sync")[0])

REALM = ""
SVEN, KAKA, KAJ = "Sven Svedig", "Kakashi Klunkesved", "Sven Kaj"  # two share a first name
ROSTER = [(SVEN, "WARRIOR", 58), (KAKA, "MAGE", 57), (KAJ, "WARRIOR", 20)]

class ForeverClient(Client):
    def __init__(self, name, cls, level, db=None, now=1000):
        first, last = name.split(" ")
        super().__init__(name, cls, level, db, now, extra=f"""
            UNITS.player = {{ "{first}", "{last}" }}
            function RegionalUniqueNamesEnabled() return true end
            -- The roster has no realm, not even the dash.
            local real = GetGuildRosterInfo
            function GetGuildRosterInfo(i)
                return (real(i):gsub("%-$", "")), select(2, real(i))
            end""")

def login(name, cls, level, db=None):
    now = max([c.eval("NOW") for c in online()] or [1000])
    clients[name] = ForeverClient(name, cls, level, db, now)
    return clients[name]

Client.key = lambda self: self.name  # senders have no realm either

def members(c): return sorted(c.eval("NS.Data:Members()").values())

# What 0.10.1 saved: first names only.
OLD = """{ myChars = { ["Sven-"] = true, ["Sven-CAMWOWEU4Realm8PvP"] = true }, guilds = { ["/%s"] = { entries = {
    ["Sven-"] = { rev = 19, w = 0, l = 0, class = "WARRIOR" }, ["Kakashi-"] = { rev = 16, w = 0, l = 0 } } } } }""" % GUILD
s = login(SVEN, "WARRIOR", 58, OLD)
k = login(KAKA, "MAGE", 57)
j = login(KAJ, "WARRIOR", 20)
pump(40)

everyone = sorted(K(n) for n in (SVEN, KAKA, KAJ))
for c in (s, k, j):
    check(members(c) == everyone, f"{c.name} sees all three members: {members(c)}")
check(s.eval('NS.Data:Entries()["Sven-"] == nil and NS.Data:Entries()["Kakashi-"] == nil'), "old first-name entries are gone")
check(sorted(s.eval("DuelLadderDB.myChars").keys()) == [K(SVEN)], "only the full name is marked as our own character")

# Duels, however the result writes the names.
duel(SVEN, KAKA)
check(s.stat(SVEN, "w") == 1 and k.stat(KAKA, "l") == 1, "both duelists record a duel")
check(all(c.stat(SVEN, "rating") == 1520 and c.stat(KAKA, "rating") == 1480 for c in (s, k, j)), "everyone sees the new ratings")
for c in (s, k):
    c.L.globals().FIRE("CHAT_MSG_SYSTEM", "Kakashi-Klunkesved has defeated Sven-Svedig in a duel")
pump(8)
check(s.stat(KAKA, "w") == 1 and k.stat(SVEN, "l") == 1, "names written First-Surname count too")
check(j.stat(KAJ, "w") == 0 and j.stat(KAJ, "l") == 0, "someone with the same first name isn't mixed in")
check(s.eval(f'NS.Compat.DisplayName("{K(KAKA)}")') == KAKA, "names are shown without the dash")

# Trading and a bet, both of which need the name of a unit or another member.
s.run('UNITS.target = { "Kakashi", "Klunkesved" }')
check(s.eval(f'NS.Compat.FindUnit("{K(KAKA)}")') == "target", "the opponent is found among our units")
s.run(f'assert(NS.Bets:Challenge("{K(KAKA)}", 10000))')
pump(10)
check(k.eval("BETCOUNT()") == 1, "a challenge reaches the one challenged")

if failures:
    raise SystemExit(1)

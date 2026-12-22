"""Checks the window itself: the tabs fit under it, every texture it asks for is in Art and has a
size the game can load, and the cards on top of it open and close."""
import glob, os, re, struct
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
src = open(os.path.join(HERE, "sim.py"), encoding="utf-8").read()
exec(src.split("# --- 1. Login and sync")[0])   # only the harness, not the scenarios

# Remember every size, position and texture, which the fake widgets otherwise throw away.
c = Client("Anna", "WARRIOR", 70, extra="""
  TEXTURES = {}
  local orig = CreateFrame
  local function Watch(f)
    rawset(f, "SetSize", function(s, w, h) rawset(s, "w", w) end)
    rawset(f, "SetPoint", function(s, ...) rawset(s, "point", { ... }) end)
    local create = f.CreateTexture
    rawset(f, "CreateTexture", function(...)
      local t = create(...)
      rawset(t, "SetTexture", function(_, path) TEXTURES[tostring(path)] = true end)
      return t
    end)
    return f
  end
  function CreateFrame(...) return Watch(orig(...)) end
""")
c.run("ADVANCE(5); NS.UI:Toggle()")

# --- Tabs ----------------------------------------------------------------------------------
n = c.eval('(function() local n = 0 while _G["DuelLadderFrameTab" .. (n + 1)] do n = n + 1 end return n end)()')
check(n == 5, f"there are five tabs ({n})")
window = c.eval("DuelLadderFrame.w")
edges = [(c.eval(f"DuelLadderFrameTab{i}.point[4]"), c.eval(f"DuelLadderFrameTab{i}.w")) for i in range(1, n + 1)]
check(edges[0][0] >= 0 and edges[-1][0] + edges[-1][1] <= window, f"the tabs end at {edges[-1][0] + edges[-1][1]}px, inside the {window}px window")
check(all(a[0] + a[1] <= b[0] for a, b in zip(edges, edges[1:])), "the tabs don't overlap")

# --- Textures --------------------------------------------------------------------------------
for tab in ["Ladder", "Members", "Bets", "Tournament", "Badges"]:
    c.run(f'NS.UI:ShowTab("{tab}"); ADVANCE(1)')
c.run('NS.UI.Confirm("Sure?", function() SAID_YES = true end)')
wanted = {t.split("\\")[-1] for t in c.eval("TEXTURES").keys() if "DuelLadder\\Art\\" in t}
for path in glob.glob(os.path.join(ROOT, "*.lua")) + glob.glob(os.path.join(ROOT, "UI", "*.lua")):
    wanted |= set(re.findall(r'(?:UI\.Glyph\("|\|T%s)(\w+)', open(path, encoding="utf-8").read())) # drawn inside text
have = {os.path.splitext(f)[0] for f in os.listdir(os.path.join(ROOT, "Art"))}
check(len(wanted) > 15, f"the window uses its own textures ({len(wanted)})")
check(not wanted - have, f"every texture it asks for is in Art {sorted(wanted - have) or ''}")
check(not have - wanted, f"nothing in Art goes unused {sorted(have - wanted) or ''}")
bad = []
for f in os.listdir(os.path.join(ROOT, "Art")):
    head = open(os.path.join(ROOT, "Art", f), "rb").read(18)
    w, h, bits = struct.unpack("<HHB", head[12:17])
    if w & (w - 1) or h & (h - 1) or max(w, h) > 1024 or bits != 32: bad.append(f"{f} {w}x{h}x{bits}")
check(not bad, f"every texture is 32-bit with power-of-two sides {bad or ''}")

# --- Cards -------------------------------------------------------------------------------------
check(c.eval("NS.UI.dialog.shown") is True, "a question opens a card")
c.run("NS.UI.dialog.no.scripts.OnClick(NS.UI.dialog.no)")
check(c.eval("NS.UI.dialog.shown") is False and c.eval("SAID_YES") is None, "No closes it and does nothing")
c.run('NS.UI.Confirm("Sure?", function() SAID_YES = true end); ACCEPT_POPUP()')
check(c.eval("NS.UI.dialog.shown") is False and c.eval("SAID_YES") is True, "Yes closes it and goes ahead")
c.run('NS.UI.Confirm("Sure?", function() end); NS.UI:ShowTab("Ladder")')
check(c.eval("NS.UI.dialog.shown") is False, "switching tabs closes it too")
c.run('NS.UI.Prompt("Name?", "Create", 32, function(name) NAMED = name end)')
c.run('NS.UI.dialog.box:SetText("Winter Brawl"); ACCEPT_POPUP()')
check(c.eval("NAMED") == "Winter Brawl", "a card with a text box hands over what was typed")

print()
print(f"{failures} failure(s)")

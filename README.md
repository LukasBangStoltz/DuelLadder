# DuelLadder

A guild duel ladder for World of Warcraft: ratings, titles, King of the Hill, badges,
head-to-head records and gold betting for every character in your guild. Works in
**TBC Anniversary** (client 2.5.6), **WoW Forever** (client 1.60.1) and Retail.

Every character is its own entry, so alts show up separately. Stats are shared with the
guild over hidden addon messages, so everyone with the addon sees the same ladder, even
for members who are offline.

## Features

- **Ladder** - everyone ranked by rating, with title, wins, losses, win %, streaks, times
  fled and badge count. Click a column to sort.
- **Rating and titles** - chess-style (Elo) rating starting at 1500. Titles from Peasant to
  Warlord; Recruit until 5 duels.
- **King of the Hill** - the first winner takes the crown; beat the king to take it.
- **Members** - a profile for everyone with the addon: record, streaks, nemesis, favourite
  victim, biggest rival, badges and their record against every other member.
- **Challenges** (gold and silver) - challenge someone from their profile for an amount;
  they accept (matching it) or decline. The winner of your next duel takes it all.
  - Cancel until the duel starts. A cancel made mid-fight doesn't count.
  - You can't bet more than you have: new bets must fit in your gold minus what's already
    riding on undecided duels and what you still owe.
  - A bet with no duel within 7 days expires and is void, even if they fight later.
  - DuelLadder never moves money: it works out who pays whom, **Pay** fills in a trade
    (if they're next to you) or a mail, and the winner confirms with **Got it**.
- **Tournaments** - a knockout bracket of up to 16 players, drawn like a sports bracket.
  - Anyone can host. Members join; the host presses Start, which seeds the bracket by ladder
    rating (the top seeds get the byes) and locks it.
  - A match is decided by the first duel between its two players after the match opens.
    Duels from before that never count. The final is best of three. Tournament duels count
    for the ladder too.
  - The host can give a walkover (right-click the match) when someone doesn't show up.
  - A tournament nobody has played in for 14 days expires, and its undecided bets are void.
  - Every match has its own pot (open until its first duel starts; a walkover voids it),
    and there's a champion pot that closes when the host presses Start. Players can only bet
    on themselves.
- **Badges** - 21 badges like Flawless, Clutch, Giant Slayer, Kingslayer, Chicken and Champion.
- **Minimap button** with your record, the king, the top 3 and anything waiting on you.
- **Counts on the tabs**: a splash of blood with a number on Bets when challenges or payments
  need you, and the same on the Tournament tab for tournament payments.

## Install

1. Download the latest zip from [Releases](https://github.com/LukasBangStoltz/DuelLadder/releases),
   or clone this repo.
2. Put it in the AddOns folder of your client so you have `AddOns\DuelLadder\DuelLadder.toc`:
   - TBC Anniversary: `World of Warcraft\_anniversary_\Interface\AddOns`
   - WoW Forever: `World of Warcraft\_forever_\Interface\AddOns`
   - Retail: `World of Warcraft\_retail_\Interface\AddOns`
3. Restart the game (a `/reload` won't pick up new files).

Everyone in the guild should run the same version: sync formats change between versions.

## Commands

| Command | What it does |
| --- | --- |
| `/duels` | Show or hide the window |
| `/duels me` | Your profile |
| `/duels bets` | Open the Bets tab |
| `/duels tournament` | Open the Tournament tab |
| `/duels sync` | Ask the guild for fresh stats (normally automatic) |
| `/duels guildonly` | Toggle counting only duels against guild members |
| `/duels announce` | Toggle posting your wins in guild chat |
| `/duels minimap` | Show or hide the minimap button |

## How it works

- Duel results come from the system message ("X has defeated Y in a duel"), read with the
  client's own localized strings, so it works in any language. Each duelist records their
  own side.
- Only the owner of a character changes its stats; everyone else keeps the copy with the
  highest revision. Bets and tournaments are merged, since several people change parts of them.
- Every client works out a tournament's bracket from the duel history the same way, so it
  keeps going when the host is offline. Duels that decide matches are copied into the
  tournament, since each character only keeps its last 10 duels.
- Everything that differs between game clients lives in `Compat.lua`. The addon never reads
  combat data. On Retail and Forever, addon messages are blocked in boss fights, Mythic+ and
  rated PvP; sync waits and sends them once that lifts.

## Files

| File | Purpose |
| --- | --- |
| `Compat.lua` | Every client-specific API call |
| `Core.lua` | Event bus and startup |
| `Data.lua` | Saved data, rating, titles, crown, wire format |
| `Badges.lua` | Badge definitions and awarding |
| `Bets.lua` | Challenges, pots, payouts, payments |
| `Tournament.lua` | Tournaments: sign-ups, bracket, results, tournament pots |
| `Sync.lua` | Guild sync over addon messages |
| `Duel.lua` | Detecting duel results |
| `UI/Theme.lua` | The look: colours, textures, buttons, tables, cards |
| `UI/` | The window (`Frame.lua`) and one file per tab |
| `Art/` | The window's textures, drawn by `media/make_art.py` |
| `Commands.lua`, `Minimap.lua` | Slash commands and the minimap button |
| `Libs/` | LibStub, CallbackHandler, LibDataBroker, LibDBIcon |
| `tests/` | Out-of-game test harness (not loaded by WoW) |
| `media/` | Project logo and the script that draws `Art/` (not part of the addon) |

## Tests

The tests run the addon in a Lua 5.1 runtime with fake WoW APIs and simulate several guild
members dueling, syncing and betting. They need Python 3 and
[lupa](https://pypi.org/project/lupa/):

```bash
pip install lupa
```

```bash
python tests/run_all.py
```

To change a texture, edit `media/make_art.py` and run it (needs `pip install pillow numpy`).

The tests can't show what the window looks like in the game, so changes to the UI still
need a look in-game. GitHub runs them on every push (`.github/workflows/tests.yml`).

## Releasing

Releases are automatic. Merging a pull request into `main` publishes one when the version
in `DuelLadder.toc` is new (`.github/workflows/release.yml`):

1. In the pull request, bump `## Version:` in `DuelLadder.toc`. A pull request that changes
   addon files without a bump fails the "Version bump" check (`version-check.yml`).
2. Merge it. GitHub runs the tests, tags the merge commit `v<version>`, and the
   [BigWigs packager](https://github.com/BigWigsMods/packager) builds the zip (without
   `tests/`, see `.pkgmeta`) and publishes the GitHub Release.
3. Merges that don't change the version (docs, tests, workflows) publish nothing.

**CurseForge:** the project ID is in `DuelLadder.toc` (`## X-Curse-Project-ID`), and the
upload token is the repository secret `CF_API_TOKEN` (created under Author Settings → API
Tokens on authors.curseforge.com). Every release is uploaded to CurseForge too.
One zip works in every client: `## Interface: 20506, 120100, 16001` lists one version per
client (TBC Anniversary, Retail, WoW Forever), and the packager tags the CurseForge file with all of them. When a
client patches, update its number there.

## License

MIT - see [LICENSE](LICENSE). The bundled libraries in `Libs/` keep their own licenses.

<p align="center"><img src="media/logo.png" width="160" alt="Forever BG logo"></p>

# Forever BG

Battleground timers and **win math** for WoW Forever.

Instead of just a final-score guess, Forever BG tells you what to *do*:

- **Arathi Basin**: "Hold 3 bases to win (you have 2)", "Take 1 more", "Can lose 1 base and still win",
  and "Winning in 4:10 - 2000 to 1640", using Forever's per-team tick rates.
- **Warsong Gulch**: the score, and "your next cap wins" / "their next cap wins - stop it".
- **Alterac Valley**: how many buffs each general gets at 20:00 and how many bunkers or towers are left to burn.
- **Darkspear Islands**: learns each side's tick rate and projects the finish.
- **Match clock** in the panel's corner: how long the game has run, in every battleground.
- **Games to exalted** (`/fbg rep`, and after every game): wins or losses left for Warsong / Arathi / Alterac rep, at your own win rate, plus what your marks are worth. Rep per game and per mark is measured from your own games, so it fits Forever's numbers.

Timer bars:
- queue wait and time left to enter
- battle start
- base, tower and graveyard captures
- spirit-healer resurrection wave
- **rez waves at each graveyard** - "Enemy rez: Farm 0:12" / "Our rez: Stables", learned when you die there (and estimated when a base is capped); loops every 30 s. In Warsong Gulch both graveyards rez together on a 30 s cycle from the gates opening, so it is one bar, up from the start: "Rez: both sides"
- **body rez** - how long until you can rez at your corpse, and when a res offer runs out
- flag respawn, and a 10 s return bar when a flag is dropped in Warsong Gulch
- AV general buffs
- final score

Shift-click a bar to post its time to /say, Ctrl-click to battleground chat (like Capping; change either in /fbg); right-click it for settings. Raid-warning alerts fire when the game flips. Nothing shows outside a battleground except your queue timers.

## Commands

| | |
|---|---|
| `/fbg` | settings |
| `/fbg lock` / `unlock` | lock or move the bars and panel |
| `/fbg test` | show sample bars and panel |
| `/fbg rep` | games (wins / losses) and marks left to exalted |
| `/fbg minimap` | show / hide the minimap button |
| `/fbg reset` | reset all settings |
| `/fbg dump` | save the current score widgets (for bug reports) |

## Safe with this client's chat

WoW Forever marks chat messages as "secret". Addons that read them can break the chat window.
Forever BG never reads chat: everything comes from the score widgets and the map.

## Development

```
lua5.1 tests/test.lua
```

Releases: push a `v*` tag; GitHub Actions runs the tests and uploads to CurseForge.

MIT licensed.

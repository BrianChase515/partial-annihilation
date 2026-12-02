# Developing Partial Annihilation

Plain Lua on [LÖVE 11.5](https://love2d.org), with no other dependencies. Run it from the repo with `love .`.

## Layout

| File | What it does |
|---|---|
| `src/world.lua` | The simulation: economy, construction, combat, veterancy, fog of war, retreat and repair |
| `src/map.lua`, `src/path.lua` | Procedural symmetric maps; A* pathfinding with shared routes and a per-tick budget |
| `src/game.lua`, `src/ui.lua` | Input and the HUD |
| `src/render.lua`, `src/sprites*.lua`, `src/decor.lua`, `src/shots.lua`, `src/skillfx.lua` | Drawing: the world, the unit pictures (drawn in code), wrecks and tracks, projectiles, skill effects |
| `src/ai.lua`, `src/ai2.lua` | Annihilation's computer opponents |
| `src/commander.lua` | Commander levels, upgrades and the Nuke |
| `src/arena.lua`, `src/arena_ai.lua`, `src/jungle.lua` | Commander Arena: lanes, towers, creeps, the hero classes, the jungle |
| `src/craft*.lua` | Commander Craft: races, workers, heroes, creep camps and its AI |
| `src/squads.lua`, `src/squads_ai2.lua` | Commander of Heroes and War is Hell |
| `src/twin.lua` | Commander Wars (prototype): the twin-stick Commander, his three guns, aimed shots, the bot Commanders, pings and the portrait HUD |
| `src/mods.lua` | Modifiers: Alien Tech, Dropships, Metal Alert, Post-Apocalypse, Groovy, scoring |
| `src/automation.lua` | The Auto panel's standing orders |
| `src/music.lua`, `src/sfx.lua`, `src/voice.lua`, `src/cries.lua` | Music, positional sound, the announcer, War is Hell's voices |
| `src/scores.lua`, `src/online.lua` | High scores, the self-updater and the online leaderboard (via `curl` and GitHub) |
| `src/menu.lua`, `src/maps.lua`, `src/settings.lua` | Title screen, saved maps, settings |
| `tools/compose*.py`, `tools/sfx.py`, `tools/voices.py` | Generate the soundtrack, sound effects and announcer |
| `tools/leaderboard.py`, `.github/workflows/leaderboard.yml` | The leaderboard bot (checks a score issue, updates `LEADERBOARD.md`, replies, closes it) |

## Testing

Computer-vs-computer games run headless at high speed:

```sh
love . --smoketest     # a scripted "player" drives the real input handlers
love . --autotest 25 <seed> <size> <level1> <profile1> <level2> <profile2> [--mods alien,drops,convoy,apoc,groovy]
love . --autotest4 30 <seed> 128 ffa|2v2|3
love . --crafttest 20 <seed> 5/5 [raceA,raceB] [classA,classB]
love . --arenatest 25 <seed> <size> 1v1|2v2|1v2 <level> [class1,class2,...]
love . --tourney <coh|wih|rts> [games] [level2|mix] [level1|mix] [fixed]
love . --twintest 15 <seed> <size> 2|4|2v2 <level>   # Commander Wars: every Commander on the twin-stick bot
love . --maptest [seeds] [first seed]   # every Power Core reachable from every base by at least two ways in (1,080 maps by default)
love . --twinsmoke [minutes]   # Commander Wars with a scripted player: menu, keys, fire, dash, pings, HUD
tools/twinbatch.sh <games> <minutes> 2|4|2v2 <level> [size] [seed]   # many --twintest games: lengths, deaths, what hurt the Commanders (PA_TWINDBG=<team|0> traces the bots)
```

The tourney plays many games and reports win rates and a variety score (how far apart the games are); `fixed` replays the same map and armies so the variety left is the AI's own. Match logs record each side's play and the computer's decisions.

These tools quit from their last drawn frame, so keep their window visible: macOS may stop drawing a covered window and the run waits.

## The browser build

`docs/` is the browser version (love.js, served by GitHub Pages). It runs plain **Lua 5.1** with no JIT and no FFI, and its WebGL 1 renderer is stricter than desktop. Keep in mind:

- No `goto` (Lua 5.1 can't parse it): use `repeat ... until true` with `break` to skip to the next loop item.
- **`pcall` can't catch errors from LÖVE itself in the browser:** they crash the page. Check before you call (`love.filesystem.getInfo` before loading a file, and so on).
- No multisampled or mipmapped canvases, and no mipmaps on textures whose size isn't a power of two. `love.system.getOS() == "Web"` tells you where you are.

## Releasing

1. Bump `VERSION` and `D.VERSION` in `src/defs.lua` together. The first two numbers are the leaderboard season: changing them starts a fresh board.
2. `tools/build.sh` builds `PartialAnnihilation.love` into `dist/` (for the self-updater) and refreshes the browser build in `docs/`.
3. `tools/package.sh` builds the Windows zip and the Linux AppImage (it downloads the LÖVE 11.5 runtimes into `tools/cache/` the first time; the AppImage step needs Linux).
4. Commit and push. The game's title screen offers the update, the browser version updates when Pages redeploys, and the leaderboard bot opens the new season.

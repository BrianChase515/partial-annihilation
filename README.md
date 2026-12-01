<h1 align="center">Partial Annihilation</h1>

<p align="center"><b>A lightweight real-time strategy game in the spirit of Total Annihilation,<br>for players who'd rather command than micromanage.</b></p>

<p align="center">
  <a href="https://brianchase515.github.io/partial-annihilation/"><b>Play in your browser</b></a> &nbsp;·&nbsp;
  <a href="#download"><b>Download</b></a> &nbsp;·&nbsp;
  <a href="https://brianchase515.github.io/partial-annihilation/trailer.mp4"><b>Watch the trailer</b></a>
</p>

<p align="center"><img src="screenshots/battle.gif" alt="A large battle in Annihilation" width="720"></p>

Partial Annihilation is a free, open-source RTS for Windows, Mac, Linux, the Steam Deck and the browser. Four games share one engine: a land, sea and air RTS, a Warcraft-style hero mode, a lane-battle arena and a squad-tactics mode. All of them are built around a Commander who levels up like a roguelike hero, and an **Auto** panel that takes the busywork off your hands.

## Download

| Platform | Get it | How to run |
|---|---|---|
| **Browser** | [Play now](https://brianchase515.github.io/partial-annihilation/) | Nothing to install. Slower in very large battles, and no online leaderboard. |
| **Windows** | [PartialAnnihilation-windows.zip](dist/PartialAnnihilation-windows.zip) | Unzip and run `PartialAnnihilation.exe`. If Windows warns about an unknown publisher: *More info*, then *Run anyway*. |
| **Mac** | [PartialAnnihilation.love](dist/PartialAnnihilation.love) | Install [LÖVE 11.5](https://love2d.org) into Applications, then open the `.love` file with it. [Details](GUIDE.md#playing-on-a-mac) |
| **Linux / Steam Deck** | [PartialAnnihilation-x86_64.AppImage](dist/PartialAnnihilation-x86_64.AppImage) | Make it executable (`chmod +x`) and run it. On the Deck, add it to Steam as a non-Steam game. |

Every desktop version updates itself from the title screen, including the Windows and Linux builds (on the Steam Deck that works from Game Mode: no re-downloading). A gamepad works in every desktop version, including the Steam Deck's own controls.

## Game modes

<table>
<tr>
<td width="50%"><img src="screenshots/annihilation.jpg" alt="Annihilation"><br><b>Annihilation</b>: the full RTS. Metal and energy, factories, land, sea and air, up to four players with teams on procedural maps.</td>
<td width="50%"><img src="screenshots/craft.jpg" alt="Commander Craft"><br><b>Commander Craft</b>: two asymmetric races, gold and wood, up to three heroes, creep camps to hunt and seven maps.</td>
</tr>
<tr>
<td><img src="screenshots/arena.jpg" alt="Commander Arena"><br><b>Commander Arena</b>: just your hero, three lanes and endless creep waves. Ten classes, a jungle, shrines and a boss.</td>
<td><img src="screenshots/heroes.jpg" alt="Commander of Heroes"><br><b>Commander of Heroes</b>: no economy, a handful of named squads with two skills each, fighting over capture points. Or <i>War is Hell</i>, where the dead stay dead.</td>
</tr>
</table>

## Highlights

- **Your Commander is a roguelike hero.** He levels up from his own kills and picks one of two upgrades each time. At level 5 he gets a nuke, and one more for every level after.
- **Auto: standing orders.** Units flee at a health you choose (per unit type), idle constructors repair, expand and build power, and heroes you aren't controlling cast their own skills.
- **Veterans worth keeping.** Hurt units fall back to a factory or your flag to repair. Units that survive to level 5 become named Generals who lift the units around them.
- **Sight decides fights.** Battleships can hit anything on the map that someone can see, artillery outranges its own sight, and the Power Core in the centre watches over the map.
- **Opponents with personalities.** Difficulty 1 to 10, a personality drawn every game, and a match log that explains each choice the computer made.
- **Lightweight by design.** Everything is drawn in code, and a big four-player battle uses about 150 MB of memory, so it runs happily next to whatever else your machine is doing.
- **A soundtrack that follows the fighting**, a robot announcer, and a seasonal [online leaderboard](LEADERBOARD.md).

<table>
<tr>
<td width="33%"><img src="screenshots/nuke.jpg" alt="A nuke landing on an enemy base"></td>
<td width="33%"><img src="screenshots/battle-wrecks.jpg" alt="The aftermath of a battle: wrecks, tread marks and smoke"></td>
<td width="33%"><img src="screenshots/auto.jpg" alt="The Auto panel"></td>
</tr>
</table>

## Controls

| | |
|---|---|
| Select, move, attack | Left-click or drag to select; right-click to move or attack |
| Attack-move, stop, patrol, hold | `A`, `S`, `P`, `D` |
| Flee to your flag / plant the flag | `F` / `Ctrl+F` |
| Build | `Q W E R T Y U I` with a constructor or factory selected |
| Control groups | `Ctrl+1-9` to save, `1-9` to recall |
| Commander upgrade / nuke | `Z` or `X` / `N` |
| Hero skills (Arena, Craft) | `Q W E` and `R` for the ultimate |
| Camera | Scroll to zoom; arrow keys, screen edge or middle-drag to pan |
| Game speed / help | `+` `-` / `F1` |

## More

- **[Player guide](GUIDE.md)**: every mode in depth, the units, all controls and the controller layout.
- **[Leaderboard](LEADERBOARD.md)**: submit a score from the end-of-game screen.
- **[Developing](DEVELOPING.md)**: how it's built, the test tools and how to release.

## License

The code, music, sound effects and announcer are MIT ([LICENSE](LICENSE)). War is Hell's voices are recordings from OpenGameArt and Freesound under CC BY-SA 4.0, CC BY 3.0 and CC0 (see `assets/voice/CREDITS.md`). Interface icons are from [game-icons.net](https://game-icons.net), CC BY 3.0 (see `assets/icons/CREDITS.txt`). Built with [LÖVE](https://love2d.org).

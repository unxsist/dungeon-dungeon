# Hell, Inc.

![Hell, Inc.](docs/progress/2026-10-26-overnight/03_base_overview.jpg)

A Dungeon Keeper-inspired dungeon builder: you are a junior demon running a franchise
branch of Hell. 3D dungeon with height, Paper Mario-style cut-out characters, multiplayer
for up to 4 keepers. Working title.

- Design and roadmap: [`docs/DESIGN.md`](docs/DESIGN.md)
- Progress log with screenshots: [`docs/progress/`](docs/progress/README.md)
- The original January 2026 prototype lives in `legacy/` (tag `legacy-prototype`).

## Play

Download a build for Linux, Windows or macOS from [Releases](https://github.com/unxsist/dungeon-dungeon/releases), or run from source:

Requires Godot 4.7.

```sh
cd game
godot --path .                          # single player
godot --path . -- --host --players=2    # host a LAN game
godot --path . -- --join=HOST-ADDRESS   # join a LAN game
```

| Input | Action |
|---|---|
| LMB drag on earth/gold | Mark for digging (drag over marked tiles to unmark) |
| LMB on your imp | Pick it up (up to 8) |
| RMB | Drop the last picked-up creature on your territory |
| RMB on your imp | Slap it (works faster for a while) |
| 1 / button | Summon Imp spell (costs souls), then LMB on your territory |
| 2 - 6 | Build Treasury / Lair / Break Room / Library / Workshop: drag over your claimed floor |
| 7 | Sell rooms (half the cost back): drag over them |
| Hover a creature | Info card: activity, HP, mood, energy, food, wage owed |
| WASD / arrows / MMB drag / screen edge | Pan |
| Wheel / Ctrl+Wheel / Q, E | Zoom / tilt / rotate |
| Space | Jump to your heart |
| F3 / F8 | Debug overlay / cheat gold and souls |

## Test

```sh
cd game
godot --headless -s res://tests/run_tests.gd
godot --headless -s res://tests/view_smoke.gd
```

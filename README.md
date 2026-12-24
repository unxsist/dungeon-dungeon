# Hell, Inc.

![A branch of Hell: the Boss asleep at his desk, the Treasury and the Break Room](docs/progress/2026-10-29-painted-leftovers/01_hud_1440.jpg)

You are a junior demon with a franchise licence for a new branch of Hell. Dig out the rock, build rooms, hire monsters,
and keep them paid, fed and out of strikes, while auditors from Heaven and rival branches try to close you down. The
office jokes are the point: a troll from the union, payday, performance reviews, a Boss who hates being woken.

It is inspired by *Dungeon Keeper*, with flat paper puppets in a 3D dungeon, for one player or up to four on a local
network. Working title; made in Godot 4.7.

## How it grew

- **January 2026, a first try.** A dungeon to dig and claim. It still stands in [`legacy/`](legacy).
- **25 October, start again.** Rebuilt from nothing, with playing together in mind from the first day. The same evening
  there were rooms, staff, a payday, and staff who strike when it is late.
  ![The first staff in plain coloured rooms](docs/progress/2026-10-25-m1-staff/01_staff_overview.jpg)
- **26 October, rooms and faces.** Paper puppets with a front, a back and moods; rooms modelled in Blender; heroes who
  attack, a rival who plays by the same rules, spells and traps.
  ![The same rooms in 3D](docs/progress/2026-10-26-art-pass/01_rooms_3d.jpg)
- **26 October, the Boss.** Playing it showed that nobody knew what was going on. The glowing heart of the dungeon became
  a Boss asleep at his desk, and a first day at work teaches the game.
  ![The Boss in his corner office](docs/progress/2026-10-26-playtest1/01_boss_office.jpg)
- **27 October, a career.** Missions, new staff, fog, saved games. The map of the career was first a tower to climb. The
  same day it turned upside down: the lift goes down, because in Hell that is a promotion.
  ![The lift down to the core](docs/progress/2026-10-27-descent/01_overview.jpg)
- **28 October, a look that lasted a day.** The whole interface became a parody of office software. It was clever, and
  not nice to look at. A day later it was gone, for painted leather, brass and paper.
  ![Before and after](docs/progress/2026-10-28-painted-ui/02_menu_before_after.jpg)
- **28 to 31 October, out of the way.** The bars at the edges became loose painted pieces with the dungeon between them,
  the last icons were painted, and the briefing takes clicks again.

Every step has a report with pictures in [`docs/progress/`](docs/progress/README.md). The design is in
[`docs/DESIGN.md`](docs/DESIGN.md), the career in [`docs/CAMPAIGN.md`](docs/CAMPAIGN.md).

## What works, and what doesn't yet

Works: the whole loop of digging, building, hiring and defending; a career of twelve missions, skirmishes with twelve
rule changes, seven challenges; computer rivals; saving; playing over a local network; a long row of automatic tests.

Not there yet: playing over the internet, a gamepad, and a good balance in the last missions. Matches with three or four
rivals on a big map can go on for too long. Last worked on in October 2026.

## Play

Download a build for Linux, Windows or macOS from the [releases page](../../releases), or run it from source with
Godot 4.7:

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
godot --headless --import                       # once, after getting the source
godot --headless -s res://tests/run_tests.gd    # the rules, two players in step, speed
godot --headless -s res://tests/view_smoke.gd   # the real scene, played with a mouse
```

Without the recorded sounds (see below) 24 of the 2,976 checks in `run_tests` fail: they look for the voices of the rivals.
`audio_smoke.gd` needs the sounds too. The rest passes.

## About the sound

Sounds, voices and most of the music were made with ElevenLabs. Its terms allow them inside a finished game but not as
loose files, so they are in the releases and not in this repository. From source the game is silent, except for two
pieces of music that it computes itself (`art/audio/`).

## Credits and licence

Pictures: made with an image generator, then cut up and rigged by the scripts in `art/tools/`; rooms and furniture are
built by scripts in Blender. Fonts: Bricolage Grotesque, Fredoka, Inter, JetBrains Mono, Lilita One and Nunito (SIL Open
Font License, see `game/assets/fonts`). Engine: [Godot](https://godotengine.org). No licence chosen yet: all rights
reserved.

The history was tidied before publishing: times, generated audio and working notes were left out.

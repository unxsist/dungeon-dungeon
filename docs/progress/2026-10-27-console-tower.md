# One console, an elevator up HQ, and a campaign you grow into

Four changes after playing the last build:

1. **Grow into the game slowly.** The campaign is now **12 missions, one floor each**. Every mission introduces
   one to three things: a room, a creature, a spell, a trap or a mechanic. It names them in the briefing, badges
   them NEW in the console, points at them the first time, explains them in a Head Office line, and has an
   objective that makes you use them.
2. **The mission map looked generic.** It's gone. The career is now an **elevator ride up a 3D cutaway of
   Hell, Inc.'s HQ tower**, built in Blender like the game's rooms, with one furnished floor per mission.
3. **Drop the credits.** Done.
4. **The UI was cluttered.** The HUD is now **DK2-style**: one slim top bar with the stats, one bottom console
   with everything else. Nothing sits on the screen edges any more.

## The HUD: a top bar and one console

![Before and after](2026-10-27-console-tower/01_before_after.jpg)
*The same scene, before (left) and after (right).*

![The console](2026-10-27-console-tower/02_console.jpg)
*`--scenario=staff` with the new layout.*

- **Top bar:** the branch plate, gold (with capacity), souls, research, crafting and the payday clock on the
  left; the Boss's HP, the audit countdown, game speed, help and pause on the right.
- **Bottom console, on oxblood leather:**
  - **Left:** the minimap in a brass well.
  - **Middle:** tabs for Rooms, Spells, Traps, **Staff** and **Goals** over a tray of tiles.
  - **Right:** warning badges, a two-line memo ticker with the full history behind it, and the file box. The
    file box shows the creature or room you picked, or a short summary of your goals when nothing is picked.

![The info line](2026-10-27-console-tower/03_info_line.jpg)
*The info line hangs under the top bar, as in DK2. It shows the tool in your hand, or one line about whatever is
under the pointer: "Accountant Goblin · Lv 1 · Auditing the treasury · Mood: furious · Owed 60 gold". It replaces
most hover cards.*

![The Staff tab](2026-10-27-console-tower/04_staff_tab.jpg)
*The Staff tab: one tile per creature type with its portrait, head count, mood and wages owed.*

- **Grabbing:** click grabs one, shift-click grabs many, and Fighters grabs every fighter.
- **In your hand:** creatures you're holding show as portraits in the console's leather.

![Goals and memos](2026-10-27-console-tower/05_goals_memos.jpg)
*The Goals tab holds the mission checklist, Orientation Day and "What now?". The memo history opens from the
console. Room cards show in the file box.*

The console art (leather, brass corners, the minimap well, tab plates, the name plate) is GPT image, kept flat and
restrained.

## The career: an elevator up HQ

![The tower](2026-10-27-console-tower/06_tower.jpg)
*Hell, Inc. Headquarters at night: a lit HELL, INC. lobby on a rock over the lava sea, twelve floors, and the
Executive Suite crown with horns, spire and beacon. The Personnel File is on the left, the mission card on the
right.*

![Floors](2026-10-27-console-tower/07_tower_floors.jpg)
*Every floor is the mission's own little office, built from the game's 3D props:*

| Floor | Mission | What it looks like |
|---|---|---|
| 5 | Heresy Heights | the burning desks |
| 4 | Lust Lane | the heart-shaped sofa |
| 3 | Gluttony Food Court | the food court |

*Finished floors carry a grade plaque. Locked floors sit dim and dusty behind "UNDER RENOVATION" tape, a ladder
and a dust sheet.*

![The elevator](2026-10-27-console-tower/08_elevator.jpg)
*Your imp rides a brass cage lift. Pick a floor with the wheel, the arrow keys or a click:*

- **The ride:** the gate folds shut, the car rides there with the cable and winding wheel turning and the camera
  following, then it dings and the gate opens.
- **Locked floors:** clicking one makes the car shake with an error buzz.

![Executive Suite](2026-10-27-console-tower/09_executive_suite.jpg)
*Back from a win:*

- **Your floor:** the plaque stamps on, the car rides up, and the next floor's renovation comes down (the tape
  drops and the lights come on).
- **After mission 12:** the elevator takes you to the Executive Suite.

## The campaign: one to three new things per floor

| # | Floor | Mission | New this posting |
|---|---|---|---|
| 1 | Limbo | First Day | digging, the portal, Treasury, Lair, Accountant Goblins, Summon Imp |
| 2 | Sloth | **Rise and Grind** (new) | Break Room and Hellhounds, payday and wages, slapping |
| 3 | Gluttony | Health Inspection | Training Room, dropping staff on rooms, the first tiny audits (a lone Cherub) |
| 4 | Lust | **Office Romance** (new) | Library and Succubi, research, Mandatory Overtime |
| 5 | Heresy | Compliance Week | Workshop and Trolls, Wooden Door, Red Tape, Auditor Angels and a Paladin |
| 6 | Envy | Hostile Work Environment | the first rival, the Rally Flag, Performance Review |
| 7 | Wrath | The Headhunter | knock-outs, rescue and headhunting, Sick Day, Shredder |
| 8 | Lava | The Lava Quarter | fog of war, gems, vents and crates, corporate events |
| 9 | Greed | Mergers & Acquisitions | Shredding & Recycling and Temps, Coffee Break, abandoned offices |
| 10 | Pride | **Employee of the Month** (new) | Conference Room and Middle Managers, the Inspector, Reinforced Door, Alarm Bell |
| 11 | Fraud | **Creative Accounting** (new) | HR Office and Legal Counsel, Server Room and IT Support |
| 12 | Frozen | Regional Manager | the Regional Manager |

The full design, including each mission's objectives and the balance runs, is in
[docs/CAMPAIGN.md](../CAMPAIGN.md). Skirmish and Orientation Day are unchanged: everything is available there.

![New this posting](2026-10-27-console-tower/10_new_this_posting.jpg)
*Mission 5's briefing names what's new: crafting, the Workshop, the Union Rep Troll, the Wooden Door, Red Tape,
and the new heroes.*

![NEW badge](2026-10-27-console-tower/11_new_badge.jpg)
*In the mission:*

- **The console:** it offers only what you've been introduced to so far. Here, in mission 4, the Library gets a
  NEW badge, and the first time a pointer walks over the new buttons.
- **Head Office** explains each new thing when it first matters. There are 31 new lines, with subtitles.
- **Objectives** make you use it: "Research Overtime and cast it on a slacker".

![Next posting](2026-10-27-console-tower/12_next_posting.jpg)
*The Performance Review now shows what the next floor brings.*

![Mission 2](2026-10-27-console-tower/13_mission2.jpg)
*Mission 2, "Rise and Grind" (new): your first Hellhounds, your first payday, and three slackers to slap.*

- **Old careers:** progress from the 8-mission ladder carries over to the matching floors, with a one-off memo
  from Head Office.
- **Balance:** with your keeper played by the AI (Normal and Hard, 2 seeds each), 47 of 48 runs were won. The one
  that wasn't is mission 9 on Normal with one seed: the AI filled its staff cap with goblins. To help a real
  player, that mission now opens onto both rivals, and closing one hands you six veterans.

## Tests

`run_tests` passes with 2,538 checks, and the other nine suites pass (save/load, QA save, fog, view, UI, audio,
overlay, campaign, tutorial). They check, among other things:

- **Layout:** the console fits at UI scale 1.0 and 1.25.
- **Pointers:** the tutorial and campaign pointers find their buttons.
- **The curve:** everything is introduced exactly once.
- **Skirmish:** nothing is locked there.
- **The tower:** floor states, plaques, the ride and the finale.

## Known gaps

- **Wide screens:** at 1920 wide the console has plain leather either side of the tiles.
- **Long goal lists** scroll inside the console. The short version in the file box is always visible.
- **Tower menu cost:** about 390 draw calls. That's fine for a menu, but not optimised.

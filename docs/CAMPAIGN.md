# The Corporate Ladder: the campaign curve

Twelve missions, one basement level of Hell, Inc.'s HQ each, from Limbo under the street down to
The Burn Rate (the furnace, B12) just above the molten core. It gets hotter all the way down. The director asked to *grow slowly into the game*: every mission introduces
**one to three new things**, lets you use them straight away, and builds on what came before.

## The inventory

| Kind | Everything there is |
|---|---|
| Rooms | Treasury, Lair, Break Room, Library, Workshop, Training Room, HR Office, Shredding & Recycling, Conference Room, Server Room |
| Staff | Imp (always), Accountant Goblin, Hellhound, Succubus, Union Rep Troll, Temp Worker, Middle Manager, Legal Counsel, IT Support |
| Spells | Summon Imp, Mandatory Overtime, Rally Flag, Performance Review, Sick Day, Coffee Break |
| Traps and doors | Wooden Door, Red Tape, Shredder, Reinforced Door, Alarm Bell |
| Heaven | Cherub Intern, Auditor Angel, Paladin, Inspector (Seraph), Regional Manager (Archangel) |
| Mechanics | digging and gold, the portal, payday and wages, slapping, dropping staff on rooms, audits, research, crafting, rival keepers (raids, the Rally Flag), knock-outs/rescue/headhunting, fog of war, points of interest (gems, vents, crates), corporate events, abandoned offices (and their ex-employees), server heat |

Everything is introduced exactly once (`test_campaign_curve` checks it).

## The curve

"New" is what the mission introduces; it stays on offer for the rest of the campaign. "Uses it" is the
objective that makes the player use the new thing.

| # | Floor (`theme`) | Mission | New this posting | Already known | Uses it | Pressure |
|---|---|---|---|---|---|---|
| 1 | limbo | **First Day** (Limbo Business Park) | digging for gold, the portal, Treasury, Lair, Accountant Goblins, Summon Imp | nothing | build a Treasury and a Lair; hire 3 Goblins; bank 2,000 gold; *bonus: summon 2 imps* | none |
| 2 | sloth | **Rise and Grind** (the Sloth Suburbs) | Break Room + Hellhounds, payday and wages, slapping | M1 | build a Break Room; hire 3 Hellhounds; slap 3 slackers; get through 2 paydays; *bonus: pay everyone in full* | wages |
| 3 | gluttony | **Health Inspection** (the Gluttony Food Court) | Training Room, dropping staff on rooms, audits (a lone **Cherub**, then two) | M1–2 | build a Training Room; drop 2 staff into it; train 2 to level 3; send 2 inspections home | two tiny audits |
| 4 | lust | **Office Romance** (Lust Lane) | Library + Succubi, research, Mandatory Overtime | M1–3 | build a Library; hire 2 Succubi; research Overtime; cast it twice; see 3 cherubs off | one cherub audit |
| 5 | heresy | **Compliance Week** (Heresy Heights) | Workshop + Trolls (crafting), Wooden Door, Red Tape, **Auditor Angels** and a **Paladin** | M1–4 | install 2 Red Tape; survive 3 audits; send the Paladin home; *bonus: hang a door* | three scripted audits |
| 6 | envy | **Hostile Work Environment** (the Envy Estates) | the first **rival** keeper, the Rally Flag, Performance Review | M1–5 | close Branch 13 (napping 6 min, Easy, Boss at 60%); *bonus: 3 Performance Reviews* | an easy rival |
| 7 | wrath | **The Headhunter** (Wrath Row) | knock-outs, rescue and headhunting, Sick Day, Shredder | M1–6 | headhunt 4 of the rival's staff; *bonus: Sick Day a knocked-out employee; install a Shredder* | a Normal rival |
| 8 | lava | **The Lava Quarter** | **fog of war**, points of interest (gems, vents, crates), corporate events (one: Black Friday) | M1–7 | mine 7,000 gold before the rival (gems never run out); *bonus: hold the vent* | a race |
| 9 | greed | **Mergers & Acquisitions** (Greed Street) | Shredding & Recycling + Temps, Coffee Break, abandoned offices and their ex-employees; random events on | M1–8 | acquire both rivals; *bonus: 2 Temps; claim Lehman Brimstone's Workshop; crack 2 vaults* | two rivals, a market crash |
| 10 | pride | **Employee of the Month** (Pride Plaza) | Conference Room + Middle Managers, the **Inspector**, Reinforced Door, Alarm Bell | M1–9 | hire a Middle Manager; survive 4 audits; send the Inspector home; *bonus: an Alarm Bell, a Reinforced Door* | four audits |
| 11 | fraud | **Creative Accounting** (the Fraud Financial District) | HR Office + Legal Counsel, Server Room + IT Support, server heat; **fog and events together** | M1–10 | headhunt 3; hire IT Support; close the rival; *bonus: sign the abandoned HR Office's Legal Counsel* | a rival (Easy, Normal from 10:00), fog, events |
| 12 | furnace | **Regional Manager** (The Burn Rate) | the **Regional Manager** (Archangel) | everything | send the Regional Manager home; close Branch 999 | a rival and three audits |

Rules the curve keeps:

- **Mission 1 is tiny**: imps, digging, gold, a Treasury, a Lair and a portal. No rival, no audits.
- **No rival until the basics** (mission 6). Rivals play under the same unlocks as you.
- **Audits start small**: a lone Cherub (3), three Cherubs (4), Angels and a Paladin (5), the Inspector
  (10), the Regional Manager (12). Random audits only ever bring the heroes introduced so far.
- **The hardest content comes late**: HR (11), fog and events together (11), the Regional Manager (12).

## How it's built

- **Data**: each level's `[mission]` has `new = {"rooms": [...], "creatures": [...], "spells": [...],
  "traps": [...], "heroes": [...], "mechanics": [...]}`. `Campaign.offered_names(n)` is `BASE` (imps only)
  plus everything introduced up to mission n; `Campaign.unlocks_for(n)` turns that into the mission's
  replicated `rules` (`Objectives.allows`). Skirmish and Orientation Day have no mission, so no limits.
  `Campaign.MISSIONS` carries each mission's `theme` (the tower floor) and vignette.
- **Introducing**: the briefing's "New this posting" slip (`CampaignArt.new_strip`); `MissionIntro` badges
  the new HUD buttons "NEW" (via `Hud.command_button(kind, id)`, falling back to the command panel) and,
  the first time a mission is played (career `seen`), walks a pointer over them; Head Office's
  `cmp_new_*` lines explain each one when it first matters (level triggers); the debrief shows the next
  posting's slip.
- **Objectives that use the new thing** (`Objectives`): `slaps`, `assign {room}`, `unlocked {spell}`,
  `cast {spell}`, `traps {trap}`, `staff {of}`; matching trigger conditions `hired`, `unlocked`, `cast`,
  `slaps`, `traps`.
- **Audits**: a mission's `audits.teams` scripts each audit's heroes (`HeroAI.teams`).
- **Old careers** (eight missions) migrate: K missions done in a row become floors 1 to K x 12 / 8, grades
  follow their missions to their new floors, and Head Office leaves a one-off memo on the map.

## Balance

`godot --headless -s res://tests/campaign_balance.gd` plays every mission with the player's keeper on the AI
(Normal and Hard stand in for a human) plus a human's habits for the objectives the AI never pursues by
itself (slapping, dropping staff on a room, casting the spell, ordering the trap, building the room a wanted
hire needs, growing a full Lair). The results are in the progression report.

Results on 2026-10-27 (game time; grade and stars; 2 seeds each):

| # | Mission | Normal | Hard | Notes |
|---|---|---|---|---|
| 1 | First Day | won 2:50, 3:10 (B) | won 3:50, 3:50 (B) | |
| 2 | Rise and Grind | won 8:00, 8:00 (B) | won 8:00, 8:00 (B) | ends on the second payday |
| 3 | Health Inspection | won 9:11, 9:10 (A) | won 9:10, 9:10 (A) | |
| 4 | Office Romance | won 5:11, 5:09 (A) | won 5:09, 5:09 (A) | ends when the cherubs leave |
| 5 | Compliance Week | won 11:44, 11:40 (A) | won 11:45, 11:40 (A) | |
| 6 | Hostile Work Environment | won 15:02, 16:55 (C) | won 6:40, 6:36 (A) | |
| 7 | The Headhunter | won 7:49, 11:26 (D) | won 5:40, 5:01 (D) | D: staff lost and the rival not closed |
| 8 | The Lava Quarter | won 8:44, 8:42 (B) | won 8:33, 8:30 (D) | |
| 9 | Mergers & Acquisitions | won 26:50, **not in 60:00** | won 9:08, 8:44 (D) | the Normal stand-in hires ~20 Accountant Goblins and runs short of fit fighters |
| 10 | Employee of the Month | won 17:10, 17:11 (A) | won 17:10, 17:10 (A) | ends with the fourth audit |
| 11 | Creative Accounting | won 11:59, 10:18 (C/D) | won 10:19, 30:30 (C/B) | |
| 12 | Regional Manager | won 19:19, 18:49 (C) | won 15:53, 17:30 (C) | |

47 of 48 runs are won. Missions 9 and 12 (the old "too hard" 7 and 8) went from 1 win in several to 3/4 and 4/4.
The stand-in is not a human: scripted missions (audits, paydays) end on the clock, so their times rise with the
curve (3 → 8 → 9 → 12 → 17 → 19 min) while rival missions vary with the AI's luck.

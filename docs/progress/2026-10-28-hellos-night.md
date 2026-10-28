# HellOS, office drama, rivals with faces, and Hell gets hotter

What playing the last build showed, and what came of it:

1. **The narrator talked too much.** He now speaks only at big moments, plus the first time a joke fits. Routine
   notices are memos only. His takes are 10% faster, and there's a new **Head Office chatter** setting.
2. **Digging and room selection weren't smooth any more.** There were two causes, and both are fixed:
   - the hand used the tile under the pointer as of the last drawn frame;
   - terrain re-meshing took 80–100 ms after every dig.

   A new test sends real mouse events and checks for this.
3. **Hell should be hotter the further down.** The career map now heats up all the way down to a molten core, with
   no ice anywhere. Mission 12 is now "The Burn Rate", the furnace level.
4. **The health tags stacked.** Tags only show for creatures that are hurt, fighting, knocked out, hovered or
   selected. Hold **Alt** to see them all.
5. **The UI looked a bit dated.** It's now **HellOS**, Hell, Inc.'s own corporate software: modern
   workplace-app chrome with the odd retro gag. That covers the HUD, the main menu, the briefings and results, and
   pause and settings.

Three things are new for playing with friends: **office drama** (pun names, traits,
career events), **Head Office requests** (optional deals with a reward and a penalty), and **combat with rivals**
(readable, weighty fights; four voiced rival keepers; pressure that scales with how well you're doing). Skirmish also
got **12 mutators, 5 map layouts and 7 challenge scenarios** with medals. 

## HellOS

![HUD before and after](2026-10-28-hellos-night/01_hud_before_after.jpg)
*The same scene, before and after. It keeps the two-bar layout from last time.*

- **Top bar:** reads like an app header, with KPI chips for gold, souls, research and payday. The Boss's health is a
  status page ("Boss uptime 100% · Operational"), and the next audit is a calendar invite.
- **Console:** the tabs are now a sidebar, and the room, spell and trap cards show their keyboard shortcuts. The tray
  grows with the screen, so wide monitors no longer get empty leather either side.

![Main menu before and after](2026-10-28-hellos-night/02_menu_before_after.jpg)
*Sign in to Hell, Inc.: an OS menu bar ("Soul battery 666%"), your employee badge and the menu entries as apps.
Impclip, the office-assistant paperclip, reads out your unread memos.*

![Audit, fax, Hell 95](2026-10-28-hellos-night/06_audit_fax_hell95.jpg)
*The retro gags:*

- **Memos** arrive as messages from @HeadOffice, @Payroll and @HR. The inbox is a fax machine that prints them and
  screeches at bad news.
- **Refused orders** pop up a little Hell 95 box ("Not enough gold. A Lair tile costs 50.") that closes itself.

![Briefing email](2026-10-28-hellos-night/03_briefing_email.jpg)
*A mission briefing is an email from Head Office. It has a "What's new in this release" changelog and a
`Q3_Objectives.pptx` attachment.*

![Performance Review](2026-10-28-hellos-night/04_performance_review.jpg)
*Results are a Performance Review: a PDF with KPI tiles, a grade stamp and Lucifer's signature.*

![Lock screen and Control Panel](2026-10-28-hellos-night/05_lock_screen_control_panel.jpg)
*Pause is a "Screen locked · Coffee break" screen, and Settings is a Control Panel. The save cabinet is now a file
browser ("My Documents › Branch 666 › Saves").*

## Hotter all the way down

![The descent](2026-10-28-hellos-night/07_descent_overview.jpg)
*Under the street the rock runs grey, ochre, rust, red, basalt with glowing seams, magma, and finally a white-hot
core. Embers rise, the air shimmers, and the lift's dial is a thermometer: 18°C at the street, 6,660°C at Head Office.*

![The lava fall](2026-10-28-hellos-night/08_lava_fall.jpg)
*A lava fall pours down beside the shaft from B8 down. The level cards are now tickets ("B9-0999", acceptance
criteria, stretch goals), and the Personnel File is an HR profile.*

![The core](2026-10-28-hellos-night/09_the_core.jpg)
*B12, The Burn Rate:*

- **The office:** melting filing cabinets, a boiling water cooler, a fan doing nothing.
- **The finale:** the Executive Suite sits on the Chairman of the Board, who rises out of the magma.

![Mission 12](2026-10-28-hellos-night/10_mission12.jpg)
*Mission 12 itself is molten too, with lava pits in the central hall, warmer light and embers.*

## Office drama and Head Office requests

![Drama card and request](2026-10-28-hellos-night/11_drama_card_request.jpg)
*Wanda Wickedly, Associate Temptation Consultant: Drama Queen, and resigning in 22 seconds unless you do something.
Top right, a Head Office request: hit 2,000 gold by Q3 for +150 souls, or lose 15% of your gold.*

- **Names:** every creature gets a pun name and a job title (Tea Break Terry, Gravel Gertie, Saint Footnote). A
  level-up is a promotion: "Junior Bean Counter" becomes "Associate Vice Bean Counter".
- **15 traits**, one or two per hire, each with a real effect:
  - **Workaholic:** works harder and burns out;
  - **Brown-noser:** works harder near the Boss;
  - **Arsonist:** starts real office fires, which imps put out;
  - **Kleptomaniac:** pockets gold from the Treasury;
  - **Union Rep:** strikes spread from them;
  - **Coward:** flees early;
  - **Hothead:** starts brawls, but hits hard;
  - and eight more.
- **Career events:** Employee of the Month, burnout, gossip memos, and resignation letters. You get one chance to fix a
  resignation: slap them, pay them, or drop them on their room.
- **Requests:** about every 3–5 minutes, with a 30-second window to accept or decline. Some examples:
  - "Fire someone. Anyone.";
  - "Host the Regional Manager's nephew";
  - "Morale is too high: slap 8 employees".

  They start in the campaign at mission 3, and AI rivals get them too.

![Fire confirm](2026-10-28-hellos-night/12_fire_confirm.jpg)
*To fire someone, drop them on your portal. HR asks first, so nobody gets fired by accident.*

## Fights you can read, rivals with faces

![A brawl](2026-10-28-hellos-night/13_brawl.jpg)
*A fight shows a ring on the floor in both sides' colours and a "6 vs 1 · You vs Dash" readout. Hits show damage
numbers and knock-outs get a K.O. sticker. Big fights only tag your hurt staff.*

- **Weight:** hits freeze the struck creature for a split second and knock it back, with sparks and paper scraps. Big
  hits kick the camera, and heavy hitters wind up before they swing.
- **Drop tactics:** drop a fighter next to enemies and it dazes them, with splash damage ("SURPRISE REORG!"). Hitting
  an enemy who is busy with someone else deals 1.3×.
- **Battle spells:**
  - **Strategic Retreat:** your fighters walk home;
  - **Team Building Exercise:** your creatures hit 1.5× harder;
  - **Mandatory Fun:** enemies are dazed.

![Rival call](2026-10-28-hellos-night/14_rival_call.jpg)
*Rival keepers phone in when they raid you, lose a fight, poach your staff, lose their Boss or beat you.*

![The four rivals](2026-10-28-hellos-night/15_rival_personas.jpg)
*The four rivals, shown in the old card style. Each has a portrait, a voice, 12 taunts and their own strategy:*

| Rival | Strategy |
|---|---|
| Barry Cade, the Turtle | doors and traps, attacks late |
| Dash Brimstone, the Rusher | raids at about 6.5 minutes on Normal |
| Lucy Fur, the Poacher | headhunts your knocked-out staff |
| Damien Synergy, the Schemer | battle spells, and flags on your weakest side |

They appear in skirmish (random, or picked) and in campaign missions 7–9.

- **Notoriety:** a score of how well you're doing.
- **Audits:** they grow with it, and quiet stretches bring the next one closer. The first audit stays at about 10
  minutes.
- **AI rivals:** their aggression scales with it too. Easy stays gentle: its first attack comes no earlier than 15
  minutes.

## Skirmish: mutators, layouts, challenges

![Skirmish setup](2026-10-28-hellos-night/16_skirmish_setup.jpg)
*The setup now has a site layout with a live preview of the seed you typed, and 12 mutators that mix freely:*

- Budget Cuts, Audit Season, Casual Friday Forever, Hostile Takeover, Gold Rush, Paper-Thin Walls;
- Unpaid Internship, Hellfire Sale, Glass Ceiling, Bring Your Pet to Work, Mandatory Overtime, Fog of Bureaucracy.

![Layouts](2026-10-28-hellos-night/17_layouts.jpg)
*Five layouts: Classic, Lava Maze, Open Plan, Islands and Labyrinth (a cubicle maze). Each keeper gets a mirror image
of the others' surroundings, and the map is checked so every key spot can be reached. Every keeper also gets a few
set pieces: an abandoned break room, a hellhound den, a gem cave with a sleeping troll, a ruined outpost.*

![Challenges](2026-10-28-hellos-night/18_challenges.jpg)
*Challenges, in the "Employee Assessment Centre" on the main menu: 7 short scenarios with bronze, silver and gold
medals, such as Strike Breaker, Red Tape (traps only), The Poacher and Hostile Takeover.*

![Pause with the match's rules](2026-10-28-hellos-night/19_pause_rules.jpg)
*The lock screen lists the match's rules.*

## Under the hood

- **Speed:**

  | | Before | After |
  |---|---|---|
  | Worst terrain frame | 97 ms | 8 ms |
  | Creature cost, 174 creatures | 7.8 ms | 1.4 ms |
  | Loading a save from the menu | 4.2 s | 0.7 s |

  A match now opens behind an "Opening your branch…" card instead of a frozen screen.
- **Pacing:** in 25-minute matches the narrator went from 3.1 to 2.05 lines a minute. No two ordinary lines start
  within 8 seconds of each other, and a rival calls at most every 2.5 minutes. Memos dropped from 22–32 a minute to
  7–20.
- **Bug fixes from QA:**
  - Office lights threw about 36,000 script errors per match. Fixed.
  - Imps searched the whole map when they had nothing to do. They now remember empty areas for a while, so the worst
    tick on Open Plan went from 65 ms to 40 ms.
  - The AI no longer gets orders refused, and corporate events no longer interrupt the tutorial.
- **Soak test:** 15 thirty-minute matches over every layout, 2–4 keepers, mutator mixes and rivals finished with 0
  refused commands, 0 desyncs and 0 script errors. A 30-minute match on a large map showed no leaks.

![Loading card](2026-10-28-hellos-night/20_loading_card.jpg)

## Tests

All twelve suites pass on `main` with 0 script errors:

| Suite | Result |
|---|---|
| `run_tests` | 2,976 checks |
| `save_smoke` | 98 checks |
| `qa_save` | 134 checks |
| `campaign_smoke` | 127 checks |
| `replay_smoke` | new: layouts, challenges, picker |
| `input_smoke` | new: real mouse drags, clicks and frame times |
| `explore_smoke`, `view_smoke`, `ui_smoke`, `audio_smoke`, `overlay_smoke`, `tutorial_smoke` | pass |

## Known gaps

- **Mission 9 (Mergers & Acquisitions) on Hard:** the AI stand-in often fails to close the second rival in time. It
  won 2 of 4 runs, against about 9 minutes before. It needs a look at the level or at the
  stand-in.
- **Memos in big fights:** 3–4 keeper matches still produce 14–20 memos a minute, mostly deaths, raids and HR.
- **Host performance:** a 4-keeper medium map still has slow ticks of 18–47 ms.
- **Tags:** big fights are calmer but still busy.
- **Untuned:** request amounts haven't been tuned in long human matches.
- **Retreat** is a spell; there's no right-click shortcut for it.
- **The tower map** is built for exactly 12 levels.
- **Orientation Day** still has fog of war.

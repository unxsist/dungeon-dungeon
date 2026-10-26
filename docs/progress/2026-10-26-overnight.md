# 2026-10-26 — Chunks 3, 4 and 5

Back views, better textures everywhere, a proper UI, fixed rigs, a real heart and portals, and rooms that
feel alive: chunks 3, 4 and 5 are all in.

All test suites pass:
- `run_tests`: 432 rule, replication and performance checks, up from 108 yesterday
- `view_smoke`, `ui_smoke` and `audio_smoke`

![Main menu](2026-10-26-overnight/01_main_menu.jpg)
*The title screen. A live dungeon runs behind the menu while the mascot imp waves and cracks
jokes.*

## Chunk 3: look, feel and sound

### A proper game UI
![HUD](2026-10-26-overnight/04_hud.jpg)
*The new HUD. It was captured before the Traps tab and the wave/heart widgets were added;
see later shots.*

- **Top bar:** a leather strip with real icons for gold (with a capacity bar), souls,
  research, crafting, a payday alarm clock, staff and imps. Numbers bounce when they change.
- **Command panel:** Rooms / Spells / Traps / Staff tabs of illustrated cards, each with a
  hotkey, a cost (red when you can't afford it), a tooltip, locked states and cooldown
  shutters.
- **Minimap ("Site Plan"):** click or drag to move the camera.
- **Staff Directory:** a portrait, activity and mood per creature; click to focus it.
- **Creature card:** HP (now scaled by level), mood, energy and food, plus wage owed, XP and
  level.
- **Memo log:** paper slips with icons, with a history tab.
- **Event banners:** "AUDIT INCOMING!", "HOSTILE TAKEOVER!" and the like.
- **Heart HP and wave countdown** widgets.
- **Menus:** main menu, New Game setup, Host and Join LAN, a pause menu ("Coffee Break"),
  and Settings with an audio mixer.
- **Art and fonts:** about 45 generated icons and paper frames, plus two OFL fonts.

![Staff card](2026-10-26-overnight/05_staff_card.jpg)

### Characters: layering fixed, back views, faces
The layering bug had a root cause: every part kept its own white sticker border,
so you saw a seam around every limb. Now:
- **One border:** each part's border is stripped and the game draws a single white paper
  silhouette behind the whole puppet, so a character reads as one paper figure.
- **Back views:** every biped, heroes included, has generated back-of-head and back-of-body
  art. Puppets switch to it when they walk or work away from the camera. Arms and tools go
  behind the body, tails and wings come to the front.
- **Faces:** angry faces for unhappy, fighting or striking creatures, sleeping faces in bed,
  and blinking every few seconds.
- **Smaller fixes:** less lean towards the camera, so heads don't clip into furniture behind
  them, and the strike sign never reads mirrored.

![Back views](2026-10-26-overnight/06_back_views.jpg)
*Top: front. Bottom: the same creatures seen from behind.*

![Heroes](2026-10-26-overnight/07_heroes_front_back.jpg)
![Faces](2026-10-26-overnight/08_faces.jpg)

### Textures everywhere
- **Generated textures:** eight new hand-painted seamless textures, each with its
  own normal map and anti-repetition blending.
- **Walls:** strata faces, a darker cap, an inked edge and a shadowed foot.
- **Gold veins:** chunky shiny nuggets.
- **Bedrock:** dark violet stone with glowing cracks.
- **Reinforced walls:** office brick with a trim in your colour.
- **Claimed floor:** office tiles with your emblem, and a coloured line along the edge of your
  territory.
- **Lava:** flowing crust with heat glow on nearby walls.
- **Map edge:** a bedrock skirt that fades into the dark.
- **Wall decor:** torches, braziers, banners, lava lamps, horned clocks and a "DAYS WITHOUT
  INCIDENT: 0" board on walls bordering your territory.

![Terrain](2026-10-26-overnight/09_terrain_overview.jpg)

| Lava | Gold |
|---|---|
| ![Lava](2026-10-26-overnight/10_lava.jpg) | ![Gold](2026-10-26-overnight/11_gold.jpg) |

### A proper Dungeon Heart and portals
- **The heart:** a horned magma heart in a gold setting on a spiked iron furnace. It beats
  "lub-dub" in sync with its light, the floor sigil and the braziers. Rune and chain rings
  orbit it and embers drift up.
- **The heart room:** corner braziers and faction banners. The heart cracks and smokes as
  heroes damage it, and goes cold when your branch closes.
- **Portals:** an obsidian ring with runes, a swirling vortex shader, floating rocks, a "NOW
  HIRING" marquee with chasing bulbs and an "APPLY WITHIN" board. They turn your colour once
  claimed and flare when a recruit arrives.

| Heart | Portal |
|---|---|
| ![Heart](2026-10-26-overnight/12_heart.jpg) | ![Portal](2026-10-26-overnight/13_portal.jpg) |

### Living rooms
There are 45 Blender props in room kits. Every room is laid out as a whole: tall pieces on the
walls, a centre piece once the room reaches 4×4, and islands in between. The props animate:
- gears turn, the orrery's books orbit, coffee steams and the forge sparks;
- the forge flares when a Troll works it;
- vending machines go dark when sold out;
- sleepers lie in beds, bedrolls and sleeping bags.

| Room | Centre piece | Around it |
|---|---|---|
| Treasury | Gold mountain behind velvet ropes (grows with gold) | Counting desks, scales weighing gold against a soul, chests |
| Lair | Campfire lounge with sleeping bags | Beds, nightstands, lava lamps |
| Break Room | Ping-pong table | Vending machines, coffee bar, kitchenette, Gary the sad plant, "Mandatory Fun" banner |
| Library | Floating-book orrery | Bookshelves, reading desks, globe, candelabras, HR form stacks |
| Workshop | Forge with bellows and anvil | Workbenches, gear machine, grindstone, crates |
| Training Room | "Performance Review" boxing ring | Dummies in ties, "MONDAYS" punching bags, weights |

![Rooms](2026-10-26-overnight/14_rooms_integrated.jpg)
*Every room type at several sizes (`--scenario=showrooms`).*

![All rooms](2026-10-26-overnight/15_all_rooms.jpg)

| Forge | Library |
|---|---|
| ![Forge](2026-10-26-overnight/16_forge.jpg) | ![Library](2026-10-26-overnight/17_library.jpg) |

### Sound and music
The game had no sound. Now it has 46 procedurally synthesised sound effects (about 130
variations) and two music tracks: "Please Hold", a swing lounge piece, and "Mandatory
Overtime", a creepy waltz. There's also a dungeon drone, positional lava and heartbeat sounds,
and gibberish voices that differ per creature. A Troll on strike chants "STRIKE!".

All of it was checked from waveform and spectrum plots, not by ear yet.

![Settings](2026-10-26-overnight/28_settings.jpg)

## Chunk 4: heroes, combat and training

- **Heroes:** the Heavenly Compliance Department sends Auditor Angels, Paladins of HR
  Compliance and Cherub Interns through each keeper's Pearly Gate. The first wave comes at 4
  minutes, then one every 3 minutes, each stronger. Heroes dig towards your Heart if they
  must.
- **Combat:** staff engage enemies and call for backup. Imps and Goblins flee. Knocked-out
  staff can be rescued; hit again while down, they die. Defeated heroes drop soul bounties.
- **The Heart** has 2,000 HP. If it falls, your branch closes.
- **Training Room** (key 8): staff train for XP up to level 10, with more HP, attack and speed
  per level.

![Combat](2026-10-26-overnight/18_combat.jpg)
*Captured before the UI merge, so the old HUD is showing.*

| A wave arrives | Level up |
|---|---|
| ![Wave](2026-10-26-overnight/19_wave.jpg) | ![Training](2026-10-26-overnight/20_training.jpg) |

## Chunk 5: a rival keeper, spells, traps and winning

### A rival that plays the game
The rival keeper is now an AI that uses the same commands you do; it never touches the game
state directly. It digs to gold and its portal, builds rooms in a sensible order and grows
them, summons imps, slaps slackers, drops fighters on intruders and rescues its knocked-out
staff. Once it has a strike force, it tunnels to you and raids your Heart ("HOSTILE
TAKEOVER!"). It comes in Easy, Normal and Hard, and heroes invade it too.

| The rival's base | A raid on your Library |
|---|---|
| ![Rival](2026-10-26-overnight/25_rival_base.jpg) | ![Raid](2026-10-26-overnight/26_raid.jpg) |

### Spells (souls; Library research unlocks them)
| Spell | Effect |
|---|---|
| Mandatory Overtime | One creature works and moves 50% faster for 30 s, at a mood cost |
| Performance Review | A red-tape lightning strike on enemies |
| Coffee Break | Heals and re-energises your creatures in an area |
| Call a Meeting | A rally flag; your fighters gather there |
| Sick Day | Sends a knocked-out creature home to its bed |

### Traps and doors (Workshop crafting; imps deliver and install them)
- **Doors:** a Wooden Door and a Reinforced Door. Your creatures pass; heroes and rival staff
  have to break them down.
- **Traps:** Red Tape (slows), the Shredder (damage) and the Alarm Bell (calls your staff).
- **Hidden:** traps stay hidden from enemies until they fire.

| Shredder | Heroes batter a door |
|---|---|
| ![Shredder](2026-10-26-overnight/21_shredder.jpg) | ![Door](2026-10-26-overnight/22_door.jpg) |

![Spells](2026-10-26-overnight/23_spells.jpg)
![Spells tab](2026-10-26-overnight/24_spells_tab.jpg)

### Winning, losing and new games
- **New Game** lets you pick map size, 2–4 keepers, AI difficulty, a seed and whether hero
  waves are on.
- **Fair starts:** opposite corners for 2 keepers, a triangle for 3, corners for 4, each with
  its own Pearly Gate.
- **Winning:** destroy every rival Heart. The results screen shows time, gold mined, staff
  hired, heroes defeated, enemy staff defeated, staff lost, and how each branch fared.

| New game | Results |
|---|---|
| ![New game](2026-10-26-overnight/02_new_game.jpg) | ![Victory](2026-10-26-overnight/27_results.jpg) |

## Under the hood
- **Art pipeline:**
  - Generated images for characters, faces, back views, textures, UI art and posters.
  - `art/tools/build_rigs.sh` rebuilds every puppet.
  - Blender scripts build the props, landmarks, wall decor and traps.
  - `art/audio/build.py` synthesises all the sound.
- **Dev scenarios for screenshots:** `showrooms`, `invasion`, `siege`, `heroes`, `defenses`,
  `spells`, `rival`, `raid`.
- **Dev flags:** `--back-view`, `--warmup`, `--ui-results`, `--menu`.
- **Performance:** about 2 ms per tick with 4 Hard AIs on a large map, and roughly 40–45 fps
  on this machine's fallback renderer in full rooms.

## Known gaps and things to tune
- **Balance:** it's all untested by a human. The Shredder is strong against clumped heroes.
  Hard-vs-Hard games without hero waves can stalemate.
- **The AI's route planning** spikes a tick to about 20 ms on large maps.
- **Audio** is untested by ear.
- **Spell and trap hotkeys:** only Summon Imp has one.
- **Hero faces:** angry and sleeping faces for heroes were added at the very end, so no screenshot shows them yet.
- **Small UI issue:** some top-bar tooltips can cover a banner.
- **Fixed at the end:** the UI test overwrote your saved New Game choices. Tests now use
  their own settings file.

# Hell, Inc. — Design

Working title. A Dungeon Keeper-inspired dungeon builder with its own identity.

## Pitch

You are a junior demon who just got a franchise license for a new branch of Hell.
Dig out your branch, hire monsters, keep them paid and fed, fend off holy auditors
and crush rival franchisees. Hit quota or get demoted to tormenting telemarketers.

- **Tone:** cute paper art, dark corporate humor (memos, KPIs, performance reviews,
  union-rep trolls, mandatory fun day).
- **Look:** Paper Mario (TTYD) style: flat cut-out paper puppets with a white paper
  border living in a "normal" 3D world. Warm and readable: Hell glows (lava, braziers,
  the heart), it is not pitch black.
- **Goal:** commercial release on Steam/itch for Windows, Linux/Steam Deck and macOS.

## Pillars

1. **The DK loop, refreshed.** Dig, claim, build rooms that attract creatures, keep
   them happy, defend, conquer. Indirect control: you influence, you don't micro.
2. **Personality through paper.** Every demon is a puppet with readable, funny
   animations. Slapping an intern should feel good (for you).
3. **Terrain with height.** The grid has elevation levels, steps, cliffs, chasms and
   lava. Height matters for pathing and (later) combat.
4. **Multiplayer is first-class.** Up to 4 players, FFA or teams, architected from day 1.

## Modes

- Campaign: hand-made levels, career ladder framing ("performance reviews" between levels).
- Skirmish vs AI keepers.
- Multiplayer: up to 4 players, FFA/teams, Steam networking.
- Possession (drop into a creature, third person): later, nice to have.

Win condition: destroy the enemy Heart (campaign levels may add objectives).

## Core systems

| System | Decision |
|---|---|
| Control | Indirect, DK style. Hand: pick up & drop, slap. Spells. Traps & doors. |
| Economy | Two resources. **Gold**: mined from veins, carried to the treasury; pays rooms and wages. **Souls**: trickle in from claimed territory; pays spells and hand powers (Summon Imp, etc.). Name/flavor of souls still open. |
| Creatures | DK-sized roster (12-16 types for release). Needs: pay (payday), food, sleep, mood. DK-harsh: unpaid or unhappy creatures complain, fight each other and eventually quit through the portal. |
| Rooms | Lair, **Break Room** (food: vending machines dispensing sinner-flavored snacks), Treasury, Training, Library, Workshop and more. Rooms attract creature types. |
| Heroes | The Heavenly Compliance Department invades as PvE pressure: waves through a Pearly Gate near each keeper (see Conflict below). |
| World | Tile grid, 4 m tiles, elevation levels of 1 m, walls 3 m. Walking allowed across a height difference of at most 1 level; bigger is a cliff. |

## M1 roster

| Creature | Role | Personality | Attracted by |
|---|---|---|---|
| Imp (intern) | Worker | Digs, claims, carries. Summoned, never recruited. | Summon Imp spell |
| Hellhound | Fighter | Overworked guard dog. Cheap, loyal, eats a lot. | Lair + Break Room |
| Succubus from HR | Caster | Lifts others' mood, demands high pay, lazy. | Library |
| Union Rep Troll | Worker / tank | Strong; builds traps later; strikes if payday is late. | Workshop |
| Accountant Goblin | Support | Boosts treasury income, terrified of combat. | Treasury |

## Conflict (M1 chunk 4)

| Hero | Role | Notes |
|---|---|---|
| Auditor Angel | Fast, weak | Leads every wave. Clipboard, halo, smug spectacles. |
| Paladin of HR Compliance | Tank | From wave 2. Gold rubber-stamp hammer. |
| Cherub Intern | Very weak, comic | "Is this the break room?" |

- **Waves (audits):** rare and gentle since playtest 1. The first comes after 10 minutes, then
  one every 7 minutes, announced a minute ahead (narrator warning, notice pointing at the gate).
  Wave n spends a points budget (1 + 2n; cherub 1, angel 2, paladin 5: wave 1 is an angel and a
  cherub) and its heroes are level 1 + (n - 1) / 2. Heroes only audit human keepers; AI rivals
  are never audited, so you beat them yourself. Each wave comes through that keeper's own Pearly
  Gate, which MapGen carves about 17 tiles from its heart, away from its rivals. The HUD shows
  them as "audits" with a countdown. "Hero waves" stays a setup toggle.
- **Hero pathing:** one shared Dijkstra field from every invaded heart. Walls cost extra, so
  heroes prefer the player's tunnels but dig through earth, gold and, slowly, reinforced walls
  when they must: they always arrive. Heroes float over cliffs (holy levitation).
- **Combat:** melee only for now, hits on a timer per creature, damage from `Defs`. Staff of
  different sides fight on sight (within 6 tiles) wherever they meet and call colleagues within
  7 tiles for backup. Everyone hit fights back; imps run from fighters they see, and imps and the
  Accountant Goblin run once below half HP (fighting back when cornered). Both keepers get a
  "fight" notice (at most once per 8x8 area every 20 s) and a keeper gets an "intruders" notice
  when rival staff walk into its territory (every 30 s at most). HP 0: a hero is defeated (soul
  bounty for the keeper whose creature landed the blow), an imp dies, staff are knocked out (lie
  down for 30 s) and die only if hit again while down. Brawls stay non-lethal.
- **Rescues and headhunting** (DK's prison and conversion, the corporate way): imps carry
  knocked-out staff within 40 steps to a free Lair bed. Your own staff come round at once in bed
  (25% HP) and sleep it off. A rival keeper's staff are dragged into your Lair and lie there for a
  30 s onboarding period; then they switch employer to you (fresh mood, no wages owed). Their
  keeper can snatch them back with the hand, or its imps can carry them home, before that. No free
  bed: nobody is carried off (a "lair full" notice says so). Heroes are never headhunted.
- **The Heart** (player-facing: **the Boss**, a demon CEO asleep at his desk) has 2000 HP and
  regenerates when not hit for 10 s. The first hit after 30 quiet seconds wakes him up (a
  narrator line). At 0 the branch is closed: its creatures walk out and the keeper is out of the
  game (last keeper standing: victory). Hurt staff (below half HP) go to bed and sleep until
  they're healed.

## Rival keepers (M3 chunk 5A)

- **Skirmish setup:** map size (small 56, medium 72, large 96 tiles), 2-4 keepers (you plus AI
  rivals; in LAN the AI minds empty slots until colleagues join), AI difficulty, seed, hero waves
  on/off. Starts are fair: opposite corners (2), a triangle around the centre (3), the corners (4).
  Each keeper has its own Pearly Gate, as far from its rivals as possible; neutral portals sit in
  the centre and between neighbours.
- **The AI keeper** plays by the same commands as a player: it digs to its starter portal and gold
  veins, digs room plots in a ring around the heart and builds Treasury, Lair, Break Room, then
  Training Room, Library and Workshop, grows them with its staff and gold, summons imps, slaps
  loafers, drops fighters onto heroes and intruders, rescues knocked-out staff, and once its strike
  force is ready tunnels towards a rival and drops it near the enemy. Easy / Normal / Hard differ in
  reaction time, room sizes, imp count, how early (18 / 13 / 7 min), how often (every 8 / 5 / 2.5
  min) and how hard it attacks (strike forces of 4 / 6 / 5 fighters, Hard picks the weakest
  rival). Easy digs its war tunnel a few marks at a time instead of all at once. Against an idle
  keeper on a small map the first strike lands at about 20:00 (Easy), 15:20 (Normal), 11:20 (Hard).
- **Raids (all keepers):** fighters dropped within 10 tiles of an enemy's territory charge its
  Heart, fighting whoever stands in the way, and hit the Heart when nobody defends it. Raiders turn
  back when exhausted, starving, hurt or fed up. Imps claim enemy floor three times slower than
  neutral floor, and nobody can claim another keeper's heart room.
- **Winning:** close every rival branch (heroes are a third party: they only audit human keepers
  and don't count). Victory or defeat opens a performance review: time, gold mined, staff hired, heroes
  and enemy staff defeated, staff lost, how every branch fared.
- **Training Room** (150 gold/tile): staff train in shifts for XP (Hellhounds love it, Trolls
  like it, Goblins avoid it). Combat gives XP too. Levels 1-10, each +12% HP and attack and +5%
  speed; level-ups heal the HP difference.

## Keeper powers (M1 chunk 5B)

Spells cost souls, have a cooldown and unlock in order as the Library's research (cumulative)
passes a threshold:

| Spell | Souls | Cooldown | Research | Effect |
|---|---|---|---|---|
| Summon Imp | 60 + 20/imp | - | 0 | Another intern on your territory. |
| Rally Flag | 20 | 3 s | 0 | A flag on any open tile, rival territory included: fighters (not imps or cowards) march there and fight anyone nearby; with a rival's Boss within 10 tiles of the flag they go on to raid him. Worn-out fighters see to their needs first. Cast again to adjourn. |
| Mandatory Overtime | 40 | 10 s | 15 | Your creature: +50% speed and work for 30 s, -12 mood. |
| Performance Review | 60 | 6 s | 45 | A strike of red tape: 60 damage to enemies on the tile, 25 next to it. |
| Coffee Break | 80 | 30 s | 90 | Your creatures within 3 tiles: +50% HP, +50 energy. |
| Sick Day | 50 | 15 s | 150 | A knocked-out creature is sent to its bed (60% HP) to sleep it off. |

Traps and doors are DK style: place a blueprint on your claimed floor (no rooms; doors only in a
1-wide corridor between walls). The Workshop crafts the oldest blueprint once there are enough
crafting points (Trolls), and an imp carries the crate over and installs it (after digging and
hauling gold). Dismantling refunds 50% of the crafting points. While blueprints wait, Trolls skip
the Training Room and don't slack.

**Forcing work:** drop a creature on its work room (Succubus: Library, Troll: Workshop, Goblin:
Treasury; any fighter: Training Room) and it starts there at once and sticks to it until it needs
sleep, food or pay.

**Economy pacing:** payday every 4 minutes (wages unchanged). The portal recruits every 20 s
while it can; every hire needs a Lair bed, and the portal's status (next hire, or why not: no
portal, no Lair, Lair full, staff cap, no room mix that attracts anyone) is replicated for the
HUD. Dead staff never come back; a free bed lets the portal hire someone new (a random kind your
rooms attract, level 1).

| Item | Craft | Effect |
|---|---|---|
| Wooden Door | 30 | Your creatures pass; enemies (heroes, rival keepers) must break it (300 HP). |
| Reinforced Door | 80 | The same, 900 HP. |
| Red Tape | 25 | Enemies on it are slowed to 40% for 6 s; rearms in 10 s. |
| Shredder | 60 | 45 damage on it, 22 next to it; rearms in 3 s. |
| Alarm Bell | 20 | An enemy within 2 tiles rings it: fighters rally there for 20 s. |

Traps stay hidden from enemies until they fire once. Heroes path through doors as if they were
walls (cost by door HP) and batter them down with their weapons.

## Art pipeline

- Characters are **cut-out puppets**: separate paper parts (head, body, arms, legs, tail,
  props) animated in Godot. Only front/back art needed; turning is a paper flip.
- The art is generated, then cut up and rigged with the scripts in `art/tools/`. Each part is a PNG/SVG with a baked white paper border; a per-creature rig defines pivots and layering.
- Current imp parts are programmer-art SVGs that define the rig layout.

## Roadmap

- **M0 – Foundation (done, Oct 2026):** new architecture, height grid, chunked terrain renderer,
  imps dig/claim/mine, heart, hand (pick up/drop/slap), Summon Imp, paper puppet imp,
  warm lighting, LAN link + replication tests.
- **M1 – Core game (done, Oct 2026):**
  - Chunk 1: rooms (build/sell), Treasury with gold capacity, Lair beds, Break Room snacks,
    reinforced walls, starter portal recruiting, Hellhound with sleep and hunger.
  - Chunk 2: Succubus (Library, research), Union Rep Troll (Workshop, crafting, strikes),
    Accountant Goblin (Treasury, audits gold); mood; payday; complaining, brawling and quitting.
  - Chunk 3: art and feel. Generated paper-puppet characters with one paper border, back
    views and faces; 3D Blender rooms, heart and portals; hand-painted terrain; the game UI
    and menus; procedural sound and music.
  - Chunk 4: conflict. Hero waves (Auditor Angel, Paladin of HR Compliance, Cherub Intern)
    through Pearly Gates, combat with knock-outs and deaths, soul bounties, Heart HP and
    defeat, Training Room with XP and levels 1-10.
  - Chunk 5: a rival keeper AI (Easy/Normal/Hard, raids on hearts), spells (Overtime,
    Performance Review, Coffee Break, Call a Meeting, Sick Day) unlocked by research, traps and
    doors crafted in the Workshop and installed by imps, win/lose with a results screen, New
    Game setup (map size, 2-4 keepers, difficulty, seed, hero waves).
- **M2 – Multiplayer:** Steam (GodotSteam) transport, lobby, 2-4 players, visibility /
  fog of war filtering per faction.
- **M3 – Depth:** balance from playtests, ranged combat, hero classes with abilities, more
  creatures, rooms, spells and traps.
- **Later:** campaign framing (performance reviews between levels), possession.

## Open questions

- Final title; flavor name for souls.
- Creature roster; more heroes (an Archangel "Regional Manager" boss?).

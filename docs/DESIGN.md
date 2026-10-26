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

- **Waves:** the first wave comes after 4 minutes, then every 3 minutes, announced 15 s ahead
  ("WAVE INCOMING"). Wave n spends a points budget (2 + 2n; cherub 1, angel 2, paladin 5) and
  its heroes are level 1 + (n - 1) / 2. Heroes invade every keeper, human or AI (only idle
  placeholder keepers in tests are left alone); each wave comes through that keeper's own Pearly
  Gate, which MapGen carves about 17 tiles from its heart, away from its rivals. The HUD shows
  them as "audits" with a countdown.
- **Hero pathing:** one shared Dijkstra field from every invaded heart. Walls cost extra, so
  heroes prefer the player's tunnels but dig through earth, gold and, slowly, reinforced walls
  when they must: they always arrive. Heroes float over cliffs (holy levitation).
- **Combat:** melee only for now, hits on a timer per creature, damage from `Defs`. Staff engage
  enemies within 4 tiles and call colleagues within 7 tiles for backup; imps and the Accountant
  Goblin flee and only fight back when cornered. HP 0: a hero is defeated (soul bounty for the
  keeper whose creature landed the blow), an imp dies, staff are knocked out (lie down for 20 s)
  and die only if hit again while down; pick them up to rescue them. Brawls stay non-lethal.
- **The Heart** has 2000 HP and regenerates when not hit for 10 s. At 0 the branch is closed:
  its creatures walk out and the keeper is out of the game (last keeper standing: victory).
  Hurt staff (below half HP) go to bed and sleep until they're healed.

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
  reaction time, room sizes, imp count, how early (16 / 10 / 7 min) and how hard it attacks.
- **Raids (all keepers):** fighters dropped within 10 tiles of an enemy's territory charge its
  Heart, fighting whoever stands in the way, and hit the Heart when nobody defends it. Raiders turn
  back when exhausted, starving, hurt or fed up. Imps claim enemy floor three times slower than
  neutral floor, and nobody can claim another keeper's heart room.
- **Winning:** close every rival branch (heroes are a third party: they invade AI keepers too and
  don't count). Victory or defeat opens a performance review: time, gold mined, staff hired, heroes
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
| Mandatory Overtime | 40 | 10 s | 15 | Your creature: +50% speed and work for 30 s, -12 mood. |
| Performance Review | 60 | 6 s | 45 | A strike of red tape: 60 damage to enemies on the tile, 25 next to it. |
| Coffee Break | 80 | 30 s | 90 | Your creatures within 3 tiles: +50% HP, +50 energy. |
| Call a Meeting | 50 | 3 s | 150 | Rally flag: fighters (not imps or cowards) gather and fight nearby enemies; cast again to adjourn. |
| Sick Day | 50 | 15 s | 220 | A knocked-out creature is sent to its bed (60% HP) to sleep it off. |

Traps and doors are DK style: place a blueprint on your claimed floor (no rooms; doors only in a
1-wide corridor between walls). The Workshop crafts the oldest blueprint once there are enough
crafting points (Trolls), and an imp carries the crate over and installs it (after digging and
hauling gold). Dismantling refunds 50% of the crafting points.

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

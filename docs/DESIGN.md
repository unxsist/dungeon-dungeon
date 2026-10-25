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
| Heroes | Holy auditors, angels, paladins invading as PvE pressure (roster TBD). |
| World | Tile grid, 4 m tiles, elevation levels of 1 m, walls 3 m. Walking allowed across a height difference of at most 1 level; bigger is a cliff. |

## M1 roster

| Creature | Role | Personality | Attracted by |
|---|---|---|---|
| Imp (intern) | Worker | Digs, claims, carries. Summoned, never recruited. | Summon Imp spell |
| Hellhound | Fighter | Overworked guard dog. Cheap, loyal, eats a lot. | Lair + Break Room |
| Succubus from HR | Caster | Lifts others' mood, demands high pay, lazy. | Library |
| Union Rep Troll | Worker / tank | Strong; builds traps later; strikes if payday is late. | Workshop |
| Accountant Goblin | Support | Boosts treasury income, terrified of combat. | Treasury |

## Art pipeline

- Characters are **cut-out puppets**: separate paper parts (head, body, arms, legs, tail,
  props) animated in Godot. Only front/back art needed; turning is a paper flip.
- The art is generated, then cut up and rigged with the scripts in `art/tools/`. Each part is a PNG/SVG with a baked white paper border; a per-creature rig defines pivots and layering.
- Current imp parts are programmer-art SVGs that define the rig layout.

## Roadmap

- **M0 – Foundation (done, Oct 2026):** new architecture, height grid, chunked terrain renderer,
  imps dig/claim/mine, heart, hand (pick up/drop/slap), Summon Imp, paper puppet imp,
  warm lighting, LAN link + replication tests.
- **M1 – Core loop (single player):**
  - Chunk 1 (done): rooms (build/sell), Treasury with gold capacity, Lair beds, Break Room
    snacks, reinforced walls, starter portal recruiting, Hellhound with sleep and hunger.
  - Chunk 2 (done): Succubus (Library, research), Union Rep Troll (Workshop, crafting, strikes),
    Accountant Goblin (Treasury, audits gold); mood; payday; complaining, brawling
    (knock-outs, never deaths, staff only) and quitting.
  - Chunk 3: first art pass from `ART_SPEC.md`.
- **M2 – Multiplayer:** Steam (GodotSteam) transport, lobby, 2-4 players, visibility /
  fog of war filtering per faction.
- **M3 – Conflict:** combat, heroes, enemy keeper AI, traps & doors, spells.
- **Later:** campaign framing, possession, more creatures and rooms.

## Open questions

- Final title; flavor name for souls.
- Creature roster and hero roster.

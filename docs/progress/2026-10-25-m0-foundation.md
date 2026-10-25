# 2026-10-25 — M0: Foundation

The remake starts. The direction came first (see [DESIGN.md](../DESIGN.md)), then the project was rebuilt from scratch on a
multiplayer-ready architecture. The January prototype now lives in `legacy/`
(tag `legacy-prototype`).

**Direction locked in:** *Hell, Inc.* is a DK-inspired game where you are a junior
demon running a franchise branch of Hell. It has cute Paper Mario-style cut-out
puppets, dark corporate humor, terrain with height, campaign, skirmish and up to
4-player multiplayer, and a Steam/itch release as the goal.

## What's playable

![Base overview](2026-10-25-m0-foundation/01_base_wide.jpg)
*The starting base: heart room, dug-out sand corridors and gold veins (sparkles,
bottom right). The orange tops are earth marked for digging.*

- **Digging and mining:** drag over earth or gold to mark it. Up to four imps work one wall,
  one per face. Gold veins pay out while being dug, imps carry the gold back to the heart,
  then come back for more.
- **Claiming:** imps claim dug floor next to your territory, which turns into your stone tiles.
- **Souls**, the second resource, trickle in from claimed territory. They pay for spells.
- **Summon Imp** spell (key 1). Its cost rises with every imp you have.
- **The hand:** pick up (up to 8), drop on your territory (the imp sees stars), and slap
  (red flash, "SLAP!" and faster work for 10 seconds).
- **Height:** elevation levels. Imps hop up a one-level step, two levels is a cliff.
  Lava sits sunken and glows.

![Imp close-up](2026-10-25-m0-foundation/02_imp_closeup.jpg)
*The paper imp, a corporate intern with a tie and a name badge. It's a puppet of separate
paper parts with a white border: it flips like paper when it turns, hops as it walks,
swings its pickaxe in sync with each hit and carries a gold sack.*

![Hand](2026-10-25-m0-foundation/03_hand.jpg)
*Two imps held in the hand ("Hand: 2/8"). Right-click drops them on the highlighted tile.*

![Height](2026-10-25-m0-foundation/04_height.jpg)
*Terrain with height: a dug-out plateau one level above the heart room. Imps hop up and down
steps like this, but can't climb two-level cliffs.*

| Lava | Portal |
|---|---|
| ![Lava](2026-10-25-m0-foundation/05_lava.jpg) | ![Portal](2026-10-25-m0-foundation/06_portal.jpg) |
| A lava pocket glows and lights its surroundings. | The neutral portal in the center cave. It can be claimed; spawning comes in M1. |

## Under the hood

- **Networked from day 1.** Input becomes commands sent to the host, and the host simulation
  produces events. Clients apply exactly the same events to their own copy of the state.
  Single player is just you hosting for one. A LAN link (ENet) already works
  (`--host` / `--join=IP`); Steam plugs into the same spot in M2.
- **Desync detection:** the host sends a state hash every 5 seconds and clients compare it.
- **Performance:** simulation costs about 0.25 ms per tick with 56 imps on an 80×80, 4-player map.
- **Terrain:** a chunked mesh with elevation, organic wobbly walls, and baked ambient occlusion
  (this machine has no Vulkan, so no screen-space AO).
- **Tests:** 49 checks on the rules and networking (map generation, snapshots, dig/mine/claim,
  hand, height rules, host-vs-client match over the local link and over real ENet, performance),
  plus an end-to-end run that boots the game and drives the mouse. All passing.

## Known gaps

- The rival keeper has a heart and imps but no AI yet (M3).
- Portals can be claimed but don't attract creatures yet (M1).
- There's no Treasury yet, so gold goes straight to the heart (M1).
- The imp has no back-view art. Terrain textures are the prototype's, re-tinted warmer.
  An art pass is due.

## Next: M1, the core loop

Treasury (gold storage), Lair, Hatchery, portals attracting creatures based on your rooms,
2–3 new creature types, payday, needs and mood, reinforced walls, and a first art pass.

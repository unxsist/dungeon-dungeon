# The briefing takes clicks again

The mouse was dead on the mission briefing in every mission, and the
cursor was stuck as whatever tool it last showed. Both are fixed.

![The briefing](2026-10-31-briefing-clicks/01_briefing.jpg)
*The mission 1 briefing. "Get to work" and "Back to the map" now take mouse clicks, and the cursor is the plain
pointing hand.*

## What was wrong
- **Dead buttons:**
  - When a match starts, a loading card covers the screen while the dungeon is built, and it catches the mouse so
    nothing underneath gets clicked too early.
  - In a mission, the briefing opens straight away and pauses the game. The pause froze the loading card too, so it
    never faded and never let go of the mouse.
  - The briefing is drawn on top, so you couldn't see the card, but every click landed on it. Enter and Space worked
    because the briefing reads the keyboard directly.
- **The odd cursor:** the game swaps the cursor every frame for the tool in your hand (pickaxe, open hand, and so on).
  While the game is paused that stops, so the cursor stayed as whatever it was when the briefing opened.

## The fix
- **Loading card:** it keeps running while the game is paused, and fades as soon as a paused screen opens over it.
- **Cursor:**
  - while the game is paused, the cursor switches to the plain pointing hand: the briefing, the pause menu, the
    results screen, the Performance Review and a challenge's card;
  - the career map sets the pointer too, so a mission no longer leaves its tool cursor there.

## Why the tests missed it
The tests skip the loading card, and they pressed the briefing's buttons from code instead of clicking them.
`campaign_smoke` now puts the loading card up over the paused briefing the way a real start does, then checks that:
- the card lets go of the mouse;
- the cursor is the pointer;
- a real mouse click on "Get to work" starts the mission.

Without the fix all three checks fail, and with it they pass. A second new check clicks the career map's "Start mission"
with the mouse. It already worked.

## Tests
All twelve suites pass on `main`, with no script errors:

| Suite | Result |
|---|---|
| run_tests | 2976 checks |
| save_smoke | 98 checks |
| qa_save | 134 checks |
| campaign_smoke | 131 checks (4 new) |
| explore_smoke | passed |
| view_smoke | passed |
| ui_smoke | passed |
| audio_smoke | passed |
| overlay_smoke | passed |
| tutorial_smoke | passed |
| replay_smoke | passed |
| input_smoke | passed |

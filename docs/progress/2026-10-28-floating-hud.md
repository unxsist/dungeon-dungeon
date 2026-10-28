# A floating HUD, crisp at 1440p

The painted UI was still square, with big bars at the top and the bottom, and at 1440p the frames and the text looked
wobbly. So the bars are gone. Rounded, shadowed pieces float over the dungeon, and the world shows edge to
edge between them.

![In play at 1440p, before and after](2026-10-28-floating-hud/01_play_1440_before_after.jpg)
*A real fullscreen 2560x1440 window, last build on the left and this one on the right.*

## What changed
- **Top:** two corner clusters with the world between them.
  - On the left, the branch plate and one capsule with gold, souls, research, crafting and payday.
  - On the right, the Boss's health capsule (portrait, meter and %), the audit capsule, and the controls capsule. The
    speed buttons, `?` and the menu are bare painted glyphs that light up on hover.
- **Bottom left:** the site plan is now a round brass porthole. Only the disc takes clicks, and held creatures sit on a
  plate above it.
- **Bottom centre:** a rounded floating tray of tool tiles, with the Rooms, Spells, Traps, Staff and Goals plates
  standing on its rim like folder tabs.
- **Bottom right:** a small memo capsule. Below it, the file card shows the creature or room you select or hover, and
  otherwise the goals.
- **Shadows:** every floating piece has a soft drop shadow. `ui_assets.py` bakes each one from the piece's own outline.
- **Everything follows the new layout:** the alert edge arrows, the subtitles, the tutorial pointer and the click areas
  all moved with the clusters, and clicks between the clusters reach the world.

![A creature selected](2026-10-28-floating-hud/03_select_1440_before_after.jpg)
*The file card appears for the selected creature. With two traits it shows their names only, and the activity gets its
own row.*

![The Spells tab](2026-10-28-floating-hud/04_spells_1440_before_after.jpg)
*The Spells tab and its tooltip.*

![An audit](2026-10-28-floating-hud/06_audit_1440_before_after.jpg)
*An audit warning.*

![Tutorial](2026-10-28-floating-hud/07_tutorial_1440_before_after.jpg)
*The tutorial. Head Office's memo now moves up while the pointer points into the tray, so the arrow no longer covers
the text (fixed after these shots were taken).*

## Why it looked wonky at 1440p
- **The frames were soft.** At 1440p the game draws the 1080p UI 1.33 times bigger. The painted frames are made at 2x
  and are drawn at two thirds of their size, so with mipmaps on, the filter blended in the half-size copy and blurred
  every frame. The frames now have no mipmaps. Small icons keep theirs, which stops them sparkling.
- **The text was hard to read.** There was too much small, thin grey text, lines cut off with "…", and heavy outlines
  on the bar numbers. Small text now has a minimum size (14 for captions, 16 for body), muted text is darker, and long
  lines get less cut off. Bar values have a thin rim and a soft shadow instead of a heavy outline.
- **Checked in a real window.** Everything was checked in a real fullscreen window at 1080p, 1440p and 4K,
  and at UI scale 1.25. Earlier checks used offscreen screenshots, which scale differently and hid the problem.

![A 1:1 crop at 1440p](2026-10-28-floating-hud/10_crop_1to1.jpg)
*A 1:1 crop of the 1440p window: the frames and text are sharp now.*

![UI scale 1.25](2026-10-28-floating-hud/09_ui_scale_125.jpg)
*UI scale 1.25 at 1440p: the tab plates fold to icons and everything still fits.*

## Tests
All twelve suites pass on `main` after the merge:

| Suite | Result |
|---|---|
| run_tests | 2976 checks |
| save_smoke | 98 checks |
| qa_save | 134 checks |
| campaign_smoke | 127 checks |
| explore_smoke | passed |
| view_smoke | passed |
| ui_smoke | passed |
| audio_smoke | passed |
| overlay_smoke | passed |
| tutorial_smoke | passed |
| replay_smoke | passed |
| input_smoke | passed |

The `ui_smoke` checks were rewritten for the floating layout. `input_smoke` now checks that clicks between clusters
reach the world and clicks on the tray don't.

## Known gaps
- **No new art for the floating pieces yet.** These are stand-ins from the kit:
  - the top capsules and the memo capsule use the secondary button (a soft pill, but its gloss shows when stretched);
  - the tray uses the icon-button frame;
  - the porthole is the older DK2 bezel, a flatter orange brass than the kit.

  The code switches to proper pieces automatically once they're installed.
- **Memos:** the memo capsule still cuts long memos short. The full text is in its tooltip and the fax history.

# The rest of the painting

Parts of the UI were still stand-ins or old flat art. This build fills those gaps:
- the floating HUD's own pieces;
- the last 40 icons and the 10 cursors;
- the rival ID photos, six header icons and Head Office's intercom;
- the three icons that needed redoing.

All of it is GPT-image art in the "Executive Lacquer" style.

![The HUD at 1440p](2026-10-29-painted-leftovers/01_hud_1440.jpg)
*In play at 2560x1440. The capsules, the tray, the porthole and the file card are now painted for the floating layout.*

## The floating HUD's own pieces
![The four pieces](2026-10-29-painted-leftovers/02_floating_pieces.jpg)
*The capsule, the tray, the porthole and the personnel file card, on a checkerboard.*

- **Capsules:** the top capsules and the memo strip are now a true pill of domed oxblood lacquer with a brass rim. The
  stand-in was the stretched secondary button, whose gloss smeared.
- **Tray:** the tool tray has a raised brass rim around a slightly sunken lacquer floor, with a riveted cap in each
  corner.
- **Porthole:** the site plan sits in a new brass porthole in the kit's finish. The old DK2 bezel was a flatter orange.
- **File card:** the card for the selected creature or room is cream letterhead with a brass hairline and corner tacks.

![The top at 1:1](2026-10-29-painted-leftovers/03_top_1to1.jpg)
*The top left at 1:1 at 1440p.*

The capsule came with a rivet in each end. Those rivets sit on the strip that stretches when a capsule is taller than
the art, so in the game they drew as vertical brass bars. They are painted out of the source now.

## Icons
![New icons on leather](2026-10-29-painted-leftovers/04_icons_leather.jpg)
*The new icons on leather:*
- *the 8 mutators;*
- *the silver, bronze and empty medals;*
- *the challenge padlock and the points of interest;*
- *the three redone icons (bottom row).*

![New icons on paper](2026-10-29-painted-leftovers/05_icons_paper.jpg)
*On paper:*
- *the app and settings icons, the fax, bell, folder and the other office icons;*
- *the 10 cursors;*
- *the six tutorial and campaign header icons: the name badge, the bulb, the pennant, the map pin, the briefcase and
  the chained padlock;*
- *Head Office's intercom.*

![Before and after](2026-10-29-painted-leftovers/06_redos.jpg)
*The three icons that didn't work, before (top) and after:*
- *Black Friday was too dark on leather, and now has a light rim and a bright eyelet;*
- *Hellhound Day was too busy at 32 px, and is now a simple puppy head;*
- *Lazy Genius's night cap read as a Santa hat, so the bulb now wears a sleeping mask.*

![Cursors](2026-10-29-painted-leftovers/12_cursors.jpg)
*The 10 cursors over the dungeon at about their size in the game: point, dig, build, sell, trap, open hand, grab,
slap, spell and "no". The click points follow the new art.*

## Rivals and your own ID photo
![Rival photos](2026-10-29-painted-leftovers/07_rival_photos.jpg)
*ID photos for the four rival personas and the mascot, in the same style:*
- *Lucy Fur, the Poacher;*
- *Dash Brimstone, the Rusher;*
- *Damien Synergy, the Schemer;*
- *Barry Cade, the Turtle;*
- *you.*

![Briefing with the rival's ID](2026-10-29-painted-leftovers/08_briefing_rival.jpg)
*The briefing for mission 7 clips the rival's ID photo to the site report.*

![Incoming call](2026-10-29-painted-leftovers/09_rival_call.jpg)
*A rival's taunt shows the face from the same photo in the brass ring.*

![Personnel file](2026-10-29-painted-leftovers/13_personnel_file.jpg)
*Your own photo on the career map's personnel file.*

## Medals and mutators
![Challenges](2026-10-29-painted-leftovers/10_challenges.jpg)
*The Employee Assessment Centre, with sample records:*
- *the medals now fit inside their rows; before, they hung over the rims;*
- *an empty slot is a tan silhouette, where the cream one vanished on the paper;*
- *the detail shows each medal faded until you earn it, so every target shows which medal it's for.*

![Skirmish setup](2026-10-29-painted-leftovers/11_skirmish_mutators.jpg)
*The skirmish form's mutators, with their painted icons.*

## Under the hood
- **`ui_assets.py docs_art`:** a new step for the rival photos and the header icons. It writes square photos into
  `rivals/`, a face crop of each into the ringed `portraits/rival_*`, and the header icons into `tutorial/` and
  `campaign/`.
- **Mipmaps:** new icon files imported without them, which makes small icons sparkle. Their `.import` files now have
  mipmaps on.

## Tests
All twelve suites pass on `main`, with no script errors:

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

## Known gaps
- **Unused icons:** the app and settings-tab icons in `hellos/` are installed but nothing uses them. The menus already
  have their own painted `mi_*` icons.
- **Memos:** the memo capsule still cuts long memos short. The full text is in its tooltip and the fax history.
- **Truncated label:** "Mandatory Overtime" is cut off on its mutator button.

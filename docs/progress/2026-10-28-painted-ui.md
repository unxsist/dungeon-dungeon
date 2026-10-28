# The UI, painted

The new look did not last a day. HellOS took "corporate parody" too literally and built a flat, near-black web app. It's gone.
Every frame, button, panel, icon and illustration in the UI is now painted GPT-image art in one style,
**"Executive Lacquer"**: the furniture of a demonic CEO's office.

- **Materials:** oxblood lacquer and red leather, brass trim, and cream letterhead paper.
- **Props:** wax seals and rubber stamps.
- **Type:** Lilita One for titles, numbers and buttons, and Nunito for text.
- **The jokes:** they stay in the writing, and on paper props: memos, the pink slip, the Performance Review.

![The HUD, before and after](2026-10-28-painted-ui/01_hud_before_after.jpg)
*In play (`--scenario=rooms`). Head Office's lines now arrive as a memo slip from the fax.*

![The main menu, before and after](2026-10-28-painted-ui/02_menu_before_after.jpg)
*The title screen: a gold logo plate, lacquer menu plates and the suited Imp with his clipboard. He waves, points at
what you hover and tells a new joke every few seconds (click him for another).*

## How it was made
The first step was mockups, not code. Three full-screen GPT-image takes of the HUD and the menu were made, and take A
("Executive Lacquer", left) won. Everything after that was built to match it.

![Three mockup takes](2026-10-28-painted-ui/03_mockups_hud.jpg)
*The three HUD takes. A, on the left, is the target.*

The rest was built from it in two steps:
- **The kit:** a short style guide describes the look, and every frame and control was
  painted to it. `art/tools/ui_assets.py paint` cuts the pieces so they stretch without blurring. The theme
  (`UiTheme`) now draws every screen from these pieces, so the whole game changed over at once.
- **After that:** the HUD, the menus, the documents and the icons.

![The kit](2026-10-28-painted-ui/04_kit_sheet.jpg)
*The kit:*
- *panels, the top bar and the console;*
- *buttons in every state, nav plates and tool tiles;*
- *bars, checkboxes, sliders and inputs;*
- *the painted resource icons, padlock, NEW badge, wax seal, fax and DENIED stamp.*

## In play
![Creature card](2026-10-28-painted-ui/05_creature_card.jpg)
*The HUD now has the mockup's proportions:*
- *a chunkier top bar with big painted resource icons and the Boss's portrait on a painted health meter;*
- *a taller console with everything inside it;*
- *paper tool tiles whose painted icon takes half the tile, with a coin and price;*
- *a personnel-file creature card: a polaroid portrait, a wax seal and bars with their values written on them.*

![Spells tab and tooltip](2026-10-28-painted-ui/06_spells_tooltip.jpg)
*The Spells tab with an index-card tooltip.*

![A Head Office request](2026-10-28-painted-ui/07_request_letter.jpg)
*Head Office requests arrive as letters.*

![Firing someone](2026-10-28-painted-ui/08_pink_slip.jpg)
*The Hell 95 box is now a pink HR slip with a stamp. Refused orders get a DENIED stamp.*

## Briefings, reviews and the career map
![Mission briefing](2026-10-28-painted-ui/09_briefing.jpg)
*A briefing is a dossier on the desk:*
- *the mission photo, taped down;*
- *a site report with the rival's ID clipped on;*
- *the letter in a manila folder, stamped CONFIDENTIAL;*
- *the objectives on a clipboard;*
- *"What's new" on a sticky note.*

![Performance Review: victory](2026-10-28-painted-ui/10_review_victory.jpg)
*The Performance Review stays, now on letterhead. A VICTORY stamp slams down, and Lucifer signs it.*

![Performance Review: defeat](2026-10-28-painted-ui/11_review_defeat.jpg)
*A loss gets a pink "Notice of termination" and the Imp leaving with his box.*

![A promotion](2026-10-28-painted-ui/12_debrief_promoted.jpg)
*Mission debriefs get painted A–F grade stamps, gold stars and a PROMOTED card.*

![The career map](2026-10-28-painted-ui/13_campaign.jpg)
*The career map's panels:*
- *the Personnel File is a manila folder;*
- *the mission card is a work order;*
- *a brass floor dial whose needle swings as the lift rides.*

## Pause, settings, saves
![Pause](2026-10-28-painted-ui/14_pause.jpg)
*Pause: an "OUT TO LUNCH" sign swings over the folio, and the Imp puts his feet up.*

![Settings](2026-10-28-painted-ui/15_settings.jpg)
*Settings are a ring binder with index tabs. Every setting is still there.*

![Saves](2026-10-28-painted-ui/16_saves.jpg)
*Saves are a filing-cabinet drawer of manila folders, each with a snapshot.*

![Skirmish setup](2026-10-28-painted-ui/17_skirmish_form.jpg)
*Skirmish setup is a letterhead form, "FORM SK-1: BRANCH OPENING".*

![Challenges](2026-10-28-painted-ui/18_challenges.jpg)
*The Employee Assessment Centre has painted gold, silver and bronze medals.*

![Tutorial](2026-10-28-painted-ui/19_tutorial.jpg)
*In the tutorial, a painted arrow points at the tool you need next.*

![Loading](2026-10-28-painted-ui/20_loading.jpg)
*The loading card: the Imp feeds a printing press.*

## Icons
98 icons were repainted in the kit's style, and the portraits now sit in a brass ring. The set covers:
- rooms, spells, traps, doors and tools;
- status and warnings;
- corporate events;
- traits, career and requests;
- some mutators.

![Room, trap and tool icons](2026-10-28-painted-ui/21_icons_rooms.jpg)
*Rooms, traps and tools on paper and on leather, then at 32 px.*

![Spell icons](2026-10-28-painted-ui/22_icons_spells.jpg)
*Spell icons.*

## Under the hood
- **`UiTheme`:** rewritten onto 9-slice `StyleBoxTexture`s, with two themes (leather with cream text, paper with ink).
  Every type-variation name was kept, so all the UI files from the last few nights picked up the new look without
  edits.
- **Shared builders:**
  - `HellosDoc` builds the paperwork (letterhead, folder, clipboard, photos, stamps);
  - `MenuPlates` builds the menu plates;
  - `MenuFx.fit()` and `HellosDoc.fit()` scale big screens to fit at UI scale 1.25.
- **Retired:** Impclip, the lock screen, the fake OS desktop and their art.
- **Small icons:** they no longer sparkle when shrunk, thanks to mipmaps on the icon imports and a linear-mipmap 2D
  filter.
- **`ui_assets.py` fix:** building a few pieces in a fresh checkout used to drop everyone else's rows from the slice
  table. It now starts from the committed table.

## Tests
All twelve suites pass on `main` after the merges, with no script errors:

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
- **Not everything is painted yet.** These are still old flat art:
  - **50 icons:** 8 mutators, the silver, bronze and empty medal icons, the points of interest, a few menu and
    office icons, and the 10 cursors;
  - **the rival ID photos and your own ID photo:** still the old sticker portraits;
  - **six tutorial and campaign header icons.**

- **Icons to redo:** Hellhound Day (too detailed), Black Friday (too dark on leather) and Lazy Genius (the nightcap
  reads as a Santa hat).
- **Console height:** the console is about 24% of the screen, against 34% in the mockup. That keeps more of the
  dungeon visible. At 1.25 scale the creature card's bars are short.
- **UI scale on the menu:** the setting does little there, because the menu already fills the screen.
- **Menu navigation:** the menu plates can't be driven with the keyboard or a gamepad yet.

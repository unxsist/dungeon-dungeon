#!/usr/bin/env python3
"""Build game-ready UI art from the generated sources in art/inbox/ui/.

    python3 art/tools/ui_assets.py [step ...]   (steps: cursors icons hellos_icons hellos frames console singles portraits paint
                                                  painted_icons)

Writes into game/assets/ui/:
  icons/<name>.png      trimmed, square, 256 px (resources, rooms, spells, status)
  frames/<name>.png     panel / button / ribbon 9-patch sources, 512 px wide (2x); the HUD's
                        console / topbar / slot / tab_off / plate
  logo.png, logo_small.png, mascot.png, memo.png, results_victory.png, results_defeat.png
  portraits/<creature>.png  round badge portraits cut from art/inbox/<creature>/sheet.png
  paint/<name>.png      the painted UI kit (the art notes, "Executive Lacquer"): 9-slice frames,
                        buttons in every state, controls and small icons at 2x, plus src/ui/ui_paint_slices.gd
                        (UiPaintSlices: the 9-slice margins and sizes in UI units, read by UiTheme.paint())
and game/assets/cursors/cursor_<name>.png (128 px; prints the hotspots for HandController.CURSORS).
Needs ImageMagick 7 (`magick`).
"""
import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "art/inbox/ui"
OUT = ROOT / "game/assets/ui"

# Head crops (x, y, size) in the creature reference sheets, and the badge colour behind them.
PORTRAITS = {
    "imp": ((170, 90, 700), "#F2B320"),
    "goblin": ((180, 50, 720), "#7FC4A8"),
    "succubus": ((150, 10, 680), "#F0A6C8"),
    "troll": ((150, 30, 600), "#F2C94C"),
    "hellhound": ((540, 60, 680), "#F08A3C"),
    "angel": ((210, 110, 640), "#9FD3F2"),
    "paladin": ((380, 110, 500), "#9FD3F2"),
    "cherub": ((250, 110, 700), "#9FD3F2"),
}
INK = "#2A1414"


def magick(*args: str) -> None:
    subprocess.run(["magick", *args], check=True)


def bbox(path: pathlib.Path) -> str:
    """Crop geometry of the visible art: ignores the faint alpha haze the generator leaves around it."""
    # (A transparent border first: art that fills the canvas edge to edge trims by its corners otherwise.)
    out = subprocess.run(["magick", str(path), "-alpha", "extract", "-threshold", "8%", "-bordercolor", "black", "-border", "1",
                          "-format", "%@", "info:"], check=True, capture_output=True, text=True)
    import re
    w, h, x, y = (int(v) for v in re.match(r"(\d+)x(\d+)\+(-?\d+)\+(-?\d+)", out.stdout.strip()).groups())
    return f"{w}x{h}+{max(0, x - 1)}+{max(0, y - 1)}"


def cut(path: pathlib.Path) -> list[str]:
    return [str(path), "-crop", bbox(path), "+repage"]


# HellOS: flat icons that replace the old paper stickers of the same
# name, and the HellOS art (the Impclip assistant, avatars, app tiles, the spinner, retro bits).
# (Points of interest keep their paper stickers: they float over the 3D dungeon.)
HELLOS_ICONS = ["hellos_kpi", "hellos_rooms", "hellos_spells", "hellos_traps", "hellos_status", "hellos_events"]
# Generated but not shipped (transparency holes; the HellOS mark stands in for Head Office).
HELLOS_SKIP = ["head_office", "stamp_approved"]
HELLOS_ART = ["hellos_apps", "hellos_specials", "hellos_extra", "hellos_fix"]


# The generator's transparency sometimes punches holes into solid shapes (a blotch of alpha in a disc):
# these sources get their enclosed holes filled with the shape's colour.
FILL_HOLES = {
    "head_office": "#F5B82E", "avatar_facilities": "#9C8B82", "avatar_rnd": "#62C8EA", "avatar_payroll": "#FF8A3D",
    "avatar_hr": "#E8452C", "avatar_compliance": "#F3E9DC", "spell_heal": "#3ECF8E",
}


def source(f: pathlib.Path) -> pathlib.Path:
    """The file to cut: f, or a copy with its enclosed transparent holes filled (FILL_HOLES)."""
    color = FILL_HOLES.get(f.stem)
    if not color:
        return f
    tmp = pathlib.Path("/tmp") / f"ui_assets_{f.parent.name}_{f.name}"
    work = pathlib.Path("/tmp") / f"ui_assets_holes_{f.stem}"
    # Holes: transparent pixels the outside can't reach (flood the outside from a corner of a
    # bordered copy, so shapes touching the canvas edge don't split the outside up).
    magick(str(f), "-alpha", "extract", "-threshold", "50%", "-bordercolor", "black", "-border", "4",
           "-fill", "gray50", "-draw", "color 0,0 floodfill", "-shave", "4x4",
           "-fill", "red", "-opaque", "white", "-fill", "white", "-opaque", "black", "-fill", "black", "+opaque", "white",
           f"{work}_h.png")
    # Around the holes, the half-transparent dark fringe gets the colour too.
    magick(f"{work}_h.png", "-morphology", "Dilate", "Disk:12", "(", str(f), "-alpha", "extract", "-threshold", "96%", "-negate", ")",
           "-compose", "multiply", "-composite", f"{work}_r.png")
    magick(str(f), "(", "-clone", "0", "-alpha", "off", "-fill", color, "-colorize", "100", f"{work}_h.png",
           "-morphology", "Dilate", "Disk:12", "-alpha", "off", "-compose", "copy_opacity", "-composite", ")",
           "+swap", "-compose", "over", "-composite",
           "(", "-clone", "0", "-alpha", "off", "-fill", color, "-colorize", "100", f"{work}_r.png", "-alpha", "off",
           "-compose", "copy_opacity", "-composite", ")", "-compose", "over", "-composite", str(tmp))
    return tmp


def icons(groups: list[str] | None = None) -> None:
    (OUT / "icons").mkdir(parents=True, exist_ok=True)
    # The old sticker groups first; the HellOS groups overwrite the names they redraw.
    for group in groups or ["resources", "status", "rooms", "rooms2", "rooms3", "spells", "spells2", "traps", "conflict", "hud",
                            "hud2", "explore", "events"] + HELLOS_ICONS:
        for f in sorted((SRC / group).glob("*.png")):
            magick(*cut(source(f)), "-resize", "240x240", "-gravity", "center",
                   "-background", "none", "-extent", "256x256", str(OUT / "icons" / f.name))


def hellos() -> None:
    """HellOS art into game/assets/ui/hellos/: trimmed, 512 px on the long side (the signature 768)."""
    (OUT / "hellos").mkdir(parents=True, exist_ok=True)
    for group in HELLOS_ART:
        for f in sorted((SRC / group).glob("*.png")):
            if f.stem.startswith("avatar_") or f.stem in HELLOS_SKIP:
                continue  # (chat avatars are composed in code from the flat icons: UiTheme.avatar)
            size = "768x768" if f.stem == "signature" else "512x512"
            magick(*cut(source(f)), "-resize", size, str(OUT / "hellos" / f.name))


def frames() -> None:
    (OUT / "frames").mkdir(parents=True, exist_ok=True)
    for name in ["panel", "panel_dark", "button", "ribbon"]:
        f = SRC / "panels" / f"{name}.png"
        width = 768 if name == "ribbon" else 384
        magick(*cut(f), "-resize", f"{width}x", str(OUT / "frames" / f"{name}.png"))


# The HUD's top bar and bottom console: name -> width in px (2x).
CONSOLE = {"console": 1024, "topbar": 1600, "slot": 256, "tab_off": 320, "plate": 384}


def console() -> None:
    (OUT / "frames").mkdir(parents=True, exist_ok=True)
    for name, width in CONSOLE.items():
        f = SRC / "console" / f"{name}.png"
        magick(*cut(f), "-resize", f"{width}x", str(OUT / "frames" / f"{name}.png"))


def singles() -> None:
    magick(*cut(SRC / "logo/logo.png"), "-resize", "1400x", str(OUT / "logo.png"))
    magick(*cut(SRC / "logo/logo_small.png"), "-resize", "256x256", str(OUT / "logo_small.png"))
    magick(*cut(SRC / "mascot/mascot.png"), "-resize", "x900", str(OUT / "mascot.png"))
    magick(*cut(SRC / "mascot/memo.png"), "-resize", "512x", str(OUT / "memo.png"))
    for name in ["victory", "defeat"]:
        magick(*cut(SRC / f"results/{name}.png"), "-resize", "x760", str(OUT / f"results_{name}.png"))


def portraits() -> None:
    """Round badge: coloured disc, the head clipped to the disc, an ink ring and a white paper rim."""
    (OUT / "portraits").mkdir(parents=True, exist_ok=True)
    tmp = OUT / "portraits/_tmp.png"
    n = 256
    for name, ((x, y, s), color) in PORTRAITS.items():
        sheet = ROOT / f"art/inbox/{name}/sheet.png"
        magick(str(sheet), "-crop", f"{s}x{s}+{x}+{y}", "+repage", "-resize", f"{n}x{n}", str(tmp))
        r = n / 2
        magick(
            "-size", f"{n}x{n}", "xc:none",
            # disc behind the head
            "-fill", color, "-draw", f"circle {r},{r} {r},{12}",
            str(tmp), "-compose", "over", "-composite",
            # clip to the disc
            "(", "-size", f"{n}x{n}", "xc:black", "-fill", "white", "-draw", f"circle {r},{r} {r},{12}", ")",
            "-alpha", "off", "-compose", "copy_opacity", "-composite",
            # ink ring and paper rim
            "-compose", "over",
            "-fill", "none", "-stroke", INK, "-strokewidth", "9", "-draw", f"circle {r},{r} {r},{12}",
            "-stroke", "white", "-strokewidth", "7", "-draw", f"circle {r},{r} {r},{4.5}",
            str(OUT / "portraits" / f"{name}.png"))
    tmp.unlink()


# Cursors whose hotspot is a tip in the top-left corner; the others click at their centre.
TIP_CURSORS = ["point", "dig", "build", "sell", "trap"]
CURSOR_PX = 128


def alpha_mask(path: pathlib.Path) -> bytes:
    out = subprocess.run(["magick", str(path), "-alpha", "extract", "-depth", "8", "gray:-"],
                         check=True, capture_output=True)
    return out.stdout


def cursors() -> None:
    """Trimmed, fitted into 128 px squares: tip cursors pinned to the top-left corner (the tip is
    the hotspot), the rest centred. Prints the hotspots."""
    out_dir = ROOT / "game/assets/cursors"
    out_dir.mkdir(parents=True, exist_ok=True)
    # (Later folders win: the painted set in icons_cursors replaces the older stickers. # ICONS:)
    files = {f.stem: f for d in ["cursors", "cursors2", "icons_cursors"] for f in sorted((SRC / d).glob("cursor_*.png"))}
    for f in files.values():
        name = f.stem.removeprefix("cursor_")
        dst = out_dir / f.name
        tip = name in TIP_CURSORS
        magick(*cut(f), "-resize", f"{CURSOR_PX - 4}x{CURSOR_PX - 4}", "-background", "none",
               "-gravity", "northwest" if tip else "center",
               *(["-splice", "2x2"] if tip else []), "-extent", f"{CURSOR_PX}x{CURSOR_PX}", str(dst))
        if tip:
            a = alpha_mask(dst)
            best = min(((x + y, x, y) for y in range(CURSOR_PX) for x in range(CURSOR_PX)
                        if a[y * CURSOR_PX + x] > 160), default=(0, 0, 0))
            hot = (best[1] + 3, best[2] + 3)
        else:
            hot = (CURSOR_PX // 2, CURSOR_PX // 2)
        print(f'cursor {name}: Vector2({hot[0]}, {hot[1]})')


# --- The painted kit ("Executive Lacquer") ---------------------------------
# name -> (source in art/inbox/ui/, width at 2x in px, 9-slice margins (left, top, right, bottom) in UI
# units (1x) or None for a plain picture, options). Options:
#   "edges": rebuild the straight edges between the corners from their middle column/row, so the
#            stretched parts are perfectly uniform (the generator wobbles a little);
#   "states": derive hover / pressed / disabled variants (<name>_hover.png, ...; "state_mods" overrides
#             PAINT_STATES per piece);
#   "patch": (l, t, r, b, y) px at 2x: repaint the plain centre inside those insets in the colour at
#            (middle, y);
#   "fill": a colour for holes the generator punched into a plain centre (see FILL_HOLES);
#   "flop": mirror it left to right (MENUS: the binder tabs stick out to the right);
#   "solid": make the inside fully opaque (alpha over 50% -> 100%; MENUS: the generator left a see-through centre).
#   "fallback": the source to use while the piece's own isn't there yet (paint-float);
#   "nocut": keep the whole canvas (no crop to the opaque box); "scale": resize by this factor instead.
# The width may be an ImageMagick geometry instead ("x48": 48 px high at 2x).
PAINT = {
    # Chrome
    "console": ("paint_bars/console.png", 1024, (26, 26, 26, 6), {}),
    "topbar": ("paint_bars/topbar.png", "x64", (19, 3, 19, 16), {}),
    "well": ("paint_bars/well.png", 384, (30, 30, 30, 30), {}),
    "panel_dark": ("paint_bars/panel_dark.png", 512, (24, 24, 24, 24), {}),
    "plate": ("paint_bars/plate.png", 384, (22, 10, 22, 10), {}),
    "ribbon": ("paint_bars/ribbon.png", 768, (70, 9, 70, 10), {}),
    # Paper
    "card": ("paint_paper/card.png", 512, (14, 14, 14, 14), {}),
    "card_raised": ("paint_paper/card_raised.png", 512, (18, 18, 18, 18), {}),
    "tooltip": ("paint_paper/tooltip.png", 384, (10, 10, 10, 10), {}),
    "memo": ("paint_paper/memo.png", 307, (18, 17, 6, 4), {}),
    "page": ("paint_paper/page.png", 640, (13, 31, 13, 13), {}),
    "folder": ("paint_paper/folder.png", 512, (68, 28, 15, 15), {}),
    # Buttons
    "btn_primary": ("paint_buttons/btn_primary.png", 320, (18, 15, 18, 15), {"states": True}),
    "btn_secondary": ("paint_buttons/btn_secondary.png", 320, (18, 15, 18, 15), {"states": True}),
    "btn_danger": ("paint_buttons/btn_danger.png", 320, (18, 15, 18, 15), {"states": True}),
    "btn_ghost": ("paint_buttons/btn_ghost.png", 320, (18, 15, 18, 15), {"states": True}),
    "nav_off": ("paint_buttons/nav_off.png", 256, (11, 10, 11, 10), {"states": True}),
    "nav_on": ("paint_buttons/nav_on.png", 256, (11, 10, 11, 10), {"states": True}),
    "icon_btn": ("paint_buttons/icon_btn.png", 128, (16, 16, 16, 16), {"states": True}),
    "keycap": ("paint_buttons/keycap.png", 64, (7, 6, 7, 8), {}),
    # Tiles and small frames
    "tile": ("paint_tiles/tile.png", 256, (12, 12, 12, 12), {"states": True, "state_mods": {"hover": ("106,104,100", 1.0), "disabled": ("90,45,100", 1.0)}}),
    "tile_glow": ("paint_tiles/tile_glow.png", 256, (12, 12, 12, 12), {}),
    "slot": ("paint_tiles/slot.png", 256, (18, 18, 18, 18), {}),
    "ring": ("paint_tiles/ring.png", 128, None, {}),
    "frame_photo": ("paint_tiles/frame_photo.png", 256, None, {}),
    "badge_round": ("paint_tiles/badge_round.png", 96, None, {"states": True}),
    "badge_round_warn": ("paint_tiles/badge_round_warn.png", 96, None, {"states": True}),
    "shutter": ("paint_tiles/shutter.png", 256, (0, 0, 0, 6), {}),
    # Controls
    "bar_track": ("paint_controls/bar_track.png", "x24", (6, 5, 6, 5), {}),
    "bar_fill": ("paint_controls/bar_fill.png", "x20", (5, 4, 5, 4), {}),
    "check_off": ("paint_controls/check_off.png", 64, None, {"fill": "#F4E3C6"}),
    "check_on": ("paint_controls/check_on.png", 64, None, {}),
    "knob": ("paint_controls/knob.png", 56, None, {}),
    "scroll_grabber": ("paint_controls/scroll_grabber.png", 16, (3, 5, 3, 5), {}),
    "input": ("paint_controls/input.png", 384, (10, 10, 10, 10), {}),
    "chip": ("paint_controls/chip.png", 152, (11, 10, 11, 10), {}),
    "chevron": ("paint_controls/chevron.png", 48, None, {}),
    # Office objects
    "pink_slip": ("paint_extra/pink_slip.png", 512, (12, 30, 12, 12), {"fill": "#ECC5C1", "patch": (6, 58, 6, 6, 40)}),
    "sign": ("paint_extra/sign.png", 320, (24, 12, 24, 5), {}),
    "logo_plate": ("paint_extra/logo_plate.png", 416, (36, 10, 13, 10), {}),
    "stamp_denied": ("paint_extra/stamp_denied.png", 384, None, {}),
    "stamp_approved": ("paint_extra/stamp_approved.png", 384, None, {}),
    "fax": ("paint_extra/fax.png", 192, None, {}),
    # paint-hud: the HUD's chunky meters (the Boss's health, the creature card's bars) and the memo ticker's
    # groove, cut from the controls' sources at a bigger size; the HUD's glyphs and the price coin.
    "hud_meter": ("paint_controls/bar_track.png", "x48", (24, 12, 24, 12), {}),
    "hud_meter_fill": ("paint_controls/bar_fill.png", "x36", (16, 9, 16, 9), {}),
    "hud_ticker": ("paint_controls/bar_track.png", "x96", (40, 22, 40, 22), {}),
    # paint-float: the round site plan's brass bezel (the DK2 console pass's porthole, art/inbox/ui/console;
    # the art notes repaints it in the kit's finish).
    # (Until art/inbox/ui/paint_float/ has the kit's own: "fallback" is the source to use meanwhile.)
    "hud_map_bezel": ("paint_float/hud_map_bezel.png", 512, None, {"fallback": "console/bezel.png"}),
    # (hud_capsule.png's end rivets were painted out after generation: they sat on the row a taller capsule
    # stretches and drew as bars.)
    "hud_capsule": ("paint_float/hud_capsule.png", 384, (24, 20, 24, 20), {"edges": True}),
    "hud_tray": ("paint_float/hud_tray.png", 640, (30, 30, 30, 30), {"edges": True}),
    "hud_file": ("paint_float/hud_file.png", 512, (18, 18, 18, 18), {"edges": True}),
    **{n: (f"paint_hud_glyphs/{n}.png", 128, None, {}) for n in ["hud_coin", "hud_glyph_pause", "hud_glyph_play", "hud_glyph_ff",
                                                                  "hud_glyph_fff", "hud_glyph_help", "hud_glyph_menu", "hud_hand"]},
    # DOCS: Head Office's paperwork: the desk blotter, letterhead,
    # manila folder, clipboard, speech bubble, sticky note, photo, tape, stamps, medals, stars, the
    # crest, the floor dial, the tutorial's arrow, the mascot's poses and the rival ID photos.
    "docs_blotter": ("paint_docs_frames/docs_blotter.png", 768, (52, 52, 52, 52), {}),
    "docs_letterhead": ("paint_docs_frames/docs_letterhead.png", 640, (14, 58, 14, 14), {}),
    "docs_folder": ("paint_docs_frames/docs_folder.png", 950, (222, 31, 20, 20), {}),
    "docs_clipboard": ("paint_docs_frames/docs_clipboard.png", 512, (30, 30, 30, 30), {}),
    "docs_clip": ("paint_docs_frames/docs_clip.png", 300, None, {}),
    "docs_bubble": ("paint_docs_frames/docs_bubble.png", 512, (62, 20, 22, 44), {}),
    "docs_bubble_r": ("paint_docs_frames/docs_bubble_r.png", 512, (22, 20, 62, 44), {}),
    "docs_sticky": ("paint_docs_frames/docs_sticky.png", 384, (24, 26, 26, 26), {}),
    "docs_tape": ("paint_docs_frames/docs_tape.png", 256, None, {}),
    "docs_results_victory": ("paint_docs_mascot/results_victory.png", 800, None, {}),
    "docs_results_defeat": ("paint_docs_mascot/results_defeat.png", 800, None, {}),
    "docs_photo": ("paint_docs_props/docs_photo.png", 512, None, {}),
    "docs_crest": ("paint_docs_props/docs_crest.png", 128, None, {}),
    "docs_floor_dial": ("paint_docs_props/docs_floor_dial.png", 420, None, {}),
    # (The dial's needle and hub cap, cut from its painting: 768 px wide like it, before its crop.)
    "docs_dial_needle": ("paint_docs_props/docs_dial_needle.png", "%", None, {"nocut": True, "scale": 420 / 700}),
    "docs_dial_hub": ("paint_docs_props/docs_dial_hub.png", "%", None, {"nocut": True, "scale": 420 / 700}),
    "docs_pointer": ("paint_docs_props/docs_pointer.png", 192, None, {}),
    "docs_trophy": ("paint_docs_props/docs_trophy.png", 192, None, {}),
    **{n: (f"paint_docs_props/{n}.png", 256, None, {}) for n in ["docs_medal_gold", "docs_medal_silver", "docs_medal_bronze",
                                                                 "docs_medal_none"]},
    **{n: (f"paint_docs_props/{n}.png", 128, None, {}) for n in ["docs_star_on", "docs_star_off"]},
    **{f"docs_grade_{g}": (f"paint_docs_stamps/docs_grade_{g}.png", 256, None, {}) for g in "abcdf"},
    **{f"docs_stamp_{w}": (f"paint_docs_stamps/docs_stamp_{w}.png", 512, None, {}) for w in ["confidential", "promoted",
                                                                                           "terminated", "victory", "defeat"]},
    # Small painted icons (the HUD's own; the ICONS pass repaints the rest)
    **{n: (f"paint_icons/{n}.png", 256, None, {}) for n in ["kpi_gold", "kpi_soul", "kpi_research", "kpi_craft", "kpi_clock",
                                                            "kpi_boss", "kpi_audit", "padlock", "new_badge", "wax_seal",
                                                            "paperclip", "pin"]},
    # MENUS: the front door, pause, settings binder, filing cabinet, loading
    "menu_plate": ("menu_plates/menu_plate.png", 1024, (38, 22, 38, 22), {"states": True}),
    "menu_plate_on": ("menu_plates/menu_plate_on.png", 1024, (38, 22, 38, 22), {"states": True}),
    "menu_small": ("menu_plates/menu_small.png", 512, (30, 20, 30, 20), {"states": True}),
    "menu_socket": ("menu_plates/menu_socket.png", 192, None, {}),
    "menu_bubble": ("menu_plates/menu_bubble.png", 768, (36, 34, 36, 34), {}),
    "menu_bubble_tail": ("menu_plates/menu_bubble_tail.png", 192, None, {}),
    "menu_rule": ("menu_plates/menu_rule.png", 512, None, {}),
    "menu_logo": ("menu_logo/menu_logo.png", 1536, None, {}),
    "menu_logo_small": ("menu_logo/menu_logo_small.png", 768, None, {}),
    "menu_binder": ("menu_binder/menu_binder.png", 1280, (100, 32, 32, 32), {"solid": True}),
    "menu_tab_off": ("menu_binder/menu_tab_off.png", 384, (8, 18, 24, 18), {"flop": True, "states": True}),
    "menu_tab_on": ("menu_binder/menu_tab_on.png", 384, (8, 18, 24, 18), {"flop": True}),
    "menu_label": ("menu_binder/menu_label.png", 512, (40, 16, 40, 16), {}),
    "menu_drawer": ("menu_binder/menu_drawer.png", 1024, (40, 40, 40, 40), {"solid": True}),
    "menu_folder": ("menu_binder/menu_folder.png", 512, (80, 30, 20, 20), {"states": True, "solid": True}),
    "menu_folder_on": ("menu_binder/menu_folder_on.png", 512, (80, 30, 20, 20), {"solid": True}),
    **{n: (f"menu_mascot/{n}.png", "x1536", None, {}) for n in ["mascot_present", "mascot_wave", "mascot_think", "mascot_point"]},
    "menu_lunch": ("menu_scenes/pause_lunch.png", "x1200", None, {}),
    "menu_lunch_sign": ("menu_scenes/pause_sign.png", 1024, None, {}),
    "menu_press": ("menu_scenes/loading_press.png", 900, None, {}),
    "menu_cabinet": ("menu_scenes/cabinet.png", "x900", None, {}),
    **{n: (f"menu_icons_a/{n}.png", "256x256", None, {}) for n in ["mi_continue", "mi_career", "mi_skirmish", "mi_challenges",
                                                            "mi_orientation", "mi_multiplayer", "mi_load", "mi_settings",
                                                            "mi_quit", "mi_save", "mi_handbook", "mi_coffee"]},
    **{n: (f"menu_icons_b/{n}.png", "256x256", None, {}) for n in ["mi_gameplay", "mi_video", "mi_audio", "mi_controls", "mi_access",
                                                            "mi_host", "mi_join", "mi_phone", "mi_shred", "mi_memo", "mi_back",
                                                            "mi_spinner"]},
}
# paint-float: the floating HUD's pieces get a soft drop shadow baked around them (<name>_float.png): the
# piece's own silhouette, blurred, offset down, under the piece, on a canvas FLOAT_PAD (UI units) bigger on
# every side; its slice margins grow by the same (UiTheme.paint_float() sets the matching expand margins).
FLOAT = ["plate", "panel_dark", "logo_plate", "card", "sign", "hud_map_bezel", "tooltip", "btn_secondary", "icon_btn", "menu_small",
         "hud_capsule", "hud_tray", "hud_file"]
FLOAT_PAD = 14
# Shadow: blur sigma and downward offset in UI units, opacity.
FLOAT_SHADOW = (6.0, 5.0, 0.55)

# Derived button states: ImageMagick -modulate (brightness, saturation, hue) and an alpha factor.
PAINT_STATES = {"hover": ("112,108,100", 1.0), "pressed": ("86,100,100", 1.0), "disabled": ("80,20,100", 0.7)}


def _clean_edges(path: pathlib.Path, m: tuple) -> None:
    """Rebuild the straight edge bands between the corners from their middle column / row, so
    stretching them is seamless. m = margins in px at 2x."""
    info = subprocess.run(["magick", "identify", "-format", "%w %h", str(path)], check=True, capture_output=True, text=True)
    w, h = (int(v) for v in info.stdout.split())
    l, t, r, b = m
    p = str(path)
    bands = []
    if w - l - r > 2:
        for y, bh in ((0, t), (h - b, b)):
            bands += ["(", p, "-crop", f"1x{bh}+{w // 2}+{y}", "+repage", "-scale", f"{w - l - r}x{bh}!", ")",
                      "-geometry", f"+{l}+{y}", "-compose", "copy", "-composite"]
    if h - t - b > 2:
        for x, bw in ((0, l), (w - r, r)):
            bands += ["(", p, "-crop", f"{bw}x1+{x}+{h // 2}", "+repage", "-scale", f"{bw}x{h - t - b}!", ")",
                      "-geometry", f"+{x}+{t}", "-compose", "copy", "-composite"]
    if bands:
        magick(p, *bands, p)


def _float(src: pathlib.Path, dst: pathlib.Path) -> None:
    """The piece over its own soft shadow, on a canvas 2 * FLOAT_PAD (UI units, so 4 * at 2x) bigger."""
    pad = FLOAT_PAD * 2
    sigma, dy, alpha = FLOAT_SHADOW
    magick(str(src), "-bordercolor", "none", "-border", str(pad),
           "(", "+clone", "-alpha", "extract", "-blur", f"0x{sigma * 2:g}", "-evaluate", "multiply", str(alpha),
           "-background", "black", "-alpha", "shape", "-roll", f"+0+{int(dy * 2)}", ")",
           "+swap", "-compose", "over", "-composite", str(dst))


def paint(only: list[str] | None = None) -> None:
    """The painted kit into game/assets/ui/paint/ and the slice table paint/slices.json."""
    import json
    out = OUT / "paint"
    out.mkdir(parents=True, exist_ok=True)
    table_path = ROOT / "art/work/ui_paint_slices.json"
    table_path.parent.mkdir(parents=True, exist_ok=True)
    table = json.loads(table_path.read_text()) if table_path.exists() else {}
    if not table:
        # MENUS: a fresh checkout has no art/work cache (gitignored): start from the committed table, so
        # building only some pieces keeps everyone else's rows.
        import re
        gd = (ROOT / "game/src/ui/ui_paint_slices.gd").read_text() if (ROOT / "game/src/ui/ui_paint_slices.gd").exists() else ""
        for k, w, h, m in re.findall(r'"(\w+)": \{"size": \[([\d.]+), ([\d.]+)\](?:, "margins": \[([\d, ]+)\])?\}', gd):
            table[k] = {"size": [float(w), float(h)]}
            if m:
                table[k]["margins"] = [int(v) for v in m.split(",")]
    for name, (src, width, margins, opts) in PAINT.items():
        if only and name not in only:
            continue
        f = SRC / src
        if not f.exists() and opts.get("fallback"):
            f = SRC / opts["fallback"]
        if not f.exists():
            print("missing", f)
            continue
        dst = out / f"{name}.png"
        if opts.get("fill"):
            FILL_HOLES[f.stem] = opts["fill"]
        # DOCS: "nocut" keeps the canvas (pieces laid over another piece at fixed offsets).
        src_args = [str(source(f))] if opts.get("nocut") else cut(source(f))
        if opts.get("scale"):
            width = f"{opts['scale'] * 100:.3f}%"
        magick(*src_args, "-resize", width if isinstance(width, str) else f"{width}x", *(["-flop"] if opts.get("flop") else []), str(dst))
        if opts.get("solid"):
            magick(str(dst), "-channel", "A", "-fx", "u>0.5?1:u", "+channel", str(dst))
        if opts.get("patch"):
            # Repaint the plain centre (l, t, r, b insets in px at 2x) in the paper colour just
            # inside its top edge: the generator sometimes smudges a blank middle.
            l, t, r, b, at = opts["patch"]
            info = subprocess.run(["magick", "identify", "-format", "%w %h", str(dst)], check=True, capture_output=True, text=True)
            w, h = (int(v) for v in info.stdout.split())
            col = subprocess.run(["magick", str(dst), "-format", f"%[pixel:p{{{w // 2},{at}}}]", "info:"], check=True,
                                 capture_output=True, text=True).stdout.strip()
            magick(str(dst), "-fill", col, "-draw", f"rectangle {l},{t} {w - r - 1},{h - b - 1}", str(dst))
        if margins and opts.get("edges"):
            _clean_edges(dst, tuple(int(v * 2) for v in margins))
        info = subprocess.run(["magick", "identify", "-format", "%w %h", str(dst)], check=True, capture_output=True, text=True)
        w, h = (int(v) for v in info.stdout.split())
        table[name] = {"size": [w / 2, h / 2]}
        if margins:
            table[name]["margins"] = list(margins)
        if opts.get("states"):
            for state, (mod, alpha) in {**PAINT_STATES, **opts.get("state_mods", {})}.items():
                magick(str(dst), "-modulate", mod, "-channel", "A", "-evaluate", "multiply", str(alpha), "+channel",
                       str(out / f"{name}_{state}.png"))
    for name in FLOAT:
        if (only and name not in only) or not (out / f"{name}.png").exists():
            continue
        _float(out / f"{name}.png", out / f"{name}_float.png")
        row = dict(table[name])
        row["size"] = [row["size"][0] + 2 * FLOAT_PAD, row["size"][1] + 2 * FLOAT_PAD]
        if "margins" in row:
            row["margins"] = [int(v) + FLOAT_PAD for v in row["margins"]]
        table[f"{name}_float"] = row
    # The selected tool tile: the tile with its glow frame laid over it.
    if (out / "tile.png").exists() and (out / "tile_glow.png").exists() and (not only or "tile" in only or "tile_glow" in only):
        # (A warmer sheet, and the glow frame laid on twice: it must read at a glance in the tray.)
        glow = ["(", str(out / "tile_glow.png"), "-resize", "%dx%d!" % tuple(int(v * 2) for v in table["tile"]["size"]), ")"]
        magick(str(out / "tile.png"), "-modulate", "103,118,98", *glow, "-compose", "over", "-composite",
               *glow, "-compose", "over", "-composite", str(out / "tile_on.png"))
        magick(str(out / "tile_on.png"), "-modulate", "108,105,100", str(out / "tile_on_hover.png"))
        table["tile_on"] = dict(table["tile"])
    table_path.write_text(json.dumps(table, indent=1, sort_keys=True) + "\n")
    # The same table as GDScript for UiTheme.paint() (no data file to export).
    rows = "\n".join(f'\t"{k}": {{"size": [{v["size"][0]:g}, {v["size"][1]:g}]' +
                     (f', "margins": [{", ".join(str(int(x)) for x in v["margins"])}]' if "margins" in v else "") + "},"
                     for k, v in sorted(table.items()))
    (ROOT / "game/src/ui/ui_paint_slices.gd").write_text(
        "class_name UiPaintSlices\nextends RefCounted\n## The painted kit's pieces: size and 9-slice margins (left, top, right, bottom) in UI\n"
        "## units. Written by art/tools/ui_assets.py paint; don't edit by hand (change PAINT there).\n\n"
        f"const TABLE := {{\n{rows}\n}}\n")


# --- ICONS: the painted icon set ("Executive Lacquer", the art notes) -------------------------
# Every icon the game loads, repainted in the kit's icon style (the art notes; inventory in
# the art notesicons_inventory.md). Sources: art/inbox/ui/icons_<job>/<name>.png (1024 px; ref_*.png are the
# style references handed to the job, not icons). Names in PAINTED_HELLOS go to hellos/ (512 px), the rest
# to icons/ (trimmed into 240 px, centred on a 256 px square). Runs after the older steps, so it wins.
PAINTED_JOBS = ["rooms", "spells", "traps", "status", "people", "events", "traits_a", "traits_b", "career", "mutators",
                "explore", "apps", "misc"]
PAINTED_HELLOS = ["app_career", "app_continue", "app_handbook", "app_load", "app_multiplayer", "app_orientation",
                  "app_quit", "app_save", "app_settings", "app_skirmish", "tab_access", "tab_audio", "tab_controls",
                  "tab_gameplay", "tab_video", "bell", "calendar", "document", "fax", "folder", "lock", "uptime",
                  "pentagram", "hellos_mark"]
# Icons that are the kit's own painted HUD icons (art/inbox/ui/paint_icons): one drawing, two names.
PAINTED_SAME = {"gold": "kpi_gold", "soul": "kpi_soul", "research": "kpi_research", "craft": "kpi_craft",
                "clock": "kpi_clock", "audit": "kpi_audit", "lock": "padlock"}
# Icons whose source needs its enclosed alpha holes filled (see FILL_HOLES): name -> colour.
PAINTED_FILL: dict[str, str] = {}
# Painted but held back until the rest of their family is painted too (one medal style per row).
PAINTED_HOLD = {"medal_gold": ["medal_silver", "medal_bronze", "medal_none"]}


def _painted_one(f: pathlib.Path, name: str) -> None:
    if name in PAINTED_FILL:
        FILL_HOLES[f.stem] = PAINTED_FILL[name]
    if name in PAINTED_HELLOS:
        (OUT / "hellos").mkdir(parents=True, exist_ok=True)
        magick(*cut(source(f)), "-resize", "512x512", str(OUT / "hellos" / f"{name}.png"))
    else:
        (OUT / "icons").mkdir(parents=True, exist_ok=True)
        magick(*cut(source(f)), "-resize", "240x240", "-gravity", "center", "-background", "none", "-extent", "256x256",
               str(OUT / "icons" / f"{name}.png"))


def painted_icons(only: list[str] | None = None) -> None:
    """The painted icon set into icons/ and hellos/ (only: job names or icon names)."""
    for job in PAINTED_JOBS:
        for f in sorted((SRC / f"icons_{job}").glob("*.png")):
            if f.stem.startswith("ref_") or (only and job not in only and f.stem not in only):
                continue
            if any(not (f.parent / f"{n}.png").exists() for n in PAINTED_HOLD.get(f.stem, [])):
                continue
            _painted_one(f, f.stem)
    for name, kpi in PAINTED_SAME.items():
        if not only or name in only or "kpi" in only:
            _painted_one(SRC / "paint_icons" / f"{kpi}.png", name)


# ICONS: creature portraits in a polished brass ring (the kit's `ring`) instead of the old white sticker
# rim: the round portraits as they were (art/inbox/ui/portraits_src/, from `portraits` and the staff
# passes), clipped inside their ink ring, the brass ring laid over.
def portrait_rims() -> None:
    n = 256
    ring = ROOT / "game/assets/ui/paint/ring.png"
    for f in sorted((SRC / "portraits_src").glob("*.png")):
        magick(str(f), "-resize", f"{n}x{n}",
               "(", "-size", f"{n}x{n}", "xc:black", "-fill", "white", "-draw", f"circle {n / 2},{n / 2} {n / 2},{n / 2 - 110}", ")",
               "-alpha", "off", "-compose", "copy_opacity", "-composite",
               "(", str(ring), "-resize", f"{n}x{n}", ")", "-compose", "over", "-composite",
               str(OUT / "portraits" / f.name))


# DOCS: the rival ID photos and the mascot's (the art notes: square photos with their own
# backdrop) into rivals/ for the briefing's clipped photo, and a crop of each into portraits_src/ for the brass-ringed
# portrait RivalCard shows; Head Office's intercom and the header icons (ui_paint_docs_icons.prompt) into tutorial/ and
# campaign/ (only: file names without .png).
DOCS_ART = {"rival_turtle": "rivals", "rival_rusher": "rivals", "rival_poacher": "rivals", "rival_schemer": "rivals",
            "portrait_manager": "rivals", "head_office": "tutorial", "orientation": "tutorial", "advisor": "tutorial",
            "objective": "tutorial", "marker_pin": "tutorial", "briefcase": "campaign", "lock_chain": "campaign"}


def docs_art(only: list[str] | None = None) -> None:
    for name, folder in DOCS_ART.items():
        job = "paint_docs_rivals" if folder == "rivals" or name == "head_office" else "paint_docs_icons"
        f = SRC / job / f"{name}.png"
        if (only and name not in only) or not f.exists():
            continue
        if folder == "rivals":
            magick(str(f), "-resize", "384x384", str(OUT / "rivals" / f"{name}.png"))
            if name.startswith("rival_"):  # the face fills the ring: the top 80% of the photo, centred
                magick(str(f), "-gravity", "north", "-crop", "80%x80%+0+0", "+repage", "-resize", "256x256",
                       str(SRC / "portraits_src" / f"{name}.png"))
        else:
            magick(*cut(f), "-resize", "240x240", "-gravity", "center", "-background", "none", "-extent", "256x256",
                   str(OUT / folder / f"{name}.png"))


STEPS = {"paint": paint, "docs_art": docs_art, "cursors": cursors, "icons": icons, "hellos_icons": lambda: icons(HELLOS_ICONS), "hellos": hellos, "frames": frames, "console": console, "singles": singles,
         "portraits": portraits, "painted_icons": painted_icons,
         "portrait_rims": portrait_rims}  # ICONS: painted_icons last (it wins)

if __name__ == "__main__":
    # Every step, or only the ones named: python3 art/tools/ui_assets.py icons hellos
    import sys
    if sys.argv[1:2] == ["paint"]:
        paint(sys.argv[2:] or None)  # python3 art/tools/ui_assets.py paint [card tile ...]: only those pieces
    elif sys.argv[1:2] == ["painted_icons"]:
        painted_icons(sys.argv[2:] or None)  # ICONS: painted_icons [rooms spell_heal ...]: only those jobs / icons
    elif sys.argv[1:2] == ["docs_art"]:
        docs_art(sys.argv[2:] or None)  # DOCS: docs_art [rival_turtle briefcase ...]
    else:
        for step in sys.argv[1:] or list(STEPS):
            STEPS[step]()
    print("UI assets written to", OUT)

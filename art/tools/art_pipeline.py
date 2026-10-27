#!/usr/bin/env python3
"""Art pipeline: AI-generated paper-doll parts sheets -> rigged puppet parts for the game.

  art_pipeline.py split NAME
      Finds the separate pieces in art/inbox/NAME/parts.png (transparent background),
      cuts each one out into art/work/NAME/cN.png and writes art/work/NAME/preview.png
      with numbered boxes, plus pieces.json.

  art_pipeline.py build NAME STYLE HEIGHT MAPPING [TWEAKS]
      MAPPING is a comma list like "0=head,1=body,2=arm_front,..." (append ~ to a part
      name to mirror that piece). Uses one uniform scale
      for all pieces (keeps the artist's proportions), finds joints from the fixed piece
      orientations, lays out the rig and writes game/assets/puppets/NAME/{part}.png and
      rig.json (read by PaperPuppet). STYLE is biped or quad. HEIGHT is the target height
      in rig units (the imp is 330). TWEAKS is optional JSON overriding layout factors,
      e.g. '{"arm_x": 0.44, "leg_x": 0.22}' for a wide creature.

  art_pipeline.py back NAME
      Splits art/inbox/NAME/back_parts.png (two pieces: head and torso seen from behind,
      left to right) and writes head_back.png / body_back.png (+ _sil) fitted to exactly the
      size of the front head/body textures, so the front pivots stay valid.

  art_pipeline.py faces NAME
      Same for art/inbox/NAME/faces.png (angry head, sleeping head) -> head_angry / head_sleep.

  art_pipeline.py prop NAME SRC
      Trims a prop image and copies it to game/assets/props/NAME.png.

  art_pipeline.py overlays
      Trims the creature overlay art (art/inbox/fx_badges, fx_icons: level badge, HP bar,
      faction tie, fight bubble, KO star and bird, NEW HIRE contract, HIRED stamp, rally ring,
      hit impact; fx_impact)
      and writes game-sized copies to game/assets/fx/overlay/ (sizes in OVERLAYS).

Needs ImageMagick 7 (`magick`). No Python packages beyond the standard library.
"""
import glob
import json
import math
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
INBOX = os.path.join(ROOT, "art", "inbox")
WORK = os.path.join(ROOT, "art", "work")
PUPPETS = os.path.join(ROOT, "game", "assets", "puppets")
PROPS = os.path.join(ROOT, "game", "assets", "props")
RASTER = 2  # textures are stored at 2x rig units
BLENDER_PY = (glob.glob(os.path.expanduser("~/.local/opt/blender-*/4.5/python/bin/python3.11")) or [""])[0]


def strip_border(src: str, core: str, sil: str) -> None:
    """Split a piece into core (paper border removed) and a white silhouette (paper_border.py)."""
    subprocess.run([BLENDER_PY, os.path.join(os.path.dirname(__file__), "paper_border.py"), src, core, sil],
                   check=True, capture_output=True)
MIN_AREA = 2500


def run(*args: str) -> str:
    return subprocess.run(["magick", *args], check=True, capture_output=True, text=True).stdout


def run_err(*args: str) -> str:
    p = subprocess.run(["magick", *args], check=True, capture_output=True, text=True)
    return p.stdout + p.stderr


def size_of(path: str) -> tuple[int, int]:
    w, h = run("identify", "-format", "%w %h", path).split()
    return int(w), int(h)


# --- split -----------------------------------------------------------------------

def split(name: str) -> None:
    src = os.path.join(INBOX, name, "parts.png")
    out = os.path.join(WORK, name)
    os.makedirs(out, exist_ok=True)
    mask = os.path.join(out, "_mask.png")
    run(src, "-alpha", "extract", "-threshold", "40%", mask)
    txt = run_err(mask, "-define", "connected-components:verbose=true",
                  "-define", f"connected-components:area-threshold={MIN_AREA}",
                  "-connected-components", "8", "null:")
    comps = []
    for line in txt.splitlines():
        m = re.match(r"\s*(\d+): (\d+)x(\d+)\+(\d+)\+(\d+) [\d.]+,[\d.]+ (\d+) (\S+)", line)
        if not m:
            continue
        cid, w, h, x, y, area, color = m.groups()
        if "255" not in color and "white" not in color:
            continue  # background component
        comps.append({"id": int(cid), "w": int(w), "h": int(h), "x": int(x), "y": int(y), "area": int(area)})
    comps.sort(key=lambda c: (c["y"] // 200, c["x"]))
    pieces = []
    draw = []
    for n, c in enumerate(comps):
        piece = os.path.join(out, f"c{n}.png")
        keep = os.path.join(out, "_keep.png")
        run(mask, "-define", f"connected-components:keep-ids={c['id']}",
            "-define", "connected-components:mean-color=true", "-connected-components", "8",
            "-morphology", "Dilate", "Disk:3", keep)
        pad = 8
        geo = f"{c['w'] + 2 * pad}x{c['h'] + 2 * pad}+{max(0, c['x'] - pad)}+{max(0, c['y'] - pad)}"
        run(src, "(", "+clone", "-alpha", "extract", keep, "-compose", "multiply", "-composite", ")",
            "-alpha", "off", "-compose", "CopyOpacity", "-composite", "-crop", geo, "+repage", "-trim", "+repage", piece)
        pw, ph = size_of(piece)
        pieces.append({"n": n, "file": piece, "w": pw, "h": ph, "x": c["x"], "y": c["y"]})
        draw += ["-stroke", "#00ffff", "-fill", "none", "-strokewidth", "4",
                 "-draw", f"rectangle {c['x']},{c['y']} {c['x'] + c['w']},{c['y'] + c['h']}",
                 "-stroke", "none", "-fill", "#00ffff", "-pointsize", "64",
                 "-draw", f"text {c['x'] + 6},{c['y'] + 60} '{n}'"]
    for f in ("_mask.png", "_keep.png"):
        p = os.path.join(out, f)
        if os.path.exists(p):
            os.remove(p)
    run(src, "-background", "#5a3a32", "-flatten", *draw, "-resize", "1400x1400>", os.path.join(out, "preview.png"))
    with open(os.path.join(out, "pieces.json"), "w") as fh:
        json.dump(pieces, fh, indent=1)
    print(f"{name}: {len(pieces)} pieces")
    for p in pieces:
        print(f"  c{p['n']}: {p['w']}x{p['h']}")


# --- alpha profile helpers ---------------------------------------------------------

def alpha_grid(path: str, w: int, h: int) -> list[list[int]]:
    raw = subprocess.run(["magick", path, "-alpha", "extract", "-depth", "8", "gray:-"],
                         check=True, capture_output=True).stdout
    return [list(raw[y * w:(y + 1) * w]) for y in range(h)]


def row_span(grid: list[list[int]], y: int) -> tuple[int, int] | None:
    row = grid[max(0, min(len(grid) - 1, y))]
    xs = [x for x, a in enumerate(row) if a > 100]
    return (xs[0], xs[-1]) if xs else None


def col_span(grid: list[list[int]], x: int) -> tuple[int, int] | None:
    ys = [y for y in range(len(grid)) if grid[y][max(0, min(len(grid[0]) - 1, x))] > 100]
    return (ys[0], ys[-1]) if ys else None


def pivot_for(kind: str, grid: list[list[int]], w: int, h: int) -> tuple[float, float]:
    """Joint position in texture pixels, from the fixed piece orientations."""
    if kind == "top":  # arms, legs: joint at the top, centred in the rounded end
        span = row_span(grid, int(h * 0.12)) or (0, w)
        width = span[1] - span[0]
        return ((span[0] + span[1]) / 2, min(h * 0.45, width * 0.5 + 2))
    if kind == "bottom":  # head: neck at the bottom
        span = row_span(grid, int(h * 0.93)) or (0, w)
        return ((span[0] + span[1]) / 2, h * 0.9)
    if kind == "hip":  # torso: hips near the bottom
        span = row_span(grid, int(h * 0.85)) or (0, w)
        return ((span[0] + span[1]) / 2, h * 0.84)
    if kind == "grip":  # tools: handle at the bottom
        span = row_span(grid, int(h * 0.88)) or (0, w)
        return ((span[0] + span[1]) / 2, h * 0.85)
    if kind == "right":  # tails, wings: attachment end at the right
        span = col_span(grid, int(w * 0.94)) or (0, h)
        return (w * 0.9, (span[0] + span[1]) / 2)
    if kind == "left":  # flat held objects (clipboards, ledgers): gripped by the left edge
        span = col_span(grid, int(w * 0.08)) or (0, h)
        return (w * 0.1, (span[0] + span[1]) / 2)
    if kind == "neck_left":  # quadruped head: neck at the lower left
        span = col_span(grid, int(w * 0.18)) or (0, h)
        return (w * 0.22, span[0] + (span[1] - span[0]) * 0.65)
    return (w / 2, h / 2)  # centre (quadruped body, sack)


PIVOTS = {
    "head": "bottom", "body": "hip", "arm_front": "top", "arm_back": "top", "leg_front": "top",
    "leg_back": "top", "tail": "right", "tool": "grip", "sign": "grip", "wings": "right", "sack": "center",
    "wing_far": "left",
    "q_head": "neck_left", "q_body": "center", "leg": "top", "hind_leg": "top",
}


# --- build -----------------------------------------------------------------------

def build(name: str, style: str, height: float, mapping: str, tweaks: dict | None = None) -> None:
    pieces = {p["n"]: p for p in json.load(open(os.path.join(WORK, name, "pieces.json")))}
    parts = {}
    mirror = set()
    for item in mapping.split(","):
        n, part = item.split("=")
        part = part.strip()
        if part.endswith("~"):  # "6=wings~": mirror the piece horizontally
            part = part[:-1]
            mirror.add(part)
        parts[part] = pieces[int(n)]
    # "6=wings,6=wing_far~": one wing piece doubles as the far wing of the pair, mirrored so it
    # spreads out to the right behind the far shoulder.
    measure = {k: (v["w"], v["h"]) for k, v in parts.items()}

    # One uniform scale for the creature, from its natural assembled height.
    if style == "biped":
        leg_h = measure["leg_front"][1]
        natural = leg_h * 0.88 + measure["body"][1] * 0.82 + measure["head"][1] * 0.92
    else:
        leg_h = measure["leg"][1]
        natural = leg_h * 0.85 + measure["body"][1] * 0.45 + measure["head"][1] * 0.75
    k = height / natural  # rig units per source pixel

    tweaks = tweaks or {}
    dest = os.path.join(PUPPETS, name)
    os.makedirs(dest, exist_ok=True)
    info = {}
    for part, p in parts.items():
        ps = k * (tweaks.get("tool_scale", 1.0) if part == "tool" else 1.0)
        if part == "wing_far":
            ps *= tweaks.get("far_wing_scale", 0.85)
        tw, th = max(1, round(p["w"] * ps * RASTER)), max(1, round(p["h"] * ps * RASTER))
        out = os.path.join(dest, f"{part}.png")
        run(p["file"], *(["-flop"] if part in mirror else []), "-filter", "Lanczos", "-resize", f"{tw}x{th}!", out)
        # The game draws one white silhouette behind the whole puppet (part_sil.png) and the
        # bare cores on top, so only the character's outside gets a paper border.
        strip_border(out, out, os.path.join(dest, f"{part}_sil.png"))
        grid = alpha_grid(out, tw, th)
        kind = PIVOTS.get(("q_" + part) if style == "quad" and part in ("head", "body") else part, "center")
        if part == "tool" and "tool_pivot" in tweaks:
            kind = tweaks["tool_pivot"]
        px, py = pivot_for(kind, grid, tw, th)
        if part == "tool" and tweaks.get("tool_rot"):
            # Held at an angle (degrees clockwise, e.g. a sword pointing forward): rotate the
            # texture and carry the pivot found on the upright piece along.
            deg = float(tweaks["tool_rot"])
            for f in (out, os.path.join(dest, f"{part}_sil.png")):
                run(f, "-background", "none", "-rotate", str(deg), "+repage", f)
            nw, nh = size_of(out)
            a = math.radians(deg)
            dx, dy = px - tw / 2, py - th / 2
            px = nw / 2 + dx * math.cos(a) - dy * math.sin(a)
            py = nh / 2 + dx * math.sin(a) + dy * math.cos(a)
            tw, th = nw, nh
        # Rig units: pivot inside the texture, and the texture size.
        info[part] = {"pivot": [px / RASTER, py / RASTER], "size": [tw / RASTER, th / RASTER], "grid": grid}

    layout = _layout_biped(info, tweaks) if style == "biped" else _layout_quad(info)
    rig = {"style": style, "height": height, "parts": layout}
    with open(os.path.join(dest, "rig.json"), "w") as fh:
        json.dump(rig, fh, indent=1)
    print(f"{name}: wrote {len(layout)} parts, scale {k:.3f} units/px")


class Sil:
    """Silhouette queries on a part's alpha grid, in rig units (texture is RASTER x)."""

    def __init__(self, part: dict):
        self.g = part["grid"]
        self.h = len(self.g)
        self.w = len(self.g[0])
        self.rows = []
        for y in range(self.h):
            xs = [x for x, a in enumerate(self.g[y]) if a > 100]
            self.rows.append((xs[0], xs[-1]) if xs else None)
        filled = [y for y, r in enumerate(self.rows) if r]
        self.top, self.bottom = filled[0], filled[-1]
        self.max_w = max(r[1] - r[0] for r in self.rows if r)

    def span(self, row_units: float) -> tuple[float, float]:
        y = max(self.top, min(self.bottom, int(row_units * RASTER)))
        r = self.rows[y] or (0, self.w - 1)
        return r[0] / RASTER, r[1] / RASTER

    def top_at(self, col_units: float) -> float:
        x = max(0, min(self.w - 1, int(col_units * RASTER)))
        for y in range(self.h):
            if self.g[y][x] > 100:
                return y / RASTER
        return self.h / RASTER

    def bottom_at(self, col_units: float) -> float:
        x = max(0, min(self.w - 1, int(col_units * RASTER)))
        for y in range(self.h - 1, -1, -1):
            if self.g[y][x] > 100:
                return y / RASTER
        return 0.0

    def mass_bottom(self, frac: float = 0.4) -> float:
        """Lowest row that is still at least frac of the widest row (ignores dangling bits)."""
        for y in range(self.bottom, self.top, -1):
            r = self.rows[y]
            if r and r[1] - r[0] >= self.max_w * frac:
                return y / RASTER
        return self.bottom / RASTER

    def neck_bottom(self) -> float:
        """First row (from the top) where the torso is at least 45% of its widest: below any neck stub."""
        for y in range(self.top, self.bottom):
            r = self.rows[y]
            if r and r[1] - r[0] >= self.max_w * 0.45:
                return y / RASTER
        return self.top / RASTER


def _layout_biped(info: dict, tw: dict) -> list:
    """Measure the torso silhouette and hang limbs on it, paper-doll style.

    Positions are pivot locations in puppet space (y up, feet at 0). Layer order (back to
    front): tail, wings, back arm, back leg, front leg, sack, TORSO, tool, front arm, HEAD.
    Legs and the back arm tuck behind the torso so their joint ends never show; the front arm
    sits in front of the torso but behind the head, so swings never cover the face. Front = near
    side = screen-left for the right-facing three-quarter art.
    """
    body = info["body"]
    bpx, bpy = body["pivot"]
    bs = Sil(body)
    leg = info["leg_front"]
    ls = Sil(leg)
    lpx, lpy = leg["pivot"]
    leg_len = ls.bottom / RASTER - lpy       # pivot to sole
    leg_cap = lpy - ls.top / RASTER          # pivot to top of the leg piece
    leg_w = ls.span(lpy + 4)[1] - ls.span(lpy + 4)[0]

    # Legs stand on the ground; the torso's lower edge overlaps the leg tops generously.
    leg_y = leg_len
    tuck = max(leg_cap * 1.8, leg_len * 0.14) * tw.get("tuck", 1.0)
    torso_bottom_world = leg_y + leg_cap - tuck
    bottom_row = bs.bottom / RASTER
    body_y = torso_bottom_world + (bottom_row - bpy)   # world y of the torso pivot

    def wx(col: float) -> float:   # torso column (units) -> world x
        return col - bpx

    def wy(row: float) -> float:   # torso row (units, from top) -> world y
        return body_y + bpy - row

    # Leg x: inside the torso's bottom span.
    hl, hr = bs.span(bottom_row - 6)
    mid = (hl + hr) / 2
    half = (hr - hl) / 2
    leg_off = min(half - leg_w * 0.35, half * tw.get("leg_spread", 0.5))
    leg_off = max(leg_off, leg_w * 0.25)

    # Shoulders: just below the neck stub, at the torso's outer edges.
    neck_row = bs.neck_bottom()
    torso_h = bottom_row - bs.top / RASTER
    sh_row = neck_row + torso_h * tw.get("shoulder", 0.1)
    sl, sr = bs.span(sh_row)
    arm = info["arm_front"]
    asil = Sil(arm)
    apx, apy = arm["pivot"]
    arm_cap = apy - asil.top / RASTER
    arm_w = asil.span(apy + 4)[1] - asil.span(apy + 4)[0]
    inset = arm_w * tw.get("arm_inset", 0.3)
    # The art is a three-quarter view facing RIGHT: the near shoulder (front arm, drawn over the
    # torso) is on the screen-LEFT edge, the far one (back arm, behind the torso) on the right.
    front_col = sl + inset
    back_col = sr - inset

    def shoulder_y(col: float) -> float:
        # Arm top sits just under the torso outline across the arm's width (no poking out).
        # Sample inside the torso's shoulder span; arms may hang partly outside it.
        cols = [min(sr - 2, max(sl + 2, col + d)) for d in (-arm_w * 0.3, 0.0, arm_w * 0.3)]
        top = max(min(bs.top_at(c), sh_row) for c in cols)
        return wy(top + 3) - arm_cap

    arm_len = asil.bottom / RASTER - apy

    # Head: its lower edge covers the neck stub / collar.
    head = info["head"]
    hs = Sil(head)
    hpx, hpy = head["pivot"]
    head_bottom_row = hs.mass_bottom(0.4)
    neck_world = wy(neck_row + torso_h * tw.get("chin", 0.04))
    head_y = neck_world + (head_bottom_row - hpy)
    nl, nr = bs.span(bs.top / RASTER + 2)
    head_x = wx((nl + nr) / 2) + tw.get("head_dx", 0.0)

    out = []

    def add(name, tex, pos, layer, parent="", back=False):
        if tex not in info:
            return
        out.append({"name": name, "tex": tex, "pivot": info[tex]["pivot"], "pos": [round(pos[0], 2), round(pos[1], 2)],
                    "layer": layer, "parent": parent, "back": back})

    tail_row = bottom_row - torso_h * 0.3
    tl, _ = bs.span(tail_row)
    add("tail", "tail", (wx(tl + 6), wy(tail_row)), 0, back=True)
    # Wing roots at the torso's back edge, so the wings spread out behind it.
    add("wings", "wings", (wx(sl + 8), wy(sh_row + torso_h * 0.02)), 0.2, back=True)
    # The far wing of a pair (wing_far) rises behind the far shoulder, behind everything else.
    add("wing_far", "wing_far", (wx(sr - 8), wy(sh_row + torso_h * 0.02) + tw.get("far_wing_dy", 0.0)), 0.1, back=True)
    add("arm_back", "arm_back", (wx(back_col), shoulder_y(back_col)), 1, back=True)
    # Same for the legs: the near (front) leg stands on the screen-left side.
    add("leg_back", "leg_back", (wx(mid + leg_off), leg_y), 1.5, back=True)
    add("leg_front", "leg_front", (wx(mid - leg_off), leg_y), 2)
    add("sack", "sack", (wx(sl), wy(sh_row + torso_h * 0.25)), 2.5)
    add("body", "body", (0, body_y), 3)
    add("tool", "tool", (0, -arm_len * 0.86), 4.2, parent="arm_front")
    add("sign", "sign", (0, -arm_len * 0.86), 5.4, parent="arm_front")  # held up in front of the head
    add("arm_front", "arm_front", (wx(front_col), shoulder_y(front_col)), 4.5)
    add("head", "head", (head_x, head_y), 5)
    return out


def _layout_quad(info: dict) -> list:
    leg = info["leg"]
    leg_len = leg["size"][1] - leg["pivot"][1]
    hip_y = leg_len * 0.95
    body = info["body"]
    bw, bh = body["size"]
    body_y = hip_y + bh * 0.08
    out = []

    def add(name, tex, pos, layer, back=False):
        if tex not in info:
            return
        out.append({"name": name, "tex": tex, "pivot": info[tex]["pivot"], "pos": [pos[0], pos[1]],
                    "layer": layer, "parent": "", "back": back})

    hind = "hind_leg" if "hind_leg" in info else "leg"
    # All legs tuck behind the body so their joint sockets stay hidden (paper-doll style).
    add("leg_ff", "leg", (bw * 0.3, hip_y + 4), 0, back=True)
    add("leg_hf", hind, (-bw * 0.18, hip_y + 4), 0.3, back=True)
    add("leg_fn", "leg", (bw * 0.2, hip_y), 0.6)
    add("leg_hn", hind, (-bw * 0.28, hip_y), 0.9)
    add("body", "body", (0, body_y), 2)
    # Head and tail sit on the body's end sockets, covering them.
    add("tail", "tail", (-bw * 0.42, body_y + bh * 0.04), 2.5)
    add("head", "head", (bw * 0.42, body_y + bh * 0.06), 4)
    return out


def fit_variants(name: str, sheet: str, targets: list) -> None:
    """Split art/inbox/NAME/SHEET into pieces (left to right) and fit each onto an existing
    part texture: targets is [(front_part, out_name), ...] in the same order. Variants get
    exactly the front texture's size, standing on its bottom edge, so front pivots stay valid."""
    src = os.path.join(INBOX, name, sheet)
    out = os.path.join(WORK, name + "_" + os.path.splitext(sheet)[0])
    os.makedirs(out, exist_ok=True)
    mask = os.path.join(out, "_mask.png")
    run(src, "-alpha", "extract", "-threshold", "40%", mask)
    txt = run_err(mask, "-define", "connected-components:verbose=true",
                  "-define", f"connected-components:area-threshold={MIN_AREA}",
                  "-connected-components", "8", "null:")
    comps = []
    for line in txt.splitlines():
        m = re.match(r"\s*(\d+): (\d+)x(\d+)\+(\d+)\+(\d+) [\d.]+,[\d.]+ (\d+) (\S+)", line)
        if m and ("255" in m.group(7) or "white" in m.group(7)):
            comps.append(tuple(int(v) for v in m.groups()[:6]))
    comps.sort(key=lambda c: c[3])
    if len(comps) != len(targets):
        raise SystemExit(f"{name}/{sheet}: expected {len(targets)} pieces, found {len(comps)}")
    dest = os.path.join(PUPPETS, name)
    for (cid, w, h, x, y, _), (front, out_name) in zip(comps, targets):
        piece = os.path.join(out, f"{out_name}.png")
        run(src, "-crop", f"{w + 16}x{h + 16}+{max(0, x - 8)}+{max(0, y - 8)}", "+repage", "-trim", "+repage", piece)
        fw, fh = size_of(os.path.join(dest, f"{front}.png"))
        target = os.path.join(dest, f"{out_name}.png")
        run(piece, "-filter", "Lanczos", "-resize", f"{fw}x{fh}", "-background", "none", "-gravity", "south",
            "-extent", f"{fw}x{fh}", target)
        strip_border(target, target, os.path.join(dest, f"{out_name}_sil.png"))
    os.remove(mask)
    print(f"{name}: {sheet} -> {', '.join(t[1] for t in targets)}")


def back(name: str) -> None:
    fit_variants(name, "back_parts.png", [("head", "head_back"), ("body", "body_back")])


def faces(name: str) -> None:
    fit_variants(name, "faces.png", [("head", "head_angry"), ("head", "head_sleep")])


def prop(name: str, src: str) -> None:
    os.makedirs(PROPS, exist_ok=True)
    out = os.path.join(PROPS, f"{name}.png")
    run(src, "-trim", "+repage", "-resize", "900x900>", out)
    print(f"prop {name}: {size_of(out)}")


# name -> (inbox job, longest side in px). Billboards are drawn at a fixed pixel_size in game.
OVERLAYS = {
    "badge": ("fx_badges", 128), "bar": ("fx_badges", 256), "tie": ("fx_badges", 96),
    "fight": ("fx_icons", 160), "star": ("fx_icons", 96), "bird": ("fx_icons", 112),
    "contract": ("fx_icons", 256), "stamp": ("fx_icons", 320), "ring": ("fx_icons", 512),
    "impact": ("fx_impact", 192),
}


def overlays() -> None:
    dest = os.path.join(ROOT, "game", "assets", "fx", "overlay")
    os.makedirs(dest, exist_ok=True)
    for name, (job, size) in OVERLAYS.items():
        src = os.path.join(INBOX, job, f"{name}.png")
        out = os.path.join(dest, f"{name}.png")
        # The ring stays square (it is centred on a tile); everything else is trimmed.
        trim = [] if name == "ring" else ["-trim", "+repage"]
        run(src, *trim, "-filter", "Lanczos", "-resize", f"{size}x{size}", out)
        print(f"overlay {name}: {size_of(out)}")


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "split":
        split(sys.argv[2])
    elif cmd == "build":
        build(sys.argv[2], sys.argv[3], float(sys.argv[4]), sys.argv[5],
              json.loads(sys.argv[6]) if len(sys.argv) > 6 else None)
    elif cmd == "back":
        back(sys.argv[2])
    elif cmd == "faces":
        faces(sys.argv[2])
    elif cmd == "overlays":
        overlays()
    elif cmd == "prop":
        prop(sys.argv[2], sys.argv[3])
    else:
        print(__doc__)

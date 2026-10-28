#!/usr/bin/env python3
"""DRAMA: install the trait and career icons as game/assets/ui/icons/<name>.png.

They are part of the painted icon set now (art/inbox/ui/icons_traits_a, icons_traits_b, icons_career), trimmed and squared to 256 px by
art/tools/ui_assets.py painted_icons. (The older stickers in art/inbox/ui/drama_traits, drama_career are
no longer installed.)

    python3 art/tools/drama_icons.py
"""
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import ui_assets  # noqa: E402


def main() -> None:
    ui_assets.painted_icons(["traits_a", "traits_b", "career"])


if __name__ == "__main__":
    main()

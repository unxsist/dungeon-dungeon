#!/usr/bin/env python3
"""Round portraits for the STAFF part's creatures (same badge as ui_assets.py portraits()).

  python3 art/tools/staff_portraits.py
"""
import ui_assets

# Head crops (x, y, size) in art/inbox/<creature>/sheet.png, and the badge colour behind them.
ui_assets.PORTRAITS = {
	"vampire": ((240, 30, 520), "#C76A7A"),
	"minotaur": ((230, 20, 560), "#E0A060"),
	"gremlin": ((230, 60, 600), "#6FD3C8"),
	"skeleton": ((110, 20, 760), "#B9B3D9"),
	"seraph": ((230, 140, 560), "#9FD3F2"),
	"archangel": ((400, 0, 440), "#9FD3F2"),
}

if __name__ == "__main__":
	ui_assets.portraits()

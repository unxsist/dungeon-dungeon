#!/usr/bin/env bash
# Make a texture tile seamlessly: blend a half-offset copy (whose edges wrap cleanly)
# over the original's borders, keeping the original's untouched centre.
#   make_seamless.sh in.png out.png [size]
set -euo pipefail
in="$1"
out="$2"
size="${3:-1024}"
tmp="$(mktemp -d)"
magick "$in" -alpha off -resize "${size}x${size}!" "$tmp/a.png"
magick "$tmp/a.png" -roll "+$((size / 2))+$((size / 2))" "$tmp/b.png"
# Mask: white near the borders (use the rolled copy), black in the middle (keep the original).
magick -size "${size}x${size}" radial-gradient:black-white -level 35%,80% "$tmp/radial.png"
magick -size "${size}x$((size / 2))" gradient:white-black "$tmp/top.png"
magick "$tmp/top.png" \( "$tmp/top.png" -flip \) -append -level 55%,100% "$tmp/v.png"
magick "$tmp/v.png" -rotate 90 "$tmp/h.png"
magick "$tmp/v.png" "$tmp/h.png" -compose lighten -composite "$tmp/radial.png" -compose lighten -composite -blur 0x12 "$tmp/mask.png"
magick "$tmp/a.png" "$tmp/b.png" "$tmp/mask.png" -compose over -composite "$out"
rm -rf "$tmp"
echo "seamless: $out"

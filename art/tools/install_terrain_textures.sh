#!/usr/bin/env bash
# Install the generated terrain textures into the game: colour-grade each source from
# art/inbox/, write it to game/assets/textures/terrain/, and derive its normal map.
#   art/tools/install_terrain_textures.sh [name ...]   (default: all)
# After running, `godot --headless --import` from game/ (the .import files enable mipmaps).
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
in="$root/art/inbox"
out="$root/game/assets/textures/terrain"
mkdir -p "$out"

# name | source | magick grading | normal height mode | normal strength | blur
specs=(
	"earth_face|terrain/earth_face/earth_face.png|-modulate 104,78,106|luma|3|1.5"
	"earth_top|terrain/earth_top/earth_top.png|-modulate 100,80,104|luma|3|1.5"
	"rock|textures/rock.png|-modulate 100,90,100|luma|4|2"
	"gold_vein|terrain/gold_vein/gold_vein.png|-modulate 100,85,104|gold|4|1.5"
	"dug_floor|terrain/dug_floor/dug_floor.png|-modulate 100,85,103|luma|2|1.5"
	"claimed_floor|terrain/claimed_floor/claimed_floor.png||luma|3|1.5"
	"brick|terrain/reinforced_brick/reinforced_brick.png|-modulate 100,85,100|sat|4|2"
	"lava|terrain/lava/lava.png||inv|3|2"
	"capstone|terrain/capstone/capstone.png||luma|3|1.5"
	"fog_parchment|terrain/fog_parchment/fog_parchment.png||luma|2|2"
	"gem_seam|terrain/gem_seam/gem_seam.png|-modulate 100,95,100|luma|4|1.5"
)

want=" $* "
for spec in "${specs[@]}"; do
	IFS='|' read -r name src grade hmode strength blur <<< "$spec"
	if [[ $# -gt 0 && "$want" != *" $name "* ]]; then
		continue
	fi
	# shellcheck disable=SC2086
	magick "$in/$src" -alpha off -resize 1024x1024! $grade "$out/$name.png"
	if [[ "$name" == claimed_floor ]]; then
		# The cyan emblem becomes a grey shade, with the emblem mask in alpha (so it
		# mipmaps cleanly); the shader recolours it with the owner's colour.
		magick "$out/$name.png" \
			\( +clone -fx "clamp((min(g,b)-r-0.1)*4)" -colorspace Gray -blur 0x0.6 \) \
			\( -clone 0 -fx "min(g,b)" -colorspace Gray \) \
			\( -clone 0 -clone 2 -clone 1 -compose over -composite \) \
			-delete 0,2 +swap -alpha off -compose CopyOpacity -composite "$out/$name.png"
	fi
	python3 "$root/art/tools/make_normal.py" "$out/$name.png" "$out/${name}_n.png" \
		--height "$hmode" --strength "$strength" --blur "$blur" &
done
wait
echo "installed into $out"

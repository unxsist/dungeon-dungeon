#!/usr/bin/env bash
# Rebuild every generated creature rig from art/inbox (splits first if needed).
# Piece numbers come from art/work/<name>/preview.png after `art_pipeline.py split <name>`.
set -euo pipefail
cd "$(dirname "$0")/.."
P="python3 tools/art_pipeline.py"
for n in imp goblin succubus troll hellhound angel paladin cherub; do
	[ -f work/$n/pieces.json ] || $P split $n
done
$P build imp biped 330 "0=head,1=body,2=arm_front,3=arm_back,4=leg_front,5=leg_back,6=tail,7=tool,8=sack"
$P build goblin biped 313 "0=head,1=body,2=arm_front,3=arm_back,5=leg_front,6=leg_back,4=tool" '{"tool_scale": 0.8, "tool_pivot": "left"}'
$P build troll biped 520 "0=head,1=body,2=arm_front,3=arm_back,6=leg_front,7=leg_back,4=tool,5=sign" '{"arm_inset": -0.15}'
$P build succubus biped 380 "0=head,1=body,3=arm_front,4=arm_back,6=leg_front,7=leg_back,2=wings~,5=tail,8=tool" '{"arm_inset": -0.25, "tool_scale": 0.6, "tool_pivot": "left"}'
$P build hellhound quad 300 "0=head,1=body,4=tail,2=leg,3=hind_leg"
# Heroes (chunk 4)
$P build angel biped 360 "0=head,1=body,2=arm_front,3=arm_back,4=leg_back,5=leg_front,6=wings,7=tool" '{"tool_scale":0.62,"tool_pivot":"center"}'
$P build paladin biped 490 "0=head,1=body,2=tool,3=arm_back,4=arm_front,5=leg_back,6=leg_front"
$P build cherub biped 250 "0=head,1=body,2=arm_front,3=arm_back,4=leg_back,5=leg_front,6=wings,7=tool" '{"tool_scale":0.8,"tool_pivot":"center"}'
# Back views (head_back/body_back), when back_parts.png exists.
for n in imp goblin succubus troll angel paladin cherub; do
	[ -f inbox/$n/back_parts.png ] && $P back $n || true
done
# Expression heads (head_angry/head_sleep), when faces.png exists.
for n in imp goblin succubus troll hellhound angel paladin cherub; do
	[ -f inbox/$n/faces.png ] && $P faces $n || true
done

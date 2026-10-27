#!/usr/bin/env bash
# QA: long headless AI-vs-AI matches with everything on (fog, events, audits, mirror hashes) over
# map sizes, keeper counts and seeds, several in parallel. Run from game/:
#   tests/qa_matrix.sh [minutes=35] [jobs=6] [out=/tmp/qa/matrix] [seeds_per_cell=2]
# Each run writes <out>/<name>.log; the summary greps the RESULT lines and every script error.
set -u
MIN=${1:-35}
JOBS=${2:-6}
OUT=${3:-/tmp/qa/matrix}
SEEDS=${4:-2}
mkdir -p "$OUT"
runs=()
seed=11
for size in small medium large; do
	for k in 2 3 4; do
		ai="hard,normal,easy,hard"
		# Alternate: audits at every keeper, or one idle keeper the audits go for.
		extra="--audit=all"
		[ $(( (seed + k) % 2 )) -eq 0 ] && extra="--idle=$((k - 1))"
		for s in $(seq $seed 100 $((seed + 100 * (SEEDS - 1)))); do
			runs+=("${size}_k${k}_s${s}|--size=$size --keepers=$k --seed=$s --ai=$ai --minutes=$MIN --mirror --quiet $extra")
		done
		seed=$((seed + 1))
	done
done
printf '%s\n' "${runs[@]}" | xargs -P "$JOBS" -I{} bash -c '
	name="${1%%|*}"; flags="${1#*|}"
	timeout 3600 godot --headless -s res://tests/ai_match.gd -- $flags > "'"$OUT"'/$name.log" 2>&1
	echo "$name exit $?" >> "'"$OUT"'/$name.log"
' _ {}
echo "=== results"
for f in "$OUT"/*.log; do
	n=$(basename "$f" .log)
	r=$(grep -h '^RESULT' "$f" | sed 's/^RESULT //')
	e=$(grep -c 'SCRIPT ERROR\|DESYNC\|STALL\|RUNAWAY' "$f")
	echo "$n errors=$e $r"
done
echo "=== distinct script errors"
grep -h -A1 'SCRIPT ERROR' "$OUT"/*.log | grep -v '^--$' | sort | uniq -c | sort -rn | head -40

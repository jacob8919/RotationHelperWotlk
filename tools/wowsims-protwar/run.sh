#!/usr/bin/env bash
# Generates the rotation variants and compares their threat (5,000 fights each).
#   ./run.sh [protwarcmp options]       one enemy: WoWSims' priority against the addon's
#   ./run.sh aoe [protwarcmp options]   2, 3 and 5 enemies: those two and the addon's one-enemy priority
#   ./run.sh try '<variants json>' [enemies] [protwarcmp options]   options of aplgen.py, on top of the addon's
# Gear sets: GEARS="p1 p4" ./run.sh (default: p1 p2 p3 p4). Fights: ITERS=2000 ./run.sh
# e.g. ./run.sh -hit 8000     ./run.sh try '{"hs30": {"hs_rage": 30}, "no_demo": {"demo": false}}'
set -euo pipefail
cd "$(dirname "$0")"
C=${WOWSIMS_CACHE:-$HOME/.cache/rotationhelper-wowsims}
W=$(cat "$C/protwarcmp.dir" 2>/dev/null) || { echo "Run ./setup.sh first"; exit 1; }
A=$C/apls-protwar
GEARS=${GEARS:-p1 p2 p3 p4}
ITERS=${ITERS:-5000}
# Fights from 2 to 5 minutes: a fixed length flatters whichever rotation happens to
# end on a fresh cooldown.
FIGHT="-dur 210 -var 90"

# compare <enemies> <variants json> [protwarcmp options]
compare() {
    local targets=$1 variants=$2 files
    shift 2
    rm -rf "$A" && mkdir -p "$A"
    python3 aplgen.py "$A" "$variants" "$targets"
    files=("$A/wowsims.apl.json" "$A/addon.apl.json")
    for f in "$A"/*.apl.json; do
        case "$(basename "$f")" in addon.apl.json | wowsims.apl.json) ;; *) files+=("$f") ;; esac
    done
    for gear in $GEARS; do
        echo "== $gear, $targets enemies $*"
        (cd "$W" && "$C/protwarcmp" -gear "$gear" -targets "$targets" -iters "$ITERS" $FIGHT "$@" "${files[@]}" 2>&1 | grep -v iterations)
    done
}

case "${1:-}" in
aoe)
    shift
    for n in 2 3 5; do
        # Packs hit softer than a raid boss.
        compare $n '{"one_enemy_priority": {"aoe_at": null, "cleave_at": null}}' -hit 8000 "$@"
    done ;;
try)
    variants=$2; shift 2
    targets=1
    if [[ "${1:-}" =~ ^[0-9]+$ ]]; then targets=$1; shift; fi
    compare "$targets" "$variants" "$@" ;;
*)
    compare 1 '{}' "$@" ;;
esac

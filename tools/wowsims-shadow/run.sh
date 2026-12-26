#!/usr/bin/env bash
# Generates the rotation variants and compares them (10,000 fights each).
#   ./run.sh [shadowcmp options]       one target: WoWSims' rotation, the addon before and after tuning
#   ./run.sh aoe [shadowcmp options]   3 to 8 targets: the addon before and after tuning
#   ./run.sh try '<variants json>' [targets] [shadowcmp options]   options of aplgen.py, on top of the addon's
# Gear sets: GEARS="p1 p4" ./run.sh (default: p1 p2 p3 p4). Fights: ITERS=2000 ./run.sh
# e.g. ./run.sh -lust=false -dur 300     ./run.sh try '{"dp_now": {"dp": 0}}'
set -euo pipefail
cd "$(dirname "$0")"
C=${WOWSIMS_CACHE:-$HOME/.cache/rotationhelper-wowsims}
W=$(cat "$C/shadowcmp.dir" 2>/dev/null) || { echo "Run ./setup.sh first"; exit 1; }
A=$C/apls-shadow
GEARS=${GEARS:-p1 p2 p3 p4}
ITERS=${ITERS:-10000}
# Fights from 2 to 5 minutes: a fixed length flatters whichever rotation happens to
# end on a fresh DoT.
FIGHT="-dur 210 -var 90"

# compare <targets> <variants json> <files in $A to compare...> -- [shadowcmp options]
compare() {
    local targets=$1 variants=$2 files=()
    shift 2
    while [ "$1" != -- ]; do files+=("$A/$1.apl.json"); shift; done
    shift
    rm -rf "$A" && mkdir -p "$A"
    python3 aplgen.py "$A" "$variants" "$targets"
    cp "$W/ui/shadow_priest/apls/default.apl.json" "$A/wowsims.apl.json"
    if [ ${#files[@]} -eq 0 ]; then   # the original, the addon's, then the variants
        files=("$A/addon_original.apl.json" "$A/addon.apl.json")
        for f in "$A"/*.apl.json; do
            case "$(basename "$f")" in addon.apl.json | addon_original.apl.json | wowsims.apl.json) ;; *) files+=("$f") ;; esac
        done
    fi
    for gear in $GEARS; do
        echo "== $gear, $targets target(s) $*"
        (cd "$W" && "$C/shadowcmp" -gear "$gear" -targets "$targets" -iters "$ITERS" $FIGHT "$@" "${files[@]}" 2>&1 | grep -v iterations)
    done
}

case "${1:-}" in
aoe)
    shift
    for n in 3 4 5 6 8; do
        # Packs die sooner than bosses.
        GEARS=${AOE_GEARS:-p2} compare $n '{}' addon_original addon -- -dur 45 -var 20 "$@"
    done ;;
try)
    variants=$2; shift 2
    targets=1
    if [[ "${1:-}" =~ ^[0-9]+$ ]]; then targets=$1; shift; fi
    compare "$targets" "$variants" -- "$@" ;;
*)
    compare 1 '{}' wowsims addon_original addon -- "$@" ;;
esac

#!/usr/bin/env bash
# Generates the rotation variants and compares them (10,000 fights each).
#   ./run.sh [balancecmp options]       one target: WoWSims' rotations, the addon before and after tuning
#   ./run.sh aoe [balancecmp options]   3 to 8 targets: the single-target rotation against Hurricane
#   ./run.sh try '<variants json>' [targets] [balancecmp options]   options of aplgen.py, on top of the addon's
# Gear sets: GEARS="p1 p4" ./run.sh (default: p1 p2 p3 p4). Fights: ITERS=2000 ./run.sh
# e.g. ./run.sh -glyphs focus,insectswarm,starfall     ./run.sh try '{"no_swarm": {"insect_swarm": null}}'
set -euo pipefail
cd "$(dirname "$0")"
C=${WOWSIMS_CACHE:-$HOME/.cache/rotationhelper-wowsims}
W=$(cat "$C/balancecmp.dir" 2>/dev/null) || { echo "Run ./setup.sh first"; exit 1; }
A=$C/apls-balance
GEARS=${GEARS:-p1 p2 p3 p4}
ITERS=${ITERS:-10000}
# Fights from 2 to 5 minutes: a fixed length flatters whichever rotation happens to
# end on a fresh DoT or Eclipse.
FIGHT="-dur 210 -var 90"

# The -glyphs option, if given: the addon's Moonfire rule looks at it.
glyphs_of() {
    while [ $# -gt 0 ]; do
        case "$1" in -glyphs) echo "$2"; return ;; -glyphs=*) echo "${1#-glyphs=}"; return ;; esac
        shift
    done
}

# compare <targets> <variants json> <rotations to compare...> -- [balancecmp options]
compare() {
    local targets=$1 variants=$2 names=() files
    shift 2
    while [ "$1" != -- ]; do names+=("$1"); shift; done
    shift
    for gear in $GEARS; do
        rm -rf "$A" && mkdir -p "$A"
        python3 aplgen.py "$A" "$variants" "$targets" "$gear" "$(glyphs_of "$@")"
        for f in p4_focus_glyph p4_starfire_glyph basic_p3; do cp "$W/ui/balance_druid/apls/$f.apl.json" "$A/wowsims_$f.apl.json"; done
        files=()
        for n in ${names[@]+"${names[@]}"}; do files+=("$A/$n.apl.json"); done
        if [ ${#files[@]} -eq 0 ]; then   # the original, the addon's, then the variants
            files=("$A/addon_original.apl.json" "$A/addon.apl.json")
            for f in "$A"/*.apl.json; do
                case "$(basename "$f")" in addon.apl.json | addon_original.apl.json | wowsims_*) ;; *) files+=("$f") ;; esac
            done
        fi
        echo "== $gear, $targets target(s) $*"
        (cd "$W" && "$C/balancecmp" -gear "$gear" -targets "$targets" -iters "$ITERS" $FIGHT "$@" "${files[@]}" 2>&1 | grep -v iterations)
    done
}

case "${1:-}" in
aoe)
    shift
    for n in 3 4 5 6 7 8; do
        # Packs die sooner than bosses.
        compare $n '{"single_target": {"aoe": null}, "hurricane": {"aoe": {"hurricane": 1}}}' single_target hurricane -- -dur 45 -var 20 "$@"
    done ;;
try)
    variants=$2; shift 2
    targets=1
    if [[ "${1:-}" =~ ^[0-9]+$ ]]; then targets=$1; shift; fi
    compare "$targets" "$variants" -- "$@" ;;
*)
    compare 1 '{}' wowsims_p4_focus_glyph wowsims_p4_starfire_glyph wowsims_basic_p3 addon_original addon -- "$@" ;;
esac

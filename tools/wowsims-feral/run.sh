#!/usr/bin/env bash
# Generates the rotation variants and compares them.
#   ./run.sh [feralcmp options]          cat: WoWSims vs the addon before/after tuning, 10,000 fights
#   ./run.sh pack [feralcmp options]     cat on 3 to 8 enemies
#   ./run.sh tf [feralcmp options]       Tiger's Fury rules (2026-10-17)
#   ./run.sh bear [feralcmp options]     bear tank, 1 and 3 targets, Whitemane threat
# e.g. ./run.sh -gear p3 -dur 90
set -euo pipefail
cd "$(dirname "$0")"
HERE=$PWD
C=${WOWSIMS_CACHE:-$HOME/.cache/rotationhelper-wowsims}
rm -rf "$C/apls" && mkdir -p "$C/apls"
if [ "${1:-}" = bear ]; then
    shift
    python3 aplgen.py --bear "$C/apls" '{
      "bear_tuned": {"mangle_wait": 1.0, "ff_wait": 1.5, "maul_rage": 25, "aoe_maul_rage": 40,
                     "aoe": ["swipe", "demo", "mangle", "ff", "lacerate"]}
    }'
    cp "$C/wowsims/ui/feral_tank_druid/apls/default.apl.json" "$C/apls/wowsims_tank.apl.json"
    cd "$C/wowsims"
    for n in 1 3; do
        echo "== $n target(s)"
        "$C/feralcmp" -spec tank -targets $n -iters 10000 "$@" "$C"/apls/wowsims_tank.apl.json \
            "$C"/apls/bear_original.apl.json "$C"/apls/bear_tuned.apl.json 2>&1 | grep -v iterations
    done
    exit 0
fi
if [ "${1:-}" = tf ]; then
    # Tiger's Fury: when to use it (2026-10-17). "tuned" is the rotation as shipped before.
    shift
    T='"bite_rip": 5, "bite_roar": 5, "rake_refresh": 0.1, "pool_shred": 70, "ff_energy": 87, "wait_ff": 0.5, "roar_clip": [3, 10]'
    python3 aplgen.py "$C/apls" "{
      \"tuned_tf30\": {$T},
      \"tf_never\": {$T, \"tf_energy\": null},
      \"tf20\": {$T, \"tf_energy\": 20},
      \"tf40\": {$T, \"tf_energy\": 40},
      \"tf40_cc30\": {$T, \"tf_energy\": 40, \"tf_cc\": 10},
      \"tf40_cc25\": {$T, \"tf_energy\": 40, \"tf_cc\": 15},
      \"tf30_cc15\": {$T, \"tf_energy\": 30, \"tf_cc\": 15},
      \"tf50\": {$T, \"tf_energy\": 50}
    }"
    cd "$C/wowsims"
    "$C/feralcmp" -iters 10000 "$@" "$C"/apls/tuned_tf30.apl.json "$C"/apls/tf_never.apl.json "$C"/apls/tf20.apl.json \
        "$C"/apls/tf40.apl.json "$C"/apls/tf40_cc30.apl.json "$C"/apls/tf40_cc25.apl.json "$C"/apls/tf30_cc15.apl.json \
        "$C"/apls/tf50.apl.json 2>&1 | grep -v iterations
    exit 0
fi

# The cat. On Whitemane's fork of WoWSims when setup.sh built it (WOWSIMS_DIR), else upstream.
BIN=$C/feralcmp
W=$C/wowsims
if [ -x "$C/feralcmp-wm" ]; then
    BIN=$C/feralcmp-wm
    W=$(cat "$C/feralcmp-wm.dir")
fi
MODE=cat
if [ "${1:-}" = pack ]; then
    MODE=pack
    shift
fi
# 1_addon_2026_10: the rotation after the first tuning (docs/WHITEMANE.md, sections 7 and 10).
# 2_addon_now: what APLs/Druid_Feral.lua does today.
# 3_addon_now_embersoul: the same with Embersoul equipped (the fork's p2, p2_4set and p3 gear
# sets); a WoWSims rotation can't check the weapon, so it's a variant of its own.
OLD='"bite_rip": 5, "bite_roar": 5, "rake_refresh": 0.1, "pool_shred": 70, "ff_energy": 87, "wait_ff": 0.5,
     "roar_clip": [3, 10], "tf_energy": 40, "tf_berserk_block": true'
NOW="$OLD, \"cc_shred_any\": true, \"aoe_builder\": \"rake\", \"aoe_rake\": true, \"aoe_rake_max\": 4,
     \"aoe_roar\": 1, \"aoe_build_at\": 1, \"aoe_ff_energy\": 87, \"aoe_wait_ff\": 0.9"
python3 aplgen.py "$C/apls" "{
  \"1_addon_2026_10\": {$OLD},
  \"2_addon_now\": {$NOW},
  \"3_addon_now_embersoul\": {$NOW, \"ff_berserk_energy\": 15}
}"
rm "$C/apls/addon_original.apl.json"
if [ $MODE = pack ]; then
    # The 3+ enemies list: total DPS on 3 to 8 enemies (all of them bosses, for the whole fight).
    rm "$C/apls/3_addon_now_embersoul.apl.json"
    cd "$W"
    for n in 3 4 5 6 8; do
        echo "== $n enemies"
        "$BIN" -iters 2000 -dur 210 -var 90 -targets $n "$@" "$C"/apls/*.apl.json 2>&1 | grep -v iterations
    done
    exit 0
fi
# WoWSims' own rotation, without its pre-pull Clearcasting and Berserk: a fair comparison.
python3 -c '
import json, sys
c, w = sys.argv[1:]
d = json.load(open(w + "/ui/feral_druid/apls/default.apl.json"))
d["prepullActions"] = []
json.dump(d, open(c + "/apls/0_wowsims.apl.json", "w"))
' "$C" "$W"
cd "$W"
"$BIN" -iters 10000 -dur 210 -var 90 "$@" "$C"/apls/*.apl.json 2>&1 | grep -v iterations

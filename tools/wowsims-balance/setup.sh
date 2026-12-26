#!/usr/bin/env bash
# Builds the Balance Druid rotation comparison tool on WoWSims WotLK (Linux/WSL).
# Uses the Go toolchain and the WoWSims checkout that ../wowsims-feral/setup.sh puts in
# ~/.cache/rotationhelper-wowsims (run that one first), or another checkout given as
# WOWSIMS_DIR (Whitemane's fork of WoWSims).
# Nothing is written into the checkout: the tool's files are overlaid at build time,
# and so is a one-line fix for WoWSims crashing when a Moonkin casts Hurricane (its
# Omen of Clarity code asks the tick for a DoT it doesn't have).
set -euo pipefail
cd "$(dirname "$0")"
HERE=$PWD
C=${WOWSIMS_CACHE:-$HOME/.cache/rotationhelper-wowsims}
W=${WOWSIMS_DIR:-$C/wowsims}
if [ ! -x "$C/go/bin/go" ] || [ ! -d "$W/sim/druid/balance" ]; then
    echo "Run ../wowsims-feral/setup.sh first (it fetches Go and WoWSims), or point WOWSIMS_DIR at a WoWSims checkout."
    exit 1
fi
W=$(cd "$W" && pwd)
export PATH=$C/go/bin:$C/gopath/bin:$PATH GOPATH=$C/gopath GOCACHE=$C/gocache
sed 's/curCastTickSpeed := spell.CurDot().TickPeriod()/curCastTickSpeed := druid.Hurricane.AOEDot().TickPeriod()/' \
    "$W/sim/druid/talents.go" > "$C/balance-talents.go"
python3 - "$W" "$HERE" "$C" <<'PY'
import json, sys
checkout, here, cache = sys.argv[1:]
json.dump({"Replace": {f"{checkout}/cmd/balancecmp/main.go": f"{here}/main.go",
                       f"{checkout}/sim/druid/talents.go": f"{cache}/balance-talents.go"}},
          open(f"{cache}/balance-overlay.json", "w"))
PY
cd "$W"
go build -overlay "$C/balance-overlay.json" -tags with_db -o "$C/balancecmp" ./cmd/balancecmp
echo "$W" > "$C/balancecmp.dir"
echo "Built $C/balancecmp on $W"

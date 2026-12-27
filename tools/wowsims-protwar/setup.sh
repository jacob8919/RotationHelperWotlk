#!/usr/bin/env bash
# Builds the Protection Warrior rotation comparison tool on WoWSims WotLK (Linux/WSL).
# Uses the Go toolchain and the WoWSims checkout that ../wowsims-feral/setup.sh puts in
# ~/.cache/rotationhelper-wowsims (run that one first), or another checkout given as
# WOWSIMS_DIR: Whitemane's fork of WoWSims, which is the one to use here (Whitemane
# reworked the Protection tree; upstream WoWSims doesn't know its talents).
# Nothing is written into the checkout: the tool's file is overlaid at build time.
set -euo pipefail
cd "$(dirname "$0")"
HERE=$PWD
C=${WOWSIMS_CACHE:-$HOME/.cache/rotationhelper-wowsims}
W=${WOWSIMS_DIR:-$C/wowsims}
if [ ! -x "$C/go/bin/go" ] || [ ! -d "$W/sim/warrior/protection" ]; then
    echo "Run ../wowsims-feral/setup.sh first (it fetches Go and WoWSims), or point WOWSIMS_DIR at a WoWSims checkout."
    exit 1
fi
W=$(cd "$W" && pwd)
export PATH=$C/go/bin:$C/gopath/bin:$PATH GOPATH=$C/gopath GOCACHE=$C/gocache
python3 - "$W" "$HERE" "$C" <<'PY'
import json, sys
checkout, here, cache = sys.argv[1:]
json.dump({"Replace": {f"{checkout}/cmd/protwarcmp/main.go": f"{here}/main.go"}},
          open(f"{cache}/protwar-overlay.json", "w"))
PY
cd "$W"
go build -overlay "$C/protwar-overlay.json" -tags with_db -o "$C/protwarcmp" ./cmd/protwarcmp
echo "$W" > "$C/protwarcmp.dir"
echo "Built $C/protwarcmp on $W"

#!/usr/bin/env bash
# Builds the Shadow Priest rotation comparison tool on WoWSims WotLK (Linux/WSL).
# Uses the Go toolchain and the WoWSims checkout that ../wowsims-feral/setup.sh puts in
# ~/.cache/rotationhelper-wowsims (run that one first), or another checkout given as
# WOWSIMS_DIR: Whitemane's fork of WoWSims, for its Glyph of Quick Pain.
# Nothing is written into the checkout: the tool's files are overlaid at build time.
set -euo pipefail
cd "$(dirname "$0")"
HERE=$PWD
C=${WOWSIMS_CACHE:-$HOME/.cache/rotationhelper-wowsims}
W=${WOWSIMS_DIR:-$C/wowsims}
if [ ! -x "$C/go/bin/go" ] || [ ! -d "$W/sim/priest" ]; then
    echo "Run ../wowsims-feral/setup.sh first (it fetches Go and WoWSims), or point WOWSIMS_DIR at a WoWSims checkout."
    exit 1
fi
W=$(cd "$W" && pwd)
export PATH=$C/go/bin:$C/gopath/bin:$PATH GOPATH=$C/gopath GOCACHE=$C/gocache
TAGS=with_db
if grep -q GlyphOfQuickPain "$W/proto/priest.proto"; then TAGS=with_db,whitemane; fi
python3 - "$W" "$HERE" "$C/shadow-overlay.json" <<'PY'
import json, sys
checkout, here, out = sys.argv[1:]
files = ["main.go", "quickpain_whitemane.go", "quickpain_stock.go"]
json.dump({"Replace": {f"{checkout}/cmd/shadowcmp/{f}": f"{here}/{f}" for f in files}}, open(out, "w"))
PY
cd "$W"
go build -overlay "$C/shadow-overlay.json" -tags "$TAGS" -o "$C/shadowcmp" ./cmd/shadowcmp
echo "$W" > "$C/shadowcmp.dir"
echo "Built $C/shadowcmp on $W ($TAGS)"

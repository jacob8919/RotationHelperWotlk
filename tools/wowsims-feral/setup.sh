#!/usr/bin/env bash
# Builds the feral rotation comparison tool on WoWSims WotLK (Linux/WSL).
# Downloads Go, protoc and WoWSims into ~/.cache/rotationhelper-wowsims (or $WOWSIMS_CACHE);
# nothing is installed system-wide. Run once, then ./run.sh.
#   WOWSIMS_DIR=/path/to/checkout ./setup.sh   also builds the tool on another WoWSims
#   checkout (Whitemane's fork), without writing anything into it.
set -euo pipefail
cd "$(dirname "$0")"
HERE=$PWD
C=${WOWSIMS_CACHE:-$HOME/.cache/rotationhelper-wowsims}
if [ -n "${WOWSIMS_DIR:-}" ]; then
    # Another checkout, e.g. Whitemane's fork of WoWSims (its Ferocious Bite, Embersoul and
    # upgraded items): built as feralcmp-wm, which run.sh prefers for the cat. Nothing is
    # written into the checkout: the tool's file is overlaid at build time. Needs the Go
    # toolchain from a plain ./setup.sh run first.
    if [ ! -x "$C/go/bin/go" ] || [ ! -d "$WOWSIMS_DIR/sim/druid/feral" ]; then
        echo "Run ./setup.sh without WOWSIMS_DIR first (it fetches Go), and point WOWSIMS_DIR at a WoWSims checkout."
        exit 1
    fi
    W=$(cd "$WOWSIMS_DIR" && pwd)
    export PATH=$C/go/bin:$C/gopath/bin:$PATH GOPATH=$C/gopath GOCACHE=$C/gocache
    printf '{"Replace": {"%s/cmd/feralcmp/main.go": "%s/main.go"}}' "$W" "$HERE" > "$C/feral-overlay.json"
    cd "$W"
    go build -overlay "$C/feral-overlay.json" -tags with_db -o "$C/feralcmp-wm" ./cmd/feralcmp
    echo "$W" > "$C/feralcmp-wm.dir"
    echo "Built $C/feralcmp-wm on $W"
    exit 0
fi
WOWSIMS_COMMIT=563e4a08cb15729f1fdcbcf68e6d68224553bfef # 2025-12-22
mkdir -p "$C"
cd "$C"
if [ ! -x go/bin/go ]; then
    curl -sSfL https://go.dev/dl/go1.23.4.linux-amd64.tar.gz | tar -xz
fi
if [ ! -x protoc/bin/protoc ]; then
    curl -sSfL -o protoc.zip https://github.com/protocolbuffers/protobuf/releases/download/v25.3/protoc-25.3-linux-x86_64.zip
    python3 -c "import zipfile; zipfile.ZipFile('protoc.zip').extractall('protoc')"
    chmod +x protoc/bin/protoc
    rm protoc.zip
fi
export PATH=$C/go/bin:$C/gopath/bin:$C/protoc/bin:$PATH GOPATH=$C/gopath GOCACHE=$C/gocache
[ -x gopath/bin/protoc-gen-go ] || go install google.golang.org/protobuf/cmd/protoc-gen-go@v1.36.6
if [ ! -d wowsims ]; then
    git clone -q https://github.com/wowsims/wotlk wowsims
fi
cd wowsims
git checkout -q -f "$WOWSIMS_COMMIT"
rm -f sim/druid/whitemane.go
# Whitemane Frostmourne's bear threat changes, behind feralcmp's -whitemane flag.
git apply "$HERE/whitemane-threat.patch"
protoc -I=./proto --go_out=./sim/core ./proto/*.proto
mkdir -p cmd/feralcmp
cp "$HERE/main.go" "$HERE/threat_upstream.go" cmd/feralcmp/
go build -tags with_db -o "$C/feralcmp" ./cmd/feralcmp
echo "Built $C/feralcmp"

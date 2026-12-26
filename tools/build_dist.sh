#!/bin/sh
# Rebuilds the obfuscated release from src/: root main.lua and dist/modules/*.lua.
# Needs Lua 5.1 and a Prometheus checkout:
#   PROMETHEUS_DIR=/path/to/Prometheus tools/build_dist.sh
set -e
: "${PROMETHEUS_DIR:?set PROMETHEUS_DIR to a Prometheus checkout}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

obfuscate() {
	(cd "$PROMETHEUS_DIR" && lua5.1 cli.lua --preset Medium --LuaU --nocolors --out "$2" "$1")
}

mkdir -p "$ROOT/dist/modules"
obfuscate "$ROOT/src/main.lua" "$ROOT/main.lua"
for f in "$ROOT"/src/modules/*.lua; do
	obfuscate "$f" "$ROOT/dist/modules/$(basename "$f")"
done

#!/bin/sh
# Rebuilds the obfuscated release from src/: root main.lua and dist/modules/*.lua.
# Needs Lua 5.1 and a Prometheus checkout:
#   PROMETHEUS_DIR=/path/to/Prometheus tools/build_dist.sh
set -e
: "${PROMETHEUS_DIR:?set PROMETHEUS_DIR to a Prometheus checkout}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

obfuscate() {
	cfg="$ROOT/tools/prometheus.lua"
	case "$(basename "$1")" in
		reanim_keyframes.lua) cfg="$ROOT/tools/prometheus_nocff.lua" ;;
	esac
	(cd "$PROMETHEUS_DIR" && lua5.1 cli.lua --config "$cfg" --LuaU --nocolors --out "$2" "$1")
}

mkdir -p "$ROOT/dist/modules"
obfuscate "$ROOT/src/main.lua" "$ROOT/main.lua"
for f in "$ROOT"/src/modules/*.lua; do
	obfuscate "$f" "$ROOT/dist/modules/$(basename "$f")"
done

# CHILLZ ADMIN

A modular Roblox admin GUI written in Lua. `main.lua` is the entry point: it builds a shared context table (`ctx`), then downloads and runs each module over HTTP.

## Usage

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/aphesari1-spec/CHILLZ-ADMIN/refs/heads/main/main.lua"))()
```

Call `getgenv().ModularAppDestroy()` to disconnect all connections and run every registered cleanup.

## Structure

| File | Purpose |
| --- | --- |
| `src/main.lua` | Entry point source. Creates `ctx` (services, colors, config, connection/cleanup tracking), loads modules, exposes `ModularAppDestroy`. |
| `src/modules/ui.lua` | Core GUI containers, styling helpers, notifications. |
| `src/modules/config_theme.lua` | Saved settings (`ChillzAdmin/config.json`) and theme presets. |
| `src/modules/features.lua` | Movement/world state (fly, noclip, infinite jump, click TP), player and server helpers. |
| `src/modules/pages.lua` | Wires UI buttons and commands to the feature modules. |
| `src/modules/vcb.lua` | Mic HUD, mute toggle and cleanup. |
| `src/modules/reanim.lua` | Limb state, joint sync, playback/recording hooks. |

Edit files in `src/`. The root `main.lua` and `dist/modules/*.lua` are generated from them and should not be edited by hand.

## Module contract

Each module receives the shared context as its argument:

```lua
local ctx = ...
```

Useful `ctx` members: `ctx.services`, `ctx.LP`, `ctx.cfg`, `ctx.C` (colors), `ctx.ui`, `ctx.bind(signal, fn)` (tracked connection), `ctx.onCleanup(fn)`, and `ctx.notify(title, message, duration)`.

## Development

While iterating, set `CACHE_BUSTER` in `src/main.lua` (e.g. `"?v=2"`) and rebuild, so GitHub's raw CDN doesn't serve stale modules.

## Test place

`test/` holds a safe, offline test experience for Roblox Studio (e.g. through Vinegar on Linux). It bundles the modules locally, so nothing is downloaded and nothing touches a live game.

```bash
python3 test/build_place.py            # writes test/CHILLZ-Test.rbxlx
python3 test/build_place.py --autotest # same, but runs the automated checks on Play
```

Open `test/CHILLZ-Test.rbxlx` in Studio and press Play (F5). The **Test Lab** bar (bottom left) previews phone sizes (portrait and landscape presets or a custom width and height). The place also has three test bots for the Players page, plus a wall, steps, a tower and a far platform for testing noclip, fly and click teleport.

With `--autotest`, pass/fail lines prefixed `[CHILLZ-TEST]` appear in the Studio output. They check every page at every preset, the UI scale and panel size settings, the Click TP tool, and the View/Stop button.

## Obfuscated build

The release is built from `src/` by Prometheus (Medium preset, Luau target): the root `main.lua` and every `dist/modules/*.lua`. Rebuild after any change to `src/`:

```bash
PROMETHEUS_DIR=/path/to/Prometheus tools/build_dist.sh   # needs Lua 5.1
```

Loader for the obfuscated build:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/aphesari1-spec/CHILLZ-ADMIN/refs/heads/claude/dreamy-meitner-gsnrai/main.lua"))()
```

Based on Prometheus by Elias Oelschner, https://github.com/prometheus-lua/Prometheus

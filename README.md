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
| `main.lua` | Entry point. Creates `ctx` (services, colors, config, connection/cleanup tracking), loads modules, exposes `ModularAppDestroy`. |
| `modules/ui.lua` | Core GUI containers, styling helpers, notifications. |
| `modules/config_theme.lua` | Saved settings (`ChillzAdmin/config.json`) and theme presets. |
| `modules/features.lua` | Movement/world state (fly, noclip, infinite jump, click TP), player and server helpers. |
| `modules/pages.lua` | Wires UI buttons and commands to the feature modules. |
| `modules/vcb.lua` | Mic HUD, mute toggle and cleanup. |
| `modules/reanim.lua` | Limb state, joint sync, playback/recording hooks. |

## Module contract

Each module receives the shared context as its argument:

```lua
local ctx = ...
```

Useful `ctx` members: `ctx.services`, `ctx.LP`, `ctx.cfg`, `ctx.C` (colors), `ctx.ui`, `ctx.bind(signal, fn)` (tracked connection), `ctx.onCleanup(fn)`, and `ctx.notify(title, message, duration)`.

## Development

While iterating, set `CACHE_BUSTER` in `main.lua` (e.g. `"?v=2"`) so GitHub's raw CDN doesn't serve stale modules.

## Test place

`test/` holds a safe, offline test experience for Roblox Studio (e.g. through Vinegar on Linux). It bundles the modules locally, so nothing is downloaded and nothing touches a live game.

```bash
python3 test/build_place.py            # writes test/CHILLZ-Test.rbxlx
python3 test/build_place.py --autotest # same, but runs the automated checks on Play
```

Open `test/CHILLZ-Test.rbxlx` in Studio and press Play (F5). The **Test Lab** bar (bottom left) previews phone sizes (portrait and landscape presets or a custom width and height). The place also has three test bots for the Players page, plus a wall, steps, a tower and a far platform for testing noclip, fly and click teleport.

With `--autotest`, pass/fail lines prefixed `[CHILLZ-TEST]` appear in the Studio output. They check every page at every preset, the UI scale and panel size settings, the Click TP tool, and the View/Stop button.

## Obfuscated build

`dist/main.obf.lua` is `main.lua` run through Prometheus (Medium preset, Luau target). Edit `main.lua`, not the dist file.

Based on Prometheus by Elias Oelschner, https://github.com/prometheus-lua/Prometheus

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

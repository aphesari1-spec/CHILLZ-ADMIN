-- Example pattern for main.lua
local BASE_URL = "https://raw.githubusercontent.com/aphesari1-spec/CHILLZ-ADMIN/refs/heads/main/CHILLZ%20ADMIN"

local function loadMod(relPath, ctx)
	local src = game:HttpGet(BASE_URL .. relPath)
	local chunk = assert(loadstring(src, "@" .. relPath))
	return chunk(ctx)
end

local ctx = {
	conns = {},
	cfg = {},
	ui = {},
	S = {},
	F = {},
}

loadMod("modules/config_theme.lua", ctx)
loadMod("modules/ui.lua", ctx)
loadMod("modules/features.lua", ctx)
loadMod("modules/vcb.lua", ctx)
loadMod("modules/reanim.lua", ctx)
loadMod("modules/pages.lua", ctx)

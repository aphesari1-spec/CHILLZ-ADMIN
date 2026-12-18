-- Pages module: wires UI buttons/commands to the loaded feature modules.
local ctx = ...
assert(type(ctx) == "table", "modules/pages.lua expected context table")

local UI = ctx.ui
local root = UI.rootFrame

local function buildCommands()
	UI.label(root, "Quick Actions", 15, ctx.C.text, true)

	UI.button(root, "Server Hop", function()
		if ctx.features then
			ctx.features.hop()
		end
	end)

	UI.button(root, "Toggle Noclip", function()
		if ctx.S then
			ctx.S.noclip = not ctx.S.noclip
			ctx.notify("Noclip", ctx.S.noclip and "Enabled" or "Disabled", 2)
		end
	end)

	UI.button(root, "Toggle Mic Mute", function()
		if ctx.vcb then
			ctx.vcb.toggleMute()
		end
	end)

	UI.button(root, "Save Config", function()
		if ctx.config then
			local ok = ctx.config.save()
			ctx.notify("Config", ok and "Saved." or "writefile unavailable.", 2)
		end
	end)
end

local Pages = {
	buildCommands = buildCommands,
}

buildCommands()
ctx.pages = Pages
return Pages
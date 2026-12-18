-- VCB module: isolates mic HUD, mute toggle, and cleanup logic.
local ctx = ...
assert(type(ctx) == "table", "modules/vcb.lua expected context table")

local LP = ctx.LP

local state = {
	muted = false,
	hud = nil,
}

local function vcbCleanupGuis()
	if state.hud and state.hud.Parent then
		state.hud:Destroy()
		state.hud = nil
	end
end

local function vcbEnsureMicHud()
	if state.hud and state.hud.Parent then
		return state.hud
	end
	local playerGui = LP:WaitForChild("PlayerGui")
	local gui = ctx.ui.new("ScreenGui", {
		Name = "ModularVCB_Hud",
		ResetOnSpawn = false,
		Parent = playerGui,
	})
	state.hud = gui
	return gui
end

local function vcbToggleMute()
	state.muted = not state.muted
	ctx.notify("Voice", state.muted and "Muted" or "Unmuted", 2)
	return state.muted
end

local function vcbExecute(mode)
	vcbEnsureMicHud()
	ctx.notify("VCB", "Executed mode: " .. tostring(mode or "default"), 2)
end

local VCB = {
	state = state,
	ensureMicHud = vcbEnsureMicHud,
	cleanupGuis = vcbCleanupGuis,
	toggleMute = vcbToggleMute,
	execute = vcbExecute,
}

ctx.vcb = VCB
ctx.onCleanup(vcbCleanupGuis)
return VCB
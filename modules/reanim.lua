-- Reanim module: isolates limb state, joint sync, and playback/recording hooks.
local ctx = ...
assert(type(ctx) == "table", "modules/reanim.lua expected context table")

local RunService = ctx.services.RunService

local LIMBS = {
	"Head",
	"Torso",
	"Left Arm",
	"Right Arm",
	"Left Leg",
	"Right Leg",
}

local RE = {
	active = false,
	recording = false,
	playing = false,
}

local function syncJoints()
	-- Sync your rig joints here when active.
end

local function reStep()
	if not RE.active then
		return
	end
	syncJoints()
end

ctx.bind(RunService.Heartbeat, reStep)

local function stopAll()
	RE.active = false
	RE.recording = false
	RE.playing = false
end

local Reanim = {
	LIMBS = LIMBS,
	RE = RE,
	syncJoints = syncJoints,
	stopAll = stopAll,
}

ctx.reanim = Reanim
ctx.onCleanup(stopAll)
return Reanim
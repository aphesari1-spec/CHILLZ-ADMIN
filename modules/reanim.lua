-- Reanimate bootstrap: wires the reanim_* modules (see modules/reanim_core.lua and its
-- siblings) into CHILLZ-ADMIN's own ctx/module-loading conventions.
local ctx = ...

-- Original file (now module path) -> the require("./Name") string it's called with internally.
local REQUIRE_MAP = {
	["./reanimTricks"] = "modules/reanim_tricks.lua",
	["./reanimPair"] = "modules/reanim_pair.lua",
	["./reanimMimic"] = "modules/reanim_mimic.lua",
	["./reanimBlend"] = "modules/reanim_blend.lua",
	["./keyframeRecorder"] = "modules/reanim_keyframes.lua",
}

local function shimRequire(path)
	local relPath = REQUIRE_MAP[path]
	assert(relPath, "reanim.lua: no module mapped for require(\"" .. tostring(path) .. "\")")
	return ctx.loadFactory(relPath)
end

local env = {
	notify    = ctx.notify,
	loadstring = loadstring,
	require   = shimRequire,
}

local coreFactory = ctx.loadFactory("modules/reanim_core.lua")
local Reanim = coreFactory(env)

-- Also expose the keyframe recorder directly, so the UI can record/save/list/load clips;
-- Reanim.play_keyframes() plays back a loaded clip's table.
ctx.reanimKeyframes = ctx.loadFactory("modules/reanim_keyframes.lua")()

ctx.reanim = Reanim
return Reanim

-- Reanimate bootstrap: wires the vendored reanim_* modules (see modules/reanim_core.lua and its
-- siblings) into CHILLZ-ADMIN's own ctx/module-loading conventions, instead of the standalone
-- "Novoline" framework they were written against.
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

local function createInstance(className, props)
	local inst = Instance.new(className)
	if props then
		local parent = props.Parent
		for k, v in props do
			if k ~= "Parent" then inst[k] = v end
		end
		if parent then inst.Parent = parent end
	end
	return inst
end

local env = {
	_nvAny = next,
	_nvL = { notify = ctx.notify },
	_safeLoadstring = loadstring,
	createInstance = createInstance,
	saveSettings = ctx.config and ctx.config.autosave,
	require = shimRequire,
}

local coreFactory = ctx.loadFactory("modules/reanim_core.lua")
local Reanim = coreFactory(env)

-- Also expose the keyframe recorder directly, so the UI can record/save/list/load clips;
-- Reanim.play_keyframes() plays back a loaded clip's table.
ctx.reanimKeyframes = ctx.loadFactory("modules/reanim_keyframes.lua")()

ctx.reanim = Reanim
return Reanim

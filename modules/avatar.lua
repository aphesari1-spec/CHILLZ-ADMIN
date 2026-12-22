-- Avatar-wear bootstrap: wires modules/avatar_wear.lua (client-only, local-only avatar try-on by
-- username) into CHILLZ-ADMIN's own ctx/module-loading conventions, and persists the worn
-- username across sessions via ctx.cfg.wearAvatar (config_theme.lua saves ctx.cfg generically,
-- so no changes were needed there).
local ctx = ...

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
	createInstance = createInstance,
	saveSettings = ctx.config and ctx.config.autosave,
}

-- avatar_wear.lua re-applies whatever _G._nv_charName already holds via a deferred
-- task.spawn at load time, so seed it with the persisted username before loading it.
_G._nv_charName = ctx.cfg.wearAvatar or ""

local wearFactory = ctx.loadFactory("modules/avatar_wear.lua")
wearFactory(env)

local AvatarWear = {}

function AvatarWear.set(name)
	name = tostring(name or "")
	local ok, res = _G._nv_charSet(name)
	if ok then
		ctx.cfg.wearAvatar = name == "" and nil or (type(res) == "table" and res.Username or name)
		if ctx.config and ctx.config.autosave then ctx.config.autosave() end
	end
	return ok, res
end

function AvatarWear.stop()
	return AvatarWear.set("")
end

function AvatarWear.current()
	return ctx.cfg.wearAvatar
end

ctx.avatarWear = AvatarWear
return AvatarWear

-- Features module: movement/world state, player helpers, server helpers, and loops.
local ctx = ...
assert(type(ctx) == "table", "modules/features.lua expected context table")

local Players = ctx.services.Players
local RunService = ctx.services.RunService
local UserInputService = ctx.services.UserInputService
local HttpService = ctx.services.HttpService
local LP = ctx.LP

-- These always start off: silently reactivating Fly/Noclip/Click TP on join would be
-- surprising (and risky — easy to forget one is on). Their last value still saves below,
-- but only the passive settings (speed, theme, layout, favorites) auto-restore.
local S = {
	fly = false,
	noclip = false,
	infjump = false,
	clicktp = false,
}

-- Infinite Yield style flight: the Humanoid is put in PlatformStand, a BodyVelocity carries the
-- body and holds its height, and a BodyGyro keeps it upright, facing the camera's yaw. The default
-- animation is turned off while flying so the body stays still.
local flyMovers = nil -- { velocity, gyro, hum, animate, animateWas } while Fly is on

local function clearFlyMovers()
	local m = flyMovers
	if not m then
		return
	end
	flyMovers = nil
	pcall(function() m.velocity:Destroy() end)
	pcall(function() m.gyro:Destroy() end)
	if m.hum and m.hum.Parent then
		m.hum.PlatformStand = false
		m.hum.AutoRotate = m.autoRotateWas
	end
	if m.animate and m.animate.Parent then
		m.animate.Disabled = m.animateWas
	end
end

local function ensureFlyMovers(root, hum)
	if flyMovers and flyMovers.velocity.Parent == root then
		return flyMovers
	end
	clearFlyMovers()
	local char = root.Parent
	local animate = char and char:FindFirstChild("Animate")
	local animateWas = animate and animate.Disabled or false
	if animate then
		animate.Disabled = true
	end
	local bv = Instance.new("BodyVelocity")
	bv.Name = "CHILLZ_FlyVelocity"
	bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
	bv.Velocity = Vector3.zero
	bv.Parent = root
	local bg = Instance.new("BodyGyro")
	bg.Name = "CHILLZ_FlyGyro"
	bg.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
	bg.P = 9e4
	bg.CFrame = root.CFrame
	bg.Parent = root
	-- Auto-rotate turns the body toward movement and would fight the gyro's tilt.
	local autoRotateWas = hum.AutoRotate
	hum.AutoRotate = false
	hum.PlatformStand = true
	flyMovers = {
		autoRotateWas = autoRotateWas,
		velocity = bv,
		gyro = bg,
		hum = hum,
		animate = animate,
		animateWas = animateWas,
		animator = hum:FindFirstChildOfClass("Animator"),
	}
	return flyMovers
end

-- Up/down from the on-screen buttons, or Space/E (up) and Ctrl/Q (down) on PC.
local function flyVerticalInput(buttonUp)
	local up = buttonUp
	if not UserInputService:GetFocusedTextBox() then
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsKeyDown(Enum.KeyCode.E) then
			up += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.Q) then
			up -= 1
		end
	end
	return math.clamp(up, -1, 1)
end

local function setFly(v)
	S.fly = v
	if not v then
		clearFlyMovers()
	end
	ctx.cfg.fly = v
	ctx.config.autosave()
	if ctx.ui and ctx.ui.setFlyControlsVisible then
		ctx.ui.setFlyControlsVisible(v)
	end
end

local function setNoclip(v)
	S.noclip = v
	ctx.cfg.noclip = v
	ctx.config.autosave()
end

local function setInfJump(v)
	S.infjump = v
	ctx.cfg.infjump = v
	ctx.config.autosave()
end

local F = {
	ws = ctx.cfg.ws or 16,
	jp = ctx.cfg.jp or 50,
	flySpeed = ctx.cfg.flySpeed or 60,
	flyVertical = 0, -- -1/0/1, set by the on-screen fly up/down buttons
	grav = workspace.Gravity,
	fov = workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView or 70,
}

local function getChar()
	return LP.Character
end

local function getHumanoid()
	local char = getChar()
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function getRoot()
	local char = getChar()
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function findPlayer(query)
	if not query or query == "" then
		return nil
	end
	local q = string.lower(query)
	for _, plr in ipairs(Players:GetPlayers()) do
		if string.find(string.lower(plr.Name), q, 1, true)
			or string.find(string.lower(plr.DisplayName), q, 1, true) then
			return plr
		end
	end
	return nil
end

local function asPlayer(target)
	if typeof(target) == "Instance" or type(target) == "table" then
		return target
	end
	return findPlayer(target)
end

local function gotoPlayer(target)
	local plr = asPlayer(target)
	if not plr or not plr.Character then
		ctx.notify("Teleport", "Player not found.", 2)
		return
	end
	local myRoot = getRoot()
	local theirRoot = plr.Character:FindFirstChild("HumanoidRootPart")
	if myRoot and theirRoot then
		myRoot.CFrame = theirRoot.CFrame + Vector3.new(0, 3, 0)
	end
end

local function viewPlayer(target)
	local plr = target ~= nil and asPlayer(target) or nil
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local hum = plr and plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
		F.viewing = plr
	else
		cam.CameraSubject = getHumanoid()
		F.viewing = nil
	end
end

local function isViewing(plr)
	return F.viewing ~= nil and F.viewing == plr
end

-- Stop viewing automatically when the viewed player leaves or respawns away
ctx.bind(Players.PlayerRemoving, function(plr)
	if F.viewing == plr then
		viewPlayer(nil)
	end
end)
ctx.bind(LP.CharacterAdded, function()
	F.viewing = nil
end)

local function fetchServers(limit)
	if ctx.mockServers then
		return ctx.mockServers
	end
	local url = string.format(
		"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=%d",
		game.PlaceId,
		limit or 25
	)
	local ok, raw = pcall(game.HttpGet, game, url)
	if not ok then
		return {}
	end
	local okJson, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okJson or type(data) ~= "table" then
		return {}
	end
	return data.data or {}
end

-- Join with automatic retries. Keeps trying the same server until Roblox accepts the teleport,
-- which is when a full server stops failing. The status bubble shows the retry count.
local TeleportService = game:GetService("TeleportService")
pcall(function() TeleportService.CustomizedTeleportUI = true end)
local RETRY_DELAY = 1.5 -- seconds to wait after a failed attempt before the next one
local ATTEMPT_WAIT = 25 -- longest wait for one attempt to report a failure; a slow success is not re-sent before this
local join = {
	gen = 0, -- bumped to stop an old retry loop
	active = false,
	target = nil,
	attempts = 0,
	failed = false, -- set by TeleportInitFailed for the current attempt
	lastReason = nil,
}

local function shortId(id)
	return string.sub(tostring(id), 1, 8)
end

local function cancelJoin()
	if not join.active then
		return
	end
	join.gen += 1
	join.active = false
	join.target = nil
	ctx.bubble.hide()
	ctx.notify("Join", "Retries cancelled.", 2)
end

ctx.bind(TeleportService.TeleportInitFailed, function(plr, result, message)
	if plr ~= LP or not join.active then
		return
	end
	join.failed = true
	if typeof(result) == "EnumItem" then
		join.lastReason = result.Name
	else
		join.lastReason = tostring(message or result)
	end
end)

local GuiService = game:GetService("GuiService")

local function isInputLocked()
	local ok, val = pcall(function() return GuiService.MenuIsOpen end)
	return ok and val == true
end

local POLL_DELAY = 0.75 -- seconds between server-list checks while waiting for a free slot

-- Looks up one server in the public list. Returns the entry, or nil and a short reason.
local function findServer(jobId)
	local list = fetchServers(100)
	if #list == 0 then
		return nil, "server list unavailable"
	end
	for _, s in ipairs(list) do
		if s.id == jobId then
			return s, "found"
		end
	end
	return nil, "not in the list"
end

local function joinServer(jobId)
	if ctx.mockServers then
		ctx.notify("Join (test)", "Would join " .. shortId(jobId), 2)
		return
	end
	jobId = tostring(jobId)
	if jobId == game.JobId then
		ctx.notify("Join", "You are already in this server.", 2)
		return
	end

	-- A new join replaces any loop that is still running
	join.gen += 1
	local gen = join.gen
	join.active = true
	join.target = jobId
	join.attempts = 0
	join.checks = 0
	join.lastReason = nil

	ctx.bubble.show("Joining " .. shortId(jobId), "Checking the server list…", cancelJoin)

	-- Only call TeleportToPlaceInstance when the server list shows a free slot. Calling it against a
	-- full server makes Roblox show its "Teleport Failed" box, which locks the screen until it is dismissed.
	task.spawn(function()
		while join.gen == gen do
			if game.JobId == jobId then
				join.active = false
				ctx.bubble.hide()
				return
			end

			join.checks += 1
			local server, why = findServer(jobId)
			if join.gen ~= gen then
				return
			end

			if not server then
				ctx.bubble.update(string.format("Checks: %d · %s, still waiting", join.checks, why))
			elseif server.playing >= server.maxPlayers - 1 then
				ctx.bubble.update(string.format("Checks: %d · near-full (%d/%d), waiting for 2+ slots", join.checks, server.playing, server.maxPlayers))
			else
				-- Double-check: wait a moment and re-fetch to confirm the slot is real
				task.wait(0.5)
				if join.gen ~= gen then return end
				local server2, _ = findServer(jobId)
				if join.gen ~= gen then return end

				if not server2 or server2.playing >= server2.maxPlayers - 1 then
					ctx.bubble.update(string.format("Checks: %d · slot vanished on recheck, waiting", join.checks))
				else
					join.attempts += 1
					join.failed = false
					ctx.bubble.update(string.format("Tries: %d · confirmed open (%d/%d)", join.attempts, server2.playing, server2.maxPlayers))

					local ok, err = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, jobId, LP)
					if not ok then
						join.failed = true
						join.lastReason = tostring(err)
					end

					local deadline = os.clock() + ATTEMPT_WAIT
					while join.gen == gen and not join.failed and os.clock() < deadline do
						task.wait(0.25)
					end
					if join.gen ~= gen then return end

					if join.failed then
						ctx.bubble.update(string.format("Tries: %d · last: %s", join.attempts, join.lastReason or "failed"))
						task.wait(RETRY_DELAY)
					end
				end
			end

			task.wait(POLL_DELAY)
		end
	end)
end

local function hop()
	local servers = fetchServers(50)
	for _, s in ipairs(servers) do
		if s.id ~= game.JobId and s.playing < s.maxPlayers then
			joinServer(s.id)
			return
		end
	end
	ctx.notify("Server Hop", "No open servers found.", 2.5)
end

local function rejoin()
	local TeleportService = game:GetService("TeleportService")
	if #Players:GetPlayers() <= 1 then
		TeleportService:Teleport(game.PlaceId, LP)
	else
		TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
	end
end

local function setFov(v)
	F.fov = v
	if workspace.CurrentCamera then
		workspace.CurrentCamera.FieldOfView = v
	end
end

local function setGravity(v)
	F.grav = v
	workspace.Gravity = v
end

local function setFlyVertical(dir)
	F.flyVertical = dir
end

-- Infinite jump
ctx.bind(UserInputService.JumpRequest, function()
	if S.infjump then
		local hum = getHumanoid()
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
end)

-- Click / tap teleport: gives the player a "Click TP" tool (works with touch: equip it, then tap).
local mouse = LP:GetMouse()
local clickTool

local function removeClickTool()
	if clickTool then
		clickTool:Destroy()
		clickTool = nil
	end
end

local function giveClickTool()
	removeClickTool()
	local backpack = LP:FindFirstChildOfClass("Backpack") or LP:WaitForChild("Backpack", 5)
	if not backpack then
		return
	end
	local tool = Instance.new("Tool")
	tool.Name = "Click TP"
	tool.ToolTip = "Equip, then tap the world to teleport"
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.Activated:Connect(function()
		local root = getRoot()
		local hit = mouse.Hit
		if root and hit then
			root.CFrame = CFrame.new(hit.Position + Vector3.new(0, 3, 0)) * (root.CFrame - root.CFrame.Position)
		end
	end)
	tool.Parent = backpack
	clickTool = tool
end

-- PC (mouse and keyboard) teleports on left click. Phones and tablets get the Click TP tool.
local UserInputService = game:GetService("UserInputService")
local function isPC()
	return UserInputService.MouseEnabled and UserInputService.KeyboardEnabled
end

local pcClickConn
local function startPcClick()
	if pcClickConn then
		return
	end
	pcClickConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or not S.clicktp then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		-- If a modifier key is saved, it must be held while clicking
		if ctx.cfg.clickKey then
			local kc = Enum.KeyCode[ctx.cfg.clickKey]
			if kc and not UserInputService:IsKeyDown(kc) then
				return
			end
		end
		local root = getRoot()
		local hit = mouse.Hit
		if root and hit then
			root.CFrame = CFrame.new(hit.Position + Vector3.new(0, 3, 0)) * (root.CFrame - root.CFrame.Position)
		end
	end)
end

local function stopPcClick()
	if pcClickConn then
		pcClickConn:Disconnect()
		pcClickConn = nil
	end
end

-- Asks for one keyboard key and saves it as the Click TP modifier. Esc clears it.
local function captureClickKey(onDone)
	ctx.notify("Click TP", "Press a key on your keyboard. Esc clears it.", 3)
	local conn
	conn = UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		conn:Disconnect()
		if input.KeyCode == Enum.KeyCode.Escape then
			ctx.cfg.clickKey = nil
		else
			ctx.cfg.clickKey = input.KeyCode.Name
		end
		ctx.config.autosave()
		if ctx.cfg.clickKey then
			ctx.notify("Click TP", "Hold " .. ctx.cfg.clickKey .. " and click to teleport.", 3)
		else
			ctx.notify("Click TP", "Key cleared. A plain click teleports.", 3)
		end
		if onDone then
			onDone()
		end
	end)
end

local function setClickTp(on)
	S.clicktp = on
	ctx.cfg.clicktp = on
	ctx.config.autosave()
	if on and isPC() then
		removeClickTool()
		startPcClick()
		ctx.notify("Click TP", "Click anywhere to teleport.", 3)
	elseif on then
		stopPcClick()
		giveClickTool()
		ctx.notify("Click TP", "Tool added to your backpack. Equip it, then tap.", 3)
	else
		stopPcClick()
		removeClickTool()
	end
end

ctx.bind(LP.CharacterAdded, function()
	if S.clicktp and not isPC() then
		task.wait(0.5)
		giveClickTool()
	end
end)
ctx.onCleanup(function()
	stopPcClick()
	removeClickTool()
end)

-- Turn PC click-to-teleport back on after a restart, if it was saved as on
if S.clicktp and isPC() then
	startPcClick()
end

-- ======================== Antivoid ========================
local antivoidOn = false
local lastGroundCF = nil
local avWasCarried = false
local avDisabledDead = false -- true while WE have the Dead state disabled for a carry
local avSavedFPDH = nil -- original FallenPartsDestroyHeight while we have it lowered
local avRecover = nil -- os.clock() when a catch happened; stay unkillable until safe
local carrierCache, carrierCacheT = nil, 0
local AV_GROUND_CHECK = 12 -- studs below root that still count as standing on ground
local AV_DROP = 50 -- teleport back once we fall this many studs below the last safe spot

-- Diagnostics: prints to the executor console (warn = easy to spot). Turn off later.
local AV_DEBUG = true
local avLogCarrier, avLogT = "init", 0
local avHookedHum = nil
local avCarrierVia = nil
local function avlog(...)
	if AV_DEBUG then
		warn("[CHILLZ AV]", ...)
	end
end

local function avRaycastDown(from, dist, char)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	if char then params.FilterDescendantsInstances = { char } end
	return workspace:Raycast(from, Vector3.new(0, -dist, 0), params)
end

-- The player that owns the character a part belongs to, or nil.
local function playerOfPart(part)
	local m = part and part:FindFirstAncestorWhichIsA("Model")
	while m do
		local pl = Players:GetPlayerFromCharacter(m)
		if pl then return pl end
		m = m:FindFirstAncestorWhichIsA("Model")
	end
	return nil
end

-- The two parts a joint/constraint links, or nil.
local function jointParts(d)
	if d:IsA("Weld") or d:IsA("Motor6D") or d:IsA("WeldConstraint") then
		return d.Part0, d.Part1
	elseif d:IsA("AlignPosition") or d:IsA("AlignOrientation") then
		local a0 = d.Attachment0 and d.Attachment0.Parent
		local a1 = d.Attachment1 and d.Attachment1.Parent
		return a0, a1
	end
	return nil, nil
end

-- If another player is carrying us (a joint links our character to theirs),
-- return that player; else nil.
local function detectCarrier()
	local char = getChar()
	if not char then return nil end
	avCarrierVia = nil
	local function linkCarrier(d)
		local p0, p1 = jointParts(d)
		if not p0 or not p1 then return nil end
		local o0, o1 = playerOfPart(p0), playerOfPart(p1)
		if o0 == LP and o1 and o1 ~= LP then avCarrierVia = d.ClassName return o1 end
		if o1 == LP and o0 and o0 ~= LP then avCarrierVia = d.ClassName return o0 end
		return nil
	end
	for _, d in ipairs(char:GetDescendants()) do
		local c = linkCarrier(d)
		if c then return c end
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LP and pl.Character then
			for _, d in ipairs(pl.Character:GetDescendants()) do
				local c = linkCarrier(d)
				if c then return c end
			end
		end
	end
	return nil
end

-- Cached so the cross-player scan runs at most ~5x/second.
local function getCarrier()
	if os.clock() - carrierCacheT < 0.2 then return carrierCache end
	carrierCacheT = os.clock()
	carrierCache = detectCarrier()
	return carrierCache
end

-- Destroy every joint that links us to another player, so we can get free of a
-- carrier even while they are alive (teleporting a welded part just snaps back).
local function breakCarryJoints()
	local n = 0
	local function sweep(root)
		if not root then return end
		for _, d in ipairs(root:GetDescendants()) do
			local p0, p1 = jointParts(d)
			if p0 and p1 then
				local o0, o1 = playerOfPart(p0), playerOfPart(p1)
				if (o0 == LP and o1 and o1 ~= LP) or (o1 == LP and o0 and o0 ~= LP) then
					pcall(function() d:Destroy() end)
					n = n + 1
				end
			end
		end
	end
	sweep(getChar())
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LP and pl.Character then sweep(pl.Character) end
	end
	return n
end

local function setAntivoid(v)
	antivoidOn = v
	if v then
		local root = getRoot()
		if root then lastGroundCF = root.CFrame end
	else
		avWasCarried = false
		avRecover = nil
		local hum = getHumanoid()
		-- If the destroy floor is lowered and we are below the original, get to safety
		-- before restoring it, or restoring would destroy us.
		if avSavedFPDH ~= nil then
			local root = getRoot()
			if root and lastGroundCF and root.Position.Y < (lastGroundCF.Position.Y - 5) then
				pcall(function()
					root.CFrame = lastGroundCF + Vector3.new(0, 3, 0)
					root.AssemblyLinearVelocity = Vector3.zero
				end)
			end
			local saved = avSavedFPDH
			pcall(function() workspace.FallenPartsDestroyHeight = saved end)
			avSavedFPDH = nil
		end
		if avDisabledDead then
			avDisabledDead = false
			if hum then
				pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
			end
		end
		lastGroundCF = nil
	end
end

local function teleportToSafe(root, hum)
	root.CFrame = lastGroundCF + Vector3.new(0, 3, 0)
	pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
	hum:ChangeState(Enum.HumanoidStateType.GettingUp)
end

-- "Disable the void" while carried: stop the humanoid from dying and keep its
-- health topped, so a kill-brick / void script can't kill us even though we are
-- not teleporting. Only our own change is ever undone, so this never fights
-- reanim's own Dead-state handling for longer than a frame.
local function avEnableGod(hum)
	avDisabledDead = true
	pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end)
	pcall(function()
		if hum.MaxHealth <= 0 then hum.MaxHealth = 100 end
		if hum.Health < hum.MaxHealth then hum.Health = hum.MaxHealth end
	end)
end

local function avDisableGod(hum)
	if not avDisabledDead then return end
	avDisabledDead = false
	if hum then
		pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
	end
end

-- Full void immunity while carried: push the engine's part-destroy floor far below
-- so our parts are never destroyed as we follow the carrier down, plus the no-kill
-- health guard above. This is what actually stops the void kill (god mode alone
-- can't, because the void destroys the parts regardless of health).
local function avEnterVoidImmune(hum)
	avEnableGod(hum)
	local firstTime = (avSavedFPDH == nil)
	if avSavedFPDH == nil then
		local ok, cur = pcall(function() return workspace.FallenPartsDestroyHeight end)
		if ok then avSavedFPDH = cur end
	end
	local wok = false
	if avSavedFPDH ~= nil then
		wok = pcall(function() workspace.FallenPartsDestroyHeight = -1e6 end)
	end
	if firstTime then
		local rb = "?"
		pcall(function() rb = tostring(workspace.FallenPartsDestroyHeight) end)
		avlog(("ENTER immune: FPDH_orig=%s write_ok=%s readback=%s deadOff=%s")
			:format(tostring(avSavedFPDH), tostring(wok), rb, tostring(avDisabledDead)))
	end
end

-- Restore only the destroy floor (NOT death handling). Caller must be at a safe
-- height first, or restoring it destroys us.
local function avRestoreFPDH()
	if avSavedFPDH ~= nil then
		local v = avSavedFPDH
		pcall(function() workspace.FallenPartsDestroyHeight = v end)
		avSavedFPDH = nil
		avlog("restored FPDH=" .. tostring(v))
	end
end

-- Restore the destroy floor and death handling. The caller MUST teleport us to
-- safety first if we are below the original floor, or restoring it destroys us.
local function avExitVoidImmune(hum)
	avRestoreFPDH()
	avDisableGod(hum)
end

local function antivoidTick()
	if not antivoidOn or S.fly then return end
	local root, hum = getRoot(), getHumanoid()
	if not root or not hum then return end
	local char = getChar()

	-- Standing on solid ground and not falling -> remember this as the safe spot.
	local grounded = avRaycastDown(root.Position, AV_GROUND_CHECK, char) ~= nil
	local vy = 0
	pcall(function() vy = root.AssemblyLinearVelocity.Y end)
	local st = hum:GetState()
	local falling = st == Enum.HumanoidStateType.Freefall
		or st == Enum.HumanoidStateType.FallingDown
		or vy < -2
	-- The engine kills a character once it passes FallenPartsDestroyHeight, so this
	-- is the absolute floor we must never cross.
	local floorY = -1e9
	pcall(function() floorY = workspace.FallenPartsDestroyHeight + 50 end)

	-- Being carried by a living player (e.g. Mic Up pickup)?
	local carrier = getCarrier()
	local carrierAlive = false
	if carrier and carrier.Character then
		local ch = carrier.Character:FindFirstChildOfClass("Humanoid")
		carrierAlive = ch ~= nil and ch.Health > 0
	end

	-- New character (respawn) clears the immunity latch: the fresh character is not
	-- flagged-dead, so normal death handling should resume.
	if avHookedHum ~= hum then
		if avRecover then
			avRecover = false
			avDisabledDead = false
			avRestoreFPDH()
		end
	end

	-- DIAGNOSTICS -------------------------------------------------------------
	-- Hook death once per character so we can see the exact state when we die.
	if avHookedHum ~= hum then
		avHookedHum = hum
		pcall(function()
			hum.Died:Connect(function()
				local y, fp = "?", "?"
				local r = getRoot()
				if r then pcall(function() y = string.format("%.0f", r.Position.Y) end) end
				pcall(function() fp = tostring(workspace.FallenPartsDestroyHeight) end)
				avlog(("DIED y=%s carrier=%s was=%s FPDH=%s saved=%s deadOff=%s")
					:format(y, tostring(carrierCache and carrierCache.Name),
						tostring(avWasCarried), fp, tostring(avSavedFPDH),
						tostring(avDisabledDead)))
			end)
		end)
	end
	-- Log when the carrier changes (found / lost, and via which joint).
	local cname = carrier and carrier.Name or "nil"
	if cname ~= avLogCarrier then
		avLogCarrier = cname
		avlog(("carrier=%s via=%s alive=%s"):format(cname, tostring(avCarrierVia), tostring(carrierAlive)))
	end
	-- While falling, stream position + state so we can see what happens on the way down.
	local belowSafe = lastGroundCF and root.Position.Y < (lastGroundCF.Position.Y - 5)
	if (falling or belowSafe) and (os.clock() - avLogT) > 0.4 then
		avLogT = os.clock()
		avlog(("fall y=%.0f safe=%s carrier=%s alive=%s FPDH=%s saved=%s state=%s")
			:format(root.Position.Y,
				lastGroundCF and string.format("%.0f", lastGroundCF.Position.Y) or "nil",
				cname, tostring(carrierAlive), tostring(floorY),
				tostring(avSavedFPDH), tostring(st)))
	end
	-- -------------------------------------------------------------------------

	if carrierAlive then
		-- Follow the carrier down (god mode + lowered destroy floor as protection).
		-- The game deals a lethal state in the void that god mode only HIDES, so we
		-- must break free and teleport back before the real kill height AND stay
		-- unkillable through a recovery window afterwards, or that hidden death fires
		-- the moment god mode is removed.
		avWasCarried = true
		avEnterVoidImmune(hum) -- god mode on (health full + Dead off) + floor lowered
		local voidFloor = (avSavedFPDH or -500) + 150
		if lastGroundCF and root.Position.Y < voidFloor then
			local atY = root.Position.Y
			local broke = breakCarryJoints()
			teleportToSafe(root, hum)
			avRestoreFPDH() -- safe height now, floor can go back to normal for the game
			-- The game's void kill is sticky (it holds you dead), so re-enabling death
			-- would kill you even up here. Latch god mode until this character respawns.
			avRecover = true
			carrierCache, carrierCacheT = nil, 0 -- force a fresh carrier scan next tick
			avWasCarried = false
			avlog(("carried CATCH at y=%.0f floor=%.0f broke=%d -> immune until respawn"):format(atY, voidFloor, broke))
		end
		return
	end

	-- Carrier died or let us go while carried: get to safety and latch immunity.
	if avWasCarried then
		if lastGroundCF and root.Position.Y < (lastGroundCF.Position.Y - 5) then
			teleportToSafe(root, hum)
		end
		avRestoreFPDH()
		avEnableGod(hum)
		avRecover = true
		avWasCarried = false
		avlog("carrier gone -> teleport + immune until respawn")
		return
	end

	-- Immunity latch after a void catch: stay unkillable (health topped, Dead off)
	-- until this character respawns, because the game keeps you flagged-dead once you
	-- touch the void and re-enabling death would kill you even on safe ground.
	if avRecover then
		avEnableGod(hum)
		if lastGroundCF and root.Position.Y < (lastGroundCF.Position.Y - 5) then
			teleportToSafe(root, hum) -- if we drift/fall again, keep us up
		end
		if grounded and not falling then lastGroundCF = root.CFrame end
		return
	end

	avExitVoidImmune(hum) -- idempotent: make sure normal handling is restored

	-- Standing on solid ground and not falling -> remember this as the safe spot.
	if grounded and not falling then
		lastGroundCF = root.CFrame
		return
	end

	if not lastGroundCF then return end

	-- Normal (not carried): fixed-height drop plus the absolute kill-floor backstop.
	local droppedBelowSafe = root.Position.Y < (lastGroundCF.Position.Y - AV_DROP)
	local nearKillFloor = root.Position.Y < floorY
	if droppedBelowSafe or nearKillFloor then
		teleportToSafe(root, hum)
	end
end

-- Main loop for persistent humanoid / noclip state
ctx.bind(RunService.Stepped, function()
	local hum = getHumanoid()
	if hum then
		hum.WalkSpeed = F.ws
		hum.UseJumpPower = true -- games that use JumpHeight ignore JumpPower unless this is on
		hum.JumpPower = F.jp
	end
	if S.fly then
		local root, cam = getRoot(), workspace.CurrentCamera
		if root and hum and cam then
			local m = ensureFlyMovers(root, hum)
			-- Horizontal input is Humanoid.MoveDirection, relative to the camera's yaw. Looking up or
			-- down does not change height; height comes from the up/down input only.
			local vertical = flyVerticalInput(F.flyVertical)
			-- Forward and back follow where the camera points, including up and down (as in Infinite
			-- Yield). Left and right follow the camera's horizontal right. Height from the buttons is added on top.
			local look, right = cam.CFrame.LookVector, cam.CFrame.RightVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			flatLook = flatLook.Magnitude > 1e-3 and flatLook.Unit or Vector3.zero
			local flatRight = Vector3.new(right.X, 0, right.Z)
			flatRight = flatRight.Magnitude > 1e-3 and flatRight.Unit or Vector3.zero
			local md = hum.MoveDirection
			local fwd, side = md:Dot(flatLook), md:Dot(flatRight)
			local dir = look * fwd + flatRight * side
			m.velocity.Velocity = dir * F.flySpeed + Vector3.new(0, vertical * F.flySpeed, 0)
			-- Turning Animate off does not stop tracks that are already playing (such as the fall
			-- animation), so stop whatever is playing each frame while flying.
			if m.animator and m.animator.Parent then
				for _, track in m.animator:GetPlayingAnimationTracks() do
					track:Stop(0)
				end
			end
			-- The body tilts with the camera's full look direction, as in Infinite Yield. This only
			-- changes the body's tilt; movement and height above stay as they are.
			local look = cam.CFrame.LookVector
			if look.Magnitude > 1e-3 then
				local aim = CFrame.lookAt(root.Position, root.Position + look)
				m.gyro.CFrame = aim
				-- The gyro alone did not visibly tilt the body, so the root's orientation is also
				-- set directly each frame. Position stays where physics put it.
				root.CFrame = aim
			end
		end
	end
	if S.noclip then
		local char = getChar()
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					part.CanCollide = false
				end
			end
		end
	end
	antivoidTick()
	-- vis refresh is on its own Heartbeat timer
end)

-- ======================== ESP / Chams (unified) ========================
local vis = {
	mode = "off",
	entries = {},
	conns = {},
	folder = nil,
}

local VIS_FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
local VIS_FONT_MED = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Medium)

local function visColor(plr)
	if plr.Team and LP.Team and plr.Team == LP.Team then
		return Color3.fromRGB(0, 200, 150)
	end
	local ok, isFriend = pcall(function() return LP:IsFriendsWith(plr.UserId) end)
	if ok and isFriend then return Color3.fromRGB(80, 160, 255) end
	return Color3.fromRGB(255, 70, 70)
end

local function visRoot(char)
	return char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso"))
end

local function visHead(char)
	return char and (char:FindFirstChild("Head") or visRoot(char))
end

local function visDestroyGui(entry, key)
	if entry[key] then pcall(function() entry[key]:Destroy() end); entry[key] = nil end
end

local function visDestroyEntry(p)
	local entry = vis.entries[p]
	if not entry then return end
	visDestroyGui(entry, "hl")
	visDestroyGui(entry, "bb")
	vis.entries[p] = nil
end

local function visMakeLabel(entry, p, adornee)
	if entry.bb then entry.bb.Adornee = adornee; return end
	local bb = Instance.new("BillboardGui")
	bb.Name = "CHILLZ_ESP_" .. tostring(p.UserId)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(280, 50)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0)
	bb.Adornee = adornee
	bb.Parent = vis.folder

	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.AnchorPoint = Vector2.new(0.5, 1)
	pill.Position = UDim2.new(0.5, 0, 1, -2)
	pill.Size = UDim2.fromOffset(130, 44)
	pill.BackgroundColor3 = Color3.new(1, 1, 1)
	pill.BackgroundTransparency = 0.12
	pill.BorderSizePixel = 0
	pill.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = pill

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new(Color3.fromRGB(8, 8, 9), Color3.fromRGB(26, 26, 28))
	grad.Parent = pill

	local rim = Instance.new("UIStroke")
	rim.Color = Color3.new(1, 1, 1)
	rim.Thickness = 1
	rim.Transparency = 0.86
	rim.Parent = pill

	local scale = Instance.new("UIScale")
	scale.Parent = pill

	local avatar = Instance.new("ImageLabel")
	avatar.Name = "Avatar"
	avatar.AnchorPoint = Vector2.new(0, 0.5)
	avatar.Position = UDim2.new(0, 5, 0.5, 0)
	avatar.Size = UDim2.fromOffset(30, 30)
	avatar.BackgroundColor3 = Color3.fromRGB(40, 40, 44)
	avatar.BorderSizePixel = 0
	avatar.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(p.UserId) .. "&w=48&h=48"
	avatar.Parent = pill

	local avCorner = Instance.new("UICorner")
	avCorner.CornerRadius = UDim.new(1, 0)
	avCorner.Parent = avatar

	local ring = Instance.new("UIStroke")
	ring.Color = visColor(p)
	ring.Thickness = 1.25
	ring.Parent = avatar

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "Name"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Position = UDim2.fromOffset(43, 5)
	nameLabel.Size = UDim2.new(1, -55, 0, 16)
	nameLabel.FontFace = VIS_FONT
	nameLabel.TextSize = 13
	nameLabel.TextColor3 = Color3.fromRGB(242, 242, 244)
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = pill

	local subLabel = Instance.new("TextLabel")
	subLabel.Name = "Sub"
	subLabel.BackgroundTransparency = 1
	subLabel.Position = UDim2.fromOffset(43, 20)
	subLabel.Size = UDim2.new(1, -55, 0, 13)
	subLabel.FontFace = VIS_FONT_MED
	subLabel.TextSize = 11
	subLabel.TextColor3 = Color3.fromRGB(154, 154, 162)
	subLabel.TextXAlignment = Enum.TextXAlignment.Left
	subLabel.Parent = pill

	local track = Instance.new("Frame")
	track.Name = "Health"
	track.Position = UDim2.fromOffset(43, 35)
	track.Size = UDim2.new(1, -57, 0, 2)
	track.BackgroundColor3 = Color3.new(1, 1, 1)
	track.BackgroundTransparency = 0.86
	track.BorderSizePixel = 0
	track.Parent = pill

	local tCorner = Instance.new("UICorner")
	tCorner.CornerRadius = UDim.new(1, 0)
	tCorner.Parent = track

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(78, 229, 154)
	fill.BorderSizePixel = 0
	fill.Parent = track

	local fCorner = Instance.new("UICorner")
	fCorner.CornerRadius = UDim.new(1, 0)
	fCorner.Parent = fill

	entry.bb = bb
	entry.pill = pill
	entry.rim = rim
	entry.scale = scale
	entry.avatar = avatar
	entry.ring = ring
	entry.nameLabel = nameLabel
	entry.subLabel = subLabel
	entry.track = track
	entry.fill = fill
end

local function visPaintLabel(entry, p, char, dist, col)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hp = 1
	if hum and hum.MaxHealth > 0 then hp = math.clamp(hum.Health / hum.MaxHealth, 0, 1) end
	entry.nameLabel.Text = p.DisplayName
	entry.subLabel.Text = dist > 0 and (dist .. " studs") or "nearby"
	entry.ring.Color = col
	entry.fill.Size = UDim2.fromScale(hp, 1)
	entry.fill.BackgroundColor3 = hp > 0.6 and Color3.fromRGB(78, 229, 154) or hp > 0.3 and Color3.fromRGB(255, 170, 64) or Color3.fromRGB(255, 92, 92)
	entry.scale.Scale = math.clamp(1 - (dist - 40) / 400, 0.62, 1)
	local fade = math.clamp((dist - 80) / 500, 0, 0.45)
	entry.pill.BackgroundTransparency = 0.12 + fade
	entry.rim.Transparency = 0.86 + fade * 0.3
	entry.nameLabel.TextTransparency = fade
	entry.subLabel.TextTransparency = fade
	entry.avatar.ImageTransparency = fade
	entry.avatar.BackgroundTransparency = fade
	entry.ring.Transparency = fade
	entry.track.BackgroundTransparency = 0.86 + fade * 0.2
	entry.fill.BackgroundTransparency = fade
end

local function visEnsure(p)
	if p == LP then return end
	local char = p.Character
	local root = visRoot(char)
	local head = visHead(char)
	if not (char and root and head) then visDestroyEntry(p); return end

	local entry = vis.entries[p]
	if not entry then
		entry = {}
		vis.entries[p] = entry
	end

	local col = visColor(p)

	if vis.mode ~= "off" then
		if not entry.hl then
			local hl = Instance.new("Highlight")
			hl.Name = "CHILLZ_HL_" .. tostring(p.UserId)
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.Parent = vis.folder
			entry.hl = hl
		end
		entry.hl.Adornee = char
		if vis.mode == "chams" then
			entry.hl.FillColor = col
			entry.hl.OutlineColor = col:Lerp(Color3.new(1, 1, 1), 0.55)
			entry.hl.FillTransparency = 0.68
			entry.hl.OutlineTransparency = 0
		else
			entry.hl.FillColor = col
			entry.hl.OutlineColor = col
			entry.hl.FillTransparency = 0.92
			entry.hl.OutlineTransparency = 0.3
		end
	else
		visDestroyGui(entry, "hl")
	end

	if vis.mode == "esp" then
		visMakeLabel(entry, p, head)
		entry.bb.Adornee = head
		local myRoot = getRoot()
		local dist = myRoot and math.floor((myRoot.Position - root.Position).Magnitude + 0.5) or 0
		pcall(visPaintLabel, entry, p, char, dist, col)
	else
		visDestroyGui(entry, "bb")
	end
end

local function visRefresh()
	local alive = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP then
			alive[p] = true
			visEnsure(p)
		end
	end
	for p in vis.entries do
		if not alive[p] then visDestroyEntry(p) end
	end
end

local function visStart()
	if vis.conns.heartbeat then return end
	vis.folder = Instance.new("Folder")
	vis.folder.Name = "CHILLZ_VIS"
	vis.folder.Parent = game:GetService("CoreGui")
	vis.conns.added = Players.PlayerAdded:Connect(function(p)
		p.CharacterAdded:Connect(function()
			task.wait(0.5)
			if vis.mode ~= "off" then pcall(visEnsure, p) end
		end)
	end)
	vis.conns.removing = Players.PlayerRemoving:Connect(visDestroyEntry)
	local acc = 0
	vis.conns.heartbeat = RunService.Heartbeat:Connect(function(dt)
		acc = acc + dt
		if acc < 0.18 then return end
		acc = 0
		visRefresh()
	end)
	visRefresh()
end

local function visStop()
	for _, c in pairs(vis.conns) do
		if c and typeof(c) == "RBXScriptConnection" and c.Connected then c:Disconnect() end
	end
	vis.conns = {}
	for p in vis.entries do visDestroyEntry(p) end
	if vis.folder then vis.folder:Destroy(); vis.folder = nil end
end

local function visSetMode(mode)
	vis.mode = mode
	if mode ~= "off" then
		visStart()
		visRefresh()
	else
		visStop()
	end
end

local function setEsp(v)
	if v then
		visSetMode("esp")
	else
		if vis.mode == "esp" then visSetMode("off") end
	end
end

local function setChams(v)
	if v then
		visSetMode("chams")
	else
		if vis.mode == "chams" then visSetMode("off") end
	end
end

-- Tracers: lines from bottom center of screen to each player
local tracersOn = false
local tracerLayer = nil

local function visTracerLayer()
	if tracerLayer and tracerLayer.Parent then return tracerLayer end
	tracerLayer = Instance.new("ScreenGui")
	tracerLayer.Name = "CHILLZ_Tracers"
	tracerLayer.IgnoreGuiInset = true
	tracerLayer.ResetOnSpawn = false
	tracerLayer.DisplayOrder = 1
	tracerLayer.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	tracerLayer.Parent = game:GetService("CoreGui")
	return tracerLayer
end

local function drawTracers()
	if not tracersOn then
		if tracerLayer then tracerLayer:Destroy(); tracerLayer = nil end
		return
	end
	local cam = workspace.CurrentCamera
	local layer = visTracerLayer()
	if not (cam and layer) then return end
	local vp = cam.ViewportSize
	local origin = Vector2.new(vp.X / 2, vp.Y - 6)
	local used = {}
	for p, entry in pairs(vis.entries) do
		local char = p.Character
		local root = visRoot(char)
		if root then
			local s2, onScreen = cam:WorldToViewportPoint(root.Position)
			if onScreen and s2.Z > 0 then
				local col = visColor(p)
				local target = Vector2.new(s2.X, s2.Y)
				local d = target - origin
				local len = d.Magnitude
				if len > 2 then
					local line = entry.line
					if not line or not line.Parent then
						line = Instance.new("Frame")
						line.Name = "Tracer"
						line.AnchorPoint = Vector2.new(0.5, 0.5)
						line.BorderSizePixel = 0
						line.BackgroundTransparency = 0.3
						line.Parent = layer
						entry.line = line
					end
					local mid = origin + d / 2
					line.Position = UDim2.fromOffset(mid.X, mid.Y)
					line.Size = UDim2.fromOffset(len, 1.5)
					line.Rotation = math.deg(math.atan2(d.Y, d.X))
					line.BackgroundColor3 = col
					line.Visible = true
					used[p] = true
				end
			end
		end
	end
	for p, entry in pairs(vis.entries) do
		if not used[p] and entry.line then
			entry.line.Visible = false
		end
	end
end

local tracerConn = nil
local function setTracers(v)
	tracersOn = v
	if v then
		if not tracerConn or not tracerConn.Connected then
			tracerConn = RunService.Heartbeat:Connect(drawTracers)
		end
	else
		if tracerConn and tracerConn.Connected then tracerConn:Disconnect() end
		tracerConn = nil
		if tracerLayer then tracerLayer:Destroy(); tracerLayer = nil end
		for _, entry in pairs(vis.entries) do
			if entry.line then entry.line:Destroy(); entry.line = nil end
		end
	end
end

-- Team colors option
local useTeamColors = false
local function setTeamColors(v)
	useTeamColors = v
	if vis.mode ~= "off" then visRefresh() end
end

-- Hitboxes: BoxHandleAdornment around each player
local hitboxesOn = false
local hitboxFolder = nil

local function setHitboxes(v)
	hitboxesOn = v
	if v then
		if not hitboxFolder then
			hitboxFolder = Instance.new("Folder")
			hitboxFolder.Name = "CHILLZ_Hitboxes"
			hitboxFolder.Parent = game:GetService("CoreGui")
		end
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LP then
				local char = p.Character
				local root = visRoot(char)
				if root then
					local existing = hitboxFolder:FindFirstChild("hb_" .. p.Name)
					if not existing then
						local box = Instance.new("BoxHandleAdornment")
						box.Name = "hb_" .. p.Name
						box.Adornee = root
						box.AlwaysOnTop = true
						box.ZIndex = 1
						box.Size = Vector3.new(4.5, 6.5, 3.2)
						box.Transparency = 0.52
						box.Color3 = visColor(p)
						box.Parent = hitboxFolder
					end
				end
			end
		end
	else
		if hitboxFolder then hitboxFolder:Destroy(); hitboxFolder = nil end
	end
end

-- ======================== Friend / Unfriend ========================
local friendCache = {}

local function isFriendsWith(plr)
	if not plr or plr == ctx.LP then return false end
	local cached = friendCache[plr.UserId]
	if cached ~= nil and (os.clock() - cached.at) < 10 then return cached.val end
	local ok, result = pcall(function() return ctx.LP:IsFriendsWith(plr.UserId) end)
	local val = ok and result == true
	friendCache[plr.UserId] = { val = val, at = os.clock() }
	return val
end

local function friendPlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Friend", "Player not found: " .. tostring(target), 2)
		return
	end
	if plr == ctx.LP then
		ctx.notify("Friend", "Can't friend yourself", 2)
		return
	end
	friendCache[plr.UserId] = nil
	local ok = pcall(function()
		game:GetService("StarterGui"):SetCore("PromptSendFriendRequest", plr)
	end)
	if not ok then
		ctx.notify("Friend", "Couldn't open friend prompt", 2)
	end
end

local function unfriendPlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Unfriend", "Player not found: " .. tostring(target), 2)
		return
	end
	if plr == ctx.LP then
		ctx.notify("Unfriend", "Can't unfriend yourself", 2)
		return
	end
	friendCache[plr.UserId] = nil
	local ok = pcall(function()
		game:GetService("StarterGui"):SetCore("PromptUnfriend", plr)
	end)
	if not ok then
		ctx.notify("Unfriend", "Couldn't open unfriend prompt", 2)
	end
end

-- ======================== Hide / Unhide ========================
local hiddenPlayers = {}

-- ======================== Mute engine ========================
local mutedUserIds = {}
local muteHooked = false

local function installMuteHook()
	if muteHooked then return end
	muteHooked = true
	local TCS = game:GetService("TextChatService")
	if TCS and TCS.OnIncomingMessage ~= nil then
		local prev = TCS.OnIncomingMessage
		TCS.OnIncomingMessage = function(msg)
			local props = Instance.new("TextChatMessageProperties")
			if msg.TextSource then
				local uid = msg.TextSource.UserId
				if mutedUserIds[uid] then
					props.PrefixText = " "
					props.Text = " "
					return props
				end
			end
			if prev then
				local ok, r = pcall(prev, msg)
				if ok and r then return r end
			end
			return props
		end
	end
end

local function killBubbles(char)
	if not char then return end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BillboardGui") and (d.Name == "BubbleChat" or d.Name == "ChatBubble" or d.Name == "TextBubble") then
			d:Destroy()
		end
	end
end

local mutePropCache = {}

local function findAudioDevice(plr)
	local ok, dev = pcall(function() return plr:FindFirstChildWhichIsA("AudioDeviceInput") end)
	if ok and dev then return dev end
	local ok2, dev2 = pcall(function() return plr:FindFirstChildWhichIsA("AudioDeviceInput", true) end)
	if ok2 and dev2 then return dev2 end
	local char = plr.Character
	if char then
		local ok3, dev3 = pcall(function() return char:FindFirstChildWhichIsA("AudioDeviceInput", true) end)
		if ok3 and dev3 then return dev3 end
	end
	return nil
end

local function deviceMute(dev, uid, on)
	local cached = mutePropCache[uid]
	local props = cached and {cached} or {"MutedByLocalUser", "Muted"}
	for _, prop in ipairs(props) do
		local ok, val = pcall(function() return dev[prop] end)
		if ok and type(val) == "boolean" then
			local wok = pcall(function() dev[prop] = on end)
			if wok then
				local rok, after = pcall(function() return dev[prop] end)
				if rok and after == on then
					mutePropCache[uid] = prop
					return true
				end
			end
		end
	end
	pcall(function() dev.Volume = on and 0 or 1 end)
	return false
end

local function muteVoice(plr, mute)
	local uid = plr.UserId
	local dev = findAudioDevice(plr)
	if dev then
		deviceMute(dev, uid, mute)
	end

	pcall(function()
		local VCI = game:GetService("VoiceChatInternal")
		VCI:SubscribePause(uid, mute)
	end)

	pcall(function()
		local VCS = game:GetService("VoiceChatService")
		if mute then
			VCS:MuteUser(uid)
		else
			VCS:UnmuteUser(uid)
		end
	end)

	pcall(function()
		local SG = game:GetService("StarterGui")
		if mute then
			SG:SetCore("MutePlayer", plr)
		else
			SG:SetCore("UnmutePlayer", plr)
		end
	end)
end

local function muteUser(uid)
	mutedUserIds[uid] = true
	pcall(installMuteHook)
	local plr = Players:GetPlayerByUserId(uid)
	if plr then muteVoice(plr, true) end
end

local function unmuteUser(uid)
	mutedUserIds[uid] = nil
	local plr = Players:GetPlayerByUserId(uid)
	if plr then muteVoice(plr, false) end
end

-- ======================== Hide (invisible + mute) ========================

local function hideChar(char)
	if not char then return end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") or part:IsA("Decal") or part:IsA("Texture") then
			part.Transparency = 1
		elseif part:IsA("ParticleEmitter") or part:IsA("Fire") or part:IsA("Smoke") or part:IsA("Sparkles") then
			part.Enabled = false
		elseif part:IsA("BillboardGui") then
			part.Enabled = false
		end
	end
end

local function showChar(char)
	if not char then return end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Transparency = part.Name == "HumanoidRootPart" and 1 or 0
		elseif part:IsA("Decal") or part:IsA("Texture") then
			part.Transparency = 0
		elseif part:IsA("ParticleEmitter") or part:IsA("Fire") or part:IsA("Smoke") or part:IsA("Sparkles") then
			part.Enabled = true
		elseif part:IsA("BillboardGui") then
			part.Enabled = true
		end
	end
end

local hideBound = {}

local function hidePlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Hide", "Player not found: " .. tostring(target), 2)
		return
	end
	hiddenPlayers[plr.UserId] = true
	pcall(hideChar, plr.Character)
	pcall(killBubbles, plr.Character)
	pcall(muteUser, plr.UserId)
	pcall(muteVoice, plr, true)
	if not hideBound[plr.UserId] then
		hideBound[plr.UserId] = true
		ctx.bind(plr.CharacterAdded, function(char)
			if hiddenPlayers[plr.UserId] then
				task.wait(0.5)
				pcall(hideChar, char)
				pcall(muteVoice, plr, true)
			end
		end)
	end
	ctx.notify("Hide", "Hidden & muted " .. plr.DisplayName, 2)
end

local function unhidePlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Unhide", "Player not found: " .. tostring(target), 2)
		return
	end
	hiddenPlayers[plr.UserId] = nil
	pcall(showChar, plr.Character)
	pcall(muteVoice, plr, false)
	if not hushedPlayers[plr.UserId] then
		pcall(unmuteUser, plr.UserId)
	end
	ctx.notify("Unhide", "Unhidden " .. plr.DisplayName, 2)
end

-- ======================== Hush (mute only) ========================
local hushedPlayers = {}

local hushBound = {}

local function hushPlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Hush", "Player not found: " .. tostring(target), 2)
		return
	end
	hushedPlayers[plr.UserId] = true
	pcall(muteUser, plr.UserId)
	pcall(muteVoice, plr, true)
	pcall(killBubbles, plr.Character)
	if not hushBound[plr.UserId] then
		hushBound[plr.UserId] = true
		ctx.bind(plr.CharacterAdded, function()
			if hushedPlayers[plr.UserId] then
				task.wait(0.5)
				pcall(muteVoice, plr, true)
				pcall(killBubbles, plr.Character)
			end
		end)
	end
	ctx.notify("Hush", "Muted " .. plr.DisplayName, 2)
end

local function unhushPlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Unhush", "Player not found: " .. tostring(target), 2)
		return
	end
	hushedPlayers[plr.UserId] = nil
	pcall(muteVoice, plr, false)
	if not hiddenPlayers[plr.UserId] then
		pcall(unmuteUser, plr.UserId)
	end
	ctx.notify("Unhush", "Unmuted " .. plr.DisplayName, 2)
end

-- Reset walk speed and jump power to Roblox defaults and save them
local function resetMovement()
	F.ws = 16
	F.jp = 50
	ctx.cfg.ws = 16
	ctx.cfg.jp = 50
	ctx.config.autosave()
end

-- Friends and presence need the executor's HTTP request function. The endpoints are not
-- verified on every executor, so every call fails soft and returns an empty list.
local HttpService = game:GetService("HttpService")

local function httpJson(opts)
	local req = request or http_request or (syn and syn.request)
	if not req then
		return nil, "no request function"
	end
	local ok, res = pcall(req, opts)
	if not ok or not res then
		return nil, "request failed"
	end
	local body = res.Body or res.body
	if not body then
		return nil, "empty response"
	end
	local okJ, data = pcall(HttpService.JSONDecode, HttpService, body)
	if not okJ then
		return nil, "bad json"
	end
	return data
end

local function fetchFriends()
	local data, err = httpJson({
		Url = "https://friends.roblox.com/v1/users/" .. tostring(LP.UserId) .. "/friends?limit=100",
		Method = "GET",
	})
	if not data or type(data.data) ~= "table" then
		return {}, err or "no list"
	end
	local out = {}
	for _, f in ipairs(data.data) do
		out[#out + 1] = { id = f.id, name = f.name, displayName = f.displayName or f.name }
	end
	return out
end

-- Returns a table keyed by userId. userPresenceType 2 means in a game.
local function friendPresence(ids)
	local out = {}
	if #ids == 0 then
		return out
	end
	local data = httpJson({
		Url = "https://presence.roblox.com/v1/presence/users",
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode({ userIds = ids }),
	})
	if data and type(data.userPresences) == "table" then
		for _, p in ipairs(data.userPresences) do
			out[p.userId] = p
		end
	end
	return out
end

local function joinFriend(p)
	if not p or p.userPresenceType ~= 2 or not p.gameId or not p.placeId then
		ctx.notify("Friends", "That friend is not in a joinable game.", 2)
		return
	end
	if tostring(p.gameId) == game.JobId then
		ctx.notify("Friends", "You are already in their server.", 2)
		return
	end
	local ok, err = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, p.placeId, p.gameId, LP)
	if not ok then
		ctx.notify("Friends", "Teleport failed: " .. tostring(err), 3)
	end
end

local Features = {
	S = S,
	F = F,
	getChar = getChar,
	getHumanoid = getHumanoid,
	getRoot = getRoot,
	findPlayer = findPlayer,
	gotoPlayer = gotoPlayer,
	viewPlayer = viewPlayer,
	fetchServers = fetchServers,
	joinServer = joinServer,
	hop = hop,
	isViewing = isViewing,
	setClickTp = setClickTp,
	captureClickKey = captureClickKey,
	setFly = setFly,
	setNoclip = setNoclip,
	setInfJump = setInfJump,
	rejoin = rejoin,
	setFov = setFov,
	setGravity = setGravity,
	setFlyVertical = setFlyVertical,
	resetMovement = resetMovement,
	fetchFriends = fetchFriends,
	friendPresence = friendPresence,
	joinFriend = joinFriend,
	setAntivoid = setAntivoid,
	antivoidOn = function() return antivoidOn end,
	setEsp = setEsp,
	espOn = function() return vis.mode == "esp" end,
	setChams = setChams,
	chamsOn = function() return vis.mode == "chams" end,
	setTracers = setTracers,
	tracersOn = function() return tracersOn end,
	setTeamColors = setTeamColors,
	teamColorsOn = function() return useTeamColors end,
	setHitboxes = setHitboxes,
	hitboxesOn = function() return hitboxesOn end,
	friendPlayer = friendPlayer,
	isFriendsWith = isFriendsWith,
	unfriendPlayer = unfriendPlayer,
	hidePlayer = hidePlayer,
	unhidePlayer = unhidePlayer,
	hushPlayer = hushPlayer,
	unhushPlayer = unhushPlayer,
}

ctx.S = S
ctx.F = F
ctx.features = Features
return Features

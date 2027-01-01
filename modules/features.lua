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
	antislide = false,
	antisit = false,
	antiragdoll = false,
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
		ctx.ui.setFlyControlsVisible(v or S.airwalk)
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

-- ======================== Anti-slide / Anti-sit / Anti-ragdoll ========================
-- Anti-slide: kill leftover horizontal velocity when you are grounded with no move input, so a
-- high WalkSpeed or a reanimate clone does not keep sliding after you let go of the stick.
local function setAntislide(v)
	S.antislide = v
	ctx.cfg.antislide = v
	ctx.config.autosave()
end

-- Anti-sit: never stay seated. The per-frame loop also clears Sit; this pops you out at once.
local function setAntisit(v)
	S.antisit = v
	ctx.cfg.antisit = v
	ctx.config.autosave()
	if v then
		local hum = getHumanoid()
		if hum and hum.Sit then hum.Sit = false end
	end
end

-- Anti-ragdoll: disable the humanoid states a client-side ragdoll rides on, and keep PlatformStand
-- off. A server-authoritative ragdoll cannot be fully blocked from the client.
local ANTIRAGDOLL_STATES = { Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.FallingDown }
local function applyAntiragdoll(hum, on)
	if not hum then return end
	for _, st in ipairs(ANTIRAGDOLL_STATES) do
		pcall(function() hum:SetStateEnabled(st, not on) end)
	end
	if on then
		pcall(function() hum.PlatformStand = false end)
	end
end

local function setAntiragdoll(v)
	S.antiragdoll = v
	ctx.cfg.antiragdoll = v
	ctx.config.autosave()
	applyAntiragdoll(getHumanoid(), v)
end

-- A fresh Humanoid (respawn, or a reanimate character swap) resets its enabled states, so re-apply.
ctx.bind(LP.CharacterAdded, function(char)
	if not S.antiragdoll then return end
	local hum = char:WaitForChild("Humanoid", 5)
	if hum then applyAntiragdoll(hum, true) end
end)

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

-- Infinite jump. The mobile jump button does NOT fire UserInputService.JumpRequest for
-- the reanimate clone, so we also drive the jump off the controlled Humanoid's own Jump
-- property (set by every platform's control) and re-bind that watcher whenever the
-- character changes -- reanim swaps player.Character to the clone, which fires
-- CharacterAdded too.
local function doInfJump()
	if not S.infjump then return end
	local hum = getHumanoid()
	local root = getRoot()
	if hum then
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
	if root then
		local power = 50
		if hum then
			if hum.UseJumpPower then
				power = hum.JumpPower
			else
				local ok, v = pcall(function()
					return math.sqrt(2 * workspace.Gravity * hum.JumpHeight)
				end)
				if ok and v == v then power = v end -- v == v rejects NaN
			end
		end
		local vel = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(vel.X, power, vel.Z)
	end
end

-- Path 1: JumpRequest (works when not reanimated).
ctx.bind(UserInputService.JumpRequest, doInfJump)

-- Path 2: PC spacebar, independent of which character is controlled.
ctx.bind(UserInputService.InputBegan, function(input, gpe)
	if gpe or not S.infjump then return end
	if input.KeyCode == Enum.KeyCode.Space then doInfJump() end
end)

-- Path 3: the controlled Humanoid's Jump property. Every platform's control sets this
-- (PC space, mobile jump button), and it targets the reanim clone once player.Character
-- is the clone. Re-bound on each new character (respawn and reanim swap).
local jumpWatchConn
local function bindJumpWatch(char)
	if jumpWatchConn then jumpWatchConn:Disconnect(); jumpWatchConn = nil end
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 5)
	if not hum then return end
	jumpWatchConn = hum:GetPropertyChangedSignal("Jump"):Connect(function()
		if hum.Jump then doInfJump("Jump") end
	end)
end
bindJumpWatch(getChar())
ctx.bind(LP.CharacterAdded, bindJumpWatch)
ctx.onCleanup(function()
	if jumpWatchConn then jumpWatchConn:Disconnect(); jumpWatchConn = nil end
end)

-- Click / tap teleport: gives the player a "Click TP" tool (works with touch: equip it, then tap).
local mouse = LP:GetMouse()
local clickTool

local function safeTPTarget(hitCF)
	local pos = hitCF.Position
	local char = LP.Character
	local exclude = {}
	if char then table.insert(exclude, char) end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	params.FilterDescendantsInstances = exclude
	local down = workspace:Raycast(pos + Vector3.new(0, 5, 0), Vector3.new(0, -2000, 0), params)
	if down then
		return down.Position + Vector3.new(0, 3, 0)
	end
	local root = getRoot()
	if not root then return nil end
	local origin = root.Position
	local dir = (pos - origin)
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 1 then return nil end
	dir = dir.Unit
	local best = nil
	for dist = math.floor(dir.Magnitude), 10, -10 do
		local probe = origin + dir * dist
		local check = workspace:Raycast(probe + Vector3.new(0, 50, 0), Vector3.new(0, -2000, 0), params)
		if check then
			best = check.Position + Vector3.new(0, 3, 0)
			break
		end
	end
	if not best then
		if ctx.notify then
			ctx.notify("Click TP", "No solid ground found near that spot.", 2)
		end
	end
	return best
end

local function removeClickTool()
	if clickTool then
		clickTool:Destroy()
		clickTool = nil
	end
end

-- Teleports to the clicked point. Normally it lands on solid ground; with airwalk on it lands
-- exactly where you clicked and airwalk's floor moves there, so you can stand anywhere in the air.
-- Blocks placed by clicking mid-air with airwalk on. Only on your screen; others see you standing
-- in the air. The oldest goes once there are more than AIR_BLOCK_MAX, and all go when airwalk stops.
local AIR_BLOCK_MAX = 12
local airBlocks = {}
local function clearAirBlocks()
	for _, b in ipairs(airBlocks) do
		if b.Parent then b:Destroy() end
	end
	table.clear(airBlocks)
end
local function placeAirBlock(top)
	local b = Instance.new("Part")
	b.Name = "ChillzAirBlock"
	b.Size = Vector3.new(6, 1, 6)
	b.Anchored = true
	b.CanCollide = true
	b.CanTouch = false
	b.CastShadow = false
	b.Material = Enum.Material.SmoothPlastic
	b.Color = (ctx.C and ctx.C.accent) or Color3.fromRGB(90, 200, 160)
	b.Transparency = 0.45
	b.CFrame = CFrame.new(top - Vector3.new(0, 0.5, 0))
	b.Parent = workspace
	table.insert(airBlocks, b)
	while #airBlocks > AIR_BLOCK_MAX do
		local old = table.remove(airBlocks, 1)
		if old.Parent then old:Destroy() end
	end
end
ctx.onCleanup(clearAirBlocks)

local function clickTeleport()
	local root = getRoot()
	local hit = mouse.Hit
	if not (root and hit) then
		return
	end
	local dest
	if S.airwalk then
		if mouse.Target then
			dest = hit.Position + Vector3.new(0, 3, 0)
		else
			-- Clicked the sky: pick a spot along where you clicked, a bit past your character,
			-- and put a block there to stand on so you don't fall.
			local cam = workspace.CurrentCamera
			local ray = mouse.UnitRay
			if not (cam and ray) then return end
			local dist = math.min((root.Position - ray.Origin).Magnitude + 40, 300)
			local top = ray.Origin + ray.Direction * dist
			placeAirBlock(top)
			dest = top + Vector3.new(0, 3, 0)
		end
	else
		dest = safeTPTarget(hit)
	end
	if dest then
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.new(dest) * (root.CFrame - root.CFrame.Position)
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
		clickTeleport()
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
		clickTeleport()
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

-- ======================== Airwalk ========================
-- An invisible floor that follows you under your feet, so you can walk on air. The floor only
-- exists on your screen; your character standing on it is what others see. Up / down come from the
-- on-screen buttons (phones and PC) or E / Q. A teleport (click TP, goto, waypoints) moves the
-- floor to your new height.
local AIRWALK_SPEED = 24 -- studs per second while holding up / down
local air = { part = nil, conn = nil, y = nil, last = nil }

local function airBody()
	local R = ctx.reanim
	if R and R.is_reanimated and R.get_clone then
		local okR, on = pcall(R.is_reanimated)
		local clone = okR and on and R.get_clone(LP)
		local r = clone and clone:FindFirstChild("HumanoidRootPart")
		if r then
			return r, clone:FindFirstChildOfClass("Humanoid")
		end
	end
	return getRoot(), getHumanoid()
end

local function airFeet(root, hum)
	if hum and hum.RigType == Enum.HumanoidRigType.R15 then
		return hum.HipHeight + root.Size.Y / 2
	end
	return root.Size.Y / 2 + 2
end

local function airVertical()
	local v = F.flyVertical or 0
	if not UserInputService:GetFocusedTextBox() then
		if UserInputService:IsKeyDown(Enum.KeyCode.E) then v += 1 end
		if UserInputService:IsKeyDown(Enum.KeyCode.Q) then v -= 1 end
	end
	return math.clamp(v, -1, 1)
end

local function stopAirwalk()
	clearAirBlocks()
	if air.conn then air.conn:Disconnect() end
	if air.part then air.part:Destroy() end
	air.part, air.conn, air.y, air.last = nil, nil, nil, nil
end

local function setAirwalk(v)
	S.airwalk = v and true or false
	stopAirwalk()
	if ctx.ui and ctx.ui.setFlyControlsVisible then
		ctx.ui.setFlyControlsVisible(S.airwalk or S.fly)
	end
	if not S.airwalk then
		return
	end
	local p = Instance.new("Part")
	p.Name = "ChillzAirwalk"
	p.Size = Vector3.new(8, 1, 8)
	p.Anchored = true
	p.CanCollide = true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Parent = workspace
	air.part = p
	air.conn = RunService.Heartbeat:Connect(function(dt)
		local root, hum = airBody()
		if not (root and root.Parent) then
			return
		end
		local feet = root.Position.Y - airFeet(root, hum)
		-- First frame, or a teleport (a big jump in one frame): the floor goes to your new feet.
		if not air.y or (air.last and (root.Position - air.last).Magnitude > 12) then
			air.y = feet
		end
		air.last = root.Position
		if S.fly then
			air.y = feet -- flying: follow along, so you stay where you stop flying
			p.CFrame = CFrame.new(root.Position.X, -1e5, root.Position.Z)
			return
		end
		local dir = airVertical()
		if dir ~= 0 then
			air.y += dir * AIRWALK_SPEED * dt
		end
		-- Keep you on top: lift you if you sank below the floor (going up, or a laggy frame).
		if feet < air.y - 0.05 then
			local vel = root.AssemblyLinearVelocity
			root.CFrame = root.CFrame + Vector3.new(0, air.y - feet, 0)
			if vel.Y < 0 then
				root.AssemblyLinearVelocity = Vector3.new(vel.X, 0, vel.Z)
			end
		end
		p.CFrame = CFrame.new(root.Position.X, air.y - p.Size.Y / 2, root.Position.Z)
	end)
	ctx.notify("Airwalk", "On. Up / down buttons (or E / Q) change height. Click TP into the sky to drop a block there.", 4)
end

ctx.bind(LP.CharacterAdded, function()
	air.y, air.last = nil, nil
end)
ctx.onCleanup(stopAirwalk)

-- ======================== Antivoid ========================
local antivoidOn = false
local lastGroundCF = nil
local AV_GROUND_CHECK = 12 -- studs below root that still count as standing on ground
local AV_DROP = 50 -- teleport back once we fall this many studs below the last safe spot

local function avRaycastDown(from, dist, exclude)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	if exclude then params.FilterDescendantsInstances = exclude end
	return workspace:Raycast(from, Vector3.new(0, -dist, 0), params)
end

local function setAntivoid(v)
	antivoidOn = v
	if v then
		local root = getRoot()
		if root then lastGroundCF = root.CFrame end
	else
		lastGroundCF = nil
	end
end

local function antivoidTick()
	if not antivoidOn or S.fly then return end
	local root, hum = getRoot(), getHumanoid()
	if not root or not hum then return end
	-- Exclude every player body, the reanim clone AND your real puppet body from the ground ray.
	-- While reanimated you control an invisible clone and your visible real body follows it right
	-- under the controlled root, so the ray used to hit your own body and read "grounded" forever --
	-- antivoid then never fired. Excluding both makes the ray read the real floor (or the void).
	local exclude = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then exclude[#exclude + 1] = pl.Character end
	end
	local re = ctx.reanim
	if re then
		local okc, clone = pcall(function() return re.get_clone and re.get_clone(LP) end)
		if okc and typeof(clone) == "Instance" then exclude[#exclude + 1] = clone end
		local okr, realc = pcall(function() return re.get_real_character and re.get_real_character(LP) end)
		if okr and typeof(realc) == "Instance" then exclude[#exclude + 1] = realc end
	end

	-- Standing on solid ground and not falling -> remember this as the safe spot.
	local grounded = avRaycastDown(root.Position, AV_GROUND_CHECK, exclude) ~= nil
	local vy = 0
	pcall(function() vy = root.AssemblyLinearVelocity.Y end)
	local st = hum:GetState()
	local falling = st == Enum.HumanoidStateType.Freefall
		or st == Enum.HumanoidStateType.FallingDown
		or vy < -2
	if grounded and not falling then
		lastGroundCF = root.CFrame
		return
	end

	if not lastGroundCF then return end

	-- Primary (fixed height): catch once we have fallen AV_DROP studs below the last
	-- safe spot -- you fall a little first and can step/jump off edges normally.
	local droppedBelowSafe = root.Position.Y < (lastGroundCF.Position.Y - AV_DROP)
	-- Backstop (guarantee): the engine kills a character once it passes
	-- FallenPartsDestroyHeight, so always catch 50 studs above that floor. This means
	-- you can never actually die to the void even if the primary trigger is late.
	local floorY = -1e9
	pcall(function() floorY = workspace.FallenPartsDestroyHeight + 50 end)
	local nearKillFloor = root.Position.Y < floorY
	if droppedBelowSafe or nearKillFloor then
		root.CFrame = lastGroundCF + Vector3.new(0, 3, 0)
		pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
		hum:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

-- Main loop for persistent humanoid / noclip state
ctx.bind(RunService.Stepped, function(_, dt)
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
	if S.antisit and hum and hum.Sit then
		hum.Sit = false
	end
	if S.antiragdoll and hum then
		if hum.PlatformStand then hum.PlatformStand = false end
		local st = hum:GetState()
		if st == Enum.HumanoidStateType.Ragdoll or st == Enum.HumanoidStateType.FallingDown then
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
	if S.antislide and not S.fly and hum then
		local root = getRoot()
		-- Only while grounded with no movement input. FloorMaterial is Air in mid-air, so jumps and
		-- falls are left alone.
		if root and hum.MoveDirection.Magnitude < 0.05 and hum.FloorMaterial ~= Enum.Material.Air then
			-- Read the surface under us, excluding every player body, the reanim clone AND the real
			-- puppet body (the visible model that mirrors the clone). Without the puppet excluded the
			-- downward ray hits its CFrame-driven legs first, reads ~0 velocity, and mistakes a moving
			-- treadmill for static ground -- that is what jittered after a respawn re-enabled reanim.
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.IgnoreWater = true
			local exclude = {}
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl.Character then
					exclude[#exclude + 1] = pl.Character
				end
			end
			local re = ctx.reanim
			if re then
				local okc, clone = pcall(function()
					return re.get_clone and re.get_clone(LP)
				end)
				if okc and typeof(clone) == "Instance" then
					exclude[#exclude + 1] = clone
				end
				local okr, puppet = pcall(function()
					return re.get_real_character and re.get_real_character(LP)
				end)
				if okr and typeof(puppet) == "Instance" then
					exclude[#exclude + 1] = puppet
				end
			end
			params.FilterDescendantsInstances = exclude
			local hit = workspace:Raycast(root.Position, Vector3.new(0, -6, 0), params)
			local groundVel = Vector3.zero
			if hit and hit.Instance then
				local part = hit.Instance
				pcall(function() groundVel = part:GetVelocityAtPosition(root.Position) end)
				-- Anchored conveyor/surface-velocity parts report ~0 above but still carry you.
				if groundVel.Magnitude < 1e-3 and part.Anchored then
					pcall(function() groundVel = part.AssemblyLinearVelocity end)
				end
			end
			local groundSpeed2 = groundVel.X * groundVel.X + groundVel.Z * groundVel.Z
			local cur = root.AssemblyLinearVelocity
			if getgenv and getgenv().CHILLZ_AS_DEBUG then
				print(string.format(
					"[CHILLZ AS] ground=%.1f cur=%.1f hit=%s moving=%s",
					math.sqrt(groundSpeed2),
					math.sqrt(cur.X * cur.X + cur.Z * cur.Z),
					(hit and hit.Instance and hit.Instance.Name) or "nil",
					tostring(groundSpeed2 > 0.25)
				))
			end
			-- On a moving surface (treadmill/conveyor) the carry is intended: damping it fights the
			-- surface, and with reanim on it also fights the clone's own driver -- that is the jitter.
			-- Leave velocity completely alone there, and only kill leftover slide on static ground.
			if groundSpeed2 <= 0.25 and (cur.X * cur.X + cur.Z * cur.Z) > 0.25 then
				local decay = math.exp(-14 * math.clamp(dt, 0, 0.1))
				root.AssemblyLinearVelocity = Vector3.new(cur.X * decay, cur.Y, cur.Z * decay)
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

local hiddenTeams = {} -- [teamName] = true; players on these teams are skipped by ESP/Chams

local VIS_FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
local VIS_FONT_MED = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Medium)

local function visColor(plr)
	if plr.Team and LP.Team and plr.Team == LP.Team then
		return Color3.fromRGB(90, 220, 160)
	end
	local ok, isFriend = pcall(function() return LP:IsFriendsWith(plr.UserId) end)
	if ok and isFriend then return Color3.fromRGB(50, 190, 255) end
	return Color3.fromRGB(255, 80, 80)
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
	bb.Name = "CZ_E_" .. tostring(p.UserId)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(260, 52)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 4.0, 0)
	bb.Adornee = adornee
	bb.Parent = vis.folder

	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.AnchorPoint = Vector2.new(0.5, 1)
	pill.Position = UDim2.new(0.5, 0, 1, -2)
	pill.Size = UDim2.fromOffset(140, 42)
	pill.BackgroundColor3 = Color3.fromRGB(14, 15, 20)
	pill.BackgroundTransparency = 0.08
	pill.BorderSizePixel = 0
	pill.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = pill

	local rim = Instance.new("UIStroke")
	rim.Color = Color3.fromRGB(40, 44, 52)
	rim.Thickness = 1
	rim.Transparency = 0.4
	rim.Parent = pill

	local scale = Instance.new("UIScale")
	scale.Parent = pill

	-- accent bar on left
	local accentBar = Instance.new("Frame")
	accentBar.Name = "AccentBar"
	accentBar.Size = UDim2.new(0, 3, 1, -12)
	accentBar.Position = UDim2.new(0, 6, 0, 6)
	accentBar.BackgroundColor3 = visColor(p)
	accentBar.BorderSizePixel = 0
	accentBar.Parent = pill
	local abCorner = Instance.new("UICorner")
	abCorner.CornerRadius = UDim.new(0, 2)
	abCorner.Parent = accentBar

	-- avatar
	local avatar = Instance.new("ImageLabel")
	avatar.Name = "Avatar"
	avatar.AnchorPoint = Vector2.new(0, 0.5)
	avatar.Position = UDim2.new(0, 14, 0.5, -2)
	avatar.Size = UDim2.fromOffset(26, 26)
	avatar.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
	avatar.BorderSizePixel = 0
	avatar.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(p.UserId) .. "&w=48&h=48"
	avatar.Parent = pill

	local avCorner = Instance.new("UICorner")
	avCorner.CornerRadius = UDim.new(1, 0)
	avCorner.Parent = avatar

	local ring = Instance.new("UIStroke")
	ring.Color = visColor(p)
	ring.Thickness = 1.5
	ring.Parent = avatar

	-- name
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "Name"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Position = UDim2.fromOffset(46, 4)
	nameLabel.Size = UDim2.new(1, -56, 0, 15)
	nameLabel.FontFace = VIS_FONT
	nameLabel.TextSize = 12
	nameLabel.TextColor3 = Color3.fromRGB(230, 232, 240)
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = pill

	-- distance
	local subLabel = Instance.new("TextLabel")
	subLabel.Name = "Sub"
	subLabel.BackgroundTransparency = 1
	subLabel.Position = UDim2.fromOffset(46, 19)
	subLabel.Size = UDim2.new(1, -56, 0, 12)
	subLabel.FontFace = VIS_FONT_MED
	subLabel.TextSize = 10
	subLabel.TextColor3 = Color3.fromRGB(120, 124, 135)
	subLabel.TextXAlignment = Enum.TextXAlignment.Left
	subLabel.Parent = pill

	-- health bar
	local track = Instance.new("Frame")
	track.Name = "Health"
	track.Position = UDim2.fromOffset(46, 33)
	track.Size = UDim2.new(1, -56, 0, 3)
	track.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
	track.BorderSizePixel = 0
	track.Parent = pill

	local tCorner = Instance.new("UICorner")
	tCorner.CornerRadius = UDim.new(1, 0)
	tCorner.Parent = track

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(90, 220, 160)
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
	entry.accentBar = accentBar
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
	if entry.accentBar then entry.accentBar.BackgroundColor3 = col end
	entry.fill.Size = UDim2.fromScale(hp, 1)
	entry.fill.BackgroundColor3 = hp > 0.6 and Color3.fromRGB(90, 220, 160) or hp > 0.3 and Color3.fromRGB(255, 180, 70) or Color3.fromRGB(255, 85, 85)
	entry.scale.Scale = math.clamp(1 - (dist - 40) / 400, 0.6, 1)
	local fade = math.clamp((dist - 80) / 500, 0, 0.5)
	entry.pill.BackgroundTransparency = 0.08 + fade
	entry.rim.Transparency = 0.4 + fade * 0.4
	entry.nameLabel.TextTransparency = fade
	entry.subLabel.TextTransparency = fade
	entry.avatar.ImageTransparency = fade
	entry.avatar.BackgroundTransparency = fade
	entry.ring.Transparency = fade
	if entry.accentBar then entry.accentBar.BackgroundTransparency = fade end
	entry.track.BackgroundTransparency = fade
	entry.fill.BackgroundTransparency = fade
end

local function visEnsure(p)
	if p == LP then return end
	if p.Team and hiddenTeams[p.Team.Name] then visDestroyEntry(p); return end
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

-- Hide teams: skip ESP/Chams for chosen teams. listTeams() feeds the panel's "Hide teams" list.
local function setTeamHidden(name, hidden)
	if hidden then hiddenTeams[name] = true else hiddenTeams[name] = nil end
	if vis.mode ~= "off" then visRefresh() end
end
local function isTeamHidden(name)
	return hiddenTeams[name] == true
end
local function listTeams()
	local out, seen = {}, {}
	local teamsOk, teamsSvc = pcall(function() return game:GetService("Teams") end)
	if teamsOk and teamsSvc then
		for _, t in ipairs(teamsSvc:GetTeams()) do
			if not seen[t.Name] then
				seen[t.Name] = true
				out[#out + 1] = { name = t.Name, color = t.TeamColor.Color }
			end
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Team and not seen[p.Team.Name] then
			seen[p.Team.Name] = true
			out[#out + 1] = { name = p.Team.Name, color = p.Team.TeamColor.Color }
		end
	end
	return out
end

-- Hitboxes: BoxHandleAdornment around each player, yours included. Refreshed twice a second so
-- players who join or respawn get one too. Your own box sits on your real body's root (the one the
-- game hits), which is not the reanimate body you see while reanimated.
local hitboxesOn = false
local hitboxFolder = nil
local hitboxLoop = nil
local HITBOX_SIZE = Vector3.new(4.5, 6.5, 3.2)

local function hitboxRootOf(p)
	local char = p.Character
	if p == LP then
		local R = ctx.reanim
		if R and R.is_reanimated and R.get_real_character then
			local ok, on = pcall(R.is_reanimated)
			local real = ok and on and R.get_real_character(LP)
			if real then char = real end
		end
	end
	return visRoot(char)
end

local function refreshHitboxes()
	if not hitboxFolder then return end
	local keep = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local root = hitboxRootOf(p)
		if root then
			local name = "hb_" .. p.UserId
			keep[name] = true
			local box = hitboxFolder:FindFirstChild(name)
			if not box then
				box = Instance.new("BoxHandleAdornment")
				box.Name = name
				box.AlwaysOnTop = true
				box.ZIndex = 1
				box.Size = HITBOX_SIZE
				box.Transparency = 0.52
				box.Parent = hitboxFolder
			end
			if box.Adornee ~= root then box.Adornee = root end
			box.Color3 = p == LP and ((ctx.C and ctx.C.accent) or Color3.fromRGB(90, 200, 160)) or visColor(p)
		end
	end
	for _, box in ipairs(hitboxFolder:GetChildren()) do
		if not keep[box.Name] then box:Destroy() end
	end
end

local function setHitboxes(v)
	hitboxesOn = v
	if hitboxLoop then hitboxLoop:Disconnect(); hitboxLoop = nil end
	if v then
		if not hitboxFolder then
			hitboxFolder = Instance.new("Folder")
			hitboxFolder.Name = "CHILLZ_Hitboxes"
			hitboxFolder.Parent = game:GetService("CoreGui")
		end
		refreshHitboxes()
		local acc = 0
		hitboxLoop = RunService.Heartbeat:Connect(function(dt)
			acc += dt
			if acc < 0.5 then return end
			acc = 0
			pcall(refreshHitboxes)
		end)
	else
		if hitboxFolder then hitboxFolder:Destroy(); hitboxFolder = nil end
	end
end
ctx.onCleanup(function()
	if hitboxLoop then hitboxLoop:Disconnect(); hitboxLoop = nil end
	if hitboxFolder then hitboxFolder:Destroy(); hitboxFolder = nil end
end)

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
local hushedPlayers = {}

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

-- Pair actions: Hyperion's WeldEngine (modules/weld_engine.lua) pins your body to the target with
-- PhysicsRepRootPart so other players see no trailing; emotes play through Reanimate.
local pair = {
	target = nil, actionId = nil, mode = nil, gen = 0, active = false, welded = false,
	conns = {}, watch = nil, reanimOwned = false, reanimBusy = false, saved = nil, glue = nil,
	origC0 = {}, animScript = nil, animWas = nil, offsetFn = nil, buddyTracks = nil,
}
local stopPairAction

local EMOTE_BASE = "https://raw.githubusercontent.com/aphesari1-spec/CHILLZ-ADMIN/refs/heads/claude/dreamy-meitner-gsnrai/"

local PAIR_EMOTES = {
	kiss = "emotes/library/kiss_kiss.lua",
	hug = "emotes/library/hug.lua",
	back_hug = "emotes/library/sharp_hug.lua",
	quick_kiss = "emotes/library/kiss_kiss.lua",
	quick_hug = "emotes/library/hug_intro.lua",
	piggyback = "emotes/library/Astros_Carry_Bounce.lua",
	piggyback2 = "emotes/library/Astros_carry_bounce_f.lua",
	backpack = "emotes/library/Astros_Carry_Bounce.lua",
	carry = "emotes/library/Astros_Carry_Bounce.lua",
	carry_high = "emotes/library/Astros_Bring_her_up.lua",
	shoulder_sit = "emotes/library/Sit_On_it.lua",
	sit_on_head = "emotes/library/Sit_On_it.lua",
	headstand = "emotes/library/Special_Handstand.lua",
	orbit = "emotes/library/Uni's_Spinner.lua",
	spin = "emotes/library/Floor_Spin.lua",
	upside_down = "emotes/library/Upside_Down_Shocked.lua",
	cross = "emotes/library/Astros_cross_legs_missionary.lua",
	ghost = "emotes/library/ghost_dive_2.lua",
	block_view = "emotes/library/Astros_pose.lua",
	block_jump = "emotes/library/Astros_pose.lua",
	headbutt = "emotes/library/Meat_Slap_Slow.lua",
	slap = "emotes/library/Meat_Slap_Slow.lua",
	jumpscare = "emotes/library/ghost_flip.lua",
	licking = "emotes/library/Astros_give_blowjob.lua",
	sucking = "emotes/library/Astros_blowjob_2.lua",
	suck_it = "emotes/library/Astros_blowjob_3.lua",
	facefuck = "emotes/library/Astros_blowjob_4.lua",
	backshots = "emotes/library/Astros_doggy_hump.lua",
	backshots2 = "emotes/library/Astros_Doggy_2.lua",
	doggy = "emotes/library/Astro_Doggy.lua",
	lay = "emotes/library/Astros_lay.lua",
	spread = "emotes/library/Astros_Open_Those_Legs.lua",
	thrust = "emotes/library/6sydeney_thrust_up.lua",
}

local weldEngine = nil
local function getWeldEngine()
	if weldEngine then return weldEngine end
	local ok, res = pcall(function()
		return ctx.loadFactory("modules/weld_engine.lua")()
	end)
	if not ok or type(res) ~= "table" then
		ctx.notify("Pair", "WeldEngine failed to load: " .. tostring(res), 3)
		return nil
	end
	weldEngine = res
	-- WeldEngine's own limb pin freezes each loose limb at the spot it had 1.2 s after the
	-- ragdoll started, every frame. Reanimate places those same limbs every frame for the pose,
	-- so the two fought: for other players your limbs flickered between the two spots (the
	-- "teleporting in a small radius") and an arm could stay stretched out. Reanimate does the
	-- limbs; WeldEngine only pins the root.
	res.config.noLagPin = false
	res.config.onNotify = function(title, message)
		ctx.notify(title, message, 2)
	end
	ctx.onCleanup(function()
		pcall(res.destroy)
	end)
	return res
end

local function isReanimated()
	local R = ctx.reanim
	return R ~= nil and R.is_reanimated ~= nil and R.is_reanimated() == true
end

-- While reanimated, LP.Character is the clone and the real body is welded to the clone root.
local function pairRoots()
	local roots = {}
	local r = getRoot()
	if r then roots[1] = r end
	local R = ctx.reanim
	local real = R and R.get_real_character and R.get_real_character(LP)
	local rr = real and real:FindFirstChild("HumanoidRootPart")
	if rr and rr ~= r then roots[#roots + 1] = rr end
	return roots
end

-- The body others see and emotes move: the real character while reanimated.
local function pairBody()
	local R = ctx.reanim
	if isReanimated() and R.get_anim_body then
		local body = R.get_anim_body(LP)
		if body then return body end
	end
	return getChar()
end

-- Some reanimate scripts (Veritas, for one) protect their emotes by moving the real root part
-- (and head) far away and keeping it moving, while the limbs everyone sees stay in place. Anything
-- that follows the root then flies off into the sky. When a player's root is further than
-- PARKED_ROOT studs from their torso, pair actions and buddy go by the torso instead.
local PARKED_ROOT = 6
local function visibleTorso(c)
	return c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso")
end
local function rootParked(c)
	local hrp = c:FindFirstChild("HumanoidRootPart")
	local torso = visibleTorso(c)
	return hrp and torso and torso:IsA("BasePart") and (hrp.Position - torso.Position).Magnitude > PARKED_ROOT
end
-- The part of a character to attach to: their root, or their torso when the root is parked.
local function pairAnchorPart(c)
	if not c then return nil end
	if rootParked(c) then return visibleTorso(c) end
	return c:FindFirstChild("HumanoidRootPart")
end

local function pairTargetRoot()
	local t = pair.target
	local c = t and t.Parent and t.Character
	return c and (pair.anchorPart and pair.anchorPart.Parent == c and pair.anchorPart or pairAnchorPart(c))
end

-- Where you sit relative to the part you're attached to. Normally that's their root, which stays
-- upright. When their root is parked and you're held to their torso instead, the torso tilts and
-- lies down with their emote; following that tilt would lay your whole body over on top of the
-- pose buddy copies. So on a torso only its position and the way it faces are followed, and you
-- are lowered by the torso's height above the root, as if attached to their root.
local function pairLocalOffset(part)
	local f = pair.offsetFn
	local base = CFrame.identity
	if f then
		local ok, off = pcall(f, CFrame.identity)
		if ok and typeof(off) == "CFrame" then base = off end
	end
	if not (part and part.Parent) or part.Name == "HumanoidRootPart" then return base end
	local cf = part.CFrame
	local flat = cf.LookVector * Vector3.new(1, 0, 1)
	local yaw
	if flat.Magnitude > 0.3 then
		yaw = math.atan2(-flat.X, -flat.Z)
		pair.anchorYaw = yaw
	else
		yaw = pair.anchorYaw or 0 -- lying flat: keep the last way they faced
	end
	local level = CFrame.new(cf.Position) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, -(pair.torsoLift or 1.2), 0)
	return cf:Inverse() * level * base
end

-- Camera while attached: it follows you normally, but when their emote carries you far away it
-- stays where you were, and comes back when you return (or after 10 seconds away).
local PAIR_CAM_RANGE = 15
local function pairCamAnchor()
	local tr = pairTargetRoot()
	if not tr then return nil end
	local pos = (tr.CFrame * pairLocalOffset(tr)).Position
	local now = os.clock()
	local home = pair.camHome
	if not home or (pos - home).Magnitude < PAIR_CAM_RANGE
		or (pair.camAwaySince and now - pair.camAwaySince > 10) then
		pair.camHome, pair.camAwaySince = pos, nil
	else
		pair.camAwaySince = pair.camAwaySince or now
	end
	return pair.camHome
end

local GHOST_STRIP = { "LuaSourceContainer", "JointInstance", "WeldConstraint", "Constraint", "BodyMover", "ForceField", "Sound", "Animator" }

-- Local-only copy of the real body. Each frame its parts take the real body's limb CFrames, so it
-- shows whatever moves the real body (emote keyframes, copied animations) without reading joints.
local function buildGhost(body)
	local tagged, unarchived = {}, {}
	for _, d in body:GetDescendants() do
		if not d.Archivable then
			unarchived[#unarchived + 1] = d
			d.Archivable = true
		end
		if d:IsA("BasePart") then
			tagged[#tagged + 1] = d
			d:SetAttribute("ChillzGhostSrc", #tagged)
		end
	end
	local bodyArchivable = body.Archivable
	body.Archivable = true
	local ok, ghost = pcall(body.Clone, body)
	body.Archivable = bodyArchivable
	for _, d in unarchived do d.Archivable = false end
	for _, p in tagged do p:SetAttribute("ChillzGhostSrc", nil) end
	if not ok or not ghost then return nil end
	for _, d in ghost:GetDescendants() do
		for _, cls in GHOST_STRIP do
			if d:IsA(cls) then pcall(d.Destroy, d); break end
		end
	end
	local map = {}
	for _, d in ghost:GetDescendants() do
		if d:IsA("BasePart") then
			local src = tagged[d:GetAttribute("ChillzGhostSrc") or 0]
			d:SetAttribute("ChillzGhostSrc", nil)
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			if src then map[src] = d end
		elseif d:IsA("Humanoid") then
			d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end
	ghost.Name = "ChillzPairView"
	ghost.Parent = workspace
	return ghost, map
end

local function sweepPairViews()
	for _, m in workspace:GetChildren() do
		if m.Name == "ChillzPairView" and m:IsA("Model") then pcall(m.Destroy, m) end
	end
end

-- Our Reanimate welds the clone root to the real root (PuppetRoot) and keeps the clone invisible.
-- WeldEngine's reanimate mode (_G.__HYPERION_REANIM_ACTIVE) wants two separate bodies: it pins the
-- real body in relative space and holds the clone at the world pose for the camera. So while a pair
-- runs the weld is off, the real body (parked near the origin on your screen) is hidden, and a local
-- ghost of it is drawn at the world pose.
local function startReanimGlue()
	if not isReanimated() then return end
	local R = ctx.reanim
	local clone = R.get_clone and R.get_clone(LP)
	local real = R.get_real_character and R.get_real_character(LP)
	local realRoot = real and real:FindFirstChild("HumanoidRootPart")
	if not (clone and realRoot) then return end
	local g = { hidden = {}, realRoot = realRoot, cloneHum = clone:FindFirstChildOfClass("Humanoid") }
	local cRoot = clone:FindFirstChild("HumanoidRootPart")
	local puppet = cRoot and cRoot:FindFirstChild("PuppetRoot")
	if puppet and puppet:IsA("JointInstance") then
		g.puppet, g.puppetWas = puppet, puppet.Enabled
		puppet.Enabled = false
	end
	for _, d in real:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then g.hidden[#g.hidden + 1] = d end
	end
	for _, d in clone:GetDescendants() do
		if d:IsA("Decal") then g.hidden[#g.hidden + 1] = d end
	end
	pcall(RunService.UnbindFromRenderStep, RunService, "ChillzPairView")
	sweepPairViews()
	local okG, ghost, map = pcall(buildGhost, real)
	if okG and ghost then g.ghost, g.map = ghost, map end
	RunService:BindToRenderStep("ChillzPairView", Enum.RenderPriority.Camera.Value + 2, function()
		for _, p in g.hidden do
			p.LocalTransparencyModifier = 1
		end
		local tr = pairTargetRoot()
		if not (g.map and tr and pair.offsetFn and realRoot.Parent) then return end
		local toWorld = tr.CFrame * pairLocalOffset(tr) * realRoot.CFrame:Inverse()
		for src, dst in g.map do
			if src.Parent then dst.CFrame = toWorld * src.CFrame end
		end
	end)
	_G.__HYPERION_REANIM_ACTIVE = true
	pair.glue = g
end

local function stopReanimGlue()
	_G.__HYPERION_REANIM_ACTIVE = nil
	pcall(RunService.UnbindFromRenderStep, RunService, "ChillzPairView")
	local g = pair.glue
	pair.glue = nil
	sweepPairViews()
	if not g then return end
	if g.ghost then pcall(function() g.ghost:Destroy() end) end
	for _, p in g.hidden do
		if p.Parent then p.LocalTransparencyModifier = 0 end
	end
	if g.puppet and g.puppet.Parent then g.puppet.Enabled = g.puppetWas end
	-- WeldEngine.detach re-enables the Dead state that Reanimate turns off on the clone.
	if g.cloneHum and g.cloneHum.Parent then
		pcall(g.cloneHum.SetStateEnabled, g.cloneHum, Enum.HumanoidStateType.Dead, false)
	end
end

-- Reanimate is shared by every pair action: the first action that needs it turns it on, switching
-- actions keeps it on, and it only turns off a moment after the last action stops. Spam clicking
-- never toggles it back and forth.
local PAIR_REANIM_LINGER = 0.4

local function ensurePairReanim()
	local R = ctx.reanim
	if not R then return false end
	while pair.reanimBusy do task.wait() end
	if isReanimated() then return true end
	pair.reanimBusy = true
	local ok, res = pcall(R.reanimate, true)
	if ok and res == "Already active" then
		pair.reanimBusy = false
		return true
	end
	if not ok or (type(res) == "string" and res ~= "") then
		pair.reanimBusy = false
		ctx.notify("Pair", "Reanimate failed: " .. tostring(res), 2)
		return false
	end
	pair.reanimOwned = true
	task.wait(0.3)
	pair.reanimBusy = false
	return isReanimated()
end

-- Turns reanimate off where you are now. Between letting go and this, you walk with the reanimate
-- body while your real body can stay at the spot you let go (next to the target); switching off
-- would then drop you back there. So the real body is moved to the reanimate body first, and your
-- character again right after reanimate hands it back.
local function dereanimHere()
	local R = ctx.reanim
	if R.protect_hold then pcall(R.protect_hold, "dereanim", true) end
	local clone = R.get_clone and R.get_clone(LP)
	local cRoot = clone and clone:FindFirstChild("HumanoidRootPart")
	local cf = cRoot and cRoot.CFrame
	if cf then
		local real = R.get_real_character and R.get_real_character(LP)
		local rRoot = real and real:FindFirstChild("HumanoidRootPart")
		if rRoot then
			local delta = cf * rRoot.CFrame:Inverse()
			for _, d in real:GetDescendants() do
				if d:IsA("BasePart") then
					d.CFrame = delta * d.CFrame
					d.AssemblyLinearVelocity = Vector3.zero
				end
			end
		end
	end
	pcall(R.reanimate, false)
	if not cf then return end
	-- Reanimate may put the body back over a couple of frames; hold the spot briefly.
	for _ = 1, 6 do
		local root = getRoot()
		if root and (root.Position - cf.Position).Magnitude > 3 then
			root.CFrame = cf
			root.AssemblyLinearVelocity = Vector3.zero
		end
		task.wait()
	end
end

local function scheduleDereanim()
	if not pair.reanimOwned then return end
	local gen = pair.gen
	task.delay(PAIR_REANIM_LINGER, function()
		if pair.gen ~= gen or pair.target or pair.reanimBusy or not pair.reanimOwned then return end
		pair.reanimOwned = false
		if isReanimated() and ctx.reanim then dereanimHere() end
	end)
end

local function freezePairHumanoid()
	if pair.saved then return end
	local char = getChar()
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	pair.saved = { hum = hum, ws = hum.WalkSpeed, jp = hum.JumpPower, jh = hum.JumpHeight, rotate = hum.AutoRotate }
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	hum.JumpHeight = 0
	hum.AutoRotate = false
end

local function restorePairHumanoid()
	local s = pair.saved
	pair.saved = nil
	if s and s.hum.Parent then
		s.hum.WalkSpeed, s.hum.JumpPower, s.hum.JumpHeight, s.hum.AutoRotate = s.ws, s.jp, s.jh, s.rotate
	end
end

-- Where to leave you when an attach ends: upright, level with the target and at least 4 studs
-- from them. Most offsets overlap the target's body (hug, piggyback, carry high). Letting go
-- inside it makes physics push the two bodies apart, which flips you over or flings you.
-- Distance from a character's HumanoidRootPart center down to the floor it stands on, read from
-- its rig: R15 stands HipHeight below the root's bottom face, R6 on its legs below the torso.
-- Taller avatars (longer legs) have a larger value.
local function pairGroundDepth(char)
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not (root and hum) then
		return nil
	end
	if hum.RigType == Enum.HumanoidRigType.R15 then
		return hum.HipHeight + root.Size.Y / 2
	end
	local leg = char:FindFirstChild("Left Leg") or char:FindFirstChild("Right Leg")
	return root.Size.Y / 2 + (leg and leg.Size.Y or 2)
end

-- How far to move your root up (or down) from the target's root height so your feet stand on the
-- same ground as theirs. Offsets are measured from the target's root, which sits higher on a taller
-- avatar, so without this you float next to a taller player and sink into the ground next to a
-- shorter one.
local function pairHeightShift(plr)
	local mine = pairGroundDepth(LP.Character)
	local theirs = pairGroundDepth(plr and plr.Character)
	if not (mine and theirs) then
		return 0
	end
	return math.clamp(mine - theirs, -8, 8)
end

local function pairSafeCFrame()
	local tr = pairTargetRoot()
	if not tr then return nil end
	local tcf = tr.CFrame
	local goal = tcf * pairLocalOffset(tr)
	local flat = (goal.Position - tcf.Position) * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.5 then flat = tcf.LookVector * Vector3.new(-1, 0, -1) end
	if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, 1) end
	-- Level with the target's feet, not their root, so you don't land inside the ground next to a
	-- shorter player (that flings you) or drop from a height next to a taller one.
	local pos = tcf.Position + flat.Unit * math.max(flat.Magnitude, 4)
		+ Vector3.new(0, pairHeightShift(pair.target), 0)
	local look = goal.LookVector * Vector3.new(1, 0, 1)
	if goal.UpVector.Y < 0.5 or look.Magnitude < 0.1 then
		look = (tcf.Position - pos) * Vector3.new(1, 0, 1)
	end
	return CFrame.lookAt(pos, pos + look.Unit)
end

local function placePairRoots(cf, roots)
	for _, r in roots do
		if r and r.Parent then
			r.CFrame = cf
			r.AssemblyLinearVelocity = Vector3.zero
			r.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

-- Reanimate's emote protection parks your real root far away; the weld needs that root, so the
-- protection pauses for as long as you're attached.
local function pairProtectHold(on)
	local R = ctx.reanim
	if R and R.protect_hold then pcall(R.protect_hold, "pair", on) end
end

local function startPairWeld(plr)
	local WE = getWeldEngine()
	if not WE then return false end
	pairProtectHold(true)
	startReanimGlue()
	-- In reanimate mode startReanimGlue draws the local view, so WeldEngine's own ghost is not needed.
	WE.config.ghostView = pair.glue == nil
	-- The offset is read every frame, so switching actions on the same player keeps this weld.
	-- Height of your own torso above your root, to sit right when held to their torso.
	do
		local body = getChar()
		local R = ctx.reanim
		if isReanimated() and R and R.get_clone then body = R.get_clone(LP) or body end
		local myRoot = body and body:FindFirstChild("HumanoidRootPart")
		local myTorso = body and (body:FindFirstChild("UpperTorso") or body:FindFirstChild("Torso"))
		pair.torsoLift = (myRoot and myTorso) and (myTorso.Position.Y - myRoot.Position.Y) or 1.2
	end
	pair.camHome, pair.camAwaySince, pair.anchorYaw = nil, nil, nil
	WE.attachSession(plr, function(c)
		local part = pairAnchorPart(c)
		pair.anchorPart = part
		return part
	end, function()
		return pairLocalOffset(pair.anchorPart)
	end, nil, function()
		WE.camAnchor = pairCamAnchor
	end)
	WE.camAnchor = pairCamAnchor
	pair.welded = true
	pair.active = true
	local nextCheck = 0
	pair.watch = RunService.Heartbeat:Connect(function()
		local t = pair.target
		if not (t and t.Parent) or (pair.glue and not isReanimated()) then
			stopPairAction()
			return
		end
		-- Their root can start or stop being parked mid-action (an emote turning the protection on
		-- or off). Twice a second, move the weld to the part that is actually where they are.
		local now = os.clock()
		if now < nextCheck then return end
		nextCheck = now + 0.5
		local c = t.Character
		local want = c and pairAnchorPart(c)
		if want and want ~= pair.anchorPart and WE._doAttach then
			pcall(WE._doAttach)
		end
	end)
	return true
end

local function releasePairWeld()
	if pair.watch then
		pcall(function() pair.watch:Disconnect() end)
		pair.watch = nil
	end
	if pair.welded then
		pair.welded = false
		local safe = pairSafeCFrame()
		local g = pair.glue
		-- WeldEngine writes the world CFrame back before it clears the pin. Both bodies then move
		-- to the safe spot, and only after that does the PuppetRoot weld join them again.
		if weldEngine then pcall(weldEngine.detach) end
		if safe then
			local roots = pairRoots()
			if g and g.realRoot then roots[#roots + 1] = g.realRoot end
			placePairRoots(safe, roots)
		end
	end
	stopReanimGlue()
	pairProtectHold(false)
end

local function pairSnapTo(offsetFn)
	local tr = pairTargetRoot()
	if not tr then
		ctx.notify("Pair", "Target not found", 2)
		return false
	end
	local cf = offsetFn(tr.CFrame)
	for _, r in pairRoots() do
		r.CFrame = cf
		r.AssemblyLinearVelocity = Vector3.zero
		r.AssemblyAngularVelocity = Vector3.zero
	end
	pair.active = true
	return true
end

-- Buddy plays the target's own animation tracks on the body others see, kept in sync with theirs.
-- Roblox replicates those to everyone directly. When the target has no tracks playing (for example
-- a keyframe emote), their joint poses are copied instead.
-- Reanimate's rig reader (the one its mimic uses). It rebuilds a player's joints from their
-- actual limb positions, so it still works when their body is loose because they are reanimated
-- and their own script is moving the limbs (their animation tracks then show only the idle or walk
-- underneath, not the emote others see). Loaded on first use; nil if it fails to load.
local buddyK, buddyKTried = nil, false
local function getBuddyK()
	if not buddyKTried then
		buddyKTried = true
		local ok, res = pcall(function()
			return ctx.loadFactory("modules/reanim_keyframes.lua")()
		end)
		if ok and type(res) == "table" and res.rig and res.pose and res.rigid then
			buddyK = res
		end
	end
	return buddyK
end

-- Upright, yaw-only frame of a rig's root: their HumanoidRootPart when it is still attached or
-- standing, otherwise rebuilt from the torso (same rule as reanimate's mimic).
local function buddyAnchor(K, char, rig)
	local root = rig.root
	if not (root and root.p1 and root.p1.Parent == char) then return nil end
	-- Measure their pose from the part the weld holds you to (their HumanoidRootPart). When a
	-- reanimated emote turns their body, only their limbs turn, so measuring from that part keeps
	-- the turn. Measuring from their torso would cancel it out, and you'd keep facing the same way.
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp and rootParked(char) then hrp = nil end -- parked far away: measure from their body
	if not (hrp and hrp:IsA("BasePart")) then
		hrp = root.p0
		if not (hrp and hrp.Parent == char and K.rigid(root)) then
			hrp = K.upright and K.upright(char, rig) or nil
		end
	end
	local cf = hrp and hrp.CFrame or (root.p1.CFrame * root.c1 * root.c0:Inverse())
	local _, _, _, r00, _, r02, _, _, _, r20, _, r22 = cf:GetComponents()
	local sn, cs = r02 - r20, r00 + r22
	local yaw = sn * sn + cs * cs > 0.04 and math.atan2(sn, cs) or select(2, cf:ToOrientation())
	return CFrame.new(cf.Position) * CFrame.Angles(0, yaw, 0)
end

-- How far (studs) a reanimated target's emote may move their torso from their root and still be
-- copied. Some emotes send the body thousands of studs away; past this it's treated as broken data.
local BUDDY_FOLLOW = 50000

local function startBuddyPose(plr)
	local body = pairBody()
	if not body then return end
	local R = ctx.reanim
	if R and R.stop_animation then pcall(R.stop_animation) end
	local motors = {}
	for _, d in body:GetDescendants() do
		if d:IsA("Motor6D") and d.Part1 then
			motors[d.Part1.Name] = d
			pair.origC0[d] = d.C0
		end
	end
	local animScript = body:FindFirstChild("Animate")
	if animScript then
		pair.animScript, pair.animWas = animScript, animScript.Enabled
		animScript.Enabled = false
	end
	local hum = body:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, t in animator:GetPlayingAnimationTracks() do t:Stop(0) end
	end
	local mine, failed = {}, {}
	pair.buddyTracks = mine
	local jointMode = false
	local tChar, tMotors, tAnimator = nil, {}, nil
	local rig, rigChar, rigAt = nil, nil, 0
	pair.conns[#pair.conns + 1] = RunService.Heartbeat:Connect(function()
		local c = plr.Character
		if not c then return end
		if c ~= tChar then
			tChar, tMotors = c, {}
			for _, d in c:GetDescendants() do
				if d:IsA("Motor6D") then tMotors[#tMotors + 1] = d end
			end
			local th = c:FindFirstChildOfClass("Humanoid") or c:FindFirstChildOfClass("AnimationController")
			tAnimator = th and th:FindFirstChildOfClass("Animator")
		end
		-- A reanimated target: copy where their limbs really are instead of their tracks.
		local K = getBuddyK()
		if K then
			local now = os.clock()
			if c ~= rigChar or now - rigAt > 1 then
				rigChar, rigAt = c, now
				local okR, r = pcall(K.rig, c)
				rig = okR and r or nil
			end
		end
		local loose = false
		if K and rig and rig.root then
			local n = K.rigid(rig.root) and 0 or 2
			for _, j in rig.joints do
				if not K.rigid(j) then n += 1 end
			end
			loose = n >= 2
		end
		if loose then
			for _, m in mine do
				if m.IsPlaying then m:Stop(0.1) end
			end
			jointMode = true
			for _, j in rig.joints do
				local m = motors[j.name]
				local c0 = m and pair.origC0[m]
				if c0 then
					local ok, t = pcall(K.pose, j)
					if ok and t then m.C0 = c0 * t end
				end
			end
			local rr = rig.root
			local m = rr.p1 and motors[rr.name]
			local c0 = m and pair.origC0[m]
			local ref = c0 and buddyAnchor(K, c, rig)
			if ref then
				local t = (ref * rr.c0):Inverse() * (rr.p1.CFrame * rr.c1)
				-- Copy where their emote moves their body (lying down, jumping, flipping), not just
				-- its lean and turn. This moves your torso through its joint, so your root, and the
				-- weld holding it to them, stay where they are. A torso further than BUDDY_FOLLOW
				-- studs from their root means their root is parked somewhere else, not an emote:
				-- then only the lean and turn are copied.
				if t.Position.Magnitude > BUDDY_FOLLOW then t = t - t.Position end
				m.C0 = c0 * t
			end
			return
		end
		local live, any = {}, false
		if animator and tAnimator and tAnimator.Parent then
			for _, t in tAnimator:GetPlayingAnimationTracks() do
				local id = t.Animation and t.Animation.AnimationId
				if id and id ~= "" and not failed[id] then
					any = true
					live[id] = true
					local m = mine[id]
					if not m then
						local a = Instance.new("Animation")
						a.AnimationId = id
						local ok, tr = pcall(animator.LoadAnimation, animator, a)
						if ok and tr then
							tr.Priority = t.Priority
							tr.Looped = t.Looped
							mine[id], m = tr, tr
						else
							failed[id] = true
						end
					end
					if m then
						if not m.IsPlaying then m:Play(0.1, t.WeightTarget, t.Speed) end
						if m.Speed ~= t.Speed then m:AdjustSpeed(t.Speed) end
						if math.abs(m.WeightTarget - t.WeightTarget) > 0.01 then m:AdjustWeight(t.WeightTarget, 0.1) end
						if m.Length > 0 and math.abs(m.TimePosition - t.TimePosition) > 0.15 then
							m.TimePosition = t.TimePosition
						end
					end
				end
			end
		end
		for id, m in mine do
			if not live[id] and m.IsPlaying then m:Stop(0.1) end
		end
		if any then
			if jointMode then
				jointMode = false
				for m, c0 in pair.origC0 do
					if m.Parent then m.C0 = c0 end
				end
			end
			return
		end
		jointMode = true
		for _, d in tMotors do
			local p0, p1 = d.Part0, d.Part1
			local m = p1 and motors[p1.Name]
			local c0 = m and pair.origC0[m]
			if p0 and c0 then
				m.C0 = c0 * ((p0.CFrame * d.C0):Inverse() * (p1.CFrame * d.C1))
			end
		end
	end)
end

-- Stops the emote or buddy pose of the current action but keeps the weld.
local function endPairMotion()
	for _, c in pair.conns do
		pcall(function() c:Disconnect() end)
	end
	table.clear(pair.conns)
	for m, c0 in pair.origC0 do
		if m.Parent then pcall(function() m.C0 = c0 end) end
	end
	table.clear(pair.origC0)
	if pair.buddyTracks then
		for _, t in pair.buddyTracks do
			pcall(function() t:Stop(0); t:Destroy() end)
		end
		pair.buddyTracks = nil
	end
	if pair.animScript and pair.animScript.Parent then pair.animScript.Enabled = pair.animWas end
	pair.animScript, pair.animWas = nil, nil
	local R = ctx.reanim
	if R and R.stop_animation then pcall(R.stop_animation) end
end

-- Ends the current action and lets go of the target. Reanimate stays as it is.
-- After letting go: the weld releasing, being set down next to the target and reanimate handing
-- your body back can each tip you over into a ragdoll. For a short while after reanimate is off,
-- block the fall-over states, keep you upright and stop any spin, then put your settings back.
-- Nothing is done while reanimate is still on: its ragdoll mode needs those states.
local settleGen = 0
local function settleAfterDetach()
	settleGen += 1
	local gen = settleGen
	-- Deferred so it starts after finishPair has cleared the target; a new action then ends it.
	task.defer(function()
		local t0, offAt, guarded = os.clock(), nil, nil
		while gen == settleGen and not pair.target and os.clock() - t0 < 8 do
			if isReanimated() then
				offAt = nil
			else
				offAt = offAt or os.clock()
				if os.clock() - offAt > 2.5 then break end
				local hum = getHumanoid()
				local root = getRoot()
				if hum then
					if hum ~= guarded then
						applyAntiragdoll(hum, true)
						guarded = hum
					end
					hum.PlatformStand = false
					local st = hum:GetState()
					if st == Enum.HumanoidStateType.Ragdoll or st == Enum.HumanoidStateType.FallingDown
						or st == Enum.HumanoidStateType.Physics then
						pcall(hum.ChangeState, hum, Enum.HumanoidStateType.GettingUp)
					end
				end
				if root then
					if root.CFrame.UpVector.Y < 0.8 then
						local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
						if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
						root.CFrame = CFrame.lookAt(root.Position, root.Position + look.Unit)
					end
					root.AssemblyAngularVelocity = Vector3.zero
				end
			end
			task.wait()
		end
		if guarded and guarded.Parent and not S.antiragdoll then
			applyAntiragdoll(guarded, false)
		end
	end)
end

local function finishPair()
	local hadAction = pair.target ~= nil
	local wasActive = pair.active
	pair.gen += 1
	pair.active = false
	if hadAction then endPairMotion() end
	releasePairWeld()
	restorePairHumanoid()
	if wasActive then
		local hum = getHumanoid()
		if hum then
			hum.PlatformStand = false
			pcall(hum.ChangeState, hum, Enum.HumanoidStateType.GettingUp)
		end
		settleAfterDetach()
		local char = getChar()
		local animScript = char and char:FindFirstChild("Animate")
		if animScript and animScript.Enabled then
			animScript.Enabled = false
			task.defer(function()
				if animScript.Parent then animScript.Enabled = true end
			end)
		end
	end
	pair.target, pair.actionId, pair.mode, pair.offsetFn = nil, nil, nil, nil
	pair.anchorPart = nil
	pair.camHome, pair.camAwaySince = nil, nil
end

stopPairAction = function()
	finishPair()
	scheduleDereanim()
end

local function playPairMotion(plr, actionId, mode, gen)
	if mode == "buddy" then startBuddyPose(plr) end
	local file = PAIR_EMOTES[actionId]
	local R = ctx.reanim
	if not (file and R and R.play_animation) then return end
	task.spawn(function()
		local okE, err = pcall(R.play_animation, EMOTE_BASE .. file, 1)
		if pair.gen ~= gen then
			-- The emote finished downloading after the action changed. A newer emote replaces it
			-- on its own; a newer action without one must not be left playing this one.
			if not (pair.actionId and PAIR_EMOTES[pair.actionId]) then pcall(R.stop_animation) end
			return
		end
		if not okE then ctx.notify("Pair", "Emote failed: " .. tostring(err), 2) end
	end)
end

local function beginPair(plr, actionId, mode, offsetFn)
	-- Switching between held actions on the same player keeps the weld and reanimate running and
	-- only swaps the offset and the emote, so it is instant and safe to spam.
	if pair.welded and pair.active and pair.target == plr and mode ~= "snap" then
		pair.gen += 1
		local gen = pair.gen
		endPairMotion()
		pair.actionId, pair.mode, pair.offsetFn = actionId, mode, offsetFn
		playPairMotion(plr, actionId, mode, gen)
		return
	end
	finishPair()
	local gen = pair.gen
	pair.target, pair.actionId, pair.mode, pair.offsetFn = plr, actionId, mode, offsetFn
	task.spawn(function()
		if PAIR_EMOTES[actionId] or mode == "buddy" then
			ensurePairReanim()
			if pair.gen ~= gen then
				-- A newer click took over while reanimate was starting. If that click stopped
				-- everything, turn reanimate back off once it settles.
				if not pair.target then scheduleDereanim() end
				return
			end
		end
		freezePairHumanoid()
		local ok
		if mode == "snap" then
			ok = pairSnapTo(offsetFn)
		else
			ok = startPairWeld(plr)
		end
		if not ok then
			stopPairAction()
			return
		end
		playPairMotion(plr, actionId, mode, gen)
	end)
end

local function runPairAction(plr, actionId)
	if not plr or not plr.Character then
		ctx.notify("Pair", "Player not found", 2)
		return
	end
	if pair.target == plr and pair.actionId == actionId and pair.mode ~= "snap" then
		stopPairAction()
		ctx.notify("Pair", "Stopped", 1)
		return
	end
	local function loop(fn) beginPair(plr, actionId, "loop", fn) end
	local function snap(fn) beginPair(plr, actionId, "snap", fn) end
	-- For actions where you stand (or kneel) on the ground beside the target, keep your feet level
	-- with theirs. Actions on their body (carry, piggyback, sit on head...) are measured from their
	-- hips and are left as they are.
	local dy = pairHeightShift(plr)
	local function ground(fn)
		if math.abs(dy) < 0.05 then
			return fn
		end
		local lift = CFrame.new(0, dy, 0)
		return function(cf) return fn(cf * lift) end
	end

	if actionId == "kiss" then
		loop(ground(function(cf) return cf * CFrame.new(0, 0, -2.5) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "hug" then
		loop(ground(function(cf) return cf * CFrame.new(0, 0, -1.8) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "back_hug" then
		loop(ground(function(cf) return cf * CFrame.new(0, 0, 1.5) end))
	elseif actionId == "quick_kiss" then
		snap(ground(function(cf) return cf * CFrame.new(0, 0, -2.5) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "quick_hug" then
		snap(ground(function(cf) return cf * CFrame.new(0, 0, -1.8) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "buddy_left" or actionId == "buddy_right" then
		local xOff = actionId == "buddy_left" and -3 or 3
		beginPair(plr, actionId, "buddy", ground(function(cf) return cf * CFrame.new(xOff, 0, 0) end))

	elseif actionId == "piggyback" then
		loop(function(cf) return cf * CFrame.new(0, 1.8, 1) end)
	elseif actionId == "piggyback2" then
		loop(function(cf) return cf * CFrame.new(0, 2.2, 0.8) end)
	elseif actionId == "backpack" then
		loop(function(cf) return cf * CFrame.new(0, 0, 1.5) end)
	elseif actionId == "carry" then
		loop(function(cf) return cf * CFrame.new(2, 1, 0) end)
	elseif actionId == "carry_high" then
		loop(function(cf) return cf * CFrame.new(0, 4, 0) end)
	elseif actionId == "shoulder_sit" then
		loop(function(cf) return cf * CFrame.new(1.5, 2.5, 0) end)

	elseif actionId == "sit_on_head" then
		loop(function(cf) return cf * CFrame.new(0, 3.5, 0) end)
	elseif actionId == "headstand" then
		loop(function(cf) return cf * CFrame.new(0, 4, 0) * CFrame.Angles(math.pi, 0, 0) end)
	elseif actionId == "orbit" then
		local t0 = tick()
		loop(ground(function(cf)
			local angle = (tick() - t0) * 2
			return cf * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -5)
		end))
	elseif actionId == "spin" then
		local t0 = tick()
		loop(ground(function(cf)
			local angle = (tick() - t0) * 8
			return cf * CFrame.new(0, 0, -2) * CFrame.Angles(0, angle, 0)
		end))
	elseif actionId == "upside_down" then
		loop(function(cf) return cf * CFrame.new(0, 0, -2) * CFrame.Angles(math.pi, math.pi, 0) end)
	elseif actionId == "cross" then
		loop(function(cf) return cf * CFrame.new(0, 0, -1) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(math.pi / 2, 0, 0) end)
	elseif actionId == "ghost" then
		loop(ground(function(cf) return cf * CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "block_view" then
		loop(ground(function(cf) return cf * CFrame.new(0, 0, -3) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "block_jump" then
		loop(function(cf) return cf * CFrame.new(0, 5, 0) end)
	elseif actionId == "headbutt" then
		snap(ground(function(cf) return cf * CFrame.new(0, 0, -1.5) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "slap" then
		snap(ground(function(cf) return cf * CFrame.new(-1.5, 0, -1) * CFrame.Angles(0, math.pi * 0.75, 0) end))
	elseif actionId == "jumpscare" then
		snap(ground(function(cf) return cf * CFrame.new(0, 0, -2) * CFrame.Angles(0, math.pi, 0) end))

	elseif actionId == "licking" then
		loop(ground(function(cf) return cf * CFrame.new(0, -2, -1.5) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "sucking" then
		loop(ground(function(cf) return cf * CFrame.new(0, -2, -1.5) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "suck_it" then
		loop(ground(function(cf) return cf * CFrame.new(0, -1.5, -2) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "facefuck" then
		loop(ground(function(cf) return cf * CFrame.new(0, -1.5, -1.5) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "backshots" then
		loop(ground(function(cf) return cf * CFrame.new(0, 0, 2) end))
	elseif actionId == "backshots2" then
		loop(ground(function(cf) return cf * CFrame.new(0, -0.5, 2) end))
	elseif actionId == "doggy" then
		loop(ground(function(cf) return cf * CFrame.new(0, 0, 2) end))
	elseif actionId == "lay" then
		loop(function(cf) return cf * CFrame.new(0, 0, -2) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(math.pi / 2, 0, 0) end)
	elseif actionId == "spread" then
		loop(ground(function(cf) return cf * CFrame.new(0, 0, -2) * CFrame.Angles(0, math.pi, 0) end))
	elseif actionId == "thrust" then
		local t0 = tick()
		loop(ground(function(cf)
			local pulse = math.sin((tick() - t0) * 6) * 0.3
			return cf * CFrame.new(0, 0, 2 + pulse)
		end))
	else
		ctx.notify("Pair", "Unknown action: " .. tostring(actionId), 2)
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
	setAirwalk = setAirwalk,
	airwalkOn = function() return S.airwalk == true end,
	resetMovement = resetMovement,
	fetchFriends = fetchFriends,
	friendPresence = friendPresence,
	joinFriend = joinFriend,
	setAntivoid = setAntivoid,
	antivoidOn = function() return antivoidOn end,
	setAntislide = setAntislide,
	antislideOn = function() return S.antislide end,
	setAntisit = setAntisit,
	antisitOn = function() return S.antisit end,
	setAntiragdoll = setAntiragdoll,
	antiragdollOn = function() return S.antiragdoll end,
	setEsp = setEsp,
	espOn = function() return vis.mode == "esp" end,
	setChams = setChams,
	chamsOn = function() return vis.mode == "chams" end,
	setTracers = setTracers,
	tracersOn = function() return tracersOn end,
	setTeamColors = setTeamColors,
	teamColorsOn = function() return useTeamColors end,
	setTeamHidden = setTeamHidden,
	isTeamHidden = isTeamHidden,
	listTeams = listTeams,
	setHitboxes = setHitboxes,
	hitboxesOn = function() return hitboxesOn end,
	friendPlayer = friendPlayer,
	isFriendsWith = isFriendsWith,
	unfriendPlayer = unfriendPlayer,
	hidePlayer = hidePlayer,
	unhidePlayer = unhidePlayer,
	hushPlayer = hushPlayer,
	unhushPlayer = unhushPlayer,
	runPairAction = runPairAction,
	stopPairAction = stopPairAction,
	isPairActive = function() return pair.active end,
	pairTarget = function() return pair.target end,
	pairActionId = function() return pair.actionId end,
}

ctx.S = S
ctx.F = F
ctx.features = Features
return Features

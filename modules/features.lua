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
	updateEsp()
end)

-- ======================== Antivoid ========================
local antivoidOn = false
local lastGroundCF = nil
local VOID_Y = -150

local function setAntivoid(v)
	antivoidOn = v
	if v then
		local root = getRoot()
		if root and root.Position.Y > VOID_Y then
			lastGroundCF = root.CFrame
		end
	end
end

-- Runs inside the Stepped loop
local function antivoidTick()
	if not antivoidOn then return end
	local root = getRoot()
	if not root then return end
	if root.Position.Y > VOID_Y then
		local ray = workspace:Raycast(root.Position, Vector3.new(0, -50, 0))
		if ray then
			lastGroundCF = root.CFrame
		end
	elseif lastGroundCF then
		root.CFrame = lastGroundCF
		local hum = getHumanoid()
		if hum then hum.Health = hum.Health end
	end
end

-- ======================== ESP ========================
local espOn = false
local espFolder = nil
local espConns = {}

local ESP_COLORS = {
	team = Color3.fromRGB(0, 255, 100),
	enemy = Color3.fromRGB(255, 50, 50),
	friend = Color3.fromRGB(50, 150, 255),
}

local function getEspColor(plr)
	if plr.Team and LP.Team and plr.Team == LP.Team then
		return ESP_COLORS.team
	end
	if plr:IsFriendsWith(LP.UserId) then
		return ESP_COLORS.friend
	end
	return ESP_COLORS.enemy
end

local function createEspForPlayer(plr)
	if plr == LP then return end
	if not espFolder then return end
	local char = plr.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum then return end

	local existing = espFolder:FindFirstChild("esp_" .. plr.Name)
	if existing then existing:Destroy() end

	local bill = Instance.new("BillboardGui")
	bill.Name = "esp_" .. plr.Name
	bill.Adornee = hrp
	bill.Size = UDim2.new(0, 200, 0, 50)
	bill.StudsOffset = Vector3.new(0, 3, 0)
	bill.AlwaysOnTop = true
	bill.Parent = espFolder

	local color = getEspColor(plr)

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "Name"
	nameLabel.Size = UDim2.new(1, 0, 0.5, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.TextColor3 = color
	nameLabel.TextStrokeTransparency = 0.3
	nameLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextSize = 14
	nameLabel.Text = plr.DisplayName
	nameLabel.Parent = bill

	local infoLabel = Instance.new("TextLabel")
	infoLabel.Name = "Info"
	infoLabel.Size = UDim2.new(1, 0, 0.5, 0)
	infoLabel.Position = UDim2.new(0, 0, 0.5, 0)
	infoLabel.BackgroundTransparency = 1
	infoLabel.TextColor3 = color
	infoLabel.TextStrokeTransparency = 0.3
	infoLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
	infoLabel.Font = Enum.Font.Gotham
	infoLabel.TextSize = 12
	infoLabel.Text = ""
	infoLabel.Parent = bill

	-- Box highlight
	local box = Instance.new("Highlight")
	box.Name = "esphl_" .. plr.Name
	box.FillTransparency = 1
	box.OutlineColor = color
	box.OutlineTransparency = 0.3
	box.Adornee = char
	box.Parent = espFolder
end

local function updateEsp()
	if not espOn or not espFolder then return end
	local myRoot = getRoot()
	if not myRoot then return end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LP then
			local bill = espFolder:FindFirstChild("esp_" .. plr.Name)
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if bill and hrp and hum then
				local dist = math.floor((myRoot.Position - hrp.Position).Magnitude)
				local hp = math.floor(hum.Health)
				local maxHp = math.floor(hum.MaxHealth)
				local info = bill:FindFirstChild("Info")
				if info then
					info.Text = string.format("[%d/%d HP] %dm", hp, maxHp, dist)
				end
			elseif not bill and char and hrp then
				createEspForPlayer(plr)
			end
		end
	end
end

local function setEsp(v)
	espOn = v
	if v then
		espFolder = Instance.new("Folder")
		espFolder.Name = "CHILLZ_ESP"
		espFolder.Parent = game:GetService("CoreGui")
		for _, plr in ipairs(Players:GetPlayers()) do
			pcall(createEspForPlayer, plr)
		end
		espConns[#espConns + 1] = Players.PlayerAdded:Connect(function(plr)
			plr.CharacterAdded:Connect(function()
				task.wait(0.5)
				if espOn then pcall(createEspForPlayer, plr) end
			end)
		end)
		espConns[#espConns + 1] = Players.PlayerRemoving:Connect(function(plr)
			if espFolder then
				local b = espFolder:FindFirstChild("esp_" .. plr.Name)
				if b then b:Destroy() end
				local h = espFolder:FindFirstChild("esphl_" .. plr.Name)
				if h then h:Destroy() end
			end
		end)
	else
		for _, c in ipairs(espConns) do
			if c and c.Connected then c:Disconnect() end
		end
		table.clear(espConns)
		if espFolder then espFolder:Destroy() espFolder = nil end
	end
end

-- ======================== Chams ========================
local chamsOn = false
local chamsFolder = nil
local chamsConns = {}

local function createChamsForPlayer(plr)
	if plr == LP then return end
	if not chamsFolder then return end
	local char = plr.Character
	if not char then return end
	local existing = chamsFolder:FindFirstChild("cham_" .. plr.Name)
	if existing then existing:Destroy() end

	local color = getEspColor(plr)
	local hl = Instance.new("Highlight")
	hl.Name = "cham_" .. plr.Name
	hl.FillColor = color
	hl.FillTransparency = 0.5
	hl.OutlineColor = color
	hl.OutlineTransparency = 0
	hl.Adornee = char
	hl.Parent = chamsFolder
end

local function setChams(v)
	chamsOn = v
	if v then
		chamsFolder = Instance.new("Folder")
		chamsFolder.Name = "CHILLZ_CHAMS"
		chamsFolder.Parent = game:GetService("CoreGui")
		for _, plr in ipairs(Players:GetPlayers()) do
			pcall(createChamsForPlayer, plr)
		end
		chamsConns[#chamsConns + 1] = Players.PlayerAdded:Connect(function(plr)
			plr.CharacterAdded:Connect(function()
				task.wait(0.5)
				if chamsOn then pcall(createChamsForPlayer, plr) end
			end)
		end)
		chamsConns[#chamsConns + 1] = Players.PlayerRemoving:Connect(function(plr)
			if chamsFolder then
				local h = chamsFolder:FindFirstChild("cham_" .. plr.Name)
				if h then h:Destroy() end
			end
		end)
	else
		for _, c in ipairs(chamsConns) do
			if c and c.Connected then c:Disconnect() end
		end
		table.clear(chamsConns)
		if chamsFolder then chamsFolder:Destroy() chamsFolder = nil end
	end
end

-- ======================== Friend / Unfriend ========================
local function friendPlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Friend", "Player not found: " .. tostring(target), 2)
		return
	end
	local ok, err = pcall(function()
		local req = request or http_request or (syn and syn.request)
		if not req then error("no request function") end
		local res = req({
			Url = "https://friends.roblox.com/v1/users/" .. tostring(plr.UserId) .. "/request-friendship",
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = "{}",
		})
	end)
	if ok then
		ctx.notify("Friend", "Request sent to " .. plr.DisplayName, 2)
	else
		ctx.notify("Friend", "Failed: " .. tostring(err), 2)
	end
end

local function unfriendPlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Unfriend", "Player not found: " .. tostring(target), 2)
		return
	end
	local ok, err = pcall(function()
		local req = request or http_request or (syn and syn.request)
		if not req then error("no request function") end
		req({
			Url = "https://friends.roblox.com/v1/users/" .. tostring(plr.UserId) .. "/unfriend",
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = "{}",
		})
	end)
	if ok then
		ctx.notify("Unfriend", "Unfriended " .. plr.DisplayName, 2)
	else
		ctx.notify("Unfriend", "Failed: " .. tostring(err), 2)
	end
end

-- ======================== Hide / Unhide ========================
local hiddenPlayers = {}

local function hidePlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Hide", "Player not found: " .. tostring(target), 2)
		return
	end
	hiddenPlayers[plr.UserId] = true
	local char = plr.Character
	if char then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") or part:IsA("Decal") or part:IsA("Texture") then
				part.Transparency = 1
			end
		end
		local nametag = char:FindFirstChild("Head") and char.Head:FindFirstChildOfClass("BillboardGui")
		if nametag then nametag.Enabled = false end
	end
	pcall(function()
		local StarterGui = game:GetService("StarterGui")
		StarterGui:SetCore("ChatMakeSystemMessage", {
			Text = "[CHILLZ] Muted " .. plr.DisplayName,
			Color = Color3.fromRGB(255, 100, 100),
		})
	end)
	pcall(function() plr:SetExtraData("Muted", true) end)
	ctx.notify("Hide", "Hidden & muted " .. plr.DisplayName, 2)
end

local function unhidePlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Unhide", "Player not found: " .. tostring(target), 2)
		return
	end
	hiddenPlayers[plr.UserId] = nil
	local char = plr.Character
	if char then
		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				if part.Name == "HumanoidRootPart" then
					part.Transparency = 1
				else
					part.Transparency = 0
				end
			elseif part:IsA("Decal") or part:IsA("Texture") then
				part.Transparency = 0
			end
		end
		local nametag = char:FindFirstChild("Head") and char.Head:FindFirstChildOfClass("BillboardGui")
		if nametag then nametag.Enabled = true end
	end
	pcall(function() plr:SetExtraData("Muted", false) end)
	ctx.notify("Unhide", "Unhidden & unmuted " .. plr.DisplayName, 2)
end

-- ======================== Hush (mute only) ========================
local hushedPlayers = {}

local function hushPlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Hush", "Player not found: " .. tostring(target), 2)
		return
	end
	hushedPlayers[plr.UserId] = true
	pcall(function() plr:SetExtraData("Muted", true) end)
	pcall(function()
		local StarterGui = game:GetService("StarterGui")
		StarterGui:SetCore("ChatMakeSystemMessage", {
			Text = "[CHILLZ] Muted " .. plr.DisplayName,
			Color = Color3.fromRGB(255, 170, 50),
		})
	end)
	ctx.notify("Hush", "Muted " .. plr.DisplayName, 2)
end

local function unhushPlayer(target)
	local plr = asPlayer(target)
	if not plr then
		ctx.notify("Unhush", "Player not found: " .. tostring(target), 2)
		return
	end
	hushedPlayers[plr.UserId] = nil
	pcall(function() plr:SetExtraData("Muted", false) end)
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
	espOn = function() return espOn end,
	setChams = setChams,
	chamsOn = function() return chamsOn end,
	friendPlayer = friendPlayer,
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

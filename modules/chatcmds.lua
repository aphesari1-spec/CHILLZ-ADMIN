local ctx = ...
local Players = ctx.services.Players
local LP = ctx.LP

local PREFIX = "!"

local COMMANDS = {}

local function reg(name, desc, fn)
	COMMANDS[name] = { desc = desc, fn = fn }
end

reg("fly", "Toggle fly", function()
	local on = not ctx.S.fly
	ctx.features.setFly(on)
	ctx.notify("Fly", on and "On" or "Off", 2)
end)

reg("noclip", "Toggle noclip", function()
	local on = not ctx.S.noclip
	ctx.features.setNoclip(on)
	ctx.notify("Noclip", on and "On" or "Off", 2)
end)

reg("infjump", "Toggle infinite jump", function()
	local on = not ctx.S.infjump
	ctx.features.setInfJump(on)
	ctx.notify("Inf Jump", on and "On" or "Off", 2)
end)

reg("speed", "Set walk speed (!speed 100)", function(args)
	local n = tonumber(args)
	if not n then ctx.notify("Speed", "Usage: !speed <number>", 2); return end
	local hum = ctx.features.getHumanoid()
	if hum then hum.WalkSpeed = n end
	ctx.F.ws = n
	ctx.cfg.ws = n
	ctx.notify("Speed", tostring(n), 2)
end)

reg("jumppower", "Set jump power (!jumppower 100)", function(args)
	local n = tonumber(args)
	if not n then ctx.notify("Jump", "Usage: !jumppower <number>", 2); return end
	local hum = ctx.features.getHumanoid()
	if hum then hum.JumpPower = n end
	ctx.F.jp = n
	ctx.cfg.jp = n
	ctx.notify("Jump Power", tostring(n), 2)
end)

reg("goto", "Teleport to a player (!goto name)", function(args)
	if not args or args == "" then ctx.notify("Goto", "Usage: !goto <player>", 2); return end
	ctx.features.gotoPlayer(args)
end)

reg("view", "Spectate a player (!view name)", function(args)
	if not args or args == "" then
		ctx.features.viewPlayer(nil)
		ctx.notify("View", "Stopped viewing", 2)
		return
	end
	ctx.features.viewPlayer(args)
	ctx.notify("View", "Viewing " .. args, 2)
end)

reg("unview", "Stop spectating", function()
	ctx.features.viewPlayer(nil)
	ctx.notify("View", "Stopped viewing", 2)
end)

reg("fov", "Set field of view (!fov 90)", function(args)
	local n = tonumber(args)
	if not n then ctx.notify("FOV", "Usage: !fov <number>", 2); return end
	ctx.features.setFov(n)
	ctx.notify("FOV", tostring(n), 2)
end)

reg("gravity", "Set gravity (!gravity 196)", function(args)
	local n = tonumber(args)
	if not n then ctx.notify("Gravity", "Usage: !gravity <number>", 2); return end
	ctx.features.setGravity(n)
	ctx.notify("Gravity", tostring(n), 2)
end)

reg("rejoin", "Rejoin the server", function()
	ctx.features.rejoin()
end)

reg("hop", "Server hop", function()
	ctx.features.hop()
end)

reg("reset", "Reset walk speed and jump power", function()
	ctx.features.resetMovement()
	ctx.notify("Reset", "Speed and jump reset", 2)
end)

reg("flyspeed", "Set fly speed (!flyspeed 100)", function(args)
	local n = tonumber(args)
	if not n then ctx.notify("Fly Speed", "Usage: !flyspeed <number>", 2); return end
	ctx.F.flySpeed = n
	ctx.cfg.flySpeed = n
	ctx.notify("Fly Speed", tostring(n), 2)
end)

reg("clicktp", "Toggle click teleport", function()
	local on = not ctx.S.clicktp
	ctx.features.setClickTp(on)
	ctx.notify("Click TP", on and "On" or "Off", 2)
end)

-- Lounge state
local loungeFolder = nil
local savedPos = nil
local savedLighting = nil
local loungeConns = {}

local function destroyLounge()
	for _, c in ipairs(loungeConns) do
		if c and c.Connected then c:Disconnect() end
	end
	table.clear(loungeConns)
	if loungeFolder and loungeFolder.Parent then
		loungeFolder:Destroy()
	end
	loungeFolder = nil
	if savedLighting then
		local lighting = game:GetService("Lighting")
		lighting.Ambient = savedLighting.ambient
		lighting.OutdoorAmbient = savedLighting.outdoor
		lighting.Brightness = savedLighting.brightness
		lighting.ClockTime = savedLighting.clockTime
		lighting.FogEnd = savedLighting.fogEnd
		lighting.FogColor = savedLighting.fogColor
		local atmo = lighting:FindFirstChildOfClass("Atmosphere")
		if atmo and savedLighting.atmoDecay then
			atmo.Decay = savedLighting.atmoDecay
			atmo.Density = savedLighting.atmoDensity
			atmo.Glare = savedLighting.atmoGlare
			atmo.Haze = savedLighting.atmoHaze
		end
		savedLighting = nil
	end
	if savedPos then
		local root = ctx.features.getRoot()
		if root then
			root.CFrame = savedPos
		end
		savedPos = nil
	end
end

local function cloudPart(parent, pos, size, transparency)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = true
	p.Size = Vector3.new(size, size, size)
	p.Position = pos
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(245, 242, 235)
	p.Transparency = transparency or 0.15
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function buildLounge()
	if loungeFolder then
		destroyLounge()
		ctx.notify("Lounge", "Left the lounge", 2)
		return
	end

	local root = ctx.features.getRoot()
	if not root then ctx.notify("Lounge", "No character", 2); return end

	savedPos = root.CFrame
	local center = Vector3.new(root.Position.X, 2500, root.Position.Z)

	local lighting = game:GetService("Lighting")
	local atmo = lighting:FindFirstChildOfClass("Atmosphere")
	savedLighting = {
		ambient = lighting.Ambient,
		outdoor = lighting.OutdoorAmbient,
		brightness = lighting.Brightness,
		clockTime = lighting.ClockTime,
		fogEnd = lighting.FogEnd,
		fogColor = lighting.FogColor,
	}
	if atmo then
		savedLighting.atmoDecay = atmo.Decay
		savedLighting.atmoDensity = atmo.Density
		savedLighting.atmoGlare = atmo.Glare
		savedLighting.atmoHaze = atmo.Haze
	end

	lighting.ClockTime = 1
	lighting.Brightness = 0.3
	lighting.Ambient = Color3.fromRGB(40, 30, 60)
	lighting.OutdoorAmbient = Color3.fromRGB(50, 40, 80)
	lighting.FogEnd = 800
	lighting.FogColor = Color3.fromRGB(30, 20, 50)
	if atmo then
		atmo.Density = 0.4
		atmo.Decay = Color3.fromRGB(60, 50, 90)
		atmo.Glare = 0.1
		atmo.Haze = 8
	end

	local folder = Instance.new("Folder")
	folder.Name = "CHILLZ_Lounge"
	folder.Parent = workspace
	loungeFolder = folder

	-- Cloud floor
	local floorClouds = {
		{0, 0, 0, 28}, {25, 2, 10, 22}, {-20, 1, 15, 24}, {30, -1, -15, 20},
		{-30, 0, -10, 26}, {15, 1, -25, 18}, {-15, -1, 25, 20}, {40, 0, 5, 16},
		{-40, 1, 0, 18}, {10, 0, 35, 22}, {-10, -1, -35, 20}, {35, 1, 25, 16},
		{-35, 0, -25, 18}, {0, 1, -30, 20}, {0, -1, 30, 22}, {20, 0, -20, 16},
		{-25, 1, -20, 14}, {45, 0, -10, 14}, {-45, -1, 10, 16}, {5, 0, -15, 24},
		{50, 1, 0, 12}, {-50, 0, -5, 14}, {25, -1, 35, 14}, {-20, 0, -40, 12},
	}
	for _, d in ipairs(floorClouds) do
		cloudPart(folder, center + Vector3.new(d[1], d[2] - 5, d[3]), d[4], 0.1)
	end

	-- Fog clouds (semi-transparent, scattered around)
	for i = 1, 30 do
		local angle = math.rad(i * 12)
		local dist = 30 + math.random(10, 50)
		local height = math.random(-8, 20)
		local sz = math.random(8, 20)
		cloudPart(folder, center + Vector3.new(math.cos(angle) * dist, height, math.sin(angle) * dist), sz, 0.4 + math.random() * 0.3)
	end

	-- Cloud arch
	for i = 0, 14 do
		local angle = math.rad(i * (180 / 14))
		local ax = math.cos(angle) * 35
		local ay = math.sin(angle) * 25 + 10
		cloudPart(folder, center + Vector3.new(ax, ay, 0), 8 + math.random(0, 4), 0.05)
	end

	-- Moon
	local moon = Instance.new("Part")
	moon.Shape = Enum.PartType.Ball
	moon.Anchored = true
	moon.CanCollide = false
	moon.Size = Vector3.new(14, 14, 14)
	moon.Position = center + Vector3.new(0, 55, 0)
	moon.Material = Enum.Material.Neon
	moon.Color = Color3.fromRGB(255, 250, 230)
	moon.Transparency = 0
	moon.Parent = folder

	-- Moon swing (animated pendulum)
	local pivotPos = moon.Position + Vector3.new(0, -7, 0)
	local ropeLength = 33
	local swingSpeed = 1.2
	local swingMaxAngle = math.rad(25)

	local leftRope = Instance.new("Part")
	leftRope.Anchored = true
	leftRope.CanCollide = false
	leftRope.Size = Vector3.new(0.3, ropeLength, 0.3)
	leftRope.Material = Enum.Material.SmoothPlastic
	leftRope.Color = Color3.fromRGB(220, 215, 200)
	leftRope.Transparency = 0.1
	leftRope.Parent = folder

	local rightRope = Instance.new("Part")
	rightRope.Anchored = true
	rightRope.CanCollide = false
	rightRope.Size = Vector3.new(0.3, ropeLength, 0.3)
	rightRope.Material = Enum.Material.SmoothPlastic
	rightRope.Color = Color3.fromRGB(220, 215, 200)
	rightRope.Transparency = 0.1
	rightRope.Parent = folder

	local seat = Instance.new("Seat")
	seat.Anchored = true
	seat.Size = Vector3.new(4, 1, 2)
	seat.Material = Enum.Material.SmoothPlastic
	seat.Color = Color3.fromRGB(240, 235, 220)
	seat.Transparency = 0
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.BottomSurface = Enum.SurfaceType.Smooth
	seat.Parent = folder
	local swingPrompt = Instance.new("ProximityPrompt")
	swingPrompt.ActionText = "Hop on"
	swingPrompt.ObjectText = "Moon swing"
	swingPrompt.HoldDuration = 0
	swingPrompt.MaxActivationDistance = 12
	swingPrompt.Parent = seat

	local function updateSwing(t)
		local angle = math.sin(t * swingSpeed) * swingMaxAngle
		local seatBottom = pivotPos + Vector3.new(math.sin(angle) * ropeLength, -math.cos(angle) * ropeLength, 0)
		seat.CFrame = CFrame.new(seatBottom) * CFrame.Angles(0, 0, angle)
		for i, rope in ipairs({leftRope, rightRope}) do
			local xOff = i == 1 and -3 or 3
			local top = pivotPos + Vector3.new(xOff, 0, 0)
			local bot = seatBottom + Vector3.new(xOff, 0, 0)
			local mid = (top + bot) / 2
			local len = (top - bot).Magnitude
			rope.Size = Vector3.new(0.3, len, 0.3)
			rope.CFrame = CFrame.new(mid, top) * CFrame.Angles(math.rad(90), 0, 0)
		end
	end
	updateSwing(0)

	table.insert(loungeConns, ctx.services.RunService.Heartbeat:Connect(function()
		updateSwing(tick())
	end))

	-- Cloud lounger (tilted seat for lying down)
	local loungerPos = center + Vector3.new(25, -2, 15)
	for _, off in ipairs({{0,0,0,10}, {8,0.5,0,8}, {-8,0.5,0,8}, {4,1,6,6}, {-4,1,-6,6}}) do
		cloudPart(folder, loungerPos + Vector3.new(off[1], off[2], off[3]), off[4], 0.05)
	end
	local loungerSeat = Instance.new("Seat")
	loungerSeat.Anchored = true
	loungerSeat.Size = Vector3.new(6, 1, 8)
	loungerSeat.CFrame = CFrame.new(loungerPos + Vector3.new(0, 5, 0)) * CFrame.Angles(math.rad(-70), 0, 0)
	loungerSeat.Transparency = 1
	loungerSeat.CanCollide = false
	loungerSeat.Parent = folder
	local loungerPrompt = Instance.new("ProximityPrompt")
	loungerPrompt.ActionText = "Lie down"
	loungerPrompt.ObjectText = "Cloud lounger"
	loungerPrompt.HoldDuration = 0
	loungerPrompt.MaxActivationDistance = 12
	loungerPrompt.Parent = loungerSeat

	-- Leave prompt (on a hidden part near center)
	local leavePart = Instance.new("Part")
	leavePart.Anchored = true
	leavePart.CanCollide = false
	leavePart.Transparency = 1
	leavePart.Size = Vector3.new(4, 4, 4)
	leavePart.Position = center + Vector3.new(0, 2, 0)
	leavePart.Parent = folder
	local leavePrompt = Instance.new("ProximityPrompt")
	leavePrompt.ActionText = "Float back down"
	leavePrompt.ObjectText = "Leave the lounge"
	leavePrompt.HoldDuration = 0
	leavePrompt.MaxActivationDistance = 80
	leavePrompt.Parent = leavePart


	-- Floating particles (small golden cubes)
	for i = 1, 20 do
		local particle = Instance.new("Part")
		particle.Anchored = true
		particle.CanCollide = false
		particle.Size = Vector3.new(1, 1, 1)
		particle.Position = center + Vector3.new(math.random(-60, 60), math.random(5, 50), math.random(-60, 60))
		particle.Material = Enum.Material.Neon
		particle.Color = Color3.fromRGB(240, 210, 140)
		particle.Transparency = 0.3
		particle.Parent = folder
	end

	-- Connect prompts
	table.insert(loungeConns, leavePrompt.Triggered:Connect(function(plr)
		if plr == LP then
			destroyLounge()
			ctx.notify("Lounge", "Welcome back!", 2)
		end
	end))

	table.insert(loungeConns, swingPrompt.Triggered:Connect(function(plr)
		if plr == LP then
			seat:Sit(ctx.features.getHumanoid())
		end
	end))

	table.insert(loungeConns, loungerPrompt.Triggered:Connect(function(plr)
		if plr == LP then
			loungerSeat:Sit(ctx.features.getHumanoid())
		end
	end))

	-- Teleport player to lounge
	root.CFrame = CFrame.new(center + Vector3.new(0, 5, 0))
	ctx.notify("Lounge", "Welcome to Cloud Nine! Type !lounge again to leave.", 4)
end

ctx.onCleanup(function()
	if loungeFolder then destroyLounge() end
end)

reg("lounge", "Toggle the cloud lounge", function()
	buildLounge()
end)

reg("cmds", "Show all commands", function()
	local lines = {}
	for name, cmd in pairs(COMMANDS) do
		table.insert(lines, PREFIX .. name .. " - " .. cmd.desc)
	end
	table.sort(lines)
	ctx.notify("Commands", table.concat(lines, "\n"), 8)
end)

local function onChat(msg)
	if string.sub(msg, 1, #PREFIX) ~= PREFIX then return end
	local rest = string.sub(msg, #PREFIX + 1)
	local cmd, args = string.match(rest, "^(%S+)%s*(.*)")
	if not cmd then return end
	cmd = string.lower(cmd)
	local entry = COMMANDS[cmd]
	if not entry then return end
	local ok, err = pcall(entry.fn, args ~= "" and args or nil)
	if not ok then
		ctx.notify("Error", tostring(err), 3)
	end
end

if LP then
	ctx.bind(LP.Chatted, onChat)
end

return COMMANDS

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
		lighting.FogStart = savedLighting.fogStart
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

local function newBall(parent, pos, size, color, material, transparency, collide)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Anchored = true
	p.CanCollide = collide or false
	p.CastShadow = false
	p.Size = Vector3.new(size, size, size)
	p.Position = pos
	p.Material = material or Enum.Material.SmoothPlastic
	p.Color = color or Color3.fromRGB(230, 236, 246)
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local CLOUD_COLOR = Color3.fromRGB(226, 233, 245)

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
	local RunService = ctx.services.RunService

	-- Lighting: dark dreamy night
	local lighting = game:GetService("Lighting")
	local atmo = lighting:FindFirstChildOfClass("Atmosphere")
	savedLighting = {
		ambient = lighting.Ambient,
		outdoor = lighting.OutdoorAmbient,
		brightness = lighting.Brightness,
		clockTime = lighting.ClockTime,
		fogStart = lighting.FogStart,
		fogEnd = lighting.FogEnd,
		fogColor = lighting.FogColor,
	}
	if atmo then
		savedLighting.atmoDecay = atmo.Decay
		savedLighting.atmoDensity = atmo.Density
		savedLighting.atmoGlare = atmo.Glare
		savedLighting.atmoHaze = atmo.Haze
	end

	-- Dark starry sky, but clouds stay bright white (high ambient, no purple cast)
	lighting.ClockTime = 0
	lighting.Brightness = 2
	lighting.Ambient = Color3.fromRGB(165, 168, 185)
	lighting.OutdoorAmbient = Color3.fromRGB(150, 153, 172)
	lighting.FogStart = 90
	lighting.FogEnd = 520
	lighting.FogColor = Color3.fromRGB(176, 180, 205)
	if atmo then
		atmo.Density = 0.3
		atmo.Decay = Color3.fromRGB(150, 150, 185)
		atmo.Glare = 0.1
		atmo.Haze = 6
	end

	local folder = Instance.new("Folder")
	folder.Name = "CHILLZ_Lounge"
	folder.Parent = workspace
	loungeFolder = folder

	local FLOOR_TOP = center.Y + 2

	-- Walkable floor: invisible flat disc the player stands on
	local floor = Instance.new("Part")
	floor.Shape = Enum.PartType.Cylinder
	floor.Anchored = true
	floor.CanCollide = true
	floor.CastShadow = false
	floor.Size = Vector3.new(4, 220, 220)
	floor.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	floor.Transparency = 1
	floor.Parent = folder

	-- Cloud domes: solid balls sunk most of the way so only bright tops show.
	-- A spaced jittered grid keeps them from overlapping (overlap caused the flicker).
	local step = 26
	for gx = -4, 4 do
		for gz = -4, 4 do
			local px = center.X + gx * step + math.random(-5, 5)
			local pz = center.Z + gz * step + math.random(-5, 5)
			if (px - center.X) ^ 2 + (pz - center.Z) ^ 2 <= 108 * 108 then
				local sz = math.random(24, 40)
				local py = FLOOR_TOP - sz * (0.62 + math.random() * 0.08)
				newBall(folder, Vector3.new(px, py, pz), sz, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0)
			end
		end
	end

	-- A few big soft puffs far out for silhouette depth (widely spaced, low opacity)
	for i = 1, 6 do
		local a = math.rad(i * 60 + 15)
		newBall(folder, center + Vector3.new(math.cos(a) * 120, 8, math.sin(a) * 120), 40, Color3.fromRGB(205, 208, 230), Enum.Material.SmoothPlastic, 0.4)
	end

	-- Warm sun glow peeking through the clouds (off to one side, mostly below the floor)
	newBall(folder, center + Vector3.new(85, -18, 60), 48, Color3.fromRGB(244, 196, 134), Enum.Material.Neon, 0.45)

	-- Stars: tiny neon dots in the sky dome
	for i = 1, 70 do
		local ang = math.random() * math.pi * 2
		local dist = 50 + math.random() * 150
		local height = 40 + math.random() * 170
		local star = Instance.new("Part")
		star.Shape = Enum.PartType.Ball
		star.Anchored = true
		star.CanCollide = false
		star.CastShadow = false
		star.Size = Vector3.new(0.5, 0.5, 0.5)
		star.Position = center + Vector3.new(math.cos(ang) * dist, height, math.sin(ang) * dist)
		star.Material = Enum.Material.Neon
		star.Color = Color3.fromRGB(255, 255, 240)
		star.Transparency = math.random() * 0.4
		star.Parent = folder
	end

	-- Cloud arch: clean semicircle of cream balls, feet resting on the floor
	local archCenter = Vector3.new(center.X + 30, FLOOR_TOP, center.Z - 34)
	local archRadius = 26
	local archN = 18
	for i = 0, archN do
		local a = math.rad(i * (180 / archN))
		newBall(folder, archCenter + Vector3.new(math.cos(a) * archRadius, math.sin(a) * archRadius, 0), 6, Color3.fromRGB(246, 241, 228), Enum.Material.Neon, 0)
	end

	-- Moon swing: glowing ball, two short ropes, crescent cloud seat (low, animated)
	local swingCenter = Vector3.new(center.X - 32, FLOOR_TOP, center.Z - 6)
	local pivotPos = swingCenter + Vector3.new(0, 15, 0)
	newBall(folder, pivotPos, 4, Color3.fromRGB(252, 248, 232), Enum.Material.Neon, 0)
	local ropeLength = 9
	local halfWidth = 3.5
	local swingSpeed = 1.1
	local swingMaxAngle = math.rad(20)

	local function newRope()
		local r = Instance.new("Part")
		r.Anchored = true
		r.CanCollide = false
		r.CastShadow = false
		r.Size = Vector3.new(0.25, ropeLength, 0.25)
		r.Material = Enum.Material.SmoothPlastic
		r.Color = Color3.fromRGB(224, 220, 206)
		r.Transparency = 0.1
		r.Parent = folder
		return r
	end
	local leftRope = newRope()
	local rightRope = newRope()

	-- Crescent seat: row of small balls curving up at the ends (hammock shape)
	local crescent = {}
	local crescentN = 9
	for i = 1, crescentN do
		crescent[i] = newBall(folder, pivotPos, 2, Color3.fromRGB(244, 240, 228), Enum.Material.Neon, 0)
	end

	-- Invisible seat in the middle of the crescent
	local seat = Instance.new("Seat")
	seat.Anchored = true
	seat.CanCollide = false
	seat.CastShadow = false
	seat.Size = Vector3.new(4, 1, 3)
	seat.Transparency = 1
	seat.Parent = folder
	local swingPrompt = Instance.new("ProximityPrompt")
	swingPrompt.ActionText = "Hop on"
	swingPrompt.ObjectText = "Moon swing"
	swingPrompt.HoldDuration = 0
	swingPrompt.MaxActivationDistance = 12
	swingPrompt.Parent = seat

	local function updateSwing(t)
		local angle = math.sin(t * swingSpeed) * swingMaxAngle
		local dir = Vector3.new(math.sin(angle), -math.cos(angle), 0)
		local side = Vector3.new(0, 0, 1)
		local seatMid = pivotPos + dir * ropeLength
		seat.CFrame = CFrame.new(seatMid + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, angle)
		for i, rope in ipairs({ leftRope, rightRope }) do
			local off = (i == 1 and -halfWidth or halfWidth)
			local top = pivotPos + side * off
			local bot = seatMid + side * off
			local mid = (top + bot) / 2
			local len = (top - bot).Magnitude
			rope.Size = Vector3.new(0.25, len, 0.25)
			rope.CFrame = CFrame.new(mid, top) * CFrame.Angles(math.rad(90), 0, 0)
		end
		for i = 1, crescentN do
			local f = (i - 1) / (crescentN - 1)
			local zPos = (f - 0.5) * 2 * halfWidth
			local lift = ((f - 0.5) * 2) ^ 2 * 1.6
			crescent[i].CFrame = CFrame.new(seatMid + side * zPos + Vector3.new(0, lift, 0))
		end
	end
	updateSwing(0)

	-- Cloud lounge chairs: chaise-lounges built from cloud balls, with a reclining
	-- seat and a gentle floating bob. Two of them, side by side.
	local chairs = {}
	local function buildChair(basePos, faceYaw)
		local parts = {}
		local rot = CFrame.new(basePos) * CFrame.Angles(0, faceYaw, 0)
		-- seat bed (3 balls in a row along local Z)
		for _, dz in ipairs({ -3, 0, 3 }) do
			parts[#parts + 1] = { ball = newBall(folder, Vector3.zero, 5, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0), off = Vector3.new(0, 0, dz) }
		end
		-- raised backrest (2 balls at the head end, lifted)
		parts[#parts + 1] = { ball = newBall(folder, Vector3.zero, 4.5, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0), off = Vector3.new(0, 2.2, 5) }
		parts[#parts + 1] = { ball = newBall(folder, Vector3.zero, 4, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0), off = Vector3.new(0, 3.4, 6.3) }
		-- reclining seat: tilt back so the player lies toward the backrest
		local chairSeat = Instance.new("Seat")
		chairSeat.Anchored = true
		chairSeat.CanCollide = false
		chairSeat.CastShadow = false
		chairSeat.Size = Vector3.new(5, 1, 9)
		chairSeat.Transparency = 1
		chairSeat.Parent = folder
		local seatOff = CFrame.new(0, 3, 1) * CFrame.Angles(math.rad(-58), 0, 0)
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Lie down"
		prompt.ObjectText = "Cloud lounger"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.Parent = chairSeat
		table.insert(loungeConns, prompt.Triggered:Connect(function(plr)
			if plr == LP then chairSeat:Sit(ctx.features.getHumanoid()) end
		end))
		table.insert(chairs, { rot = rot, parts = parts, seat = chairSeat, seatOff = seatOff, phase = math.random() * math.pi * 2 })
	end
	buildChair(Vector3.new(center.X + 20, FLOOR_TOP + 2.5, center.Z + 26), math.rad(200))
	buildChair(Vector3.new(center.X + 33, FLOOR_TOP + 2.5, center.Z + 24), math.rad(200))

	local function updateChairs(t)
		for _, c in ipairs(chairs) do
			local bob = math.sin(t * 0.9 + c.phase) * 0.6
			local base = c.rot * CFrame.new(0, bob, 0)
			for _, pr in ipairs(c.parts) do
				pr.ball.CFrame = base * CFrame.new(pr.off)
			end
			c.seat.CFrame = base * c.seatOff
		end
	end
	updateChairs(0)

	-- Floating leaves: flat tan parallelograms that drift down and rotate
	local leaves = {}
	for i = 1, 10 do
		local leaf = Instance.new("Part")
		leaf.Anchored = true
		leaf.CanCollide = false
		leaf.CastShadow = false
		leaf.Size = Vector3.new(2.2, 0.15, 3)
		leaf.Material = Enum.Material.SmoothPlastic
		leaf.Color = Color3.fromRGB(238, 224, 176)
		leaf.Transparency = 0
		leaf.Position = center + Vector3.new(math.random(-80, 80), math.random(15, 90), math.random(-80, 80))
		leaf.Parent = folder
		leaves[i] = {
			part = leaf,
			baseX = leaf.Position.X,
			baseZ = leaf.Position.Z,
			fall = 4 + math.random() * 4,
			spin = (math.random() - 0.5) * 2,
			sway = 2 + math.random() * 5,
			phase = math.random() * math.pi * 2,
			top = center.Y + 90,
			bottom = FLOOR_TOP + 1,
		}
	end

	-- Single Heartbeat drives swing + chairs + leaves
	table.insert(loungeConns, RunService.Heartbeat:Connect(function(dt)
		local t = tick()
		updateSwing(t)
		updateChairs(t)
		for _, L in ipairs(leaves) do
			local p = L.part
			local y = p.Position.Y - L.fall * dt
			if y < L.bottom then
				y = L.top
			end
			local x = L.baseX + math.sin(t * 0.5 + L.phase) * L.sway
			local z = L.baseZ + math.cos(t * 0.4 + L.phase) * L.sway
			p.CFrame = CFrame.new(x, y, z) * CFrame.Angles(t * L.spin, t * L.spin * 0.7, L.phase)
		end
	end))

	-- Leave: a small glowing cloud bubble you walk up to and tap
	local leaveBubble = newBall(folder, Vector3.new(center.X, FLOOR_TOP + 3, center.Z + 12), 4, Color3.fromRGB(250, 246, 232), Enum.Material.Neon, 0.1)
	local leavePrompt = Instance.new("ProximityPrompt")
	leavePrompt.ActionText = "Float back down"
	leavePrompt.ObjectText = "Leave the lounge"
	leavePrompt.HoldDuration = 0
	leavePrompt.RequiresLineOfSight = false
	leavePrompt.MaxActivationDistance = 14
	leavePrompt.Parent = leaveBubble

	table.insert(loungeConns, leavePrompt.Triggered:Connect(function(plr)
		if plr == LP then
			destroyLounge()
			ctx.notify("Lounge", "Welcome back!", 2)
		end
	end))
	table.insert(loungeConns, swingPrompt.Triggered:Connect(function(plr)
		if plr == LP then seat:Sit(ctx.features.getHumanoid()) end
	end))

	-- Teleport player onto the cloud floor
	root.CFrame = CFrame.new(center + Vector3.new(0, 4, 0))
	ctx.notify("Cloud Nine", "Lie on a cloud chair or hop on the swing. Type !lounge again to leave.", 5)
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

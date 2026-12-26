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
local activeUnmount = nil -- set while the lounge is open; restores the avatar from a seat/chair

local function destroyLounge()
	if activeUnmount then
		pcall(activeUnmount)
		activeUnmount = nil
	end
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
	local UserInputService = ctx.services.UserInputService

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

	-- Dreamy night: dark starry sky, bright hazy clouds, HEAVY fog for the misty look
	lighting.ClockTime = 0
	lighting.Brightness = 1.5
	lighting.Ambient = Color3.fromRGB(172, 174, 194)
	lighting.OutdoorAmbient = Color3.fromRGB(150, 152, 176)
	lighting.FogStart = 20
	lighting.FogEnd = 210
	lighting.FogColor = Color3.fromRGB(198, 200, 222)
	if atmo then
		atmo.Density = 0.45
		atmo.Decay = Color3.fromRGB(150, 152, 190)
		atmo.Glare = 0.15
		atmo.Haze = 10
	end

	local folder = Instance.new("Folder")
	folder.Name = "CHILLZ_Lounge"
	folder.Parent = workspace
	loungeFolder = folder

	local FLOOR_TOP = center.Y + 3

	-- Manual mount. A Roblox Seat can only pose the avatar sitting upright, so to
	-- lie flat on the chairs -- and to guarantee you move with the swing -- we
	-- anchor the HumanoidRootPart and drive its CFrame every frame from a pose
	-- function. PlatformStand stops the humanoid from fighting the pose.
	local mounted = nil -- { kind = "swing"|"chair", get = function() return CFrame end, ref = chairRecord }
	local savedHum = nil
	local function unmount()
		local hum = ctx.features.getHumanoid()
		local root = ctx.features.getRoot()
		if root then root.Anchored = false end
		if hum and savedHum then
			hum.PlatformStand = savedHum.platformStand
			hum.AutoRotate = savedHum.autoRotate
		end
		if root then root.CFrame = root.CFrame + Vector3.new(0, 3.5, 0) end
		mounted = nil
		savedHum = nil
	end
	local function mountOn(kind, getCF)
		local hum = ctx.features.getHumanoid()
		local root = ctx.features.getRoot()
		if not hum or not root then return end
		if mounted then unmount() end
		savedHum = { platformStand = hum.PlatformStand, autoRotate = hum.AutoRotate }
		hum.PlatformStand = true
		hum.AutoRotate = false
		mounted = { kind = kind, get = getCF }
		root.Anchored = true
		root.CFrame = getCF()
	end
	activeUnmount = unmount

	-- Prop positions, arranged around the spawn so you see them on arrival and can
	-- walk right up. Each is kept clear of carpet puffs so it reads cleanly.
	local swingPos = Vector3.new(center.X - 16, FLOOR_TOP, center.Z - 2)
	local archPos = Vector3.new(center.X, FLOOR_TOP, center.Z - 24)
	local chair1 = Vector3.new(center.X + 13, FLOOR_TOP, center.Z + 7)
	local chair2 = Vector3.new(center.X + 21, FLOOR_TOP, center.Z + 5)
	local clearSpots = { center + Vector3.new(0, 1, 0), swingPos, chair1, chair2 }
	local function nearClear(px, pz, r)
		for _, s in ipairs(clearSpots) do
			if (px - s.X) ^ 2 + (pz - s.Z) ^ 2 < r * r then return true end
		end
		return false
	end

	-- Walkable floor: a SOLID cloud-colored disc. Being opaque and cloud-colored it
	-- fills every gap (no black holes show through) and is what the player stands on.
	local floor = Instance.new("Part")
	floor.Shape = Enum.PartType.Cylinder
	floor.Anchored = true
	floor.CanCollide = true
	floor.CastShadow = false
	floor.Size = Vector3.new(6, 240, 240)
	floor.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	floor.Material = Enum.Material.SmoothPlastic
	floor.Color = CLOUD_COLOR
	floor.Transparency = 0
	floor.Parent = folder

	-- Cloud carpet: small OPAQUE puffs on top of the solid base for a soft bumpy
	-- texture. Low (1-4 studs) so they never bury the avatar, and skipped around the
	-- spawn and props so those areas stay flat and clear. The solid base below them
	-- means any gap shows cloud-white, never black.
	local step = 8
	for gx = -13, 13 do
		for gz = -13, 13 do
			local px = center.X + gx * step + math.random(-3, 3)
			local pz = center.Z + gz * step + math.random(-3, 3)
			local d2 = (px - center.X) ^ 2 + (pz - center.Z) ^ 2
			if d2 <= 102 * 102 and not nearClear(px, pz, 12) then
				local sz = math.random(9, 16)
				local topH = 1 + math.random() * 3
				local py = FLOOR_TOP + topH - sz / 2
				newBall(folder, Vector3.new(px, py, pz), sz, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0)
			end
		end
	end

	-- Rolling cloud hills around the rim (bigger domes, softened by fog into silhouettes)
	for i = 1, 22 do
		local a = math.rad(i * (360 / 22) + math.random(-8, 8))
		local dist = 70 + math.random() * 35
		local sz = math.random(26, 40)
		local topH = 6 + math.random() * 10
		local px = center.X + math.cos(a) * dist
		local pz = center.Z + math.sin(a) * dist
		newBall(folder, Vector3.new(px, FLOOR_TOP + topH - sz / 2, pz), sz, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0)
	end

	-- Warm sun glow peeking through the clouds (very soft, mostly below the floor)
	newBall(folder, center + Vector3.new(60, -16, 48), 44, Color3.fromRGB(246, 204, 146), Enum.Material.Neon, 0.6)

	-- Stars: tiny neon dots in the sky dome
	for i = 1, 60 do
		local ang = math.random() * math.pi * 2
		local dist = 50 + math.random() * 120
		local height = 45 + math.random() * 150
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
	local archRadius = 24
	local archN = 18
	for i = 0, archN do
		local a = math.rad(i * (180 / archN))
		newBall(folder, archPos + Vector3.new(math.cos(a) * archRadius, math.sin(a) * archRadius, 0), 6, Color3.fromRGB(246, 241, 228), Enum.Material.Neon, 0)
	end

	-- Moon swing: glowing ball at top, two thin ropes, crescent cloud seat near the
	-- ground. Pivot ~17 up, long ropes, so the seat sits at standing height (animated).
	local pivotPos = swingPos + Vector3.new(0, 17, 0)
	newBall(folder, pivotPos, 4, Color3.fromRGB(252, 248, 232), Enum.Material.Neon, 0)
	local ropeLength = 13
	local halfWidth = 3.5
	local swingSpeed = 1.0
	local swingMaxAngle = math.rad(18)

	local function newRope()
		local r = Instance.new("Part")
		r.Anchored = true
		r.CanCollide = false
		r.CastShadow = false
		r.Size = Vector3.new(0.22, ropeLength, 0.22)
		r.Material = Enum.Material.Neon
		r.Color = Color3.fromRGB(236, 232, 218)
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
		crescent[i] = newBall(folder, pivotPos, 2, Color3.fromRGB(246, 242, 230), Enum.Material.Neon, 0)
	end

	-- Plain part (not a Seat): the rider is posed manually, and a Seat would
	-- auto-sit anyone who brushes it and fight the manual pose.
	local seat = Instance.new("Part")
	seat.Anchored = true
	seat.CanCollide = false
	seat.CastShadow = false
	seat.Size = Vector3.new(4, 1, 3)
	seat.Transparency = 1
	seat.Parent = folder

	-- Prompt lives on a STATIONARY anchor at the base (the seat itself swings, which
	-- makes its button hard to tap)
	local swingAnchor = Instance.new("Part")
	swingAnchor.Anchored = true
	swingAnchor.CanCollide = false
	swingAnchor.CastShadow = false
	swingAnchor.Transparency = 1
	swingAnchor.Size = Vector3.new(3, 5, 3)
	swingAnchor.Position = swingPos + Vector3.new(0, 3, 0)
	swingAnchor.Parent = folder
	local swingPrompt = Instance.new("ProximityPrompt")
	swingPrompt.ActionText = "Hop on"
	swingPrompt.ObjectText = "Moon swing"
	swingPrompt.HoldDuration = 0
	swingPrompt.RequiresLineOfSight = false
	swingPrompt.MaxActivationDistance = 16
	swingPrompt.Parent = swingAnchor

	local swingAmp = 0
	local swingRiderCF = CFrame.new()
	local function updateSwing(t, dt)
		-- Only swing while you're actually riding it. Ease the amplitude so it
		-- builds up when you hop on and settles hanging straight when you get off.
		local target = (mounted ~= nil and mounted.kind == "swing") and 1 or 0
		swingAmp = swingAmp + (target - swingAmp) * math.clamp(dt * 2, 0, 1)
		if swingAmp < 0.002 then swingAmp = 0 end
		local angle = math.sin(t * swingSpeed) * swingMaxAngle * swingAmp
		local dir = Vector3.new(math.sin(angle), -math.cos(angle), 0)
		local side = Vector3.new(0, 0, 1)
		local seatMid = pivotPos + dir * ropeLength
		seat.CFrame = CFrame.new(seatMid + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, angle)
		-- rider pose: sit on the crescent, lean with the swing, face the travel line
		swingRiderCF = CFrame.new(seatMid + Vector3.new(0, 2.3, 0)) * CFrame.Angles(0, 0, angle) * CFrame.Angles(0, math.rad(90), 0)
		for i, rope in ipairs({ leftRope, rightRope }) do
			local off = (i == 1 and -halfWidth or halfWidth)
			local top = pivotPos + side * off
			local bot = seatMid + side * off
			local mid = (top + bot) / 2
			local len = (top - bot).Magnitude
			rope.Size = Vector3.new(0.22, len, 0.22)
			rope.CFrame = CFrame.new(mid, top) * CFrame.Angles(math.rad(90), 0, 0)
		end
		for i = 1, crescentN do
			local f = (i - 1) / (crescentN - 1)
			local zPos = (f - 0.5) * 2 * halfWidth
			local lift = ((f - 0.5) * 2) ^ 2 * 1.6
			crescent[i].CFrame = CFrame.new(seatMid + side * zPos + Vector3.new(0, lift, 0))
		end
	end
	updateSwing(0, 0)

	-- Cloud lounge chairs: chaise-lounges built from cloud balls. You LIE FLAT on
	-- your back on them (manual pose, not a Roblox Seat), and the pose follows the
	-- chair's gentle float so you drift with the cloud. Two, in their own clearing.
	local chairs = {}
	-- Orientation that lays the avatar on its back: head along the chair's local +Z
	-- (toward the raised backrest), face pointing up at the sky.
	local lieLocalRot = CFrame.fromMatrix(Vector3.zero, Vector3.new(1, 0, 0), Vector3.new(0, 0, 1))
	local function buildChair(basePos, faceYaw)
		local parts = {}
		local rot = CFrame.new(basePos + Vector3.new(0, 3, 0)) * CFrame.Angles(0, faceYaw, 0)
		local rec = { rot = rot, parts = parts, phase = math.random() * math.pi * 2, lieCF = rot }
		-- seat bed: 3 balls along local Z (the length you lie along)
		for _, dz in ipairs({ -3.2, 0, 3.2 }) do
			parts[#parts + 1] = { ball = newBall(folder, Vector3.zero, 5.5, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0), off = Vector3.new(0, 0, dz) }
		end
		-- side armrests
		parts[#parts + 1] = { ball = newBall(folder, Vector3.zero, 2.6, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0), off = Vector3.new(3, 1.4, 0) }
		parts[#parts + 1] = { ball = newBall(folder, Vector3.zero, 2.6, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0), off = Vector3.new(-3, 1.4, 0) }
		-- raised backrest / pillow at the head end (+Z)
		parts[#parts + 1] = { ball = newBall(folder, Vector3.zero, 5, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0), off = Vector3.new(0, 2.6, 5) }
		parts[#parts + 1] = { ball = newBall(folder, Vector3.zero, 4.2, CLOUD_COLOR, Enum.Material.SmoothPlastic, 0), off = Vector3.new(0, 4.2, 6.4) }
		-- prompt on a stationary anchor at the chair base
		local anchor = Instance.new("Part")
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CastShadow = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(5, 4, 9)
		anchor.Position = basePos + Vector3.new(0, 3, 0)
		anchor.Parent = folder
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Lie down"
		prompt.ObjectText = "Cloud lounger"
		prompt.HoldDuration = 0
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = 16
		prompt.Parent = anchor
		table.insert(loungeConns, prompt.Triggered:Connect(function(plr)
			if plr ~= LP then return end
			if mounted and mounted.ref == rec then
				unmount()
			else
				mountOn("chair", function() return rec.lieCF end)
				if mounted then mounted.ref = rec end
			end
		end))
		table.insert(chairs, rec)
	end
	buildChair(chair1, math.rad(205))
	buildChair(chair2, math.rad(205))

	local function updateChairs(t)
		for _, c in ipairs(chairs) do
			-- gentle floating bob; the lying pose tracks it so you bob with the cloud
			local bob = math.sin(t * 0.9 + c.phase) * 0.5
			local base = c.rot * CFrame.new(0, bob, 0)
			for _, pr in ipairs(c.parts) do
				pr.ball.CFrame = base * CFrame.new(pr.off)
			end
			c.lieCF = base * CFrame.new(0, 2.8, 0) * lieLocalRot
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
		leaf.Position = center + Vector3.new(math.random(-70, 70), math.random(15, 80), math.random(-70, 70))
		leaf.Parent = folder
		leaves[i] = {
			part = leaf,
			baseX = leaf.Position.X,
			baseZ = leaf.Position.Z,
			fall = 4 + math.random() * 4,
			spin = (math.random() - 0.5) * 2,
			sway = 2 + math.random() * 5,
			phase = math.random() * math.pi * 2,
			top = center.Y + 80,
			bottom = FLOOR_TOP + 1,
		}
	end

	-- Single Heartbeat drives swing + chairs + leaves
	table.insert(loungeConns, RunService.Heartbeat:Connect(function(dt)
		local t = tick()
		updateSwing(t, dt)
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
		-- Drive the mounted avatar's pose every frame so it sits/lies in place and
		-- moves with whatever it's on (the swing arc, the chair's float).
		if mounted then
			local root = ctx.features.getRoot()
			if root then
				root.CFrame = mounted.get()
			else
				unmount()
			end
		end
	end))

	-- Press jump (space on PC, the jump button on mobile) to get up from a mount.
	table.insert(loungeConns, UserInputService.JumpRequest:Connect(function()
		if mounted then unmount() end
	end))

	-- Leave: a small glowing cloud bubble you walk up to and tap (line-of-sight off
	-- so the clouds never block the button)
	local leaveBubble = newBall(folder, Vector3.new(center.X, FLOOR_TOP + 3, center.Z + 10), 4, Color3.fromRGB(250, 246, 232), Enum.Material.Neon, 0.1)
	local leavePrompt = Instance.new("ProximityPrompt")
	leavePrompt.ActionText = "Float back down"
	leavePrompt.ObjectText = "Leave the lounge"
	leavePrompt.HoldDuration = 0
	leavePrompt.RequiresLineOfSight = false
	leavePrompt.MaxActivationDistance = 16
	leavePrompt.Parent = leaveBubble

	table.insert(loungeConns, leavePrompt.Triggered:Connect(function(plr)
		if plr == LP then
			destroyLounge()
			ctx.notify("Lounge", "Welcome back!", 2)
		end
	end))
	table.insert(loungeConns, swingPrompt.Triggered:Connect(function(plr)
		if plr ~= LP then return end
		if mounted and mounted.kind == "swing" then
			unmount()
		else
			mountOn("swing", function() return swingRiderCF end)
		end
	end))

	-- Teleport player onto the cloud floor (clear flat spot at the center)
	root.CFrame = CFrame.new(center + Vector3.new(0, 5, 0))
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

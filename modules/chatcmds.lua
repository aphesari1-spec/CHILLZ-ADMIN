local ctx = ...
local Players = ctx.services.Players
local LP = ctx.LP

-- The command prefix is set in Settings (ctx.cfg.prefix). Read it live so a change takes effect
-- immediately, without reloading the script.
local function prefix()
	local p = ctx.cfg.prefix
	if type(p) ~= "string" or p == "" then
		return "!"
	end
	return p
end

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

reg("antislide", "Toggle anti-slide", function()
	local on = not ctx.S.antislide
	ctx.features.setAntislide(on)
	ctx.notify("Anti-Slide", on and "On" or "Off", 2)
end)

reg("antisit", "Toggle anti-sit", function()
	local on = not ctx.S.antisit
	ctx.features.setAntisit(on)
	ctx.notify("Anti-Sit", on and "On" or "Off", 2)
end)

reg("antiragdoll", "Toggle anti-ragdoll", function()
	local on = not ctx.S.antiragdoll
	ctx.features.setAntiragdoll(on)
	ctx.notify("Anti-Ragdoll", on and "On" or "Off", 2)
end)

reg("speed", "Set walk speed (!speed 100)", function(args)
	local n = tonumber(args)
	if not n then ctx.notify("Speed", "Usage: " .. prefix() .. "speed <number>", 2); return end
	local hum = ctx.features.getHumanoid()
	if hum then hum.WalkSpeed = n end
	ctx.F.ws = n
	ctx.cfg.ws = n
	ctx.notify("Speed", tostring(n), 2)
end)

reg("jumppower", "Set jump power (!jumppower 100)", function(args)
	local n = tonumber(args)
	if not n then ctx.notify("Jump", "Usage: " .. prefix() .. "jumppower <number>", 2); return end
	local hum = ctx.features.getHumanoid()
	if hum then hum.JumpPower = n end
	ctx.F.jp = n
	ctx.cfg.jp = n
	ctx.notify("Jump Power", tostring(n), 2)
end)

reg("goto", "Teleport to a player (!goto name)", function(args)
	if not args or args == "" then ctx.notify("Goto", "Usage: " .. prefix() .. "goto <player>", 2); return end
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

reg("antivoid", "Toggle anti-void (saves you from falling into the void)", function()
	local on = not ctx.features.antivoidOn()
	ctx.features.setAntivoid(on)
	ctx.notify("Anti-Void", on and "On" or "Off", 2)
end)

reg("esp", "Toggle ESP (names, health, distance through walls)", function()
	local on = not ctx.features.espOn()
	ctx.features.setEsp(on)
	ctx.notify("ESP", on and "On" or "Off", 2)
end)

reg("chams", "Toggle chams (colored player highlights through walls)", function()
	local on = not ctx.features.chamsOn()
	ctx.features.setChams(on)
	ctx.notify("Chams", on and "On" or "Off", 2)
end)

reg("friend", "Send a friend request (!friend name)", function(args)
	if not args or args == "" then ctx.notify("Friend", "Usage: !friend <player>", 2); return end
	ctx.features.friendPlayer(args)
end)

reg("unfriend", "Unfriend a player (!unfriend name)", function(args)
	if not args or args == "" then ctx.notify("Unfriend", "Usage: !unfriend <player>", 2); return end
	ctx.features.unfriendPlayer(args)
end)

reg("hide", "Hide and mute a player (!hide name)", function(args)
	if not args or args == "" then ctx.notify("Hide", "Usage: !hide <player>", 2); return end
	ctx.features.hidePlayer(args)
end)

reg("unhide", "Unhide and unmute a player (!unhide name)", function(args)
	if not args or args == "" then ctx.notify("Unhide", "Usage: !unhide <player>", 2); return end
	ctx.features.unhidePlayer(args)
end)

reg("hush", "Mute a player (!hush name)", function(args)
	if not args or args == "" then ctx.notify("Hush", "Usage: !hush <player>", 2); return end
	ctx.features.hushPlayer(args)
end)

reg("unhush", "Unmute a player (!unhush name)", function(args)
	if not args or args == "" then ctx.notify("Unhush", "Usage: !unhush <player>", 2); return end
	ctx.features.unhushPlayer(args)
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
		lighting.ExposureCompensation = savedLighting.exposure or 0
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

local function buildLounge()
	if loungeFolder then
		destroyLounge()
		ctx.notify("Lounge", "Left the lounge", 2)
		return
	end

	local root = ctx.features.getRoot()
	if not root then ctx.notify("Lounge", "No character", 2); return end

	local RunService = ctx.services.RunService
	local UserInputService = ctx.services.UserInputService

	savedPos = root.CFrame
	local center = Vector3.new(root.Position.X, 2500, root.Position.Z)

	-- ===================== Wolken map (converted from the .blend) =====================
	-- All meshes live in one pack in the repo. It's downloaded once, cached to the
	-- executor's disk, and each mesh is loaded as a FileMesh via getcustomasset.
	local PACK_URL = "https://raw.githubusercontent.com/aphesari1-spec/CHILLZ-ADMIN/refs/heads/claude/dreamy-meitner-gsnrai/assets/wolken/wolken_map.pack"
	local MAP = {
		{n="Insel_Rund", p=Vector3.new(0.0,0.0,-0.0), k="island"},
		{n="Kleine_Wolke", p=Vector3.new(-8.224,-0.079,-2.514), k="smallcloud"},
		{n="Kristall_1_1", p=Vector3.new(20.438,0.317,-11.8), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_1_2", p=Vector3.new(21.184,0.532,-11.877), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_1_3", p=Vector3.new(20.189,0.447,-12.507), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_1_4", p=Vector3.new(21.183,0.536,-11.887), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_2_1", p=Vector3.new(0.0,0.599,-23.6), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_2_2", p=Vector3.new(0.214,0.013,-22.881), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_2_3", p=Vector3.new(0.255,0.035,-22.895), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_2_4", p=Vector3.new(-0.335,-0.105,-22.929), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_3_1", p=Vector3.new(-20.438,0.325,-11.8), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_3_2", p=Vector3.new(-19.996,0.136,-12.406), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_3_3", p=Vector3.new(-20.208,0.203,-12.514), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_3_4", p=Vector3.new(-20.077,0.165,-12.457), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_4_1", p=Vector3.new(-20.438,0.532,11.8), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_4_2", p=Vector3.new(-20.179,0.504,12.504), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_4_3", p=Vector3.new(-20.667,0.658,12.514), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_4_4", p=Vector3.new(-19.957,0.599,11.225), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_5_1", p=Vector3.new(-0.0,-0.014,23.6), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_5_2", p=Vector3.new(-0.69,0.131,23.894), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_5_3", p=Vector3.new(-0.47,0.004,23.015), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_5_4", p=Vector3.new(0.637,0.039,23.204), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_6_1", p=Vector3.new(20.438,0.572,11.8), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_6_2", p=Vector3.new(21.007,0.76,12.289), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_6_3", p=Vector3.new(21.173,0.597,11.651), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Kristall_6_4", p=Vector3.new(20.742,0.428,11.114), k="crystal", col=Color3.fromRGB(255,197,84)},
		{n="Schaukel_Sitz", p=Vector3.new(-13.864,1.937,1.948), k="swingseat"},
		{n="Schaukel_Wolke", p=Vector3.new(-13.864,11.237,1.948), k="swingcloud"},
		{n="Schwebewolke_1", p=Vector3.new(55.441,-3.967,-10.777), k="cloud"},
		{n="Schwebewolke_10", p=Vector3.new(-39.292,1.05,26.007), k="cloud"},
		{n="Schwebewolke_11", p=Vector3.new(-33.122,2.686,49.105), k="cloud"},
		{n="Schwebewolke_12", p=Vector3.new(-9.38,-7.0,46.106), k="cloud"},
		{n="Schwebewolke_13", p=Vector3.new(11.142,3.515,57.32), k="cloud"},
		{n="Schwebewolke_14", p=Vector3.new(26.615,7.801,40.21), k="cloud"},
		{n="Schwebewolke_15", p=Vector3.new(47.68,7.21,32.161), k="cloud"},
		{n="Schwebewolke_16", p=Vector3.new(44.346,-0.074,9.022), k="cloud"},
		{n="Schwebewolke_2", p=Vector3.new(37.588,-7.574,-24.879), k="cloud"},
		{n="Schwebewolke_3", p=Vector3.new(31.037,-6.667,-46.015), k="cloud"},
		{n="Schwebewolke_4", p=Vector3.new(9.089,-3.797,-44.673), k="cloud"},
		{n="Schwebewolke_5", p=Vector3.new(-10.629,-7.219,-54.682), k="cloud"},
		{n="Schwebewolke_6", p=Vector3.new(-25.212,2.428,-38.092), k="cloud"},
		{n="Schwebewolke_7", p=Vector3.new(-48.996,8.956,-33.049), k="cloud"},
		{n="Schwebewolke_8", p=Vector3.new(-48.907,-6.651,-9.95), k="cloud"},
		{n="Schwebewolke_9", p=Vector3.new(-55.424,2.568,10.773), k="cloud"},
		{n="Wolkenbogen", p=Vector3.new(3.119,-0.098,-14.672), k="arch"},
		{n="Wolkenstuhl_1", p=Vector3.new(-12.944,1.422,-7.175), k="chair"},
		{n="Wolkenstuhl_2", p=Vector3.new(-8.169,1.258,-12.342), k="chair"},
	}
	local MESH_NAMES = {"Insel_Rund", "Kleine_Wolke", "Kristall_1_1", "Kristall_1_2", "Kristall_1_3", "Kristall_1_4", "Kristall_2_1", "Kristall_2_2", "Kristall_2_3", "Kristall_2_4", "Kristall_3_1", "Kristall_3_2", "Kristall_3_3", "Kristall_3_4", "Kristall_4_1", "Kristall_4_2", "Kristall_4_3", "Kristall_4_4", "Kristall_5_1", "Kristall_5_2", "Kristall_5_3", "Kristall_5_4", "Kristall_6_1", "Kristall_6_2", "Kristall_6_3", "Kristall_6_4", "Schaukel_Sitz", "Schaukel_Wolke", "Schwebewolke_1", "Schwebewolke_10", "Schwebewolke_11", "Schwebewolke_12", "Schwebewolke_13", "Schwebewolke_14", "Schwebewolke_15", "Schwebewolke_16", "Schwebewolke_2", "Schwebewolke_3", "Schwebewolke_4", "Schwebewolke_5", "Schwebewolke_6", "Schwebewolke_7", "Schwebewolke_8", "Schwebewolke_9", "Wolkenbogen", "Wolkenstuhl_1", "Wolkenstuhl_2"}

	local function has(fn) return typeof(fn) == "function" end
	local meshId = {}
	local function fileFor(name) return "chillz_wolken_" .. name .. ".mesh" end

	local function allCached()
		if not (has(isfile) and has(getcustomasset)) then return false end
		for _, n in ipairs(MESH_NAMES) do
			if not isfile(fileFor(n)) then return false end
		end
		return true
	end

	local function loadMeshes()
		if not (has(writefile) and has(getcustomasset)) then
			return false, "this executor has no writefile/getcustomasset"
		end
		if allCached() then
			for _, n in ipairs(MESH_NAMES) do meshId[n] = getcustomasset(fileFor(n)) end
			return true
		end
		local ok, data = pcall(game.HttpGet, game, PACK_URL)
		if not ok then return false, "download failed: " .. tostring(data) end
		if #data < 10 or string.sub(data, 1, 4) ~= "CWLK" then return false, "bad pack header" end
		local count = string.unpack("<I4", data, 6)
		local off = 10
		for _ = 1, count do
			local nlen = string.unpack("<B", data, off); off = off + 1
			local name = string.sub(data, off, off + nlen - 1); off = off + nlen
			local dlen = string.unpack("<I4", data, off); off = off + 4
			local mdata = string.sub(data, off, off + dlen - 1); off = off + dlen
			local path = fileFor(name)
			if not (has(isfile) and isfile(path)) then writefile(path, mdata) end
			meshId[name] = getcustomasset(path)
		end
		return true
	end

	ctx.notify("Cloud Nine", "Loading the map...", 3)
	local ok, err = loadMeshes()
	if not ok then
		ctx.notify("Lounge", "Map load failed: " .. tostring(err), 6)
		return
	end

	-- ===================== Lighting: dreamy night =====================
	local lighting = game:GetService("Lighting")
	local atmo = lighting:FindFirstChildOfClass("Atmosphere")
	savedLighting = {
		ambient = lighting.Ambient, outdoor = lighting.OutdoorAmbient, brightness = lighting.Brightness,
		clockTime = lighting.ClockTime, fogStart = lighting.FogStart, fogEnd = lighting.FogEnd, fogColor = lighting.FogColor,
		exposure = lighting.ExposureCompensation,
	}
	if atmo then
		savedLighting.atmoDecay = atmo.Decay; savedLighting.atmoDensity = atmo.Density
		savedLighting.atmoGlare = atmo.Glare; savedLighting.atmoHaze = atmo.Haze
	end
	lighting.ClockTime = 0
	lighting.Brightness = 0.7
	lighting.Ambient = Color3.fromRGB(64, 68, 92)
	lighting.OutdoorAmbient = Color3.fromRGB(54, 58, 80)
	lighting.ExposureCompensation = -0.95
	lighting.FogStart = 60
	lighting.FogEnd = 420
	lighting.FogColor = Color3.fromRGB(70, 74, 104)
	if atmo then atmo.Density = 0.35; atmo.Decay = Color3.fromRGB(70, 74, 110); atmo.Glare = 0.05; atmo.Haze = 4 end

	local folder = Instance.new("Folder")
	folder.Name = "CHILLZ_Wolken"
	folder.Parent = workspace
	loungeFolder = folder

	local CLOUDC = Color3.fromRGB(198, 208, 228)

	-- ===================== Manual sit (poses the player; works even when the game blocks Seats) =====================
	local mounted = nil -- { kind = "chair"|"swing", get = function()->CFrame, ref = name }
	local sitTrack = nil
	local function sitAnimId()
		local char = (ctx.features.getChar and ctx.features.getChar()) or (LP and LP.Character)
		if not char then return nil end
		local animate = char:FindFirstChild("Animate")
		local sit = animate and animate:FindFirstChild("sit")
		local a = sit and (sit:FindFirstChild("SitAnim") or sit:FindFirstChildWhichIsA("Animation"))
		if a and a.AnimationId ~= "" then return a.AnimationId end
		return nil
	end
	local function standUp()
		local hum = ctx.features.getHumanoid()
		local hrp = ctx.features.getRoot()
		if sitTrack then pcall(function() sitTrack:Stop() end); sitTrack = nil end
		if hum then hum.PlatformStand = false; hum.AutoRotate = true; hum.Sit = false end
		if hrp then hrp.Anchored = false; hrp.CFrame = hrp.CFrame + Vector3.new(0, 3, 0) end
		mounted = nil
	end
	local function sitMount(kind, getCF)
		local hum = ctx.features.getHumanoid()
		local hrp = ctx.features.getRoot()
		if not (hum and hrp) then return end
		if mounted then standUp() end
		hum.PlatformStand = true
		hum.AutoRotate = false
		hrp.Anchored = true
		mounted = { kind = kind, get = getCF }
		hrp.CFrame = getCF()
		local id = sitAnimId()
		local animator = hum:FindFirstChildWhichIsA("Animator")
		if id and animator then
			local anim = Instance.new("Animation")
			anim.AnimationId = id
			local ok, track = pcall(function() return animator:LoadAnimation(anim) end)
			if ok and track then
				track.Priority = Enum.AnimationPriority.Action
				track.Looped = true
				pcall(function() track:Play(0.15) end)
				sitTrack = track
			end
		end
	end
	activeUnmount = standUp

	-- ===================== Build the mesh parts =====================
	local function meshPart(name, pos, color, material, transparency)
		local id = meshId[name]
		if not id then return nil end
		local p = Instance.new("Part")
		p.Anchored = true; p.CanCollide = false; p.CastShadow = false
		p.Size = Vector3.new(2, 2, 2)
		p.Color = color or CLOUDC
		p.Material = material or Enum.Material.SmoothPlastic
		p.Transparency = transparency or 0
		p.Position = center + pos
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.FileMesh
		m.MeshId = id
		m.Scale = Vector3.new(1, 1, 1)
		m.Parent = p
		p.Parent = folder
		return p
	end

	local parts = {}
	local clouds = {}
	for _, e in ipairs(MAP) do
		local color, mat, tr = CLOUDC, Enum.Material.SmoothPlastic, 0
		if e.k == "crystal" then
			color = e.col or Color3.fromRGB(255, 197, 84); mat = Enum.Material.Neon; tr = 0.12
		elseif e.k == "swingcloud" then
			color = Color3.fromRGB(205, 210, 196); mat = Enum.Material.Neon; tr = 0
		end
		local p = meshPart(e.n, e.p, color, mat, tr)
		if p then
			parts[e.n] = p
			if e.k == "cloud" then
				clouds[#clouds + 1] = { part = p, base = center + e.p, phase = math.random() * math.pi * 2, amp = 0.6 + math.random() * 0.9, spd = 0.15 + math.random() * 0.25 }
			end
		end
	end

	-- Collidable floor under the island (a FileMesh has no mesh collision)
	local floor = Instance.new("Part")
	floor.Shape = Enum.PartType.Cylinder
	floor.Anchored = true; floor.CanCollide = true; floor.CastShadow = false
	floor.Size = Vector3.new(4, 82, 82)
	floor.CFrame = CFrame.new(center + Vector3.new(0, -1.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	floor.Transparency = 1
	floor.Parent = folder

	-- glows / point lights
	local function glow(pos, color, bright, rng)
		local a = Instance.new("Part")
		a.Anchored = true; a.CanCollide = false; a.CastShadow = false; a.Transparency = 1
		a.Size = Vector3.new(1, 1, 1); a.Position = center + pos; a.Parent = folder
		local l = Instance.new("PointLight")
		l.Color = color; l.Brightness = bright; l.Range = rng; l.Shadows = false; l.Parent = a
	end
	glow(Vector3.new(-13.864, 11.237, 1.948), Color3.fromRGB(205, 212, 255), 0.7, 18) -- moon/swing cloud
	glow(Vector3.new(-12.378, 7.637, 1.74), Color3.fromRGB(195, 205, 255), 0.5, 13)   -- swing glow
	glow(Vector3.new(3.119, 3.902, -14.672), Color3.fromRGB(255, 236, 205), 0.6, 13) -- arch glow

	-- ===================== Moon swing (real Seat, animated, carries the sitter) =====================
	-- Authored geometry: two ropes separated along Z, pivot axis = Z, so it swings along X
	-- and the bench (long axis Z) is sat facing X. An anchored Seat moved each frame carries
	-- the sitter via its SeatWeld.
	local seatMesh = parts["Schaukel_Sitz"]
	local pivot = center + Vector3.new(-13.864, 11.237, 1.948)
	local ropeLen = 9.1
	local swingMax = math.rad(30)
	local swingSpeed = 1.2
	local swingAmp = 0
	-- rope top offsets from the pivot (x, _, z), taken from the scene's rope curves
	local ropeOff = { Vector3.new(0.27, 0, 1.57), Vector3.new(-0.18, 0, -1.6) }
	local swingRiderCF = CFrame.new()

	local function makeRope()
		local r = Instance.new("Part")
		r.Anchored = true; r.CanCollide = false; r.CastShadow = false
		r.Size = Vector3.new(0.18, ropeLen, 0.18)
		r.Color = Color3.fromRGB(236, 232, 218)
		r.Material = Enum.Material.SmoothPlastic
		r.Parent = folder
		return r
	end
	local ropeL, ropeR = makeRope(), makeRope()

	local function updateSwing(dt, t)
		local target = (mounted ~= nil and mounted.kind == "swing") and 1 or 0
		swingAmp = swingAmp + (target - swingAmp) * math.clamp(dt * 2, 0, 1)
		if swingAmp < 0.002 then swingAmp = 0 end
		local ang = math.sin(t * swingSpeed) * swingMax * swingAmp
		local s, c = math.sin(ang), math.cos(ang)
		-- seat centre swings about the pivot's Z axis (travel along X)
		local seatPos = pivot + Vector3.new(ropeLen * s, -ropeLen * c, 0)
		local seatCF = CFrame.new(seatPos) * CFrame.Angles(0, 0, ang)
		if seatMesh then seatMesh.CFrame = seatCF end
		-- rider sits on the crescent, facing +X (the swing's travel, toward the island centre)
		swingRiderCF = seatCF * CFrame.new(0, 1.7, 0) * CFrame.Angles(0, math.rad(-90), 0)
		for i, rope in ipairs({ ropeL, ropeR }) do
			local off = ropeOff[i]
			local top = pivot + off
			local bot = pivot + Vector3.new(off.X * c + ropeLen * s, off.X * s - ropeLen * c, off.Z)
			rope.Size = Vector3.new(0.18, (top - bot).Magnitude, 0.18)
			rope.CFrame = CFrame.new((top + bot) / 2, top) * CFrame.Angles(math.rad(90), 0, 0)
		end
	end
	updateSwing(0, 0)

	-- ===================== Prompts =====================
	local function addPrompt(pos, action, object, onTrigger)
		local a = Instance.new("Part")
		a.Anchored = true; a.CanCollide = false; a.CastShadow = false; a.Transparency = 1
		a.Size = Vector3.new(6, 6, 6); a.Position = center + pos; a.Parent = folder
		local pr = Instance.new("ProximityPrompt")
		pr.ActionText = action; pr.ObjectText = object
		pr.HoldDuration = 0; pr.RequiresLineOfSight = false; pr.MaxActivationDistance = 18
		pr.Parent = a
		table.insert(loungeConns, pr.Triggered:Connect(function(plr) if plr == LP then onTrigger() end end))
	end

	addPrompt(Vector3.new(-13.864, 3.5, 1.948), "Hop on", "Moon swing", function()
		if mounted and mounted.kind == "swing" then standUp() else sitMount("swing", function() return swingRiderCF end) end
	end)

	-- Cloud chairs: pose the player sitting on each one (no Seat object; the game blocks Seats).
	local function addChair(name)
		local e
		for _, x in ipairs(MAP) do if x.n == name then e = x; break end end
		if not e then return end
		local chairPos = center + e.p
		-- HRP sits above the chair's seat surface, facing the island centre
		local yaw = math.atan2(-(center.X - chairPos.X), -(center.Z - chairPos.Z))
		local chairCF = CFrame.new(chairPos + Vector3.new(0, 2.6, 0)) * CFrame.Angles(0, yaw, 0)
		addPrompt(e.p + Vector3.new(0, 1.5, 0), "Sit", "Cloud chair", function()
			if mounted and mounted.ref == name then
				standUp()
			else
				sitMount("chair", function() return chairCF end)
				if mounted then mounted.ref = name end
			end
		end)
	end
	addChair("Wolkenstuhl_1")
	addChair("Wolkenstuhl_2")

	addPrompt(Vector3.new(0, 2.5, 9), "Float back down", "Leave the lounge", function()
		destroyLounge()
		ctx.notify("Lounge", "Welcome back!", 2)
	end)

	-- ===================== One Heartbeat: swing + cloud bob =====================
	table.insert(loungeConns, RunService.Heartbeat:Connect(function(dt)
		local t = tick()
		updateSwing(dt, t)
		for _, c in ipairs(clouds) do
			c.part.Position = c.base + Vector3.new(0, math.sin(t * c.spd + c.phase) * c.amp, 0)
		end
		if mounted then
			local hrp = ctx.features.getRoot()
			if hrp then hrp.CFrame = mounted.get() else standUp() end
		end
	end))

	table.insert(loungeConns, UserInputService.JumpRequest:Connect(function()
		if mounted then standUp() end
	end))

	-- land the player on the island
	root.CFrame = CFrame.new(center + Vector3.new(0, 4, 0))
	ctx.notify("Cloud Nine", "Sit on a cloud chair or hop on the swing. Jump to get up. !lounge to leave.", 5)
end


ctx.onCleanup(function()
	if loungeFolder then destroyLounge() end
end)

reg("lounge", "Toggle the cloud lounge", function()
	buildLounge()
end)

reg("music", "Open music player", function()
	if ctx.music then ctx.music.toggle() end
end)

reg("play", "Search SoundCloud and play", function(args)
	if not args or args == "" then
		ctx.notify("Music", "Usage: !play <song name>", 3)
		return
	end
	if ctx.music then ctx.music.open() end
	if ctx.musicSC then
		task.spawn(function()
			ctx.notify("Music", "Searching: " .. args, 2)
			local results, err = ctx.musicSC.search(args)
			if results and #results > 0 then
				if ctx.music then
					ctx.music.addTrack(results[1])
				end
			else
				ctx.notify("Music", err or "No results for: " .. args, 3)
			end
		end)
	end
end)

reg("skip", "Skip to next song", function()
	if ctx.music then ctx.music.playNext() end
end)

reg("stop", "Stop music", function()
	if ctx.music then ctx.music.stop() end
end)

reg("cmds", "Show all commands", function()
	local lines = {}
	for name, cmd in pairs(COMMANDS) do
		table.insert(lines, prefix() .. name .. " - " .. cmd.desc)
	end
	table.sort(lines)
	ctx.notify("Commands", table.concat(lines, "\n"), 8)
end)

local function onChat(msg)
	local P = prefix()
	if string.sub(msg, 1, #P) ~= P then return end
	local rest = string.sub(msg, #P + 1)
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

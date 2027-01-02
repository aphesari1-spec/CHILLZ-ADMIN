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
local ORDER = {} -- registration order, so the menu lists commands in the order they're written
local currentCategory = "Other"

-- Every command registered here also shows up on the Commands tab by itself (see menuItems at
-- the bottom). meta can say what it needs: { args = "player", optional = true } gives it a text box.
local function reg(name, desc, fn, meta)
	if not COMMANDS[name] then ORDER[#ORDER + 1] = name end
	COMMANDS[name] = { desc = desc, fn = fn, meta = meta or {}, category = currentCategory }
end

local function category(name)
	currentCategory = name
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

reg("play", "Search SoundCloud and play", function(args)
	if not args or args == "" then
		ctx.notify("Music", "Usage: !play <song name>", 3)
		return
	end
	local M = ctx.music
	local SC = ctx.musicSC
	if not M or not SC then ctx.notify("Music", "Not loaded", 2) return end
	task.spawn(function()
		ctx.notify("Music", "Searching: " .. args, 2)
		local results, err = SC.search(args)
		if results and #results > 0 then
			M.addToQueue(results[1])
		else
			ctx.notify("Music", err or "No results for: " .. args, 3)
		end
	end)
end)

reg("skip", "Skip to next song", function()
	if ctx.music then ctx.music.playNext() end
end)

reg("stop", "Stop music", function()
	if ctx.music then ctx.music.stopPlaying() end
end)

-- ======================== Movement, camera, world and info commands ========================
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local function usage(title, text)
	ctx.notify(title, "Usage: " .. prefix() .. text, 3)
end

-- Splits "a b c" or "a,b,c" into numbers.
local function numbers(args)
	local out = {}
	for n in string.gmatch(args or "", "[^%s,]+") do
		out[#out + 1] = tonumber(n)
	end
	return out
end

local function myRoot()
	return ctx.features.getRoot()
end

local function rootOf(plr)
	local char = plr and plr.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Moves you and clears your speed, so you don't keep flying after a teleport.
local function place(cf)
	local root = myRoot()
	if not root then
		ctx.notify("Teleport", "No character", 2)
		return false
	end
	local hum = ctx.features.getHumanoid()
	if hum and hum.SeatPart then
		hum.Sit = false
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = cf
	return true
end

local function needPlayer(title, args)
	if not args or args == "" then
		usage(title, string.lower(title) .. " <player>")
		return nil
	end
	local plr = ctx.features.findPlayer(args)
	if not plr then
		ctx.notify(title, "No player matching \"" .. args .. "\"", 2)
		return nil
	end
	if not rootOf(plr) then
		ctx.notify(title, plr.DisplayName .. " has no character right now", 2)
		return nil
	end
	return plr
end

local function behind(plr, dist)
	return rootOf(plr).CFrame * CFrame.new(0, 0, dist or 3)
end

-- Every live "toggle" command keeps its stop function here, so running it again (or unloading
-- the script) turns it off.
local live = {}
local function toggleCmd(name, title, desc, start, meta)
	meta = meta or {}
	meta.isOn = function() return live[name] ~= nil end
	reg(name, desc, function(args)
		if live[name] then
			local stop = live[name]
			live[name] = nil
			pcall(stop)
			ctx.notify(title, "Off", 2)
			return
		end
		local stop = start(args)
		if stop then
			live[name] = stop
		end
	end, meta)
end
ctx.onCleanup(function()
	for name, stop in pairs(live) do
		live[name] = nil
		pcall(stop)
	end
end)

-- Teleporting ---------------------------------------------------------------------------------
category("Teleport")
local function shiftBy(title, args, fn)
	local n = tonumber(args) or 10
	local root = myRoot()
	if root and place(fn(root, n)) then
		ctx.notify(title, n .. " studs", 2)
	end
end
reg("tpup", "Teleport straight up (!tpup 20)", function(args)
	shiftBy("TP up", args, function(root, n) return root.CFrame + Vector3.new(0, n, 0) end)
end, { args = "studs, default 10", optional = true })
reg("tpdown", "Teleport straight down (!tpdown 20)", function(args)
	shiftBy("TP down", args, function(root, n) return root.CFrame - Vector3.new(0, n, 0) end)
end, { args = "studs, default 10", optional = true })
reg("thru", "Teleport forward, through a wall (!thru 8)", function(args)
	shiftBy("Thru", args, function(root, n)
		local look = root.CFrame.LookVector
		return root.CFrame + Vector3.new(look.X, 0, look.Z).Unit * n
	end)
end, { args = "studs, default 10", optional = true })

reg("tppos", "Teleport to coordinates (!tppos 0 50 0)", function(args)
	local n = numbers(args)
	if not (n[1] and n[2] and n[3]) then usage("TP pos", "tppos <x> <y> <z>"); return end
	local root = myRoot()
	if root and place(CFrame.new(n[1], n[2], n[3]) * root.CFrame.Rotation) then
		ctx.notify("TP pos", string.format("%d, %d, %d", n[1], n[2], n[3]), 2)
	end
end, { args = "x y z" })

reg("position", "Show and copy where you are", function()
	local root = myRoot()
	if not root then return end
	local p = root.Position
	local text = string.format("%.1f, %.1f, %.1f", p.X, p.Y, p.Z)
	if setclipboard then pcall(setclipboard, text) end
	ctx.notify("Position", text .. (setclipboard and " (copied)" or ""), 4)
end)

local function otherPlayers()
	local list = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LP and rootOf(plr) then
			list[#list + 1] = plr
		end
	end
	return list
end

local function byDistance(pickFarthest)
	local root = myRoot()
	if not root then return nil end
	local best, bestDist
	for _, plr in ipairs(otherPlayers()) do
		local d = (rootOf(plr).Position - root.Position).Magnitude
		if not bestDist or (pickFarthest and d > bestDist) or (not pickFarthest and d < bestDist) then
			best, bestDist = plr, d
		end
	end
	return best, bestDist
end

reg("nearest", "Teleport to the closest player", function()
	local plr, d = byDistance(false)
	if not plr then ctx.notify("Nearest", "Nobody else is here", 2); return end
	if place(behind(plr)) then ctx.notify("Nearest", plr.DisplayName .. " (" .. math.floor(d) .. " studs)", 2) end
end)
reg("farthest", "Teleport to the farthest player", function()
	local plr, d = byDistance(true)
	if not plr then ctx.notify("Farthest", "Nobody else is here", 2); return end
	if place(behind(plr)) then ctx.notify("Farthest", plr.DisplayName .. " (" .. math.floor(d) .. " studs)", 2) end
end)
reg("torandom", "Teleport to a random player", function()
	local list = otherPlayers()
	if #list == 0 then ctx.notify("Random", "Nobody else is here", 2); return end
	local plr = list[math.random(#list)]
	if place(behind(plr)) then ctx.notify("Random", plr.DisplayName, 2) end
end)
reg("creep", "Teleport right behind a player (!creep name)", function(args)
	local plr = needPlayer("Creep", args)
	if plr and place(behind(plr, 2.5)) then ctx.notify("Creep", "Behind " .. plr.DisplayName, 2) end
end, { args = "player" })

toggleCmd("loopgoto", "Loop goto", "Keep teleporting behind a player; run again to stop (!loopgoto name)", function(args)
	local plr = needPlayer("Loop goto", args)
	if not plr then return nil end
	local conns = {}
	conns[1] = RunService.Heartbeat:Connect(function()
		if rootOf(plr) then place(behind(plr)) end
	end)
	conns[2] = Players.PlayerRemoving:Connect(function(left)
		if left == plr and live.loopgoto then
			live.loopgoto()
			live.loopgoto = nil
			ctx.notify("Loop goto", plr.DisplayName .. " left", 2)
		end
	end)
	ctx.notify("Loop goto", "Following " .. plr.DisplayName .. ". Run it again to stop.", 3)
	return function()
		for _, c in ipairs(conns) do c:Disconnect() end
	end
end, { args = "player" })

-- Gliding moves you a little each frame instead of snapping, at TWEEN_SPEED studs per second.
local TWEEN_SPEED = 60
local glideToken = 0
local function glideTo(title, getGoal)
	glideToken += 1
	local token = glideToken
	task.spawn(function()
		while token == glideToken do
			local dt = RunService.Heartbeat:Wait()
			local root, goal = myRoot(), getGoal()
			if not (root and goal) then break end
			local gap = goal.Position - root.Position
			if gap.Magnitude <= TWEEN_SPEED * dt then
				place(goal)
				break
			end
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = root.CFrame.Rotation + (root.Position + gap.Unit * TWEEN_SPEED * dt)
		end
		if token == glideToken then ctx.notify(title, "Arrived", 2) end
	end)
end
reg("tweengoto", "Glide to a player instead of snapping (!tweengoto name)", function(args)
	local plr = needPlayer("Glide", args)
	if not plr then return end
	ctx.notify("Glide", "Gliding to " .. plr.DisplayName, 2)
	glideTo("Glide", function() return rootOf(plr) and behind(plr) end)
end, { args = "player" })
reg("tweenpos", "Glide to coordinates (!tweenpos 0 50 0)", function(args)
	local n = numbers(args)
	if not (n[1] and n[2] and n[3]) then usage("Glide", "tweenpos <x> <y> <z>"); return end
	local goal = CFrame.new(n[1], n[2], n[3])
	ctx.notify("Glide", string.format("Gliding to %d, %d, %d", n[1], n[2], n[3]), 2)
	glideTo("Glide", function()
		local root = myRoot()
		return root and goal * root.CFrame.Rotation
	end)
end, { args = "x y z" })
reg("tweenspeed", "Set the glide speed in studs per second (!tweenspeed 100)", function(args)
	local n = tonumber(args)
	if not n then usage("Glide", "tweenspeed <number>"); return end
	TWEEN_SPEED = math.clamp(n, 5, 1000)
	ctx.notify("Glide", "Speed " .. TWEEN_SPEED, 2)
end, { args = "studs per second" })
reg("untween", "Stop gliding", function()
	glideToken += 1
	ctx.notify("Glide", "Stopped", 2)
end)

toggleCmd("walkto", "Walk to", "Walk to a player normally; run again to stop (!walkto name)", function(args)
	local plr = needPlayer("Walk to", args)
	if not plr then return nil end
	local on = true
	task.spawn(function()
		while on do
			local hum, theirs = ctx.features.getHumanoid(), rootOf(plr)
			if not (hum and theirs) or not plr.Parent then break end
			hum:MoveTo(theirs.Position)
			task.wait(0.2)
		end
	end)
	ctx.notify("Walk to", "Walking to " .. plr.DisplayName .. ". Run it again to stop.", 3)
	return function()
		on = false
		local hum, root = ctx.features.getHumanoid(), myRoot()
		if hum and root then hum:MoveTo(root.Position) end
	end
end, { args = "player" })

-- Where you last died, for !flashback. A death in the void doesn't count.
local lastDeath
local function watchDeath(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum then return end
	hum.Died:Connect(function()
		local root = char:FindFirstChild("HumanoidRootPart")
		if root and root.Position.Y > workspace.FallenPartsDestroyHeight + 10 then
			lastDeath = root.CFrame
		end
	end)
end
if LP.Character then task.spawn(watchDeath, LP.Character) end
ctx.bind(LP.CharacterAdded, function(char) task.spawn(watchDeath, char) end)

-- Puts a freshly spawned character at spot, holding it there briefly while the game settles.
local function settleAt(char, spot)
	local root = char:WaitForChild("HumanoidRootPart", 10)
	if not root then return end
	local t0 = os.clock()
	while root.Parent and os.clock() - t0 < 1 do
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = spot
		RunService.Heartbeat:Wait()
	end
end

reg("flashback", "Teleport to where you last died", function()
	if not lastDeath then ctx.notify("Flashback", "You haven't died yet", 2); return end
	if place(lastDeath) then ctx.notify("Flashback", "Back where you died", 2) end
end)

reg("refresh", "Respawn and come back to the same spot", function()
	local root, hum = myRoot(), ctx.features.getHumanoid()
	if not (root and hum) then ctx.notify("Refresh", "No character", 2); return end
	local spot = root.CFrame
	local conn
	conn = LP.CharacterAdded:Connect(function(char)
		conn:Disconnect()
		settleAt(char, spot)
	end)
	task.delay(15, function() if conn.Connected then conn:Disconnect() end end)
	hum.Health = 0
	ctx.notify("Refresh", "Respawning here", 2)
end)

-- Waypoints are saved per game, so each map keeps its own list.
local function waypointList()
	ctx.cfg.waypoints = type(ctx.cfg.waypoints) == "table" and ctx.cfg.waypoints or {}
	local key = tostring(game.PlaceId)
	ctx.cfg.waypoints[key] = ctx.cfg.waypoints[key] or {}
	return ctx.cfg.waypoints[key]
end
reg("setwaypoint", "Save where you are as a waypoint (!setwaypoint base)", function(args)
	if not args then usage("Waypoint", "setwaypoint <name>"); return end
	local root = myRoot()
	if not root then return end
	local p = root.Position
	waypointList()[string.lower(args)] = { p.X, p.Y, p.Z }
	ctx.config.autosave()
	ctx.notify("Waypoint", "Saved \"" .. args .. "\"", 2)
end, { args = "waypoint name" })
reg("gotowaypoint", "Teleport to a waypoint (!gotowaypoint base)", function(args)
	if not args then usage("Waypoint", "gotowaypoint <name>"); return end
	local w = waypointList()[string.lower(args)]
	if not w then ctx.notify("Waypoint", "No waypoint named \"" .. args .. "\"", 2); return end
	local root = myRoot()
	if root and place(CFrame.new(w[1], w[2], w[3]) * root.CFrame.Rotation) then
		ctx.notify("Waypoint", "At \"" .. args .. "\"", 2)
	end
end, { args = "waypoint name" })
reg("deletewaypoint", "Delete a waypoint (!deletewaypoint base)", function(args)
	if not args then usage("Waypoint", "deletewaypoint <name>"); return end
	local list = waypointList()
	if not list[string.lower(args)] then ctx.notify("Waypoint", "No waypoint named \"" .. args .. "\"", 2); return end
	list[string.lower(args)] = nil
	ctx.config.autosave()
	ctx.notify("Waypoint", "Deleted \"" .. args .. "\"", 2)
end, { args = "waypoint name" })
reg("waypoints", "List your waypoints in this game", function()
	local names = {}
	for name in pairs(waypointList()) do names[#names + 1] = name end
	table.sort(names)
	ctx.notify("Waypoints", #names == 0 and "None saved in this game" or table.concat(names, ", "), 5)
end)

-- Moving --------------------------------------------------------------------------------------
category("Moving")
-- Pressing or holding a key; does nothing while you type in a text box.
local function onKey(key, down, up)
	local c1 = UIS.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == key then down() end
	end)
	local c2 = up and UIS.InputEnded:Connect(function(input)
		if input.KeyCode == key then up() end
	end)
	return function()
		c1:Disconnect()
		if c2 then c2:Disconnect() end
	end
end

toggleCmd("sprint", "Sprint", "Hold Shift to run faster (!sprint 2 = twice as fast)", function(args)
	local mult = math.clamp(tonumber(args) or 1.6, 1.1, 10)
	local base
	local stopKey = onKey(Enum.KeyCode.LeftShift, function()
		if not base then base = ctx.F.ws; ctx.F.ws = base * mult end
	end, function()
		if base then ctx.F.ws = base; base = nil end
	end)
	ctx.notify("Sprint", "Hold Shift to run " .. mult .. "x faster", 3)
	return function()
		stopKey()
		if base then ctx.F.ws = base end
	end
end)

toggleCmd("dash", "Dash", "Press X to dash forward", function(args)
	local power = math.clamp(tonumber(args) or 1, 0.2, 5)
	local ready = 0
	local stopKey = onKey(Enum.KeyCode.X, function()
		if os.clock() < ready then return end
		ready = os.clock() + 0.6
		local hum, root = ctx.features.getHumanoid(), myRoot()
		if not (hum and root) then return end
		local dir = hum.MoveDirection.Magnitude > 0.1 and hum.MoveDirection or root.CFrame.LookVector
		dir = Vector3.new(dir.X, 0, dir.Z)
		if dir.Magnitude < 0.01 then return end
		root.AssemblyLinearVelocity = dir.Unit * 110 * power + Vector3.new(0, 6, 0)
	end)
	ctx.notify("Dash", "Press X to dash", 3)
	return stopKey
end)

reg("airwalk", "Toggle airwalk: walk on air, up / down buttons or E / Q change height", function()
	local on = not ctx.features.airwalkOn()
	ctx.features.setAirwalk(on)
	if not on then ctx.notify("Airwalk", "Off", 2) end
end)

local defaultHip
reg("hipheight", "Set how high you stand; no number puts it back (!hipheight 5)", function(args)
	local hum = ctx.features.getHumanoid()
	if not hum then return end
	defaultHip = defaultHip or hum.HipHeight
	local n = tonumber(args)
	hum.HipHeight = n or defaultHip
	ctx.notify("Hip height", tostring(hum.HipHeight), 2)
end, { args = "number, empty resets", optional = true })
ctx.bind(LP.CharacterAdded, function() defaultHip = nil end)

toggleCmd("freeze", "Freeze", "Freeze yourself in place; run again to unfreeze", function()
	local root = myRoot()
	if not root then return nil end
	root.Anchored = true
	ctx.notify("Freeze", "Frozen. Run it again to unfreeze.", 3)
	return function()
		if root.Parent then root.Anchored = false end
	end
end)

reg("sit", "Sit down where you are", function()
	if ctx.S.antisit then ctx.notify("Sit", "Turn Anti-Sit off first", 2); return end
	local hum = ctx.features.getHumanoid()
	if hum then hum.Sit = true end
end)

-- Camera --------------------------------------------------------------------------------------
category("Camera")
reg("maxzoom", "Set how far out your camera can zoom (!maxzoom 500)", function(args)
	local n = tonumber(args)
	if not n then usage("Max zoom", "maxzoom <number>"); return end
	LP.CameraMaxZoomDistance = n
	ctx.notify("Max zoom", tostring(n), 2)
end, { args = "zoom distance" })

toggleCmd("unlockcam", "Unlock camera", "Get out of forced first person and zoom limits", function()
	local was = { LP.CameraMode, LP.CameraMinZoomDistance, LP.CameraMaxZoomDistance }
	local function apply()
		LP.CameraMode = Enum.CameraMode.Classic
		LP.CameraMinZoomDistance = 0.5
		if LP.CameraMaxZoomDistance < 400 then LP.CameraMaxZoomDistance = 400 end
	end
	apply()
	local acc = 0
	local conn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.5 then acc = 0; pcall(apply) end -- games often set it back
	end)
	ctx.notify("Unlock camera", "On", 2)
	return function()
		conn:Disconnect()
		pcall(function()
			LP.CameraMode, LP.CameraMinZoomDistance, LP.CameraMaxZoomDistance = was[1], was[2], was[3]
		end)
	end
end)

reg("firstperson", "Lock the camera in first person", function()
	LP.CameraMode = Enum.CameraMode.LockFirstPerson
	ctx.notify("Camera", "First person", 2)
end)
reg("thirdperson", "Unlock the camera from first person", function()
	LP.CameraMode = Enum.CameraMode.Classic
	if LP.CameraMaxZoomDistance < 20 then LP.CameraMaxZoomDistance = 128 end
	ctx.notify("Camera", "Third person", 2)
end)

toggleCmd("lookat", "Look at", "Keep your camera pointed at a player (!lookat name)", function(args)
	local plr = needPlayer("Look at", args)
	if not plr then return nil end
	local bind = "ChillzLookAt"
	RunService:BindToRenderStep(bind, Enum.RenderPriority.Camera.Value + 1, function()
		local char = plr.Character
		local aim = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
		local cam = workspace.CurrentCamera
		if aim and cam then cam.CFrame = CFrame.lookAt(cam.CFrame.Position, aim.Position) end
	end)
	ctx.notify("Look at", plr.DisplayName .. ". Run it again to stop.", 3)
	return function() pcall(function() RunService:UnbindFromRenderStep(bind) end) end
end, { args = "player" })

reg("fixcam", "Put your camera back to normal", function()
	for _, name in ipairs({ "lookat", "unlockcam" }) do
		if live[name] then pcall(live[name]); live[name] = nil end
	end
	ctx.features.viewPlayer(nil)
	local cam = workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		cam.CameraSubject = ctx.features.getHumanoid()
	end
	ctx.features.setFov(70)
	LP.CameraMode = Enum.CameraMode.Classic
	if LP.CameraMaxZoomDistance < 20 then LP.CameraMaxZoomDistance = 128 end
	ctx.notify("Camera", "Reset", 2)
end)

toggleCmd("zoomfov", "Zoom", "Hold Z to zoom in like a scope (!zoomfov 20)", function(args)
	local fov = math.clamp(tonumber(args) or 20, 5, 60)
	local was
	local stopKey = onKey(Enum.KeyCode.Z, function()
		local cam = workspace.CurrentCamera
		if cam and not was then was = cam.FieldOfView; cam.FieldOfView = fov end
	end, function()
		local cam = workspace.CurrentCamera
		if cam and was then cam.FieldOfView = was end
		was = nil
	end)
	ctx.notify("Zoom", "Hold Z to zoom", 3)
	return stopKey
end)

-- World (only on your screen) -----------------------------------------------------------------
category("World")
-- Saves the Lighting properties we touch once, so every toggle can put them back exactly.
local function saveProps(obj, names)
	local t = {}
	for _, n in ipairs(names) do
		local ok, v = pcall(function() return obj[n] end)
		if ok then t[n] = v end
	end
	return function()
		for n, v in pairs(t) do pcall(function() obj[n] = v end) end
	end
end

toggleCmd("fullbright", "Fullbright", "Light up dark maps; run again to undo", function()
	local restore = saveProps(Lighting, { "Brightness", "ClockTime", "FogEnd", "GlobalShadows", "Ambient", "OutdoorAmbient" })
	local function apply()
		Lighting.Brightness = 2
		Lighting.ClockTime = 14
		Lighting.FogEnd = 1e6
		Lighting.GlobalShadows = false
		Lighting.Ambient = Color3.fromRGB(178, 178, 178)
		Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
	end
	apply()
	local acc = 0
	local conn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 1 then acc = 0; pcall(apply) end -- day/night scripts change it back
	end)
	ctx.notify("Fullbright", "On", 2)
	return function() conn:Disconnect(); restore() end
end)

local TIMES = { day = 14, noon = 12, night = 0, midnight = 0, dawn = 6, morning = 8, sunset = 18, dusk = 19 }
local function setTime(v, label)
	Lighting.ClockTime = v
	ctx.notify("Time", label or tostring(v), 2)
end
reg("time", "Set the time of day: 0-24, or day / night / dawn / sunset", function(args)
	local v = tonumber(args) or (args and TIMES[string.lower(args)])
	if not v then usage("Time", "time <0-24 or day / night / dawn / sunset>"); return end
	setTime(math.clamp(v, 0, 24), args)
end, { args = "0-24, day, night, sunset" })
reg("day", "Make it day", function() setTime(14, "Day") end)
reg("night", "Make it night", function() setTime(0, "Night") end)

toggleCmd("nofog", "No fog", "Remove fog; run again to bring it back", function()
	local restores = { saveProps(Lighting, { "FogStart", "FogEnd" }) }
	Lighting.FogStart, Lighting.FogEnd = 0, 1e6
	for _, a in ipairs(Lighting:GetChildren()) do
		if a:IsA("Atmosphere") then
			restores[#restores + 1] = saveProps(a, { "Density", "Haze" })
			a.Density, a.Haze = 0, 0
		end
	end
	ctx.notify("No fog", "On", 2)
	return function() for _, r in ipairs(restores) do r() end end
end)

toggleCmd("xray", "X-ray", "See through walls; run again to undo", function()
	local saved = {}
	local function isCharacterPart(part)
		local model = part:FindFirstAncestorOfClass("Model")
		return model and Players:GetPlayerFromCharacter(model) ~= nil
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.6 and not isCharacterPart(d) and d.Name ~= "ChillzAirwalk" and d.Name ~= "ChillzAirBlock" then
			saved[d] = d.Transparency
			d.Transparency = 0.6
		end
	end
	ctx.notify("X-ray", "On", 2)
	return function()
		for part, t in pairs(saved) do
			if part.Parent then part.Transparency = t end
		end
	end
end)

toggleCmd("antilag", "Anti-lag", "Lower graphics for more FPS; run again to undo", function()
	local restores = { saveProps(Lighting, { "GlobalShadows" }) }
	Lighting.GlobalShadows = false
	for _, e in ipairs(Lighting:GetChildren()) do
		if e:IsA("PostEffect") and e.Enabled then
			restores[#restores + 1] = saveProps(e, { "Enabled" })
			e.Enabled = false
		end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if (d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles")) and d.Enabled then
			restores[#restores + 1] = saveProps(d, { "Enabled" })
			d.Enabled = false
		end
	end
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		restores[#restores + 1] = saveProps(terrain, { "Decoration" })
		pcall(function() terrain.Decoration = false end)
	end
	local quality
	pcall(function()
		quality = settings().Rendering.QualityLevel
		settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
	end)
	ctx.notify("Anti-lag", "On", 2)
	return function()
		for _, r in ipairs(restores) do r() end
		if quality then pcall(function() settings().Rendering.QualityLevel = quality end) end
	end
end)

-- Servers -------------------------------------------------------------------------------------
category("Servers")
local function hopBy(title, pickMost)
	ctx.notify(title, "Looking for a server...", 2)
	task.spawn(function()
		local best
		for _, s in ipairs(ctx.features.fetchServers(100)) do
			if s.id ~= game.JobId and (s.playing or 0) < (s.maxPlayers or 0) then
				if not best or (pickMost and s.playing > best.playing) or (not pickMost and s.playing < best.playing) then
					best = s
				end
			end
		end
		if not best then ctx.notify(title, "No open servers found", 3); return end
		ctx.notify(title, best.playing .. "/" .. best.maxPlayers .. " players", 3)
		ctx.features.joinServer(best.id)
	end)
end
reg("shlowest", "Server hop to the emptiest server", function() hopBy("Emptiest server", false) end)
reg("shmost", "Server hop to the fullest server that has room", function() hopBy("Fullest server", true) end)

reg("join", "Join a server by its job ID (!join <id>)", function(args)
	if not args then usage("Join", "join <job id>"); return end
	ctx.features.joinServer((string.gsub(args, "%s", "")))
end, { args = "job id" })

local function copy(title, text)
	if not setclipboard then ctx.notify(title, "Your executor can't copy to the clipboard", 3); return end
	pcall(setclipboard, text)
	ctx.notify(title, "Copied", 2)
end
reg("copyjoinscript", "Copy a line others can run to join this exact server", function()
	copy("Join script", string.format(
		'game:GetService("TeleportService"):TeleportToPlaceInstance(%d, "%s", game:GetService("Players").LocalPlayer)',
		game.PlaceId, game.JobId))
end)
reg("jobid", "Copy this server's job ID", function() copy("Job ID", game.JobId) end)

-- Info ----------------------------------------------------------------------------------------
category("Info")
reg("ping", "Show your ping", function()
	local ms
	pcall(function() ms = game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue() end)
	if not ms then pcall(function() ms = LP:GetNetworkPing() * 2000 end) end
	ctx.notify("Ping", ms and (math.floor(ms + 0.5) .. " ms") or "Unknown", 3)
end)
reg("fps", "Show your frame rate", function()
	task.spawn(function()
		local frames, t0 = 0, os.clock()
		while os.clock() - t0 < 0.5 do
			RunService.RenderStepped:Wait()
			frames += 1
		end
		ctx.notify("FPS", math.floor(frames / (os.clock() - t0) + 0.5) .. " fps", 3)
	end)
end)
reg("playercount", "Show how many players are in the server", function()
	ctx.notify("Players", #Players:GetPlayers() .. " / " .. Players.MaxPlayers, 3)
end)
reg("serverinfo", "Show info about this server", function()
	local uptime = math.floor(workspace.DistributedGameTime / 60)
	ctx.notify("Server", string.format("%d / %d players\nPlace %d\nUp %d min\nJob %s...",
		#Players:GetPlayers(), Players.MaxPlayers, game.PlaceId, uptime, string.sub(game.JobId, 1, 8)), 5)
end)

local function joinedDate(days)
	return os.date("%d %b %Y", os.time() - days * 86400)
end
reg("whois", "Show who a player is (!whois name)", function(args)
	if not args then usage("Who is", "whois <player>"); return end
	local plr = ctx.features.findPlayer(args)
	if not plr then ctx.notify("Who is", "No player matching \"" .. args .. "\"", 2); return end
	local lines = {
		plr.DisplayName .. " (@" .. plr.Name .. ")",
		"User ID " .. plr.UserId,
		"Account " .. plr.AccountAge .. " days old (joined " .. joinedDate(plr.AccountAge) .. ")",
	}
	if plr.Team then lines[#lines + 1] = "Team " .. plr.Team.Name end
	if ctx.features.isFriendsWith and ctx.features.isFriendsWith(plr) then lines[#lines + 1] = "Your friend" end
	ctx.notify("Who is", table.concat(lines, "\n"), 6)
end, { args = "player" })
reg("age", "Show a player's account age (!age name)", function(args)
	if not args then usage("Age", "age <player>"); return end
	local plr = ctx.features.findPlayer(args)
	if not plr then ctx.notify("Age", "No player matching \"" .. args .. "\"", 2); return end
	ctx.notify("Age", plr.DisplayName .. ": " .. plr.AccountAge .. " days (joined " .. joinedDate(plr.AccountAge) .. ")", 4)
end, { args = "player" })
reg("copyname", "Copy a player's username (!copyname name)", function(args)
	local plr = args and ctx.features.findPlayer(args)
	if not plr then usage("Copy name", "copyname <player>"); return end
	copy("Copy name", plr.Name)
end, { args = "player" })
reg("copyid", "Copy a player's user ID (!copyid name)", function(args)
	local plr = args and ctx.features.findPlayer(args)
	if not plr then usage("Copy ID", "copyid <player>"); return end
	copy("Copy ID", tostring(plr.UserId))
end, { args = "player" })

toggleCmd("joinlogs", "Join logs", "Show a popup when someone joins or leaves", function()
	local a = Players.PlayerAdded:Connect(function(plr)
		ctx.notify("Joined", plr.DisplayName .. " (@" .. plr.Name .. ")", 3)
	end)
	local b = Players.PlayerRemoving:Connect(function(plr)
		if plr ~= LP then ctx.notify("Left", plr.DisplayName .. " (@" .. plr.Name .. ")", 3) end
	end)
	ctx.notify("Join logs", "On", 2)
	return function() a:Disconnect(); b:Disconnect() end
end)

toggleCmd("antiafk", "Anti-AFK", "Stop the game kicking you for being idle", function()
	local conn = LP.Idled:Connect(function()
		pcall(function()
			local vu = game:GetService("VirtualUser")
			vu:CaptureController()
			vu:ClickButton2(Vector2.new())
		end)
	end)
	ctx.notify("Anti-AFK", "On", 2)
	return function() conn:Disconnect() end
end)

-- Scripts: well-known tools loaded from their developers' own repos, the moment you run them.
category("Scripts")
local SCRIPTS = {
	{ "iy", "Infinite Yield", "Load Infinite Yield (admin commands)",
		"https://raw.githubusercontent.com/EdgeIY/infiniteyield/master/source" },
	{ "dex", "Dex Explorer", "Load Dex Explorer (browse the game's objects and properties)",
		"https://raw.githubusercontent.com/infyiff/backup/main/dex.lua" },
	{ "simplespy", "SimpleSpy", "Load SimpleSpy (watch the remotes the game fires)",
		"https://raw.githubusercontent.com/78n/SimpleSpy/main/SimpleSpyBeta.lua" },
	{ "cobalt", "Cobalt", "Load Cobalt (newer remote spy)",
		"https://gitlab.com/upio/cobalt/-/releases/permalink/latest/downloads/Cobalt.luau" },
}
local loadingScript = {}
for _, sc in ipairs(SCRIPTS) do
	local name, label, desc, url = sc[1], sc[2], sc[3], sc[4]
	reg(name, desc, function()
		if loadingScript[name] then return end
		local ls = loadstring or (getfenv and getfenv(0).loadstring)
		if type(ls) ~= "function" then
			ctx.notify(label, "Your executor can't run loadstring", 3)
			return
		end
		loadingScript[name] = true
		ctx.notify(label, "Loading...", 2)
		task.spawn(function()
			local ok, src = pcall(game.HttpGet, game, url)
			if not ok or type(src) ~= "string" or #src < 100 then
				loadingScript[name] = nil
				ctx.notify(label, "Download failed", 3)
				return
			end
			local fn, err = ls(src, "=" .. label)
			if not fn then
				loadingScript[name] = nil
				ctx.notify(label, "Couldn't load: " .. tostring(err):sub(1, 80), 4)
				return
			end
			local ran, rerr = pcall(fn)
			loadingScript[name] = nil
			if not ran then ctx.notify(label, "Error: " .. tostring(rerr):sub(1, 80), 4) end
		end)
	end)
end
-- remotespy is the usual name; it opens SimpleSpy.
reg("remotespy", "Load a remote spy (SimpleSpy)", function() COMMANDS.simplespy.fn() end)

category("Other")
reg("cmds", "List commands; !cmds <name> explains one", function(args)
	if args then
		local cmd = COMMANDS[string.lower(args)]
		if cmd then
			ctx.notify(prefix() .. string.lower(args), cmd.desc, 5)
		else
			ctx.notify("Commands", "No command called \"" .. args .. "\"", 3)
		end
		return
	end
	local names = {}
	for name in pairs(COMMANDS) do
		table.insert(names, name)
	end
	table.sort(names)
	ctx.notify("Commands (" .. #names .. ")", table.concat(names, ", ") .. "\n\n" .. prefix() .. "cmds <name> explains one.", 12)
end)

-- ======================== Commands tab ========================
-- Builds the Commands tab rows from every registered command, grouped by category. New commands
-- appear here without touching pages.lua. Commands the menu already has elsewhere are left out.
local ON_MENU_ALREADY = {
	fly = true, noclip = true, infjump = true, antislide = true, antisit = true, antiragdoll = true,
	clicktp = true, antivoid = true, esp = true, chams = true, airwalk = true, rejoin = true,
	speed = true, jumppower = true, flyspeed = true, fov = true, gravity = true, reset = true,
	goto = true, view = true, unview = true, friend = true, unfriend = true, hide = true, unhide = true,
	hush = true, unhush = true, play = true, skip = true, stop = true, cmds = true,
}
local CATEGORY_ORDER = { "Teleport", "Moving", "Combat", "Camera", "World", "Visuals", "Emotes", "Servers", "Info", "Tools", "Scripts", "Other" }

-- Extra rows (sliders, lists) another module adds under a category's tab, after its commands.
-- fn is called each time the page is built and returns a list of rows.
local EXTRA_ROWS = {}
local function addRows(cat, fn)
	EXTRA_ROWS[cat] = EXTRA_ROWS[cat] or {}
	table.insert(EXTRA_ROWS[cat], fn)
end

local function runFromMenu(name, args)
	local entry = COMMANDS[name]
	if not entry then return end
	local ok, err = pcall(entry.fn, args)
	if not ok then ctx.notify("Error", tostring(err), 3) end
	if ctx.ui and ctx.ui.refresh then
		task.defer(function() pcall(ctx.ui.refresh, true) end)
	end
end

local function title(name)
	return prefix() .. name
end

local function menuRow(name, entry)
	local meta = entry.meta
	local kw = name .. " " .. entry.category .. " chat command"
	local args = meta.args
	if not args and not meta.isOn then
		-- A command written later without meta: spot "(!name something)" in its description.
		local usageArg = string.match(entry.desc, "%(!" .. name .. " ([^%)]+)%)")
		if usageArg then args = usageArg end
	end
	if args then
		local typed = ""
		local on = meta.isOn and meta.isOn()
		return {
			type = "input",
			name = title(name),
			desc = entry.desc,
			keywords = kw,
			placeholder = meta.optional and (args .. " (optional)") or args,
			buttonText = meta.isOn and (on and "Stop" or "Start") or "Run",
			get = function() return typed end,
			set = function(v) typed = v end,
			buttonRun = function(v)
				typed = v
				local a = string.match(v or "", "^%s*(.-)%s*$")
				if a == "" and not meta.optional and not on then
					ctx.notify(title(name), "Type " .. args .. " first", 2)
					return
				end
				runFromMenu(name, a ~= "" and a or nil)
			end,
		}
	end
	if meta.isOn then
		return {
			type = "toggle",
			name = title(name),
			desc = entry.desc,
			keywords = kw,
			get = meta.isOn,
			set = function(v)
				if v ~= meta.isOn() then runFromMenu(name, nil) end
			end,
		}
	end
	return {
		type = "button",
		name = title(name),
		desc = entry.desc,
		keywords = kw,
		run = function() runFromMenu(name, nil) end,
	}
end

-- The Commands page has a row of tabs at the top: "Main" holds the page's own toggles, and each
-- chat command category gets its own tab. Rows of the other tabs are still returned (marked
-- hidden) so search, Favorites and Auto Execute find them. menuItems(baseRows) takes the page's
-- own rows and returns the whole page.
local MAIN_TAB = "Main"
local commandTab = nil
local function menuItems(baseRows)
	baseRows = baseRows or {}
	local byCat = {}
	for _, name in ipairs(ORDER) do
		local entry = COMMANDS[name]
		if entry and not ON_MENU_ALREADY[name] then
			byCat[entry.category] = byCat[entry.category] or {}
			table.insert(byCat[entry.category], menuRow(name, entry))
		end
	end
	for cat, fns in pairs(EXTRA_ROWS) do
		for _, fn in ipairs(fns) do
			local ok, rows = pcall(fn)
			if ok and type(rows) == "table" then
				byCat[cat] = byCat[cat] or {}
				for _, row in ipairs(rows) do table.insert(byCat[cat], row) end
			end
		end
	end
	local cats = {}
	for _, cat in ipairs(CATEGORY_ORDER) do
		if byCat[cat] then table.insert(cats, cat) end
	end
	local extra = {}
	for cat in pairs(byCat) do
		if not table.find(CATEGORY_ORDER, cat) then table.insert(extra, cat) end
	end
	table.sort(extra)
	for _, cat in ipairs(extra) do table.insert(cats, cat) end

	local tabs = { MAIN_TAB }
	for _, cat in ipairs(cats) do table.insert(tabs, cat) end
	local valid = function(t) return t == MAIN_TAB or byCat[t] ~= nil end
	if not (commandTab and valid(commandTab)) then
		commandTab = ctx.cfg.commandTab
		if not (commandTab and valid(commandTab)) then commandTab = MAIN_TAB end
	end

	local items = {
		{
			type = "tabs",
			key = "commands",
			options = tabs,
			get = function() return commandTab end,
			set = function(v)
				commandTab = v
				ctx.cfg.commandTab = v
				ctx.config.autosave()
				if ctx.ui and ctx.ui.refresh then ctx.ui.refresh() end
			end,
		},
	}
	for _, row in ipairs(baseRows) do
		row.hidden = commandTab ~= MAIN_TAB
		table.insert(items, row)
	end
	for _, cat in ipairs(cats) do
		for _, row in ipairs(byCat[cat]) do
			row.hidden = cat ~= commandTab
			table.insert(items, row)
		end
	end
	return items
end

ctx.commands = {
	menuItems = menuItems, run = runFromMenu, list = COMMANDS,
	-- For other modules that add commands (modules/tools.lua).
	reg = reg, category = category, toggleCmd = toggleCmd, addRows = addRows,
	live = function(name) return live[name] ~= nil end,
	helpers = { usage = usage, numbers = numbers, myRoot = myRoot, place = place,
		needPlayer = needPlayer, rootOf = rootOf, prefix = prefix, saveProps = saveProps },
}

local lastCmd -- for !r
-- Runs "command args" typed without the prefix. Aliases (from !alias) swap in their command
-- first; history feeds !cmdhistory. Chat, key binds and aliases all come through here.
local ALIASES = {}
local HISTORY = {}
local function runLine(line, depth)
	local cmd, args = string.match(line or "", "^%s*(%S+)%s*(.*)")
	if not cmd then return false end
	cmd = string.lower(cmd)
	args = args ~= "" and args or nil
	if cmd == "r" then
		-- Repeat the last command you ran
		if not lastCmd then ctx.notify("Repeat", "No command to repeat yet", 2); return false end
		cmd, args = lastCmd.cmd, lastCmd.args
	end
	local alias = not COMMANDS[cmd] and ALIASES[cmd]
	if alias and (depth or 0) < 4 then
		return runLine(alias .. (args and (" " .. args) or ""), (depth or 0) + 1)
	end
	local entry = COMMANDS[cmd]
	if not entry then return false end
	lastCmd = { cmd = cmd, args = args }
	table.insert(HISTORY, 1, cmd .. (args and (" " .. args) or ""))
	if #HISTORY > 30 then table.remove(HISTORY) end
	local ok, err = pcall(entry.fn, args)
	if not ok then
		ctx.notify("Error", tostring(err), 3)
	end
	return true
end
ctx.commands.runLine = runLine
ctx.commands.aliases = ALIASES
ctx.commands.history = HISTORY

local function onChat(msg)
	local P = prefix()
	if string.sub(msg, 1, #P) ~= P then return end
	runLine(string.sub(msg, #P + 1))
end

if LP then
	ctx.bind(LP.Chatted, onChat)
end

return COMMANDS

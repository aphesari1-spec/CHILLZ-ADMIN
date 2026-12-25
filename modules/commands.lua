-- CHILLZ command system: standalone commands registered into ctx.commands.
-- Each command has a name, description, args pattern, aliases, and exec function.
local ctx = ...
assert(type(ctx) == "table", "modules/commands.lua expected context table")

local Players        = ctx.services.Players
local RunService     = ctx.services.RunService
local UIS            = ctx.services.UserInputService
local TweenService   = ctx.services.TweenService
local Lighting       = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")
local HttpService    = game:GetService("HttpService")
local StarterGui     = game:GetService("StarterGui")
local LP = ctx.LP

----------------------------------------------------------------------------
-- Registry
----------------------------------------------------------------------------
local registry = {}  -- { {name, desc, args, aliases, exec, cat} }
local byName   = {}  -- name -> entry (includes aliases)

local function reg(name, desc, args, aliases, cat, fn)
	local entry = { name = name, desc = desc, args = args or "", aliases = aliases or {}, exec = fn, cat = cat or "misc" }
	registry[#registry + 1] = entry
	byName[name:lower()] = entry
	for _, a in ipairs(aliases or {}) do
		byName[a:lower()] = entry
	end
	return entry
end

local function notify(title, text, dur)
	if ctx.notify then ctx.notify(title, text, dur or 3) end
end

----------------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------------
local function getChar()
	return LP.Character
end
local function getHum()
	local c = getChar()
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function getRoot()
	local c = getChar()
	local h = c and c:FindFirstChildOfClass("Humanoid")
	return h and h.RootPart
end
local function findPlayers(query)
	if not query or query == "" then return {} end
	local q = query:lower()
	if q == "me" or q == "." then return { LP } end
	if q == "all" or q == "*" then return Players:GetPlayers() end
	if q == "others" then
		local out = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LP then out[#out + 1] = p end
		end
		return out
	end
	if q == "random" then
		local all = Players:GetPlayers()
		return #all > 0 and { all[math.random(#all)] } or {}
	end
	if q == "nearest" or q == "closest" then
		local root = getRoot()
		if not root then return {} end
		local best, bestDist = nil, math.huge
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= LP and p.Character then
				local r = p.Character:FindFirstChild("HumanoidRootPart")
				if r then
					local d = (r.Position - root.Position).Magnitude
					if d < bestDist then best, bestDist = p, d end
				end
			end
		end
		return best and { best } or {}
	end
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Name:lower():sub(1, #q) == q or p.DisplayName:lower():sub(1, #q) == q then
			out[#out + 1] = p
		end
	end
	return out
end

local function clampNum(v, default, lo, hi)
	return math.clamp(tonumber(v) or default, lo or 0, hi or 9999)
end

local function copyToClipboard(title, value)
	local cb = setclipboard or toclipboard
	if not cb then notify(title, "Clipboard not supported") return end
	pcall(cb, tostring(value))
	notify(title, "Copied to clipboard")
end

----------------------------------------------------------------------------
-- Live toggles (each command that stays on stores its undo here)
----------------------------------------------------------------------------
local live = {}

local function toggle(cat, name, aliases, desc, args, title, startFn)
	local entry = reg(name, desc, args, aliases, cat, function(a)
		if live[name] then live[name](); live[name] = nil end
		local undo = startFn(a)
		if not undo then return end
		live[name] = undo
		notify(title, "On")
	end)
	entry.isToggle = true
	local off = reg("un" .. name, "Turn off " .. title:lower(), "", {}, cat, function()
		local undo = live[name]
		live[name] = nil
		if undo then undo() end
		notify(title, "Off")
	end)
	off.hidden = true
end

----------------------------------------------------------------------------
-- MOVEMENT
----------------------------------------------------------------------------

reg("speed", "Set walk speed", "<n>", {"ws"}, "movement", function(a)
	local h = getHum()
	if not h then return end
	h.WalkSpeed = clampNum(a[2], 16, 0, 500)
	notify("Speed", "Set to " .. h.WalkSpeed)
end)

reg("jump", "Set jump power", "<n>", {"jp"}, "movement", function(a)
	local h = getHum()
	if not h then return end
	h.UseJumpPower = true
	h.JumpPower = clampNum(a[2], 50, 0, 1000)
	notify("Jump", "Set to " .. h.JumpPower)
end)

reg("hipheight", "Set hip height", "<n>", {"hh"}, "movement", function(a)
	local h = getHum()
	if not h then return end
	h.HipHeight = clampNum(a[2], 2, -50, 500)
	notify("HipHeight", "Set to " .. h.HipHeight)
end)

reg("gravity", "Set workspace gravity", "<n>", {"grav"}, "movement", function(a)
	workspace.Gravity = clampNum(a[2], 196.2, 0, 10000)
	notify("Gravity", "Set to " .. workspace.Gravity)
end)

reg("nogravity", "Zero gravity", "", {"zerog"}, "movement", function()
	workspace.Gravity = 0
	notify("Gravity", "Zero")
end)

reg("resetgravity", "Reset gravity to default", "", {}, "movement", function()
	workspace.Gravity = 196.2
	notify("Gravity", "Reset")
end)

toggle("movement", "infjump", {"ij"}, "Infinite jump", "", "InfJump", function()
	local conn = UIS.JumpRequest:Connect(function()
		local h = getHum()
		if h then h:ChangeState(Enum.HumanoidStateType.Jumping) end
	end)
	return function() conn:Disconnect() end
end)

toggle("movement", "airwalk", {"aw"}, "Walk on air", "", "AirWalk", function()
	local part = Instance.new("Part")
	part.Size = Vector3.new(6, 0.1, 6)
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = true
	part.Name = "CHILLZ_AirWalk"
	part.Parent = workspace
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		if root then part.CFrame = root.CFrame * CFrame.new(0, -3.5, 0) end
	end)
	return function() conn:Disconnect() pcall(function() part:Destroy() end) end
end)

toggle("movement", "float", {}, "Float in place", "", "Float", function()
	local root = getRoot()
	local hum = getHum()
	if not root or not hum then return nil end
	local bp = Instance.new("BodyPosition")
	bp.Name = "CHILLZ_Float"
	bp.Position = root.Position
	bp.MaxForce = Vector3.new(0, math.huge, 0)
	bp.P = 10000
	bp.D = 1000
	bp.Parent = root
	return function() pcall(function() bp:Destroy() end) end
end)

toggle("movement", "swim", {}, "Swim in air", "", "Swim", function()
	local hum = getHum()
	if not hum then return nil end
	local conn = RunService.Heartbeat:Connect(function()
		if hum and hum.Parent then
			hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, true)
			hum:ChangeState(Enum.HumanoidStateType.Swimming)
		end
	end)
	return function() conn:Disconnect() end
end)

toggle("movement", "platform", {"plat"}, "Spawn a platform under you", "", "Platform", function()
	local root = getRoot()
	if not root then return nil end
	local plat = Instance.new("Part")
	plat.Name = "CHILLZ_Platform"
	plat.Size = Vector3.new(15, 1, 15)
	plat.Position = root.Position - Vector3.new(0, 4, 0)
	plat.Anchored = true
	plat.BrickColor = BrickColor.new("Medium stone grey")
	plat.Material = Enum.Material.SmoothPlastic
	plat.Parent = workspace
	return function() pcall(function() plat:Destroy() end) end
end)

----------------------------------------------------------------------------
-- TELEPORT
----------------------------------------------------------------------------

reg("goto", "Teleport to a player", "<p>", {"tp"}, "teleport", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Goto", "Player not found") return end
	local root = getRoot()
	local tRoot = targets[1].Character and targets[1].Character:FindFirstChild("HumanoidRootPart")
	if root and tRoot then
		root.CFrame = tRoot.CFrame * CFrame.new(0, 0, -5)
		notify("Goto", "Teleported to " .. targets[1].Name)
	end
end)

reg("tppos", "Teleport to coordinates", "<x> <y> <z>", {"tpcoords"}, "teleport", function(a)
	local root = getRoot()
	if not root then return end
	local x = tonumber(a[2]) or 0
	local y = tonumber(a[3]) or 0
	local z = tonumber(a[4]) or 0
	root.CFrame = CFrame.new(x, y, z)
	notify("Position", ("Teleported to %.1f, %.1f, %.1f"):format(x, y, z))
end)

reg("tpup", "Teleport up by N studs", "<n>", {}, "teleport", function(a)
	local root = getRoot()
	if not root then return end
	local n = tonumber(a[2]) or 10
	root.CFrame = root.CFrame + Vector3.new(0, n, 0)
	notify("TP Up", "+" .. n .. " studs")
end)

reg("tpdown", "Teleport down by N studs", "<n>", {}, "teleport", function(a)
	local root = getRoot()
	if not root then return end
	local n = tonumber(a[2]) or 10
	root.CFrame = root.CFrame - Vector3.new(0, n, 0)
	notify("TP Down", "-" .. n .. " studs")
end)

toggle("teleport", "clicktp", {"ctp"}, "Click to teleport (press key)", "", "ClickTP", function()
	local conn = UIS.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local root = getRoot()
			local mouse = LP:GetMouse()
			if root and mouse and mouse.Hit then
				root.CFrame = CFrame.new(mouse.Hit.Position + Vector3.new(0, 3, 0))
			end
		end
	end)
	return function() conn:Disconnect() end
end)

toggle("teleport", "ftp", {"mousetp"}, "Press F to teleport to mouse", "", "FTP", function()
	local conn = UIS.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.KeyCode == Enum.KeyCode.F then
			local root = getRoot()
			local mouse = LP:GetMouse()
			if root and mouse and mouse.Hit then
				root.CFrame = CFrame.new(mouse.Hit.Position + Vector3.new(0, 3, 0))
			end
		end
	end)
	return function() conn:Disconnect() end
end)

----------------------------------------------------------------------------
-- PLAYER TARGET
----------------------------------------------------------------------------

toggle("player", "stalk", {"follow"}, "Follow a player", "<p>", "Stalk", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Stalk", "Player not found") return nil end
	local target = targets[1]
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		local tChar = target.Character
		local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
		if root and tRoot then
			local dist = (root.Position - tRoot.Position).Magnitude
			if dist > 10 then
				root.CFrame = tRoot.CFrame * CFrame.new(0, 0, -6)
			end
		end
	end)
	return function() conn:Disconnect() end
end)

toggle("player", "orbit", {}, "Orbit around a player", "<p> [radius]", "Orbit", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Orbit", "Player not found") return nil end
	local target = targets[1]
	local radius = clampNum(a[3], 10, 3, 100)
	local t0 = os.clock()
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		local tChar = target.Character
		local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
		if root and tRoot then
			local elapsed = os.clock() - t0
			local angle = elapsed * 2
			local offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			root.CFrame = CFrame.new(tRoot.Position + offset, tRoot.Position)
		end
	end)
	return function() conn:Disconnect() end
end)

toggle("player", "stare", {}, "Face a player constantly", "<p>", "Stare", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Stare", "Player not found") return nil end
	local target = targets[1]
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		local tChar = target.Character
		local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
		if root and tRoot then
			root.CFrame = CFrame.lookAt(root.Position, tRoot.Position)
		end
	end)
	return function() conn:Disconnect() end
end)

reg("spectate", "Watch a player's camera", "<p>", {"view", "spec"}, "player", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Spectate", "Player not found") return end
	local target = targets[1]
	local cam = workspace.CurrentCamera
	if target.Character then
		local hum = target.Character:FindFirstChildOfClass("Humanoid")
		if hum then cam.CameraSubject = hum end
		notify("Spectate", "Viewing " .. target.Name)
	end
end)

reg("unspectate", "Stop spectating", "", {"unview", "unspec"}, "player", function()
	local cam = workspace.CurrentCamera
	local hum = getHum()
	if hum then cam.CameraSubject = hum end
	notify("Spectate", "Stopped")
end)

reg("hide", "Make a player invisible (client-side)", "<p>", {"invis"}, "player", function(a)
	local targets = findPlayers(a[2])
	for _, t in ipairs(targets) do
		if t.Character then
			for _, d in ipairs(t.Character:GetDescendants()) do
				if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
					pcall(function() d.Transparency = 1 end)
				end
			end
		end
	end
	notify("Hide", "Done")
end)

reg("unhide", "Show a player again", "<p>", {"uninvis"}, "player", function(a)
	local targets = findPlayers(a[2])
	for _, t in ipairs(targets) do
		if t.Character then
			for _, d in ipairs(t.Character:GetDescendants()) do
				if d:IsA("BasePart") then
					pcall(function() d.Transparency = 0 end)
				elseif d:IsA("Decal") or d:IsA("Texture") then
					pcall(function() d.Transparency = 0 end)
				end
			end
		end
	end
	notify("Unhide", "Done")
end)

----------------------------------------------------------------------------
-- CHARACTER
----------------------------------------------------------------------------

reg("reset", "Kill your character", "", {"die"}, "character", function()
	local h = getHum()
	if h then h.Health = 0 end
end)

reg("refresh", "Respawn at current position", "", {"re"}, "character", function()
	local root = getRoot()
	local pos = root and root.CFrame
	local h = getHum()
	if h then h.Health = 0 end
	if pos then
		local conn
		conn = LP.CharacterAdded:Connect(function(char)
			conn:Disconnect()
			local newRoot = char:WaitForChild("HumanoidRootPart", 5)
			if newRoot then
				task.wait(0.1)
				newRoot.CFrame = pos
			end
		end)
	end
end)

reg("respawn", "Force respawn", "", {}, "character", function()
	LP:LoadCharacter()
end)

reg("freeze", "Anchor your character in place", "", {"fr"}, "character", function()
	local root = getRoot()
	if root then root.Anchored = true notify("Freeze", "Anchored") end
end)

reg("unfreeze", "Unanchor your character", "", {"unfr", "thaw"}, "character", function()
	local root = getRoot()
	if root then root.Anchored = false notify("Freeze", "Unanchored") end
end)

reg("sit", "Force sit", "", {}, "character", function()
	local h = getHum()
	if h then h.Sit = true end
end)

toggle("character", "antisit", {"nosit"}, "Prevent forced sitting", "", "AntiSit", function()
	local h = getHum()
	if not h then return nil end
	h:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
	return function()
		pcall(function() h:SetStateEnabled(Enum.HumanoidStateType.Seated, true) end)
	end
end)

toggle("character", "antivoid", {}, "Teleport back if you fall into the void", "", "AntiVoid", function()
	local savedPos = getRoot() and getRoot().CFrame
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		if root then
			if root.Position.Y > -200 then
				savedPos = root.CFrame
			else
				root.CFrame = savedPos or CFrame.new(0, 50, 0)
			end
		end
	end)
	return function() conn:Disconnect() end
end)

toggle("character", "antifling", {}, "Clamp velocity to prevent flings", "", "AntiFling", function()
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		if root then
			local v = root.AssemblyLinearVelocity
			if v.Magnitude > 100 then
				root.AssemblyLinearVelocity = v.Unit * 100
			end
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end)
	return function() conn:Disconnect() end
end)

reg("maxslope", "Set max slope angle", "<n>", {}, "character", function(a)
	local h = getHum()
	if h then
		h.MaxSlopeAngle = clampNum(a[2], 89, 0, 89)
		notify("MaxSlope", "Set to " .. h.MaxSlopeAngle)
	end
end)

reg("copyemote", "Copy a player's animation", "<p>", {"syncemote", "copyanim"}, "character", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("CopyEmote", "Player not found") return end
	local target = targets[1]
	local tChar = target.Character
	local tHum = tChar and tChar:FindFirstChildOfClass("Humanoid")
	local mChar = getChar()
	local mHum = mChar and mChar:FindFirstChildOfClass("Humanoid")
	if not tHum or not mHum then return end
	for _, track in ipairs(mHum:GetPlayingAnimationTracks()) do track:Stop() end
	for _, track in ipairs(tHum:GetPlayingAnimationTracks()) do
		if track.Animation then
			local anim = mHum:LoadAnimation(track.Animation)
			anim:Play(0.1, 1, track.Speed)
			anim.TimePosition = track.TimePosition
		end
	end
	notify("CopyEmote", "Copied from " .. target.Name)
end)

reg("stopanim", "Stop all playing animations", "", {"clearanim"}, "character", function()
	local h = getHum()
	if not h then return end
	for _, track in ipairs(h:GetPlayingAnimationTracks()) do track:Stop() end
	notify("Anim", "Stopped all")
end)

reg("anim", "Play animation by ID", "<id> [speed]", {"dance", "emote"}, "character", function(a)
	local id = a[2]
	if not id then notify("Anim", "Need an animation ID") return end
	local h = getHum()
	if not h then return end
	local anim = Instance.new("Animation")
	anim.AnimationId = "rbxassetid://" .. tostring(id)
	local track = h:LoadAnimation(anim)
	track:Play()
	local spd = tonumber(a[3])
	if spd then track:AdjustSpeed(spd) end
	notify("Anim", "Playing " .. tostring(id))
end)

reg("drophats", "Drop all hats/accessories", "", {"drophat"}, "character", function()
	local c = getChar()
	if not c then return end
	local h = c:FindFirstChildOfClass("Humanoid")
	if h then
		for _, acc in ipairs(h:GetAccessories()) do
			pcall(function() acc.Parent = workspace end)
		end
	end
	notify("Hats", "Dropped")
end)

reg("nohats", "Remove all hats", "", {"nohat", "removehats"}, "character", function()
	local c = getChar()
	if not c then return end
	local h = c:FindFirstChildOfClass("Humanoid")
	if h then
		for _, acc in ipairs(h:GetAccessories()) do
			pcall(function() acc:Destroy() end)
		end
	end
	notify("Hats", "Removed")
end)

reg("naked", "Remove all clothing", "", {"noclothes"}, "character", function()
	local c = getChar()
	if not c then return end
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
			pcall(function() d:Destroy() end)
		end
	end
	notify("Clothes", "Removed")
end)

reg("firstperson", "Lock to first person", "", {"fp"}, "character", function()
	LP.CameraMaxZoomDistance = 0.5
	LP.CameraMinZoomDistance = 0.5
	notify("Camera", "First person")
end)

reg("thirdperson", "Unlock camera", "", {"tp_cam"}, "character", function()
	LP.CameraMaxZoomDistance = 128
	LP.CameraMinZoomDistance = 0.5
	notify("Camera", "Third person")
end)

reg("fov", "Set field of view", "<n>", {}, "character", function(a)
	local cam = workspace.CurrentCamera
	if cam then
		cam.FieldOfView = clampNum(a[2], 70, 1, 120)
		notify("FOV", "Set to " .. cam.FieldOfView)
	end
end)

reg("maxzoom", "Set max camera zoom distance", "<n>", {}, "character", function(a)
	LP.CameraMaxZoomDistance = clampNum(a[2], 128, 0.5, 9999)
	notify("MaxZoom", "Set to " .. LP.CameraMaxZoomDistance)
end)

reg("minzoom", "Set min camera zoom distance", "<n>", {}, "character", function(a)
	LP.CameraMinZoomDistance = clampNum(a[2], 0.5, 0.5, 9999)
	notify("MinZoom", "Set to " .. LP.CameraMinZoomDistance)
end)

----------------------------------------------------------------------------
-- WORLD / LIGHTING
----------------------------------------------------------------------------

reg("time", "Set time of day", "<hours>", {"settime"}, "world", function(a)
	local t = tonumber(a[2]) or 12
	Lighting.ClockTime = math.clamp(t, 0, 24)
	notify("Time", "Set to " .. Lighting.ClockTime)
end)

reg("day", "Set daytime", "", {}, "world", function()
	Lighting.ClockTime = 14
	notify("Time", "Day")
end)

reg("night", "Set nighttime", "", {}, "world", function()
	Lighting.ClockTime = 0
	notify("Time", "Night")
end)

reg("brightness", "Set brightness", "<n>", {"bright"}, "world", function(a)
	Lighting.Brightness = clampNum(a[2], 1, 0, 10)
	notify("Brightness", "Set to " .. Lighting.Brightness)
end)

reg("fullbright", "Max brightness, no fog, no effects", "", {"fb"}, "world", function()
	Lighting.Brightness = 2
	Lighting.FogEnd = 1e9
	Lighting.FogStart = 1e9
	Lighting.GlobalShadows = false
	for _, eff in ipairs(Lighting:GetChildren()) do
		if eff:IsA("PostEffect") then
			pcall(function() eff.Enabled = false end)
		end
	end
	notify("FullBright", "On")
end)

reg("nofullbright", "Undo fullbright (approximate)", "", {"unfb"}, "world", function()
	Lighting.GlobalShadows = true
	for _, eff in ipairs(Lighting:GetChildren()) do
		if eff:IsA("PostEffect") then
			pcall(function() eff.Enabled = true end)
		end
	end
	notify("FullBright", "Off")
end)

reg("nofog", "Remove fog", "", {"unfog"}, "world", function()
	Lighting.FogEnd = 1e9
	Lighting.FogStart = 1e9
	notify("Fog", "Removed")
end)

toggle("world", "nolights", {}, "Remove all point/spot/surface lights", "", "NoLights", function()
	local saved = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight") then
			saved[d] = d.Enabled
			d.Enabled = false
		end
	end
	return function()
		for d, was in pairs(saved) do
			pcall(function() d.Enabled = was end)
		end
	end
end)

toggle("world", "xray", {}, "Make all parts semi-transparent", "", "X-Ray", function()
	local saved = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and not Players:GetPlayerFromCharacter(d:FindFirstAncestorWhichIsA("Model")) then
			local ok, t = pcall(function() return d.Transparency end)
			if ok and t < 0.5 then
				saved[d] = t
				pcall(function() d.Transparency = 0.7 end)
			end
		end
	end
	notify("X-Ray", "On")
	return function()
		for d, t in pairs(saved) do
			pcall(function() d.Transparency = t end)
		end
	end
end)

toggle("world", "globalshadows", {"gs"}, "Toggle global shadows off", "", "GlobalShadows", function()
	local was = Lighting.GlobalShadows
	Lighting.GlobalShadows = false
	return function() Lighting.GlobalShadows = was end
end)

----------------------------------------------------------------------------
-- ANTI-LAG
----------------------------------------------------------------------------

toggle("world", "antilag", {"al"}, "Reduce lag (strip particles, decals, effects)", "", "AntiLag", function()
	local saved = {}
	local OFF = { "ParticleEmitter", "Trail", "Beam", "Fire", "Smoke", "Sparkles" }
	for _, d in ipairs(workspace:GetDescendants()) do
		for _, cls in ipairs(OFF) do
			if d:IsA(cls) then
				saved[d] = d.Enabled
				pcall(function() d.Enabled = false end)
			end
		end
		if d:IsA("BasePart") and not Players:GetPlayerFromCharacter(d:FindFirstAncestorWhichIsA("Model")) then
			pcall(function()
				if d.CastShadow then
					saved[d] = saved[d] or {}
					d.CastShadow = false
				end
			end)
		end
	end
	notify("AntiLag", "Applied")
	return function()
		for d, v in pairs(saved) do
			if typeof(v) == "boolean" then
				pcall(function() d.Enabled = v end)
			end
			pcall(function() d.CastShadow = true end)
		end
	end
end)

----------------------------------------------------------------------------
-- SERVER / UTILITY
----------------------------------------------------------------------------

reg("rejoin", "Rejoin the server", "", {"rj"}, "server", function()
	TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
end)

reg("serverhop", "Hop to a different server", "", {"sh"}, "server", function()
	local ok, data = pcall(function()
		return HttpService:JSONDecode(game:HttpGet(
			"https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=10"
		))
	end)
	if ok and data and data.data then
		for _, s in ipairs(data.data) do
			if s.playing and s.playing < s.maxPlayers and s.id ~= game.JobId then
				TeleportService:TeleportToPlaceInstance(game.PlaceId, s.id, LP)
				return
			end
		end
	end
	notify("ServerHop", "No server found")
end)

reg("serverinfo", "Show server info", "", {"si"}, "server", function()
	notify("Server", ("PlaceId: %s\nJobId: %s\nPlayers: %d/%d"):format(
		tostring(game.PlaceId), tostring(game.JobId),
		#Players:GetPlayers(), Players.MaxPlayers
	), 6)
end)

reg("ping", "Show approximate ping", "", {}, "server", function()
	local stats = game:GetService("Stats")
	local ping = stats.Network.ServerStatsItem["Data Ping"]:GetValue()
	notify("Ping", ("%d ms"):format(math.floor(ping)))
end)

reg("fps", "Show current FPS", "", {}, "server", function()
	local stats = game:GetService("Stats")
	local fps = 1 / stats.Heartbeat:GetValue()
	notify("FPS", ("%d"):format(math.floor(fps)))
end)

reg("age", "Show a player's account age", "<p>", {}, "server", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Age", "Player not found") return end
	local t = targets[1]
	notify("Age", t.Name .. ": " .. t.AccountAge .. " days old")
end)

reg("position", "Show your position", "", {"pos", "coords"}, "server", function()
	local root = getRoot()
	if root then
		local p = root.Position
		notify("Position", ("%.1f, %.1f, %.1f"):format(p.X, p.Y, p.Z))
	end
end)

reg("copycoords", "Copy your coordinates", "", {"ccoords"}, "server", function()
	local root = getRoot()
	if root then
		local p = root.Position
		copyToClipboard("Coords", ("%.1f, %.1f, %.1f"):format(p.X, p.Y, p.Z))
	end
end)

reg("copyid", "Copy a player's UserId", "<p>", {}, "server", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Copy", "Player not found") return end
	copyToClipboard("UserId", targets[1].UserId)
end)

reg("copyname", "Copy a player's username", "<p>", {}, "server", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Copy", "Player not found") return end
	copyToClipboard("Name", targets[1].Name)
end)

reg("jobid", "Copy the server's JobId", "", {}, "server", function()
	copyToClipboard("JobId", game.JobId)
end)

reg("placeid", "Copy the PlaceId", "", {"pid"}, "server", function()
	copyToClipboard("PlaceId", game.PlaceId)
end)

----------------------------------------------------------------------------
-- TROLL / FUN
----------------------------------------------------------------------------

toggle("troll", "spin", {}, "Spin your character", "[speed]", "Spin", function(a)
	local speed = clampNum(a[2], 20, 1, 500)
	local root = getRoot()
	if not root then return nil end
	local av = Instance.new("BodyAngularVelocity")
	av.Name = "CHILLZ_Spin"
	av.MaxTorque = Vector3.new(0, math.huge, 0)
	av.AngularVelocity = Vector3.new(0, speed, 0)
	av.Parent = root
	return function() pcall(function() av:Destroy() end) end
end)

toggle("troll", "headstand", {}, "Walk on your head", "", "Headstand", function()
	local root = getRoot()
	if not root then return nil end
	local joint
	for _, d in ipairs(root.Parent:GetDescendants()) do
		if d:IsA("Motor6D") and d.Name == "Root" or d.Name == "RootJoint" then
			joint = d
			break
		end
	end
	if not joint then return nil end
	local origC0 = joint.C0
	joint.C0 = origC0 * CFrame.Angles(math.rad(180), 0, 0)
	return function() pcall(function() joint.C0 = origC0 end) end
end)

toggle("troll", "creepywalk", {"cw"}, "Creepy walk animation override", "", "CreepyWalk", function()
	local char = getChar()
	if not char then return nil end
	local animate = char:FindFirstChild("Animate")
	if not animate then return nil end
	local id = "rbxassetid://183294396"
	local saved = {}
	for _, child in ipairs(animate:GetChildren()) do
		if child:IsA("StringValue") then
			for _, sub in ipairs(child:GetChildren()) do
				if sub:IsA("Animation") then
					saved[sub] = sub.AnimationId
					sub.AnimationId = id
				end
			end
		end
	end
	return function()
		for sub, orig in pairs(saved) do
			pcall(function() sub.AnimationId = orig end)
		end
	end
end)

toggle("troll", "annoy", {}, "Teleport repeatedly to a player", "<p>", "Annoy", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Annoy", "Player not found") return nil end
	local target = targets[1]
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		local tChar = target.Character
		local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
		if root and tRoot then
			root.CFrame = tRoot.CFrame
		end
	end)
	return function() conn:Disconnect() end
end)

toggle("troll", "carpet", {}, "Become a carpet under a player", "<p>", "Carpet", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Carpet", "Player not found") return nil end
	local target = targets[1]
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		local tChar = target.Character
		local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
		if root and tRoot then
			root.CFrame = tRoot.CFrame * CFrame.new(0, -3, 0) * CFrame.Angles(math.rad(90), 0, 0)
		end
	end)
	return function() conn:Disconnect() end
end)

toggle("troll", "headsit", {}, "Sit on a player's head", "<p>", "HeadSit", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("HeadSit", "Player not found") return nil end
	local target = targets[1]
	local h = getHum()
	if h then h.Sit = true end
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		local tChar = target.Character
		local tHead = tChar and tChar:FindFirstChild("Head")
		if root and tHead then
			root.CFrame = tHead.CFrame * CFrame.new(0, 2, 0)
		end
	end)
	return function() conn:Disconnect() end
end)

toggle("troll", "attach", {}, "Attach to a player (follow their root)", "<p>", "Attach", function(a)
	local targets = findPlayers(a[2])
	if #targets == 0 then notify("Attach", "Player not found") return nil end
	local target = targets[1]
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		local tRoot = target.Character and target.Character:FindFirstChild("HumanoidRootPart")
		if root and tRoot then
			root.CFrame = tRoot.CFrame
		end
	end)
	return function() conn:Disconnect() end
end)

----------------------------------------------------------------------------
-- WAYPOINTS
----------------------------------------------------------------------------
local waypoints = {}

reg("setwaypoint", "Save current position as a waypoint", "<name>", {"swp"}, "utility", function(a)
	local name = a[2]
	if not name then notify("Waypoint", "Need a name") return end
	local root = getRoot()
	if not root then return end
	waypoints[name:lower()] = root.CFrame
	notify("Waypoint", "Saved: " .. name)
end)

reg("gotowaypoint", "Teleport to a saved waypoint", "<name>", {"gwp"}, "utility", function(a)
	local name = a[2]
	if not name then notify("Waypoint", "Need a name") return end
	local cf = waypoints[name:lower()]
	if not cf then notify("Waypoint", "Not found: " .. name) return end
	local root = getRoot()
	if root then root.CFrame = cf end
end)

reg("clearwaypoints", "Delete all waypoints", "", {"cwp"}, "utility", function()
	waypoints = {}
	notify("Waypoints", "Cleared")
end)

reg("waypoints", "List saved waypoints", "", {"wp"}, "utility", function()
	local list = {}
	for name in pairs(waypoints) do list[#list + 1] = name end
	if #list == 0 then notify("Waypoints", "None saved") return end
	notify("Waypoints", table.concat(list, ", "), 5)
end)

----------------------------------------------------------------------------
-- FREECAM
----------------------------------------------------------------------------

toggle("utility", "freecam", {"fc"}, "Free camera (detach from character)", "", "Freecam", function()
	local cam = workspace.CurrentCamera
	local wasType = cam.CameraType
	local wasSub = cam.CameraSubject
	cam.CameraType = Enum.CameraType.Scriptable
	local speed = 1
	local conn = RunService.RenderStepped:Connect(function(dt)
		local move = Vector3.zero
		if UIS:IsKeyDown(Enum.KeyCode.W) then move = move + cam.CFrame.LookVector end
		if UIS:IsKeyDown(Enum.KeyCode.S) then move = move - cam.CFrame.LookVector end
		if UIS:IsKeyDown(Enum.KeyCode.A) then move = move - cam.CFrame.RightVector end
		if UIS:IsKeyDown(Enum.KeyCode.D) then move = move + cam.CFrame.RightVector end
		if UIS:IsKeyDown(Enum.KeyCode.E) or UIS:IsKeyDown(Enum.KeyCode.Space) then move = move + Vector3.yAxis end
		if UIS:IsKeyDown(Enum.KeyCode.Q) or UIS:IsKeyDown(Enum.KeyCode.LeftControl) then move = move - Vector3.yAxis end
		if move.Magnitude > 0 then
			cam.CFrame = cam.CFrame + move.Unit * speed * dt * 60
		end
	end)
	local scrollConn = UIS.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			speed = math.clamp(speed + input.Position.Z * 0.3, 0.1, 20)
		end
	end)
	return function()
		conn:Disconnect()
		scrollConn:Disconnect()
		cam.CameraType = wasType
		cam.CameraSubject = wasSub
	end
end)

reg("freecamspeed", "Set freecam speed", "<n>", {"fcspeed"}, "utility", function(a)
	notify("FreecamSpeed", "Use scroll wheel to adjust speed while in freecam")
end)

----------------------------------------------------------------------------
-- ANTI-AFK
----------------------------------------------------------------------------

toggle("utility", "antiafk", {"aafk"}, "Prevent AFK kick", "", "AntiAFK", function()
	local vu = game:GetService("VirtualUser")
	local conn = LP.Idled:Connect(function()
		pcall(function() vu:CaptureController() vu:ClickButton2(Vector2.zero) end)
	end)
	return function() conn:Disconnect() end
end)

----------------------------------------------------------------------------
-- BTOOLS / DELETE
----------------------------------------------------------------------------

reg("delete", "Click to delete parts", "", {"btools", "destroy"}, "world", function()
	local tool = Instance.new("Tool")
	tool.Name = "Delete"
	tool.RequiresHandle = false
	local c = getChar()
	if not c then return end
	local bp = c:FindFirstChildOfClass("Backpack") or LP:FindFirstChildOfClass("Backpack")
	tool.Parent = bp or c
	tool.Activated:Connect(function()
		local mouse = LP:GetMouse()
		if mouse.Target then
			pcall(function() mouse.Target:Destroy() end)
		end
	end)
	notify("BTools", "Equip the Delete tool and click parts")
end)

reg("removebaseplate", "Delete the baseplate", "", {"nobaseplate"}, "world", function()
	local bp = workspace:FindFirstChild("Baseplate") or workspace:FindFirstChild("Base")
	if bp then pcall(function() bp:Destroy() end) notify("Baseplate", "Removed") end
end)

reg("removeterrain", "Clear all terrain", "", {"noterrain"}, "world", function()
	pcall(function() workspace.Terrain:Clear() end)
	notify("Terrain", "Cleared")
end)

----------------------------------------------------------------------------
-- EXECUTOR
----------------------------------------------------------------------------

reg("console", "Open the developer console", "", {"dev"}, "utility", function()
	pcall(function()
		StarterGui:SetCore("DevConsoleVisible", true)
	end)
end)

reg("r", "Re-execute the script", "", {"rerun"}, "utility", function()
	local src = _G.CHILLZ_SOURCE
	if src and type(loadstring) == "function" then
		pcall(loadstring, src)
		notify("Re-run", "Reloaded")
	else
		notify("Re-run", "No saved source to re-execute")
	end
end)

----------------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------------
local Commands = {
	registry = registry,
	byName = byName,
	findPlayers = findPlayers,
	isOn = function(name)
		return live[name] ~= nil
	end,
	exec = function(input)
		if type(input) ~= "string" or input == "" then return false end
		local parts = {}
		for word in input:gmatch("%S+") do parts[#parts + 1] = word end
		if #parts == 0 then return false end
		local entry = byName[parts[1]:lower()]
		if not entry then return false, "Unknown command: " .. parts[1] end
		local ok, err = pcall(entry.exec, parts)
		if not ok then
			notify("Error", tostring(err), 4)
			return false, err
		end
		return true
	end,
	search = function(query)
		if not query or query == "" then return registry end
		local q = query:lower()
		local out = {}
		for _, entry in ipairs(registry) do
			if entry.name:lower():find(q, 1, true) or entry.desc:lower():find(q, 1, true) then
				out[#out + 1] = entry
			end
			for _, alias in ipairs(entry.aliases) do
				if alias:lower():find(q, 1, true) then
					out[#out + 1] = entry
					break
				end
			end
		end
		return out
	end,
}

ctx.commands = Commands
return Commands

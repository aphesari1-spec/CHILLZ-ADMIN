-- Extra tools on the Commands page: Visuals (shaders, lighting, radar), Moving (superfly, zip,
-- rewind, invisible, timestop, NDS god mode), Emotes (UGC emotes, animation packs, outfits) and
-- Tools (automate, plugins, notes, saved games, friends, teams, console, VC booster, alarm,
-- stopwatch). Each is a chat command, so it also shows up as a row on its category tab.
local ctx = ...
local Players = ctx.services.Players
local RunService = ctx.services.RunService
local UIS = ctx.services.UserInputService
local Lighting = game:GetService("Lighting")
local LP = ctx.LP

local C = ctx.commands
if not C or not C.reg then
	warn("[CHILLZ] tools: chat commands are not loaded")
	return
end
local reg, category, toggleCmd, addRows = C.reg, C.category, C.toggleCmd, C.addRows
local H = C.helpers
local usage, place, needPlayer = H.usage, H.place, H.needPlayer

ctx.cfg.tools = type(ctx.cfg.tools) == "table" and ctx.cfg.tools or {}
local T = ctx.cfg.tools

local saveToken = 0
local function save()
	saveToken += 1
	local token = saveToken
	task.delay(0.5, function()
		if token == saveToken then pcall(ctx.config.autosave) end
	end)
end

local function refresh()
	if ctx.ui and ctx.ui.refresh then
		task.defer(function() pcall(ctx.ui.refresh, true) end)
	end
end

local function getChar() return ctx.features.getChar() end
local function getRoot() return ctx.features.getRoot() end
local function getHum() return ctx.features.getHumanoid() end

-- A ScreenGui for our own small on-screen pieces (radar, rewind button).
local function overlayParent()
	local sg = ctx.ui and ctx.ui.screenGui
	return sg and sg.Parent or LP:WaitForChild("PlayerGui")
end
local function newOverlay(name)
	local g = Instance.new("ScreenGui")
	g.Name = name
	g.ResetOnSpawn = false
	g.DisplayOrder = 40
	g.IgnoreGuiInset = true
	g.Parent = overlayParent()
	return g
end

local function fmt2(v) return string.format("%.2f", v) end
local function fmt1(v) return string.format("%.1f", v) end
local function fmt0(v) return string.format("%d", math.floor(v + 0.5)) end

local function slider(name, desc, min, max, step, get, set, format)
	return {
		type = "slider", name = name, desc = desc, min = min, max = max, step = step,
		get = get, set = set, format = format or fmt2, keywords = name .. " " .. desc,
	}
end
local function section(name) return { type = "section", name = name } end
local function button(name, desc, run) return { type = "button", name = name, desc = desc, run = run, keywords = name } end
local function label(text) return { type = "label", text = text } end

-- ======================================== Visuals ========================================
category("Visuals")

-- Shaders: our own post-processing effects in Lighting, on your screen only.
T.fx = type(T.fx) == "table" and T.fx or {}
local FX = T.fx
local FX_DEFAULT = { bloom = 0.5, blur = 0, sat = 0.1, contrast = 0.1, bright = 0, rays = 0.1, dof = 0, tint = { 255, 255, 255 } }
for k, v in pairs(FX_DEFAULT) do
	if FX[k] == nil then FX[k] = v end
end
local FX_PRESETS = {
	soft      = { bloom = 0.5, blur = 0, sat = 0.05, contrast = 0.05, bright = 0.02, rays = 0.08, dof = 0.15, tint = { 255, 246, 236 } },
	vivid     = { bloom = 0.4, blur = 0, sat = 0.45, contrast = 0.2, bright = 0, rays = 0.1, dof = 0, tint = { 255, 255, 255 } },
	cinematic = { bloom = 0.6, blur = 0, sat = -0.1, contrast = 0.3, bright = -0.03, rays = 0.15, dof = 0.35, tint = { 255, 236, 214 } },
	night     = { bloom = 0.8, blur = 0, sat = -0.3, contrast = 0.15, bright = -0.08, rays = 0, dof = 0.1, tint = { 190, 205, 255 } },
	dreamy    = { bloom = 1.2, blur = 1, sat = 0.2, contrast = -0.05, bright = 0.05, rays = 0.2, dof = 0.4, tint = { 255, 225, 245 } },
	mono      = { bloom = 0.3, blur = 0, sat = -1, contrast = 0.25, bright = 0, rays = 0, dof = 0, tint = { 255, 255, 255 } },
	warm      = { bloom = 0.5, blur = 0, sat = 0.15, contrast = 0.1, bright = 0.02, rays = 0.15, dof = 0, tint = { 255, 228, 200 } },
	cold      = { bloom = 0.4, blur = 0, sat = 0, contrast = 0.15, bright = 0, rays = 0.05, dof = 0, tint = { 205, 225, 255 } },
}
local fxObjs = {}
local function fxObj(class, name)
	local o = fxObjs[name]
	if o and o.Parent == Lighting then return o end
	o = Instance.new(class)
	o.Name = "CHILLZ_" .. name
	o.Parent = Lighting
	fxObjs[name] = o
	return o
end
local fxOn = false
local function fxApply()
	if not fxOn then
		for k, o in pairs(fxObjs) do
			pcall(function() o:Destroy() end)
			fxObjs[k] = nil
		end
		return
	end
	pcall(function()
		local bloom = fxObj("BloomEffect", "Bloom")
		bloom.Intensity, bloom.Size, bloom.Threshold = FX.bloom, 24, 0.9
		local blur = fxObj("BlurEffect", "Blur")
		blur.Size = FX.blur
		blur.Enabled = FX.blur > 0
		local cc = fxObj("ColorCorrectionEffect", "Color")
		cc.Saturation, cc.Contrast, cc.Brightness = FX.sat, FX.contrast, FX.bright
		cc.TintColor = Color3.fromRGB(FX.tint[1] or 255, FX.tint[2] or 255, FX.tint[3] or 255)
		local rays = fxObj("SunRaysEffect", "Rays")
		rays.Intensity, rays.Spread = FX.rays, 0.8
		local dof = fxObj("DepthOfFieldEffect", "Focus")
		dof.FarIntensity, dof.NearIntensity, dof.FocusDistance, dof.InFocusRadius = FX.dof, 0, 40, 60
		dof.Enabled = FX.dof > 0
	end)
end

toggleCmd("shaders", "Shaders", "Screen effects: bloom, color, sun rays and depth of field, on your screen only", function()
	fxOn, FX.on = true, true
	fxApply()
	save()
	ctx.notify("Shaders", "On. Pick a preset or tune them on the Visuals tab.", 3)
	return function()
		fxOn, FX.on = false, false
		fxApply()
		save()
	end
end)

local presetNames = {}
for k in pairs(FX_PRESETS) do presetNames[#presetNames + 1] = k end
table.sort(presetNames)
reg("shaderpreset", "Use a shader preset: " .. table.concat(presetNames, ", "), function(args)
	local p = args and FX_PRESETS[string.lower(args)]
	if not p then usage("Shaders", "shaderpreset <" .. table.concat(presetNames, " / ") .. ">"); return end
	for k, v in pairs(p) do
		FX[k] = type(v) == "table" and table.clone(v) or v
	end
	if not C.live("shaders") then C.run("shaders") else fxApply() end
	save()
	ctx.notify("Shaders", "Preset: " .. string.lower(args), 2)
end, { args = table.concat(presetNames, ", ") })

local function fxSlider(name, desc, key, min, max, step)
	return slider(name, desc, min, max, step, function() return FX[key] end, function(v)
		FX[key] = v
		fxApply()
		save()
	end)
end
addRows("Visuals", function()
	return {
		section("Shader settings"),
		fxSlider("Bloom", "Glow around bright things", "bloom", 0, 3, 0.05),
		fxSlider("Blur", "Blur the whole screen", "blur", 0, 24, 1),
		fxSlider("Saturation", "Stronger or greyer colors", "sat", -1, 1, 0.05),
		fxSlider("Contrast", "Darker darks, brighter brights", "contrast", -1, 1, 0.05),
		fxSlider("Tone", "Brighten or darken the picture", "bright", -0.5, 0.5, 0.01),
		fxSlider("Sun rays", "Rays around the sun", "rays", 0, 1, 0.01),
		fxSlider("Depth of field", "Blur far away things", "dof", 0, 1, 0.01),
	}
end)

-- Lighting: sliders that change the game's lighting on your screen. The first change saves the
-- original values; !resetlighting puts them back. !locklighting keeps your values in place when
-- the game's day/night scripts change them.
local litRestore = nil
local litVals = {}
local ourAtmo = nil
local function atmo()
	local a = Lighting:FindFirstChildOfClass("Atmosphere")
	if not a then
		a = Instance.new("Atmosphere")
		a.Name = "CHILLZ_Atmosphere"
		a.Density, a.Haze, a.Glare = 0, 0, 0
		a.Parent = Lighting
		ourAtmo = a
	end
	return a
end
local function litSave()
	if litRestore then return end
	local r1 = H.saveProps(Lighting, { "ClockTime", "Brightness", "ExposureCompensation", "FogEnd", "FogStart" })
	local a = Lighting:FindFirstChildOfClass("Atmosphere")
	local r2 = a and H.saveProps(a, { "Density", "Haze", "Glare" })
	litRestore = function()
		r1()
		if r2 then r2() end
		if ourAtmo then pcall(function() ourAtmo:Destroy() end); ourAtmo = nil end
	end
end
local LIT = {
	{ "Time of day", "0 to 24", "ClockTime", 0, 24, 0.1, fmt1 },
	{ "Brightness", "How bright the light is", "Brightness", 0, 10, 0.1, fmt1 },
	{ "Exposure", "Camera exposure", "ExposureCompensation", -3, 3, 0.05, fmt2 },
	{ "Fog distance", "How far you see before fog", "FogEnd", 100, 100000, 100, fmt0 },
	{ "Atmosphere density", "Thickness of the air", "Density", 0, 1, 0.01, fmt2, true },
	{ "Haze", "Haze near the horizon", "Haze", 0, 10, 0.1, fmt1, true },
	{ "Glare", "Glare around the sun", "Glare", 0, 10, 0.1, fmt1, true },
}
local function litApply(key, v, isAtmo)
	pcall(function()
		if isAtmo then atmo()[key] = v else Lighting[key] = v end
	end)
end
toggleCmd("locklighting", "Lock lighting", "Keep your Lighting slider values when the game changes them", function()
	local acc = 0
	local conn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.5 then return end
		acc = 0
		for _, d in ipairs(LIT) do
			local v = litVals[d[3]]
			if v ~= nil then litApply(d[3], v, d[8]) end
		end
	end)
	ctx.notify("Lock lighting", "On", 2)
	return function() conn:Disconnect() end
end)
reg("resetlighting", "Put the game's lighting back", function()
	if litRestore then litRestore() end
	litRestore, litVals = nil, {}
	ctx.notify("Lighting", "Reset", 2)
	refresh()
end)
addRows("Visuals", function()
	local rows = { section("Lighting") }
	for _, d in ipairs(LIT) do
		local name, desc, key, min, max, step, f, isAtmo = table.unpack(d)
		rows[#rows + 1] = slider(name, desc, min, max, step, function()
			local ok, v = pcall(function()
				if isAtmo then
					local a = Lighting:FindFirstChildOfClass("Atmosphere")
					return a and a[key] or 0
				end
				return Lighting[key]
			end)
			return ok and v and math.clamp(v, min, max) or min
		end, function(v)
			litSave()
			litVals[key] = v
			litApply(key, v, isAtmo)
		end, f)
	end
	return rows
end)

-- Radar: a small round map in the corner, turned with your camera, with a dot per player.
T.radarRange = tonumber(T.radarRange) or 150
toggleCmd("radar", "Radar", "Minimap of the players around you (range on the Visuals tab)", function()
	local gui = newOverlay("CHILLZ_Radar")
	local SIZE = 150
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(SIZE, SIZE)
	frame.Position = UDim2.new(0, 14, 0, 70)
	frame.BackgroundColor3 = Color3.fromRGB(12, 14, 18)
	frame.BackgroundTransparency = 0.25
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(1, 0)
	local stroke = Instance.new("UIStroke", frame)
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Transparency = 0.8
	for _, rot in ipairs({ 0, 90 }) do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.fromScale(0.5, 0.5)
		line.Size = UDim2.new(1, -10, 0, 1)
		line.Rotation = rot
		line.BackgroundColor3 = Color3.new(1, 1, 1)
		line.BackgroundTransparency = 0.88
		line.BorderSizePixel = 0
		line.Parent = frame
	end
	local me = Instance.new("TextLabel")
	me.AnchorPoint = Vector2.new(0.5, 0.5)
	me.Position = UDim2.fromScale(0.5, 0.5)
	me.Size = UDim2.fromOffset(14, 14)
	me.BackgroundTransparency = 1
	me.Text = "▲"
	me.TextSize = 12
	me.TextColor3 = Color3.fromRGB(90, 220, 170)
	me.Parent = frame
	local dots, friends = {}, {}
	local function dotFor(p)
		local d = dots[p]
		if d and d.Parent then return d end
		d = Instance.new("Frame")
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Size = UDim2.fromOffset(7, 7)
		d.BorderSizePixel = 0
		d.Parent = frame
		Instance.new("UICorner", d).CornerRadius = UDim.new(1, 0)
		local n = Instance.new("TextLabel")
		n.Name = "Label"
		n.AnchorPoint = Vector2.new(0.5, 1)
		n.Position = UDim2.new(0.5, 0, 0, -1)
		n.Size = UDim2.fromOffset(60, 10)
		n.BackgroundTransparency = 1
		n.TextSize = 9
		n.Font = Enum.Font.GothamMedium
		n.TextColor3 = Color3.new(1, 1, 1)
		n.TextStrokeTransparency = 0.5
		n.Text = string.sub(p.DisplayName, 1, 10)
		n.Parent = d
		dots[p] = d
		return d
	end
	local acc = 0
	local conn = RunService.RenderStepped:Connect(function(dt)
		acc += dt
		if acc < 0.05 then return end
		acc = 0
		local root, cam = getRoot(), workspace.CurrentCamera
		if not (root and cam) then return end
		local look = cam.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 1e-3 then return end
		flat = flat.Unit
		local right = Vector3.new(-flat.Z, 0, flat.X)
		local range, half = T.radarRange, SIZE / 2 - 6
		local seen = {}
		for _, p in ipairs(Players:GetPlayers()) do
			local c = p ~= LP and p.Character
			local r = c and c:FindFirstChild("HumanoidRootPart")
			if r then
				seen[p] = true
				local off = r.Position - root.Position
				local x, y = off:Dot(right) / range * half, -off:Dot(flat) / range * half
				local m = math.sqrt(x * x + y * y)
				if m > half then x, y = x / m * half, y / m * half end
				local d = dotFor(p)
				d.Position = UDim2.new(0.5, x, 0.5, y)
				local friend = friends[p.UserId]
				if friend == nil then
					friends[p.UserId] = false
					task.spawn(function()
						local ok, yes = pcall(function() return LP:IsFriendsWith(p.UserId) end)
						friends[p.UserId] = ok and yes or false
					end)
				end
				d.BackgroundColor3 = friend and Color3.fromRGB(90, 220, 120)
					or (p.Team and p.TeamColor.Color) or Color3.fromRGB(235, 235, 235)
				d.Label.Visible = m <= half
			end
		end
		for p, d in pairs(dots) do
			if not seen[p] then d:Destroy(); dots[p] = nil end
		end
	end)
	ctx.notify("Radar", "On", 2)
	return function() conn:Disconnect(); gui:Destroy() end
end)
addRows("Visuals", function()
	return {
		section("Radar"),
		slider("Radar range", "Studs from you to the edge of the radar", 25, 1000, 25,
			function() return T.radarRange end, function(v) T.radarRange = v; save() end, fmt0),
	}
end)

-- ======================================== Moving ========================================
category("Moving")

-- Superfly: hold the screen (or left mouse) and you fly toward where you point. Let go and you
-- hover. Works on phones, where the normal fly needs the joystick.
T.superflySpeed = tonumber(T.superflySpeed) or 80
toggleCmd("superfly", "Superfly", "Hold the screen or left mouse to fly toward where you point; let go to hover", function(args)
	local n = tonumber(args)
	if n then T.superflySpeed = math.clamp(n, 5, 1000); save() end
	local holding, pos = nil, nil
	local movers = {}
	local function clear()
		for _, o in pairs(movers) do
			if typeof(o) == "Instance" then pcall(function() o:Destroy() end) end
		end
		local hum = movers.hum
		if hum and hum.Parent then hum.PlatformStand = false end
		if movers.animate and movers.animate.Parent then movers.animate.Disabled = movers.animateWas end
		table.clear(movers)
	end
	local function ensure(root, hum)
		if movers.bv and movers.bv.Parent == root then return end
		clear()
		local bv = Instance.new("BodyVelocity")
		bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
		bv.Velocity = Vector3.zero
		bv.Parent = root
		local bg = Instance.new("BodyGyro")
		bg.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
		bg.P, bg.D = 30000, 500
		bg.CFrame = root.CFrame
		bg.Parent = root
		local animate = root.Parent and root.Parent:FindFirstChild("Animate")
		movers.bv, movers.bg, movers.hum = bv, bg, hum
		movers.animate, movers.animateWas = animate, animate and animate.Disabled
		if animate then animate.Disabled = true end
		hum.PlatformStand = true
	end
	local c1 = UIS.InputBegan:Connect(function(input, gp)
		if gp then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			holding, pos = input, input.Position
		end
	end)
	local c2 = UIS.InputChanged:Connect(function(input)
		if holding and (input == holding or (holding.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement)) then
			pos = input.Position
		end
	end)
	local c3 = UIS.InputEnded:Connect(function(input)
		if input == holding or (holding and input.UserInputType == holding.UserInputType
			and input.UserInputType == Enum.UserInputType.MouseButton1) then
			holding = nil
		end
	end)
	local c4 = RunService.Heartbeat:Connect(function()
		local root, hum, cam = getRoot(), getHum(), workspace.CurrentCamera
		if not (root and hum and cam) then return end
		ensure(root, hum)
		local look = cam.CFrame.LookVector
		if holding and pos then
			local ray = cam:ViewportPointToRay(pos.X, pos.Y)
			movers.bv.Velocity = ray.Direction.Unit * T.superflySpeed
			look = ray.Direction
		else
			movers.bv.Velocity = Vector3.zero
		end
		movers.bg.CFrame = CFrame.lookAt(root.Position, root.Position + Vector3.new(look.X, 0, look.Z) + Vector3.new(0, 0, 1e-4))
	end)
	ctx.notify("Superfly", "On. Hold the screen or left mouse to fly toward that spot.", 3)
	return function()
		c1:Disconnect(); c2:Disconnect(); c3:Disconnect(); c4:Disconnect()
		clear()
	end
end, { args = "speed", optional = true })

-- Zip: jump forward instantly, in the way you're moving (or facing).
T.zipStuds = tonumber(T.zipStuds) or 20
reg("zip", "Teleport forward a few studs (default 20)", function(args)
	local n = tonumber(args)
	if n then T.zipStuds = math.clamp(n, 1, 500); save() end
	local root, hum = getRoot(), getHum()
	if not root then return end
	local dir = hum and hum.MoveDirection.Magnitude > 0.1 and hum.MoveDirection or root.CFrame.LookVector
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 1e-3 then return end
	place(root.CFrame + dir.Unit * T.zipStuds)
end, { args = "studs", optional = true })

-- Rewind: records where you were every frame (last 60 s). Hold R, or the Rewind button on
-- screen, to go back along that path.
toggleCmd("rewind", "Rewind", "Hold R or the on-screen Rewind button to go back along the path you took", function()
	local hist, MAX = {}, 60 * 60
	local rewinding = false
	local gui = newOverlay("CHILLZ_Rewind")
	local btn = Instance.new("TextButton")
	btn.AnchorPoint = Vector2.new(1, 1)
	btn.Position = UDim2.new(1, -130, 1, -40)
	btn.Size = UDim2.fromOffset(92, 40)
	btn.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	btn.BackgroundTransparency = 0.2
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 14
	btn.Text = "◀◀ Rewind"
	btn.AutoButtonColor = true
	btn.Parent = gui
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 12)
	local b1 = btn.MouseButton1Down:Connect(function() rewinding = true end)
	local b2 = btn.MouseButton1Up:Connect(function() rewinding = false end)
	local b3 = btn.MouseLeave:Connect(function() rewinding = false end)
	local k1 = UIS.InputBegan:Connect(function(input, gp)
		if not gp and input.KeyCode == Enum.KeyCode.R then rewinding = true end
	end)
	local k2 = UIS.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.R then rewinding = false end
	end)
	local conn = RunService.Heartbeat:Connect(function()
		local root = getRoot()
		if not root then return end
		if rewinding then
			local cf = table.remove(hist)
			if cf then
				root.CFrame = cf
				root.AssemblyLinearVelocity = Vector3.zero
			end
		else
			hist[#hist + 1] = root.CFrame
			if #hist > MAX then table.remove(hist, 1) end
		end
	end)
	ctx.notify("Rewind", "On. Hold R or the Rewind button to go back.", 3)
	return function()
		for _, c in ipairs({ b1, b2, b3, k1, k2, conn }) do c:Disconnect() end
		gui:Destroy()
	end
end)

-- Invisible: every frame your root is moved far below the map right before the game sends your
-- position, and put back before your screen draws. Others see you far away (out of sight); your
-- camera stays with you. You show see-through on your own screen while it's on.
toggleCmd("invisible", "Invisible", "Other players can't see you; you look see-through on your screen", function()
	local root = getRoot()
	local char = getChar()
	if not (root and char) then ctx.notify("Invisible", "No character", 2); return end
	local faded = {}
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 and d ~= root then
			faded[d] = d.LocalTransparencyModifier
			d.LocalTransparencyModifier = 0.5
		end
	end
	local cam = workspace.CurrentCamera
	local anchor = Instance.new("Part")
	anchor.Name = "CHILLZ_InvisCam"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = true, false, false, false
	anchor.Transparency, anchor.Size, anchor.CFrame = 1, Vector3.one, root.CFrame
	anchor.Parent = workspace
	local camWas = cam and cam.CameraSubject
	if cam then cam.CameraSubject = anchor end
	local real = root.CFrame
	local c1 = RunService.Heartbeat:Connect(function()
		if not root.Parent then return end
		real = root.CFrame
		anchor.CFrame = real
		root.CFrame = real * CFrame.new(0, -200, 0)
	end)
	local c2 = RunService.RenderStepped:Connect(function()
		if root.Parent then root.CFrame = real end
	end)
	local c3 = LP.CharacterAdded:Connect(function()
		task.defer(function() if C.live("invisible") then C.run("invisible") end end)
	end)
	ctx.notify("Invisible", "On", 2)
	return function()
		c1:Disconnect(); c2:Disconnect(); c3:Disconnect()
		if root.Parent then root.CFrame = real end
		for d, v in pairs(faded) do
			if d.Parent then d.LocalTransparencyModifier = v end
		end
		if cam and cam.Parent then
			cam.CameraSubject = (camWas and camWas.Parent and camWas) or getHum() or camWas
		end
		anchor:Destroy()
	end
end)

-- Timestop: freezes everyone else in place, on your screen only.
toggleCmd("timestop", "Timestop", "Freeze every other player in place, on your screen only", function()
	local frozen = {}
	local function freeze(char)
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("BasePart") and not d.Anchored then
				frozen[d] = true
				d.Anchored = true
			end
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP and p.Character then freeze(p.Character) end
	end
	local adds = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP then adds[#adds + 1] = p.CharacterAdded:Connect(function(c) task.wait(0.5); freeze(c) end) end
	end
	adds[#adds + 1] = Players.PlayerAdded:Connect(function(p)
		adds[#adds + 1] = p.CharacterAdded:Connect(function(c) task.wait(0.5); freeze(c) end)
	end)
	ctx.notify("Timestop", "Everyone else is frozen on your screen", 2)
	return function()
		for _, c in ipairs(adds) do c:Disconnect() end
		for d in pairs(frozen) do
			if d.Parent then pcall(function() d.Anchored = false end) end
		end
	end
end)

-- Natural Disaster Survival god mode: keeps your health full, and zeroes your speed for the
-- physics step so disasters can't fling you (it's put back before your screen draws).
toggleCmd("ndsgod", "NDS god mode", "God mode for Natural Disaster Survival: full health, can't be flung", function()
	local conns = {}
	local function apply(char)
		local hum = char:WaitForChild("Humanoid", 5)
		local root = char:WaitForChild("HumanoidRootPart", 5)
		if not (hum and root) then return end
		conns[#conns + 1] = hum.HealthChanged:Connect(function(h)
			if h < hum.MaxHealth and h > 0 then hum.Health = hum.MaxHealth end
		end)
		conns[#conns + 1] = RunService.Heartbeat:Connect(function()
			if not root.Parent then return end
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.zero
			RunService.RenderStepped:Wait()
			if root.Parent then root.AssemblyLinearVelocity = v end
		end)
	end
	if LP.Character then task.spawn(apply, LP.Character) end
	local added = LP.CharacterAdded:Connect(function(c) task.spawn(apply, c) end)
	ctx.notify("NDS god mode", "On", 2)
	return function()
		added:Disconnect()
		for _, c in ipairs(conns) do c:Disconnect() end
	end
end)

-- ======================================== Emotes ========================================
category("Emotes")
local DATA = {}
do
	local ok, res = pcall(function() return ctx.loadFactory("modules/tools_data.lua")() end)
	if ok and type(res) == "table" then DATA = res end
end
local EMOTES = DATA.emotes or {}
local BUNDLES = DATA.bundles or {}

-- The body others see: the real character while reanimated, otherwise your character.
local function visibleChar()
	local R = ctx.reanim
	if R and R.is_reanimated and R.get_real_character then
		local ok, on = pcall(R.is_reanimated)
		if ok and on then return R.get_real_character(LP) or getChar() end
	end
	return getChar()
end

-- UGC emotes: play any catalog emote by name or id. Walking stops it.
local emoteTrack, emoteConn = nil, nil
local function stopEmote()
	if emoteConn then emoteConn:Disconnect(); emoteConn = nil end
	if emoteTrack then pcall(function() emoteTrack:Stop(0.2) end); emoteTrack = nil end
end
local function playEmote(id, name)
	stopEmote()
	local hum = getHum()
	local animator = hum and (hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum))
	if not animator then ctx.notify("Emote", "No character", 2); return end
	local anim = Instance.new("Animation")
	anim.AnimationId = "rbxassetid://" .. tostring(id)
	local ok, track = pcall(function() return animator:LoadAnimation(anim) end)
	if not ok or not track then ctx.notify("Emote", "Couldn't load " .. (name or tostring(id)), 3); return end
	track.Priority = Enum.AnimationPriority.Action4
	track:Play(0.2)
	emoteTrack = track
	task.delay(0.5, function()
		if emoteTrack ~= track then return end
		emoteConn = RunService.Heartbeat:Connect(function()
			local h = getHum()
			if not h or h.MoveDirection.Magnitude > 0.1 or not track.IsPlaying then stopEmote() end
		end)
	end)
	ctx.notify("Emote", name or tostring(id), 2)
end
local function findEmotes(q, limit)
	q = string.lower(q or "")
	local out = {}
	for _, e in ipairs(EMOTES) do
		if q == "" or string.find(string.lower(e[1]), q, 1, true) then
			out[#out + 1] = e
			if #out >= limit then break end
		end
	end
	return out
end
reg("ugc", "Play a UGC emote by name or id (" .. #EMOTES .. " built in, search on the Emotes tab)", function(args)
	if not args then usage("Emote", "ugc <name or id>"); return end
	local id = tonumber(args)
	if id then playEmote(id); return end
	local hit = findEmotes(args, 1)[1]
	if not hit then ctx.notify("Emote", "No emote matching \"" .. args .. "\"", 2); return end
	playEmote(hit[2], hit[1])
end, { args = "name or id" })
reg("stopemote", "Stop the emote you're playing", stopEmote)
ctx.onCleanup(stopEmote)

local emoteQuery = ""
addRows("Emotes", function()
	local rows = {
		section("UGC emotes"),
		{
			type = "input", name = "Search emotes", desc = #EMOTES .. " emotes. Walking stops one.",
			keywords = "ugc emote search", placeholder = "name", buttonText = "Search",
			get = function() return emoteQuery end,
			set = function(v) emoteQuery = v end,
			buttonRun = function(v) emoteQuery = v or ""; refresh() end,
		},
	}
	for _, e in ipairs(findEmotes(emoteQuery, 30)) do
		local name, id = e[1], e[2]
		rows[#rows + 1] = button(name, "Play", function() playEmote(id, name) end)
	end
	return rows
end)

-- Animation packs: swap your walk, run, idle, jump, fall, swim and climb animations for a pack.
local PACK_KEYS = { "run", "walk", "fall", "jump", "idle", "swim", "climb" }
local packDefaults = setmetatable({}, { __mode = "k" })
local function applyPack(pack)
	local char = getChar()
	local animate = char and char:FindFirstChild("Animate")
	if not animate then return false end
	local saved = packDefaults[animate]
	if not saved then
		saved = {}
		for _, v in ipairs(animate:GetDescendants()) do
			if v:IsA("Animation") then saved[v] = v.AnimationId end
		end
		packDefaults[animate] = saved
	end
	for i, key in ipairs(PACK_KEYS) do
		local folder = animate:FindFirstChild(key)
		if folder then
			for _, a in ipairs(folder:GetChildren()) do
				if a:IsA("Animation") then
					a.AnimationId = pack and ("rbxassetid://" .. tostring(pack[i + 1])) or (saved[a] or a.AnimationId)
				end
			end
		end
	end
	-- Stop what's playing so Animate starts the new ones.
	local hum = getHum()
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
			if t ~= emoteTrack then t:Stop(0) end
		end
	end
	return true
end
local function packByName(name)
	name = string.lower(name or "")
	for _, b in ipairs(BUNDLES) do
		if string.lower(b[1]) == name then return b end
	end
	for _, b in ipairs(BUNDLES) do
		if string.find(string.lower(b[1]), name, 1, true) then return b end
	end
end
local packNames = {}
for _, b in ipairs(BUNDLES) do packNames[#packNames + 1] = b[1] end
reg("animpack", "Use an animation pack (reset for yours): " .. table.concat(packNames, ", "), function(args)
	if not args then usage("Animation pack", "animpack <name or reset>"); return end
	if string.lower(args) == "reset" then
		T.animPack = nil
		save()
		applyPack(nil)
		ctx.notify("Animation pack", "Back to yours", 2)
		return
	end
	local b = packByName(args)
	if not b then ctx.notify("Animation pack", "No pack matching \"" .. args .. "\"", 2); return end
	if applyPack(b) then
		T.animPack = b[1]
		save()
		ctx.notify("Animation pack", b[1], 2)
	else
		ctx.notify("Animation pack", "Your character has no Animate script", 3)
	end
end, { args = "pack name or reset" })
ctx.bind(LP.CharacterAdded, function(char)
	if not T.animPack then return end
	char:WaitForChild("Animate", 10)
	task.wait(0.5)
	local b = packByName(T.animPack)
	if b then applyPack(b) end
end)
if T.animPack then task.defer(function() local b = packByName(T.animPack); if b then applyPack(b) end end) end
addRows("Emotes", function()
	local rows = { section("Animation packs"), button("Your own animations", "Reset", function() C.run("animpack", "reset") end) }
	for _, b in ipairs(BUNDLES) do
		local name = b[1]
		rows[#rows + 1] = button(name, T.animPack == name and "In use" or "Use", function()
			C.run("animpack", name)
		end)
	end
	return rows
end)

-- Outfits, on your screen only: copy another player's look, save looks for this session and
-- wear them again, or go back to your own.
local LOOK_CLASSES = { Accessory = true, Shirt = true, Pants = true, ShirtGraphic = true, BodyColors = true }
local outfits = {} -- name -> list of cloned look instances
local ownLook, wornExtra = nil, {}
local function snapshot(char)
	local list = {}
	for _, d in ipairs(char:GetChildren()) do
		if LOOK_CLASSES[d.ClassName] then
			local ok, c = pcall(function() return d:Clone() end)
			if ok and c then list[#list + 1] = c end
		end
	end
	return list
end
local function weldAccessory(char, acc)
	local handle = acc:FindFirstChild("Handle")
	if not handle then return end
	for _, w in ipairs(handle:GetChildren()) do
		if w:IsA("JointInstance") or w:IsA("WeldConstraint") then w:Destroy() end
	end
	local att = handle:FindFirstChildOfClass("Attachment")
	local target = att and char:FindFirstChild(att.Name, true)
	if not (target and target:IsA("Attachment") and target.Parent:IsA("BasePart")) then
		target = nil
		local head = char:FindFirstChild("Head")
		if not head then return end
		handle.CFrame = head.CFrame
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = head, handle
		w.Parent = handle
		return
	end
	handle.CFrame = target.WorldCFrame * att.CFrame:Inverse()
	local w = Instance.new("Weld")
	w.Part0, w.Part1 = target.Parent, handle
	w.C0, w.C1 = target.CFrame, att.CFrame
	w.Parent = handle
end
local function wearLook(list)
	local char = visibleChar()
	if not char then return false end
	if not ownLook then ownLook = snapshot(char) end
	for _, d in ipairs(char:GetChildren()) do
		if LOOK_CLASSES[d.ClassName] then d:Destroy() end
	end
	wornExtra = {}
	for _, src in ipairs(list) do
		local c = src:Clone()
		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") then p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true end
		end
		c.Parent = char
		if c:IsA("Accessory") then weldAccessory(char, c) end
		wornExtra[#wornExtra + 1] = c
	end
	return true
end
reg("copyoutfit", "Wear another player's look, on your screen only", function(args)
	local plr = needPlayer("Copy outfit", args)
	if not plr then return end
	if wearLook(snapshot(plr.Character)) then ctx.notify("Outfit", "Wearing " .. plr.DisplayName .. "'s look (only you see it)", 3) end
end, { args = "player" })
reg("saveoutfit", "Save the look you're wearing under a name, for this session", function(args)
	if not args then usage("Outfits", "saveoutfit <name>"); return end
	local char = visibleChar()
	if not char then return end
	outfits[args] = snapshot(char)
	ctx.notify("Outfits", "Saved \"" .. args .. "\"", 2)
	refresh()
end, { args = "name" })
reg("wearoutfit", "Wear an outfit you saved, on your screen only", function(args)
	local list = args and outfits[args]
	if not list then ctx.notify("Outfits", "No saved outfit called \"" .. tostring(args) .. "\"", 2); return end
	if wearLook(list) then ctx.notify("Outfits", "Wearing \"" .. args .. "\"", 2) end
end, { args = "name" })
reg("resetoutfit", "Go back to your own look", function()
	if not ownLook then ctx.notify("Outfits", "You're already wearing your own look", 2); return end
	local own = ownLook
	wearLook(own)
	ownLook = nil
	ctx.notify("Outfits", "Back to your own look", 2)
end)
ctx.bind(LP.CharacterAdded, function() ownLook, wornExtra = nil, {} end)
addRows("Emotes", function()
	local rows = { section("Saved outfits") }
	local names = {}
	for n in pairs(outfits) do names[#names + 1] = n end
	table.sort(names)
	if #names == 0 then rows[#rows + 1] = label("Save one with " .. H.prefix() .. "saveoutfit <name>") end
	for _, n in ipairs(names) do
		rows[#rows + 1] = button(n, "Wear", function() C.run("wearoutfit", n) end)
	end
	return rows
end)

-- ======================================== Tools ========================================
category("Tools")

-- Automate: "when X happens, run command Y". Saved with your settings.
T.rules = type(T.rules) == "table" and T.rules or {}
local WHEN_HELP = "spawn, join, leave, every:<seconds>, chat:<word>"
local function runRule(rule, who)
	local args = rule.args
	if args and who then args = string.gsub(args, "{player}", who.Name) end
	C.run(rule.cmd, args)
end
reg("automate", "Run a command when something happens. When: " .. WHEN_HELP .. " ({player} = who joined/left/chatted)", function(args)
	local when, cmd, rest = string.match(args or "", "^(%S+)%s+(%S+)%s*(.*)$")
	if not when then usage("Automate", "automate <" .. WHEN_HELP .. "> <command> [arguments]"); return end
	when, cmd = string.lower(when), string.lower(cmd)
	local kind, arg = string.match(when, "^(%a+):?(.*)$")
	if not (kind == "spawn" or kind == "join" or kind == "leave" or (kind == "every" and tonumber(arg)) or (kind == "chat" and arg ~= "")) then
		ctx.notify("Automate", "When must be " .. WHEN_HELP, 3)
		return
	end
	if not C.list[cmd] then ctx.notify("Automate", "No command called " .. cmd, 2); return end
	table.insert(T.rules, { kind = kind, arg = arg ~= "" and arg or nil, cmd = cmd, args = rest ~= "" and rest or nil, last = 0 })
	save()
	ctx.notify("Automate", "Added: when " .. when .. " run " .. cmd, 3)
	refresh()
end, { args = "when command [arguments]" })
reg("unautomate", "Remove an automate rule by number, or all", function(args)
	if args and string.lower(args) == "all" then
		table.clear(T.rules)
	else
		local n = tonumber(args)
		if not (n and T.rules[n]) then usage("Automate", "unautomate <number or all>"); return end
		table.remove(T.rules, n)
	end
	save()
	refresh()
	ctx.notify("Automate", "Removed", 2)
end, { args = "number or all" })
ctx.bind(LP.CharacterAdded, function()
	task.wait(1)
	for _, r in ipairs(T.rules) do if r.kind == "spawn" then runRule(r, LP) end end
end)
ctx.bind(Players.PlayerAdded, function(p)
	for _, r in ipairs(T.rules) do if r.kind == "join" then runRule(r, p) end end
end)
ctx.bind(Players.PlayerRemoving, function(p)
	for _, r in ipairs(T.rules) do if r.kind == "leave" then runRule(r, p) end end
end)
do
	local acc = 0
	ctx.bind(RunService.Heartbeat, function(dt)
		acc += dt
		if acc < 0.25 then return end
		acc = 0
		local now = os.clock()
		for _, r in ipairs(T.rules) do
			local every = r.kind == "every" and tonumber(r.arg)
			if every and now - (r.last or 0) >= math.max(every, 0.5) then
				r.last = now
				runRule(r)
			end
		end
	end)
	local function onChat(text, who)
		text = string.lower(text or "")
		for _, r in ipairs(T.rules) do
			if r.kind == "chat" and r.arg and string.find(text, string.lower(r.arg), 1, true) then runRule(r, who) end
		end
	end
	pcall(function()
		local TCS = game:GetService("TextChatService")
		ctx.bind(TCS.MessageReceived, function(msg)
			local src = msg.TextSource
			onChat(msg.Text, src and Players:GetPlayerByUserId(src.UserId))
		end)
	end)
end
addRows("Tools", function()
	local rows = { section("Automate rules") }
	if #T.rules == 0 then rows[#rows + 1] = label("Example: " .. H.prefix() .. "automate spawn fly") end
	for i, r in ipairs(T.rules) do
		local when = r.kind .. (r.arg and (":" .. r.arg) or "")
		rows[#rows + 1] = button(i .. ". when " .. when .. ": " .. r.cmd .. (r.args and (" " .. r.args) or ""), "Tap to remove", function()
			C.run("unautomate", tostring(i))
		end)
	end
	return rows
end)

-- Plugins: .lua files in your executor's workspace folder CHILLZ/plugins. Each runs with the
-- CHILLZ context as its first argument (...).
local PLUGIN_DIR = "CHILLZ/plugins"
local function has(f) return type(f) == "function" end
local function pluginFiles()
	if not (has(listfiles) and has(isfolder)) then return nil end
	pcall(function()
		if not isfolder("CHILLZ") and has(makefolder) then makefolder("CHILLZ") end
		if not isfolder(PLUGIN_DIR) and has(makefolder) then makefolder(PLUGIN_DIR) end
	end)
	local ok, files = pcall(listfiles, PLUGIN_DIR)
	if not ok then return {} end
	local out = {}
	for _, f in ipairs(files) do
		local name = string.match(f, "([^/\\]+)%.lua[u]?$")
		if name then out[#out + 1] = { name = name, path = f } end
	end
	table.sort(out, function(a, b) return a.name < b.name end)
	return out
end
reg("plugin", "Run a plugin from the CHILLZ/plugins folder", function(args)
	local files = pluginFiles()
	if not files then ctx.notify("Plugins", "Your executor can't read files", 3); return end
	if not args then usage("Plugins", "plugin <name>"); return end
	for _, f in ipairs(files) do
		if string.lower(f.name) == string.lower(args) then
			local ls = loadstring
			local ok, err = pcall(function()
				local fn = assert(ls(readfile(f.path), "=" .. f.name))
				fn(ctx)
			end)
			ctx.notify("Plugins", ok and ("Ran " .. f.name) or ("Error: " .. tostring(err):sub(1, 80)), ok and 2 or 4)
			return
		end
	end
	ctx.notify("Plugins", "No plugin called " .. args, 2)
end, { args = "name" })
addRows("Tools", function()
	local rows = { section("Plugins") }
	local files = pluginFiles()
	if not files then
		rows[#rows + 1] = label("Your executor can't read files")
	elseif #files == 0 then
		rows[#rows + 1] = label("Put .lua files in workspace/" .. PLUGIN_DIR)
	end
	for _, f in ipairs(files or {}) do
		rows[#rows + 1] = button(f.name, "Run", function() C.run("plugin", f.name) end)
	end
	return rows
end)

-- Notes: a notepad saved with your settings.
T.notes = type(T.notes) == "table" and T.notes or {}
reg("note", "Write a note (saved)", function(args)
	if not args then usage("Notes", "note <text>"); return end
	table.insert(T.notes, args)
	save()
	refresh()
	ctx.notify("Notes", "Saved", 2)
end, { args = "text" })
reg("clearnotes", "Delete all your notes", function()
	table.clear(T.notes)
	save()
	refresh()
	ctx.notify("Notes", "Cleared", 2)
end)
addRows("Tools", function()
	local rows = { section("Notes") }
	if #T.notes == 0 then rows[#rows + 1] = label("No notes yet") end
	for i, n in ipairs(T.notes) do
		local row = button(n, "Tap to delete", function()
			table.remove(T.notes, i)
			save()
			refresh()
		end)
		row.glyph = "✕"
		rows[#rows + 1] = row
	end
	return rows
end)

-- Saved games: keep a list of games and join them later.
T.games = type(T.games) == "table" and T.games or {}
local TeleportService = game:GetService("TeleportService")
reg("savegame", "Save this game to your list (optional name)", function(args)
	local name = args
	if not name then
		pcall(function() name = game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId).Name end)
	end
	name = name or tostring(game.PlaceId)
	for _, g in ipairs(T.games) do
		if g.id == game.PlaceId then g.name = name; save(); refresh(); ctx.notify("Saved games", "Renamed to " .. name, 2); return end
	end
	table.insert(T.games, { name = name, id = game.PlaceId })
	save()
	refresh()
	ctx.notify("Saved games", "Saved " .. name, 2)
end, { args = "name", optional = true })
local function gameByName(q)
	q = string.lower(q or "")
	for i, g in ipairs(T.games) do
		if string.lower(g.name) == q or tostring(g.id) == q then return g, i end
	end
	for i, g in ipairs(T.games) do
		if string.find(string.lower(g.name), q, 1, true) then return g, i end
	end
end
reg("joingame", "Join a game from your saved list", function(args)
	local g = gameByName(args)
	if not g then ctx.notify("Saved games", "No saved game matching \"" .. tostring(args) .. "\"", 2); return end
	ctx.notify("Saved games", "Joining " .. g.name, 2)
	pcall(function() TeleportService:Teleport(g.id, LP) end)
end, { args = "name" })
reg("unsavegame", "Remove a game from your saved list", function(args)
	local g, i = gameByName(args)
	if not g then ctx.notify("Saved games", "No saved game matching \"" .. tostring(args) .. "\"", 2); return end
	table.remove(T.games, i)
	save()
	refresh()
	ctx.notify("Saved games", "Removed " .. g.name, 2)
end, { args = "name" })
addRows("Tools", function()
	local rows = { section("Saved games") }
	if #T.games == 0 then rows[#rows + 1] = label("Save this one with " .. H.prefix() .. "savegame") end
	for _, g in ipairs(T.games) do
		rows[#rows + 1] = button(g.name, "Join", function() C.run("joingame", tostring(g.id)) end)
	end
	return rows
end)

-- Friends online: who's playing right now, and join them when they're in a game.
local friendsOnline = nil
local function loadFriends(notifyDone)
	task.spawn(function()
		local ok, list = pcall(function() return LP:GetFriendsOnline(100) end)
		if not ok then
			if notifyDone then ctx.notify("Friends", "Couldn't load your friends", 3) end
			return
		end
		friendsOnline = list
		if notifyDone then ctx.notify("Friends", #list .. " online", 2) end
		refresh()
	end)
end
reg("friends", "Show which friends are online (list on the Tools tab)", function() loadFriends(true) end)
addRows("Tools", function()
	local rows = { section("Friends online"), button("Refresh", "Load the list again", function() loadFriends(true) end) }
	if not friendsOnline then
		rows[#rows + 1] = label("Tap Refresh to load")
		return rows
	end
	if #friendsOnline == 0 then rows[#rows + 1] = label("None online") end
	for _, f in ipairs(friendsOnline) do
		local where = f.LastLocation or "Online"
		local inGame = f.PlaceId and f.GameId and f.LocationType == 4
		local row = button(f.DisplayName or f.UserName or "?", where, inGame and function()
			ctx.notify("Friends", "Joining " .. tostring(f.DisplayName), 2)
			pcall(function() TeleportService:TeleportToPlaceInstance(f.PlaceId, f.GameId, LP) end)
		end or function() ctx.notify("Friends", "They're not in a game you can join", 2) end)
		rows[#rows + 1] = row
	end
	return rows
end)

-- Teams: who's on which team.
local function teamSummary()
	local out = {}
	local Teams = game:GetService("Teams")
	for _, t in ipairs(Teams:GetTeams()) do
		local names = {}
		for _, p in ipairs(t:GetPlayers()) do names[#names + 1] = p.DisplayName end
		out[#out + 1] = { team = t, names = names }
	end
	return out
end
reg("teams", "Show the teams and who's on them", function()
	local s = teamSummary()
	if #s == 0 then ctx.notify("Teams", "This game has no teams", 2); return end
	local parts = {}
	for _, e in ipairs(s) do parts[#parts + 1] = e.team.Name .. " (" .. #e.names .. ")" end
	ctx.notify("Teams", table.concat(parts, ", "), 5)
	refresh()
end)
addRows("Tools", function()
	local rows = { section("Teams") }
	local s = teamSummary()
	if #s == 0 then rows[#rows + 1] = label("This game has no teams") end
	for _, e in ipairs(s) do
		rows[#rows + 1] = label(e.team.Name .. " (" .. #e.names .. "): " .. (#e.names > 0 and table.concat(e.names, ", ") or "nobody"))
	end
	return rows
end)

-- Console.
reg("console", "Open Roblox's developer console", function()
	pcall(function() game:GetService("StarterGui"):SetCore("DevConsoleVisible", true) end)
end)

-- VC booster: makes other players' voices louder (or quieter) for you only.
T.vcGain = tonumber(T.vcGain) or 2
local vcSaved = {}
local function vcInputs()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LP then
			for _, holder in ipairs({ p, p.Character }) do
				for _, d in ipairs(holder and holder:GetDescendants() or {}) do
					if d:IsA("AudioDeviceInput") then out[#out + 1] = d end
				end
			end
		end
	end
	return out
end
local function vcApply()
	for _, d in ipairs(vcInputs()) do
		if vcSaved[d] == nil then vcSaved[d] = d.Volume end
		pcall(function() d.Volume = T.vcGain end)
	end
end
toggleCmd("vcbooster", "VC booster", "Make other players' voices louder for you (volume on the Tools tab)", function(args)
	local n = tonumber(args)
	if n then T.vcGain = math.clamp(n, 0, 10); save() end
	if #vcInputs() == 0 then ctx.notify("VC booster", "No voices found. This game may not use the new voice system.", 4) end
	vcApply()
	local acc = 0
	local conn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 2 then acc = 0; vcApply() end
	end)
	ctx.notify("VC booster", "On (volume " .. T.vcGain .. ")", 2)
	return function()
		conn:Disconnect()
		for d, v in pairs(vcSaved) do
			if d.Parent then pcall(function() d.Volume = v end) end
		end
		table.clear(vcSaved)
	end
end, { args = "volume 0-10", optional = true })
addRows("Tools", function()
	return {
		section("VC booster"),
		slider("Voice volume", "1 is normal", 0, 10, 0.1, function() return T.vcGain end, function(v)
			T.vcGain = v
			save()
			if C.live("vcbooster") then vcApply() end
		end, fmt1),
	}
end)

-- Alarm and stopwatch.
local alarmToken = 0
reg("alarm", "Tell you when time is up: 5 is minutes, 30s is seconds (off cancels)", function(args)
	if args and string.lower(args) == "off" then
		alarmToken += 1
		ctx.notify("Alarm", "Cancelled", 2)
		return
	end
	local n, unit = string.match(args or "", "^(%d+%.?%d*)%s*(%a*)$")
	n = tonumber(n)
	if not n then usage("Alarm", "alarm <minutes, or 30s for seconds>"); return end
	local secs = (unit == "s" or unit == "sec" or unit == "secs") and n or n * 60
	alarmToken += 1
	local token = alarmToken
	ctx.notify("Alarm", "Set for " .. (secs >= 60 and (string.format("%.1f", secs / 60) .. " min") or (secs .. " s")), 2)
	task.delay(secs, function()
		if token ~= alarmToken then return end
		ctx.notify("Alarm", "Time's up!", 8)
		pcall(function()
			local s = Instance.new("Sound")
			s.SoundId = "rbxassetid://9125402735"
			s.Volume = 1
			s.Parent = workspace
			s:Play()
			game:GetService("Debris"):AddItem(s, 5)
		end)
	end)
end, { args = "5 or 30s" })
local swStart = nil
toggleCmd("stopwatch", "Stopwatch", "Start timing; run again to stop and see the time", function()
	swStart = os.clock()
	ctx.notify("Stopwatch", "Started", 2)
	return function()
		local t = os.clock() - (swStart or os.clock())
		swStart = nil
		ctx.notify("Stopwatch", string.format("%d:%05.2f", math.floor(t / 60), t % 60), 6)
	end
end)

-- Turn shaders back on if they were on last time.
if FX.on then task.defer(function() if not C.live("shaders") then C.run("shaders") end end) end
ctx.onCleanup(function()
	fxOn = false
	fxApply()
	if litRestore then pcall(litRestore) end
end)

-- ======================================== Combat ========================================
category("Combat")

-- Your real body: the reanimate clone is only on your screen, so anything the server should see
-- (touch fling, fakelag) has to act on the real one.
local function realChar()
	local R = ctx.reanim
	if R and R.is_reanimated and R.get_real_character then
		local ok, on = pcall(R.is_reanimated)
		local real = ok and on and R.get_real_character(LP)
		if real then return real end
	end
	return LP.Character
end
local function realRoot()
	local c = realChar()
	return c and c:FindFirstChild("HumanoidRootPart")
end

-- Aimbot: turns your camera onto the player nearest your crosshair, inside a circle.
T.aim = type(T.aim) == "table" and T.aim or {}
local AIM = T.aim
local AIM_DEFAULT = { team = true, wall = true, part = "Head", fov = 150, smooth = 0.35, predict = true, ring = true, mode = "Hold right click", trigger = false }
for k, v in pairs(AIM_DEFAULT) do if AIM[k] == nil then AIM[k] = v end end

local function aimAlive(p)
	local char = p.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum and hum.Health > 0 and char:FindFirstChild("HumanoidRootPart") ~= nil
end
local function aimEligible(p)
	if p == LP or not aimAlive(p) then return false end
	if AIM.team and LP.Team and p.Team == LP.Team then return false end
	return true
end
local function aimPart(char)
	if AIM.part == "Head" then return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart") end
	return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")
end
local aimRay = RaycastParams.new()
aimRay.FilterType = Enum.RaycastFilterType.Exclude
aimRay.IgnoreWater = true
local function aimVisible(part)
	if not AIM.wall then return true end
	local cam = workspace.CurrentCamera
	local skip = { part.Parent }
	if LP.Character then skip[#skip + 1] = LP.Character end
	local rc = realChar()
	if rc and rc ~= LP.Character then skip[#skip + 1] = rc end
	aimRay.FilterDescendantsInstances = skip
	local from = cam.CFrame.Position
	return workspace:Raycast(from, part.Position - from, aimRay) == nil
end
local function aimScreenDist(part)
	local cam = workspace.CurrentCamera
	local p, on = cam:WorldToViewportPoint(part.Position)
	if not on or p.Z <= 0 then return nil end
	local c = cam.ViewportSize / 2
	return (Vector2.new(p.X, p.Y) - c).Magnitude
end
local function aimValid(part)
	if not (part and part.Parent) then return false end
	local p = Players:GetPlayerFromCharacter(part.Parent)
	if not (p and aimEligible(p)) then return false end
	local d = aimScreenDist(part)
	return d ~= nil and d <= AIM.fov and aimVisible(part)
end
local function aimPick()
	local best, bestD = nil, math.huge
	for _, p in ipairs(Players:GetPlayers()) do
		if aimEligible(p) then
			local part = aimPart(p.Character)
			local d = part and aimScreenDist(part)
			if d and d < bestD and d <= AIM.fov and aimVisible(part) then best, bestD = part, d end
		end
	end
	return best
end
local function aimLead(part)
	if not AIM.predict then return part.Position end
	local v = part.AssemblyLinearVelocity
	if v.Magnitude > 100 then v = v.Unit * 100 end
	local ping = 0
	pcall(function() ping = LP:GetNetworkPing() end)
	return part.Position + v * math.clamp(ping + 1 / 60, 0, 0.3)
end

toggleCmd("aimbot", "Aimbot", "Locks your camera onto the player nearest your crosshair (hold right click, or always on)", function()
	local holding, locked, nextShot, seen = false, nil, 0, nil
	local conns = {}
	local ring = newOverlay("ChillzAimRing")
	local circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromScale(0.5, 0.5)
	circle.BackgroundTransparency = 1
	circle.Parent = ring
	Instance.new("UICorner", circle).CornerRadius = UDim.new(1, 0)
	local stroke = Instance.new("UIStroke", circle)
	stroke.Thickness = 1.5
	stroke.Transparency = 0.4
	stroke.Color = ctx.C and ctx.C.accent or Color3.new(1, 1, 1)

	conns[#conns + 1] = UIS.InputBegan:Connect(function(input, gp)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then holding = true end
	end)
	conns[#conns + 1] = UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then holding, locked = false, nil end
	end)

	local BIND = "ChillzAimbot"
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, function()
		circle.Visible = AIM.ring
		circle.Size = UDim2.fromOffset(AIM.fov * 2, AIM.fov * 2)
		local active = AIM.mode == "Always" or holding
		if not active then locked = nil return end
		if not aimValid(locked) then locked = aimPick() end
		if not locked then return end
		local cam = workspace.CurrentCamera
		local pos = cam.CFrame.Position
		local goal = CFrame.lookAt(pos, aimLead(locked))
		local a = math.clamp(1 - AIM.smooth, 0.02, 1)
		cam.CFrame = cam.CFrame:Lerp(goal, a)

		if AIM.trigger and type(mouse1click) == "function" then
			local now = os.clock()
			if seen ~= locked then seen, nextShot = locked, now + 0.08 end
			if now >= nextShot and (aimScreenDist(locked) or math.huge) < 12 then
				nextShot = now + 0.12
				pcall(mouse1click)
			end
		end
	end)

	return function()
		pcall(function() RunService:UnbindFromRenderStep(BIND) end)
		for _, c in ipairs(conns) do c:Disconnect() end
		ring:Destroy()
	end
end)

addRows("Combat", function()
	local function tog(name, desc, key)
		return { type = "toggle", name = name, desc = desc, keywords = "aimbot " .. name,
			get = function() return AIM[key] end, set = function(v) AIM[key] = v; save() end }
	end
	return {
		section("Aimbot"),
		{ type = "choice", name = "Aim mode", desc = "Hold right click on PC, or always lock (use this on phones)", keywords = "aimbot mode",
			options = { "Hold right click", "Always" }, get = function() return AIM.mode end, set = function(v) AIM.mode = v; save() end },
		{ type = "choice", name = "Aim at", desc = "Which part to aim at", keywords = "aimbot head body",
			options = { "Head", "Body" }, get = function() return AIM.part end, set = function(v) AIM.part = v; save() end },
		slider("FOV circle", "How far from your crosshair a player can be (pixels)", 20, 600, 10,
			function() return AIM.fov end, function(v) AIM.fov = v; save() end, fmt0),
		slider("Smoothness", "0 snaps instantly, higher turns the camera slower", 0, 0.95, 0.05,
			function() return AIM.smooth end, function(v) AIM.smooth = v; save() end, fmt2),
		tog("Team check", "Skip players on your team", "team"),
		tog("Wall check", "Only lock onto players you can see", "wall"),
		tog("Prediction", "Aim ahead of moving players", "predict"),
		tog("Show FOV circle", "Draw the circle on screen", "ring"),
		tog("Trigger bot", "Clicks for you when locked on (needs an executor with mouse1click)", "trigger"),
	}
end)

-- Touch fling: every physics step your body gets a huge speed for one instant, then it's set
-- back before you see it. Anyone you walk into gets that speed passed on and flies away.
toggleCmd("touchfling", "Touch fling", "Fling anyone you walk into", function()
	local saved
	local hb = RunService.Heartbeat:Connect(function()
		local root = realRoot()
		local hum = root and root.Parent:FindFirstChildOfClass("Humanoid")
		if not (root and hum and hum.Health > 0) then return end
		saved = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = saved * 10000 + Vector3.new(0, 10000, 0)
	end)
	local rs = RunService.RenderStepped:Connect(function()
		local root = realRoot()
		if root and saved then root.AssemblyLinearVelocity = saved; saved = nil end
	end)
	return function()
		hb:Disconnect()
		rs:Disconnect()
		local root = realRoot()
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end
end)

-- Fakelag: freezes your real body for a moment, then lets it go, over and over. Others see you
-- stutter and jump ahead, like a laggy connection.
T.fakelagMs = tonumber(T.fakelagMs) or 120
toggleCmd("fakelag", "Fakelag", "Others see you stutter and skip, like you're lagging", function(args)
	local n = tonumber(args)
	if n then T.fakelagMs = math.clamp(n, 30, 1000); save() end
	local running = true
	task.spawn(function()
		while running do
			local root = realRoot()
			if root then root.Anchored = true end
			task.wait(T.fakelagMs / 1000)
			if not running then break end
			root = realRoot()
			if root then root.Anchored = false end
			task.wait(T.fakelagMs / 1000)
		end
	end)
	return function()
		running = false
		local root = realRoot()
		if root then root.Anchored = false end
	end
end, { args = "ms" })

addRows("Combat", function()
	return {
		section("Fakelag"),
		slider("Fakelag delay", "How long each freeze lasts", 30, 1000, 10,
			function() return T.fakelagMs end, function(v) T.fakelagMs = v; save() end, function(v) return fmt0(v) .. " ms" end),
	}
end)

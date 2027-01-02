-- Everyday commands: freecam, camera noclip, key binds, aliases, command history, run Lua,
-- chat log, FPS cap, movement extras (tpwalk, glide, spiderman, bhop, autojump, spin), building
-- tools, tool helpers, autoclick, hiding chat and the game's UI, blocking purchase prompts,
-- game volume, avatar inspect and a few quick utilities.
local ctx = ...
local Players = ctx.services.Players
local RunService = ctx.services.RunService
local UIS = ctx.services.UserInputService
local StarterGui = game:GetService("StarterGui")
local LP = ctx.LP

local C = ctx.commands
if not C or not C.reg then
	warn("[CHILLZ] general: chat commands are not loaded")
	return
end
local reg, category, toggleCmd, addRows = C.reg, C.category, C.toggleCmd, C.addRows
local H = C.helpers
local usage, needPlayer = H.usage, H.needPlayer

ctx.cfg.general = type(ctx.cfg.general) == "table" and ctx.cfg.general or {}
local G = ctx.cfg.general

local saveToken = 0
local function save()
	saveToken += 1
	local token = saveToken
	task.delay(0.5, function()
		if token == saveToken and ctx.config then pcall(ctx.config.autosave) end
	end)
end
local function refresh()
	if ctx.ui and ctx.ui.refresh then
		task.defer(function() pcall(ctx.ui.refresh, true) end)
	end
end

local function getRoot() return ctx.features.getRoot() end
local function getHum() return ctx.features.getHumanoid() end
local function getChar() return ctx.features.getChar() end

local function section(name) return { type = "section", name = name } end
local function label(text) return { type = "label", text = text } end
local function button(name, desc, run) return { type = "button", name = name, desc = desc, run = run, keywords = name } end
local function removable(name, desc, run)
	local row = button(name, desc, run)
	row.glyph = "✕"
	return row
end

local function newOverlay(name)
	local sg = ctx.ui and ctx.ui.screenGui
	local g = Instance.new("ScreenGui")
	g.Name = name
	g.ResetOnSpawn = false
	g.DisplayOrder = 40
	g.IgnoreGuiInset = true
	g.Parent = sg and sg.Parent or LP:WaitForChild("PlayerGui")
	return g
end

-- The game's movement controls (joystick on phones, WASD on PC) as a vector, even while your
-- character can't move.
local controls
local function moveVector()
	if not controls then
		pcall(function()
			local pm = LP:FindFirstChildOfClass("PlayerScripts"):FindFirstChild("PlayerModule")
			controls = require(pm):GetControls()
		end)
	end
	if controls then
		local ok, v = pcall(controls.GetMoveVector, controls)
		if ok and typeof(v) == "Vector3" then return v end
	end
	return Vector3.zero
end

-- ======================================== Camera ========================================
category("Camera")

-- Freecam: the camera follows an invisible point you fly around, so the normal camera controls
-- (drag to turn, pinch or scroll to zoom) keep working on phones and PC. Your body stays put.
G.freecamSpeed = tonumber(G.freecamSpeed) or 40
toggleCmd("freecam", "Freecam", "Fly your camera around while your body stays put (E / Q for up and down on PC)", function(args)
	local n = tonumber(args)
	if n then G.freecamSpeed = math.clamp(n, 1, 500); save() end
	local cam = workspace.CurrentCamera
	local root = getRoot()
	local start = cam.Focus.Position
	local point = Instance.new("Part")
	point.Name = "ChillzFreecam"
	point.Anchored = true
	point.CanCollide = false
	point.CanQuery = false
	point.Transparency = 1
	point.Size = Vector3.new(0.2, 0.2, 0.2)
	point.CFrame = CFrame.new(start)
	point.Parent = workspace
	local wasSubject = cam.CameraSubject
	local wasAnchored = root and root.Anchored
	if root then root.Anchored = true end
	cam.CameraSubject = point

	local conn = RunService.RenderStepped:Connect(function(dt)
		local mv = moveVector()
		local up = 0
		if not UIS:GetFocusedTextBox() then
			if UIS:IsKeyDown(Enum.KeyCode.E) then up += 1 end
			if UIS:IsKeyDown(Enum.KeyCode.Q) then up -= 1 end
		end
		local cf = cam.CFrame
		local dir = cf.LookVector * -mv.Z + cf.RightVector * mv.X + Vector3.yAxis * up
		if dir.Magnitude > 0 then
			point.CFrame = point.CFrame + dir.Unit * math.min(dir.Magnitude, 1) * G.freecamSpeed * dt
		end
		if cam.CameraSubject ~= point then cam.CameraSubject = point end
	end)
	return function()
		conn:Disconnect()
		point:Destroy()
		local r = getRoot()
		if r and r == root then r.Anchored = wasAnchored and true or false end
		local hum = getHum()
		cam.CameraSubject = (wasSubject and wasSubject.Parent and wasSubject) or hum
	end
end, { args = "speed" })

-- Camera noclip: walls between the camera and you turn see-through instead of pushing the
-- camera in.
toggleCmd("camnoclip", "Camera noclip", "Walls don't push your camera in; they turn see-through", function()
	local was = LP.DevCameraOcclusionMode
	LP.DevCameraOcclusionMode = Enum.DevCameraOcclusionMode.Invisicam
	return function()
		LP.DevCameraOcclusionMode = was
	end
end)

-- ======================================== Moving ========================================
category("Moving")

-- TP walk: moves you forward in small steps on top of walking, without touching your walk
-- speed (which some games check).
G.tpwalkSpeed = tonumber(G.tpwalkSpeed) or 3
toggleCmd("tpwalk", "TP walk", "Move faster without changing your walk speed (!tpwalk 5)", function(args)
	local n = tonumber(args)
	if n then G.tpwalkSpeed = math.clamp(n, 0.5, 50); save() end
	local conn = RunService.Heartbeat:Connect(function(dt)
		local hum, root = getHum(), getRoot()
		if not (hum and root) then return end
		local md = hum.MoveDirection
		if md.Magnitude > 0 then
			root.CFrame = root.CFrame + md * G.tpwalkSpeed * 10 * dt
		end
	end)
	return function() conn:Disconnect() end
end, { args = "speed" })

-- Glide: hold jump while falling and you float down slowly.
G.glideFall = tonumber(G.glideFall) or 8
toggleCmd("glide", "Glide", "Hold jump while falling to float down slowly", function(args)
	local n = tonumber(args)
	if n then G.glideFall = math.clamp(n, 1, 50); save() end
	local conn = RunService.Heartbeat:Connect(function()
		local hum, root = getHum(), getRoot()
		if not (hum and root) then return end
		local holding = hum.Jump or (not UIS:GetFocusedTextBox() and UIS:IsKeyDown(Enum.KeyCode.Space))
		local v = root.AssemblyLinearVelocity
		if holding and hum.FloorMaterial == Enum.Material.Air and v.Y < -G.glideFall then
			root.AssemblyLinearVelocity = Vector3.new(v.X, -G.glideFall, v.Z)
		end
	end)
	return function() conn:Disconnect() end
end, { args = "fall speed" })

-- Spiderman: walk into a wall and you climb straight up it.
local wallRay = RaycastParams.new()
wallRay.FilterType = Enum.RaycastFilterType.Exclude
toggleCmd("spiderman", "Spiderman", "Walk into a wall to climb up it", function()
	local conn = RunService.Heartbeat:Connect(function()
		local hum, root = getHum(), getRoot()
		if not (hum and root) then return end
		local md = hum.MoveDirection
		if md.Magnitude < 0.1 then return end
		wallRay.FilterDescendantsInstances = { getChar(), LP.Character }
		local hit = workspace:Raycast(root.Position, md.Unit * 2.5, wallRay)
		if hit and hit.Normal.Y < 0.5 and md.Unit:Dot(-hit.Normal) > 0.4 then
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, math.max(v.Y, hum.WalkSpeed * 0.9), v.Z)
		end
	end)
	return function() conn:Disconnect() end
end)

-- Bhop: jumps again the moment you land, while you're moving.
toggleCmd("bhop", "Bunny hop", "Jump again as soon as you land while moving", function()
	local conn = RunService.Heartbeat:Connect(function()
		local hum = getHum()
		if hum and hum.MoveDirection.Magnitude > 0 and hum.FloorMaterial ~= Enum.Material.Air then
			hum.Jump = true
		end
	end)
	return function() conn:Disconnect() end
end)

-- Autojump: jumps by itself when you're about to walk off an edge.
toggleCmd("autojump", "Auto jump", "Jump by yourself at the edge of a drop", function()
	local conn = RunService.Heartbeat:Connect(function()
		local hum, root = getHum(), getRoot()
		if not (hum and root) or hum.FloorMaterial == Enum.Material.Air then return end
		local md = hum.MoveDirection
		if md.Magnitude < 0.1 then return end
		wallRay.FilterDescendantsInstances = { getChar(), LP.Character }
		local ahead = root.Position + md.Unit * 2.5
		local drop = hum.HipHeight + root.Size.Y / 2 + 4
		if not workspace:Raycast(ahead, Vector3.new(0, -drop, 0), wallRay) then
			hum.Jump = true
		end
	end)
	return function() conn:Disconnect() end
end)

-- Spin: spins your character in place.
toggleCmd("spin", "Spin", "Spin your character (!spin 30)", function(args)
	local speed = math.clamp(tonumber(args) or 20, 1, 200)
	local hum = getHum()
	local wasAuto = hum and hum.AutoRotate
	if hum then hum.AutoRotate = false end
	local conn = RunService.Heartbeat:Connect(function(dt)
		local root = getRoot()
		if root then root.CFrame = root.CFrame * CFrame.Angles(0, speed * dt, 0) end
	end)
	return function()
		conn:Disconnect()
		local h = getHum()
		if h and h == hum then h.AutoRotate = wasAuto ~= false end
	end
end, { args = "speed" })

-- ======================================== Tools ========================================
category("Tools")

-- Building tools: Delete, Copy and Drag, on your screen only. Deleted parts can be brought back.
local deleted = {}
reg("btools", "Get Delete, Copy and Drag tools (your screen only)", function()
	local bp = LP:FindFirstChildOfClass("Backpack")
	if not bp then return end
	local mouse = LP:GetMouse()
	local function tool(name, onDown, onUp)
		local t = Instance.new("Tool")
		t.Name = name
		t.RequiresHandle = false
		t.CanBeDropped = false
		t.Activated:Connect(function() onDown(mouse.Target, mouse) end)
		if onUp then t.Deactivated:Connect(onUp) end
		t.Parent = bp
	end
	local function usable(p)
		return p and p:IsA("BasePart") and not p:IsA("Terrain") and not p:IsDescendantOf(getChar() or LP)
			and not (LP.Character and p:IsDescendantOf(LP.Character))
	end
	tool("Delete", function(p)
		if not usable(p) then return end
		deleted[#deleted + 1] = { part = p, parent = p.Parent }
		p.Parent = nil
	end)
	tool("Copy", function(p)
		if not usable(p) then return end
		local c = p:Clone()
		c.CFrame = p.CFrame + Vector3.new(0, p.Size.Y, 0)
		c.Parent = p.Parent
	end)
	local dragConn
	tool("Drag", function(p, m)
		if not usable(p) then return end
		if dragConn then dragConn:Disconnect() end
		m.TargetFilter = p
		dragConn = RunService.RenderStepped:Connect(function()
			if p.Parent then p.CFrame = CFrame.new(m.Hit.Position + Vector3.new(0, p.Size.Y / 2, 0)) * p.CFrame.Rotation end
		end)
	end, function()
		if dragConn then dragConn:Disconnect(); dragConn = nil end
		mouse.TargetFilter = nil
	end)
	ctx.notify("Btools", "Check your backpack", 2)
end)
reg("restoreparts", "Bring back parts you deleted with btools", function()
	local n = 0
	for i = #deleted, 1, -1 do
		local d = deleted[i]
		if d.parent and d.parent.Parent then d.part.Parent = d.parent; n += 1 end
		deleted[i] = nil
	end
	ctx.notify("Btools", "Restored " .. n .. " part" .. (n == 1 and "" or "s"), 2)
end)

-- Tool helpers.
reg("grabtools", "Pick up every tool lying in the map", function()
	local root = getRoot()
	if not root then return end
	local found = {}
	for _, d in ipairs(workspace:GetChildren()) do
		if d:IsA("Tool") and d:FindFirstChild("Handle") then found[#found + 1] = d end
	end
	if #found == 0 then ctx.notify("Grab tools", "No tools lying around", 2); return end
	local touch = type(firetouchinterest) == "function" and firetouchinterest
	task.spawn(function()
		local home = root.CFrame
		for _, t in ipairs(found) do
			local h = t:FindFirstChild("Handle")
			if h and t.Parent == workspace then
				if touch then
					pcall(touch, root, h, 0)
					pcall(touch, root, h, 1)
				else
					root.CFrame = h.CFrame
					task.wait(0.15)
				end
			end
		end
		if not touch then root.CFrame = home end
		ctx.notify("Grab tools", "Tried " .. #found .. " tool" .. (#found == 1 and "" or "s"), 2)
	end)
end)
reg("equiptools", "Hold every tool in your backpack at once", function()
	local bp, char = LP:FindFirstChildOfClass("Backpack"), LP.Character
	if not (bp and char) then return end
	local n = 0
	for _, t in ipairs(bp:GetChildren()) do
		if t:IsA("Tool") then t.Parent = char; n += 1 end
	end
	ctx.notify("Equip tools", "Holding " .. n .. " tool" .. (n == 1 and "" or "s"), 2)
end)
reg("droptools", "Drop every tool you're holding or carrying", function()
	local bp, char = LP:FindFirstChildOfClass("Backpack"), LP.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if bp then
		for _, t in ipairs(bp:GetChildren()) do
			if t:IsA("Tool") and t.CanBeDropped then t.Parent = char end
		end
	end
	task.wait()
	local n = 0
	for _, t in ipairs(char:GetChildren()) do
		if t:IsA("Tool") and t.CanBeDropped then t.Parent = workspace; n += 1 end
	end
	if hum then pcall(function() hum:UnequipTools() end) end
	ctx.notify("Drop tools", "Dropped " .. n .. " tool" .. (n == 1 and "" or "s"), 2)
end)

-- Autoclick: clicks for you over and over, or uses the tool you're holding.
G.autoclickCps = tonumber(G.autoclickCps) or 10
toggleCmd("autoclick", "Auto click", "Click over and over (!autoclick 15 = 15 per second)", function(args)
	local n = tonumber(args)
	if n then G.autoclickCps = math.clamp(n, 1, 50); save() end
	local running = true
	task.spawn(function()
		while running do
			if type(mouse1click) == "function" then
				pcall(mouse1click)
			else
				local t = LP.Character and LP.Character:FindFirstChildOfClass("Tool")
				if t then pcall(function() t:Activate() end) end
			end
			task.wait(1 / G.autoclickCps)
		end
	end)
	return function() running = false end
end, { args = "per second" })

-- Hide chat: the chat window and the box you type in.
toggleCmd("hidechat", "Hide chat", "Hide the chat window and chat bar", function()
	local TCS = game:GetService("TextChatService")
	local win = TCS:FindFirstChildOfClass("ChatWindowConfiguration")
	local bar = TCS:FindFirstChildOfClass("ChatInputBarConfiguration")
	local was = { win and win.Enabled, bar and bar.Enabled }
	pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, false) end)
	if win then win.Enabled = false end
	if bar then bar.Enabled = false end
	return function()
		pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, true) end)
		if win then win.Enabled = was[1] ~= false end
		if bar then bar.Enabled = was[2] ~= false end
	end
end)

-- Hide the game's UI: every ScreenGui the game made, but not ours.
local function ours(g)
	local sg = ctx.ui and ctx.ui.screenGui
	return g == sg or string.sub(g.Name, 1, 6) == "Chillz" or string.sub(g.Name, 1, 6) == "CHILLZ"
end
toggleCmd("hideguis", "Hide game UI", "Hide the game's buttons and menus (not CHILLZ)", function()
	local pg = LP:FindFirstChildOfClass("PlayerGui")
	if not pg then return nil end
	local hidden = {}
	local function hide(g)
		if g:IsA("ScreenGui") and g.Enabled and not ours(g) then
			hidden[g] = true
			g.Enabled = false
		end
	end
	for _, g in ipairs(pg:GetChildren()) do hide(g) end
	local conn = pg.ChildAdded:Connect(function(g) task.defer(hide, g) end)
	return function()
		conn:Disconnect()
		for g in pairs(hidden) do
			if g.Parent then g.Enabled = true end
		end
	end
end)

-- Block purchase popups: hides Roblox's "buy this" window.
toggleCmd("nopurchases", "Block purchase popups", "Stop popups asking you to buy things", function()
	local pp
	pcall(function() pp = game:GetService("CoreGui"):FindFirstChild("PurchasePromptApp") or game:GetService("CoreGui"):FindFirstChild("PurchasePrompt") end)
	if not pp then
		ctx.notify("Purchases", "Your executor can't reach Roblox's popups", 3)
		return nil
	end
	local was = pp.Enabled
	pp.Enabled = false
	local conn = pp:GetPropertyChangedSignal("Enabled"):Connect(function()
		if pp.Enabled then pp.Enabled = false end
	end)
	return function()
		conn:Disconnect()
		pp.Enabled = was
	end
end)

-- Game volume.
local function gameSettings()
	local ok, s = pcall(function() return UserSettings():GetService("UserGameSettings") end)
	return ok and s or nil
end
reg("volume", "Set the game's volume, 0 to 10", function(args)
	local n = tonumber(args)
	if not n then usage("Volume", "volume <0-10>"); return end
	local s = gameSettings()
	if not (s and pcall(function() s.MasterVolume = math.clamp(n, 0, 10) / 10 end)) then
		ctx.notify("Volume", "Couldn't change the volume here", 3)
		return
	end
	ctx.notify("Volume", tostring(math.clamp(n, 0, 10)), 2)
end, { args = "0-10" })
toggleCmd("mutegame", "Mute game", "Mute all game sounds", function()
	local s = gameSettings()
	local was = s and s.MasterVolume
	if not (s and pcall(function() s.MasterVolume = 0 end)) then
		ctx.notify("Mute", "Couldn't change the volume here", 3)
		return nil
	end
	return function()
		pcall(function() s.MasterVolume = was end)
	end
end)

-- Inspect: Roblox's avatar inspect menu for a player.
reg("inspect", "Open the avatar inspect menu for a player", function(args)
	local plr = needPlayer("Inspect", args)
	if not plr then return end
	local ok = pcall(function() game:GetService("GuiService"):InspectPlayerFromUserId(plr.UserId) end)
	if not ok then ctx.notify("Inspect", "This game has inspect turned off", 3) end
end, { args = "player" })

-- ======================================== Info ========================================
category("Info")

-- Chat log: keeps the last 100 chat messages so you can read ones that scrolled away.
local LOG_MAX = 100
local chatLog = {}
local logWindow, logList
local function addLogLine(entry)
	if not logList then return end
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, -8, 0, 0)
	t.AutomaticSize = Enum.AutomaticSize.Y
	t.TextWrapped = true
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.RichText = false
	t.Font = Enum.Font.Gotham
	t.TextSize = 13
	t.TextColor3 = Color3.fromRGB(230, 230, 235)
	t.Text = string.format("[%s] %s: %s", entry.time, entry.name, entry.text)
	t.LayoutOrder = entry.n
	t.Parent = logList
	local kids = logList:GetChildren()
	if #kids > LOG_MAX + 2 then
		local oldest, lo = nil, math.huge
		for _, k in ipairs(kids) do
			if k:IsA("TextLabel") and k.LayoutOrder < lo then oldest, lo = k, k.LayoutOrder end
		end
		if oldest then oldest:Destroy() end
	end
	task.defer(function()
		if logList then logList.CanvasPosition = Vector2.new(0, 1e6) end
	end)
end
local logN = 0
local function logChat(name, text)
	if type(text) ~= "string" or text == "" then return end
	logN += 1
	local entry = { n = logN, time = os.date("%H:%M"), name = name, text = text }
	chatLog[#chatLog + 1] = entry
	if #chatLog > LOG_MAX then table.remove(chatLog, 1) end
	addLogLine(entry)
end
do
	local TCS = game:GetService("TextChatService")
	local usedTCS = false
	pcall(function()
		if TCS.ChatVersion == Enum.ChatVersion.TextChatService then
			usedTCS = true
			ctx.bind(TCS.MessageReceived, function(msg)
				local src = msg.TextSource
				local plr = src and Players:GetPlayerByUserId(src.UserId)
				logChat(plr and plr.DisplayName or (src and src.Name) or "System", msg.Text)
			end)
		end
	end)
	if not usedTCS then
		local function watch(p)
			ctx.bind(p.Chatted, function(text) logChat(p.DisplayName, text) end)
		end
		for _, p in ipairs(Players:GetPlayers()) do watch(p) end
		ctx.bind(Players.PlayerAdded, watch)
	end
end

toggleCmd("chatlogs", "Chat log", "A window with the last 100 chat messages", function()
	logWindow = newOverlay("ChillzChatLog")
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.Position = UDim2.new(0, 12, 1, -12)
	frame.Size = UDim2.fromOffset(300, 240)
	frame.BackgroundColor3 = ctx.C and ctx.C.bg or Color3.fromRGB(18, 18, 22)
	frame.BackgroundTransparency = 0.1
	frame.Active = true
	frame.Parent = logWindow
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
	local top = Instance.new("TextButton")
	top.Size = UDim2.new(1, 0, 0, 26)
	top.BackgroundTransparency = 1
	top.Font = Enum.Font.GothamBold
	top.TextSize = 13
	top.TextColor3 = Color3.new(1, 1, 1)
	top.Text = "  Chat log   (drag to move)"
	top.TextXAlignment = Enum.TextXAlignment.Left
	top.Parent = frame
	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -4, 0, 2)
	close.Size = UDim2.fromOffset(22, 22)
	close.BackgroundTransparency = 1
	close.Font = Enum.Font.GothamBold
	close.TextSize = 14
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Text = "✕"
	close.Parent = frame
	close.Activated:Connect(function() C.run("chatlogs") end)
	logList = Instance.new("ScrollingFrame")
	logList.Position = UDim2.fromOffset(6, 28)
	logList.Size = UDim2.new(1, -12, 1, -34)
	logList.BackgroundTransparency = 1
	logList.BorderSizePixel = 0
	logList.ScrollBarThickness = 3
	logList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	logList.CanvasSize = UDim2.new()
	logList.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 3)
	layout.Parent = logList
	for _, e in ipairs(chatLog) do addLogLine(e) end

	local dragStart, frameStart
	top.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragStart, frameStart = i.Position, frame.Position
		end
	end)
	local moveConn = UIS.InputChanged:Connect(function(i)
		if dragStart and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - dragStart
			frame.Position = UDim2.new(frameStart.X.Scale, frameStart.X.Offset + d.X, frameStart.Y.Scale, frameStart.Y.Offset + d.Y)
		end
	end)
	local endConn = UIS.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragStart = nil end
	end)
	return function()
		moveConn:Disconnect()
		endConn:Disconnect()
		logList = nil
		if logWindow then logWindow:Destroy(); logWindow = nil end
	end
end)

-- ======================================== Other ========================================
category("Other")

-- Key binds: press a key to run a command (PC).
G.binds = type(G.binds) == "table" and G.binds or {}
local function keyFromName(name)
	name = string.lower(name or "")
	for _, k in ipairs(Enum.KeyCode:GetEnumItems()) do
		if string.lower(k.Name) == name then return k.Name end
	end
	return nil
end
ctx.bind(UIS.InputBegan, function(input, processed)
	if processed or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	local line = G.binds[input.KeyCode.Name]
	if line and C.runLine then C.runLine(line) end
end)
reg("bind", "Press a key to run a command (!bind F fly)", function(args)
	local key, line = string.match(args or "", "^(%S+)%s+(.+)$")
	local k = keyFromName(key)
	if not (k and line) then usage("Bind", "bind <key> <command>"); return end
	line = string.gsub(line, "^" .. string.gsub(H.prefix(), "%p", "%%%0"), "")
	G.binds[k] = line
	save()
	refresh()
	ctx.notify("Bind", k .. " runs " .. line, 2)
end, { args = "key command" })
reg("unbind", "Remove a key bind (!unbind F, or all)", function(args)
	if args and string.lower(args) == "all" then
		table.clear(G.binds)
	else
		local k = keyFromName(args)
		if not (k and G.binds[k]) then usage("Unbind", "unbind <key or all>"); return end
		G.binds[k] = nil
	end
	save()
	refresh()
	ctx.notify("Bind", "Removed", 2)
end, { args = "key" })

-- Aliases: your own short names for commands.
G.aliases = type(G.aliases) == "table" and G.aliases or {}
local function syncAliases()
	if not C.aliases then return end
	table.clear(C.aliases)
	for k, v in pairs(G.aliases) do C.aliases[k] = v end
end
syncAliases()
reg("alias", "Give a command your own name (!alias f fly)", function(args)
	local name, line = string.match(args or "", "^(%S+)%s+(.+)$")
	if not name then usage("Alias", "alias <name> <command>"); return end
	name = string.lower(name)
	if C.list[name] then ctx.notify("Alias", name .. " is already a command", 3); return end
	G.aliases[name] = line
	syncAliases()
	save()
	refresh()
	ctx.notify("Alias", name .. " runs " .. line, 2)
end, { args = "name command" })
reg("unalias", "Remove one of your aliases", function(args)
	local name = string.lower(args or "")
	if not G.aliases[name] then usage("Alias", "unalias <name>"); return end
	G.aliases[name] = nil
	syncAliases()
	save()
	refresh()
	ctx.notify("Alias", "Removed " .. name, 2)
end, { args = "name" })

-- History.
reg("cmdhistory", "List the commands you ran recently", function()
	local h = C.history or {}
	if #h == 0 then ctx.notify("History", "Nothing yet", 2); return end
	local lines = {}
	for i = 1, math.min(10, #h) do lines[i] = i .. ". " .. h[i] end
	ctx.notify("History", table.concat(lines, "\n"), 8)
end)

-- Run Lua.
reg("exec", "Run a line of Lua (!exec print('hi'))", function(args)
	if not args then usage("Exec", "exec <code>"); return end
	if type(loadstring) ~= "function" then ctx.notify("Exec", "Your executor can't run code", 3); return end
	local fn, err = loadstring(args)
	if not fn then ctx.notify("Exec", tostring(err), 4); return end
	local ok, res = pcall(fn)
	if not ok then ctx.notify("Exec", tostring(res), 4); return end
	if res ~= nil then ctx.notify("Exec", tostring(res), 4) end
end, { args = "code" })

-- FPS cap.
reg("fpscap", "Set the FPS limit (!fpscap 144, or 0 for none)", function(args)
	local n = tonumber(args)
	if not n then usage("FPS cap", "fpscap <number>"); return end
	if type(setfpscap) ~= "function" then ctx.notify("FPS cap", "Your executor can't change it", 3); return end
	pcall(setfpscap, n <= 0 and 999 or n)
	ctx.notify("FPS cap", n <= 0 and "Unlocked" or tostring(n), 2)
end, { args = "fps" })
reg("unlockfps", "Remove the 60 FPS limit", function() C.run("fpscap", "0") end)

-- Quick utilities.
reg("calc", "Quick math (!calc 12*4+2)", function(args)
	if not args or not string.match(args, "^[%d%s%.%+%-%*/%%%^%(%)]+$") then
		usage("Calc", "calc <numbers and + - * / % ^ ( )>")
		return
	end
	local fn = type(loadstring) == "function" and loadstring("return " .. args)
	local ok, res = false, nil
	if fn then ok, res = pcall(fn) end
	ctx.notify("Calc", ok and (args .. " = " .. tostring(res)) or "Couldn't work that out", 5)
end, { args = "math" })
reg("coinflip", "Flip a coin", function()
	ctx.notify("Coin flip", math.random(2) == 1 and "Heads" or "Tails", 3)
end)
reg("dice", "Roll a dice (!dice 20 for a 20-sided one)", function(args)
	local sides = math.clamp(math.floor(tonumber(args) or 6), 2, 1000)
	ctx.notify("Dice", "d" .. sides .. ": " .. math.random(sides), 3)
end, { args = "sides" })

addRows("Other", function()
	local rows = { section("Key binds") }
	local any = false
	for k, line in pairs(G.binds) do
		any = true
		rows[#rows + 1] = removable(k .. " → " .. line, "Tap to remove", function() C.run("unbind", k) end)
	end
	if not any then rows[#rows + 1] = label("Example: " .. H.prefix() .. "bind F fly") end
	rows[#rows + 1] = section("Aliases")
	any = false
	for name, line in pairs(G.aliases) do
		any = true
		rows[#rows + 1] = removable(name .. " → " .. line, "Tap to remove", function() C.run("unalias", name) end)
	end
	if not any then rows[#rows + 1] = label("Example: " .. H.prefix() .. "alias f fly") end
	local h = C.history or {}
	if #h > 0 then
		rows[#rows + 1] = section("Recent commands")
		for i = 1, math.min(8, #h) do
			local line = h[i]
			rows[#rows + 1] = button(line, "Run again", function() if C.runLine then C.runLine(line) end end)
		end
	end
	return rows
end)

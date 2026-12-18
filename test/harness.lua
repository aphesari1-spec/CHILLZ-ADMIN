-- Test place harness (LocalScript). Loads CHILLZ ADMIN from the bundled modules (no HTTP),
-- adds test bots, and a "Lab" bar for previewing phone sizes. Not used outside the test place.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local LP = Players.LocalPlayer

local TAG = "[CHILLZ-TEST]"
local function log(...)
	print(TAG, ...)
end

----------------------------------------------------------------------
-- Test bots (stand in for other players)
----------------------------------------------------------------------
local function makeBot(name, display, pos)
	local m = Instance.new("Model")
	m.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Anchored = true
	root.Position = pos
	root.Color = Color3.fromRGB(120, 170, 255)
	root.Parent = m
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(1.6, 1.6, 1.6)
	head.Anchored = true
	head.Position = pos + Vector3.new(0, 2, 0)
	head.Color = Color3.fromRGB(255, 220, 180)
	head.Parent = m
	local hum = Instance.new("Humanoid")
	hum.Parent = m
	m.PrimaryPart = root
	m.Parent = workspace
	return { Name = name, DisplayName = display, Character = m }
end

shared.CHILLZ_BOTS = {
	makeBot("TestBot1", "Alpha Bot", Vector3.new(30, 4, 0)),
	makeBot("TestBot2", "Bravo Bot", Vector3.new(-30, 4, 20)),
	makeBot("TestBot3", "Charlie Bot", Vector3.new(0, 4, -40)),
}

-- Mock public servers for the Server Browser page (no network needed)
do
	local rng = Random.new(7)
	local servers = {}
	for i = 1, 14 do
		table.insert(servers, {
			id = string.format("%08x-mock-%d", rng:NextInteger(0, 0x7fffffff), i),
			playing = rng:NextInteger(1, 60),
			maxPlayers = 70,
			ping = rng:NextInteger(18, 190),
		})
	end
	shared.CHILLZ_SERVERS = servers
end

----------------------------------------------------------------------
-- Load CHILLZ ADMIN from bundled ModuleScripts
----------------------------------------------------------------------
local bundle = RS:WaitForChild("CHILLZ")
shared.CHILLZ_LOCAL = {}
for _, m in ipairs(bundle:WaitForChild("modules"):GetChildren()) do
	shared.CHILLZ_LOCAL["modules/" .. m.Name .. ".lua"] = require(m)
end

local presets = {
	{ "Full screen", nil },
	{ "Phone small 360x640", Vector2.new(360, 640) },
	{ "iPhone SE 375x667", Vector2.new(375, 667) },
	{ "iPhone 14 390x844", Vector2.new(390, 844) },
	{ "iPhone SE landscape 667x375", Vector2.new(667, 375) },
	{ "iPhone 14 landscape 844x390", Vector2.new(844, 390) },
	{ "iPad 768x1024", Vector2.new(768, 1024) },
}

-- Default preview: a phone, so the first thing you see is the mobile layout
shared.CHILLZ_PREVIEW = presets[3][2]

require(bundle:WaitForChild("main"))()
local ctx = shared.CHILLZ_CTX
local UI = ctx.ui

----------------------------------------------------------------------
-- Lab bar
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "ChillzTestLab"
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.Parent = LP:WaitForChild("PlayerGui")

local bar = Instance.new("Frame")
bar.AnchorPoint = Vector2.new(0, 1)
bar.Position = UDim2.new(0, 8, 1, -8)
bar.Size = UDim2.fromOffset(250, 0)
bar.AutomaticSize = Enum.AutomaticSize.Y
bar.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
bar.BorderSizePixel = 0
bar.Parent = gui
Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 12)
local pad = Instance.new("UIPadding", bar)
pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
local lay = Instance.new("UIListLayout", bar)
lay.Padding = UDim.new(0, 4)
lay.SortOrder = Enum.SortOrder.LayoutOrder

local function mk(class, props, order)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.LayoutOrder = order
	o.Parent = bar
	return o
end

local header = mk("TextButton", {
	Size = UDim2.new(1, 0, 0, 26),
	BackgroundTransparency = 1,
	Text = "🧪 Test Lab  (tap to collapse)",
	TextColor3 = Color3.new(1, 1, 1),
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
}, 0)

local body = mk("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, 1)
local bl = Instance.new("UIListLayout", body)
bl.Padding = UDim.new(0, 4)

local info = Instance.new("TextLabel")
info.Size = UDim2.new(1, 0, 0, 18)
info.BackgroundTransparency = 1
info.TextColor3 = Color3.fromRGB(170, 170, 185)
info.Font = Enum.Font.Gotham
info.TextSize = 12
info.TextXAlignment = Enum.TextXAlignment.Left
info.Text = ""
info.LayoutOrder = 100
info.Parent = body

local function setPreview(size, label)
	UI.setPreviewSize(size)
	info.Text = size and (label or (size.X .. "x" .. size.Y)) or "Full screen"
end

for i, p in ipairs(presets) do
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 28)
	b.BackgroundColor3 = Color3.fromRGB(44, 44, 56)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 12
	b.Text = p[1]
	b.LayoutOrder = i
	b.Parent = body
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	b.Activated:Connect(function()
		setPreview(p[2], p[1])
	end)
end

local custom = Instance.new("Frame")
custom.Size = UDim2.new(1, 0, 0, 30)
custom.BackgroundTransparency = 1
custom.LayoutOrder = 50
custom.Parent = body
local function box(x, w, placeholder)
	local t = Instance.new("TextBox")
	t.Position = UDim2.fromOffset(x, 0)
	t.Size = UDim2.fromOffset(w, 30)
	t.BackgroundColor3 = Color3.fromRGB(44, 44, 56)
	t.TextColor3 = Color3.new(1, 1, 1)
	t.PlaceholderText = placeholder
	t.Text = ""
	t.Font = Enum.Font.Gotham
	t.TextSize = 12
	t.ClearTextOnFocus = false
	t.Parent = custom
	Instance.new("UICorner", t).CornerRadius = UDim.new(0, 8)
	return t
end
local wBox, hBox = box(0, 70, "width"), box(76, 70, "height")
local apply = Instance.new("TextButton")
apply.Position = UDim2.fromOffset(152, 0)
apply.Size = UDim2.fromOffset(82, 30)
apply.BackgroundColor3 = Color3.fromRGB(90, 145, 255)
apply.TextColor3 = Color3.new(1, 1, 1)
apply.Font = Enum.Font.GothamBold
apply.TextSize = 12
apply.Text = "Custom size"
apply.Parent = custom
Instance.new("UICorner", apply).CornerRadius = UDim.new(0, 8)
apply.Activated:Connect(function()
	local w, h = tonumber(wBox.Text), tonumber(hBox.Text)
	if w and h then
		setPreview(Vector2.new(math.clamp(w, 200, 3000), math.clamp(h, 200, 3000)))
	end
end)

local collapsed = false
header.Activated:Connect(function()
	collapsed = not collapsed
	body.Visible = not collapsed
end)

setPreview(shared.CHILLZ_PREVIEW, presets[3][1])

----------------------------------------------------------------------
-- Automated checks (print PASS/FAIL to the Studio output)
----------------------------------------------------------------------
local passed, failed = 0, 0
local function check(name, cond, detail)
	if cond then
		passed += 1
		log("PASS", name)
	else
		failed += 1
		log("FAIL", name, detail or "")
	end
end

local function findButtonByText(root, txt)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("TextButton") and d.Text == txt then
			return d
		end
	end
end

local function inside(inner, outer, tol)
	tol = tol or 1
	local ip, isz, op, osz = inner.AbsolutePosition, inner.AbsoluteSize, outer.AbsolutePosition, outer.AbsoluteSize
	return ip.X >= op.X - tol and ip.Y >= op.Y - tol and ip.X + isz.X <= op.X + osz.X + tol and ip.Y + isz.Y <= op.Y + osz.Y + tol
end

local function runChecks()
	task.wait(1.5)
	local stage = UI.screenGui.Stage
	local panel = UI.panel
	local nav = stage.Root.NavBar

	-- Sizing on every device preset, every page
	local pageIds = { "home", "player", "players", "world", "server", "voice", "reanim", "settings" }
	for _, p in ipairs(presets) do
		setPreview(p[2], p[1])
		task.wait(0.3)
		for _, id in ipairs(pageIds) do
			UI.select(id)
			task.wait(0.5)
			local label = p[1] .. " / " .. id
			check(label .. ": navbar on screen", inside(nav, stage), tostring(nav.AbsolutePosition) .. " " .. tostring(nav.AbsoluteSize))
			check(label .. ": panel on screen", inside(panel, stage), tostring(panel.AbsolutePosition) .. " " .. tostring(panel.AbsoluteSize))
			check(label .. ": panel clear of navbar", panel.AbsolutePosition.X + panel.AbsoluteSize.X <= nav.AbsolutePosition.X + 1)
			local list
			for _, d in ipairs(panel:GetChildren()) do
				if d:IsA("ScrollingFrame") then
					list = d
				end
			end
			local overflow = false
			for _, row in ipairs(list:GetChildren()) do
				if row:IsA("Frame") and row.AbsoluteSize.X > list.AbsoluteSize.X + 1 then
					overflow = true
				end
			end
			check(label .. ": rows fit width", not overflow)
			UI.close()
			task.wait(0.35)
		end
	end
	-- Customization: UI scale / panel size sliders must still fit on small screens
	for _, p in ipairs({ presets[2], presets[5] }) do
		setPreview(p[2], p[1])
		for _, combo in ipairs({ { 0.7, 1, 1 }, { 1.3, 0.6, 0.7 }, { 1.6, 1, 1 } }) do
			ctx.cfg.uiScale, ctx.cfg.panelW, ctx.cfg.panelH = combo[1], combo[2], combo[3]
			UI.layout()
			UI.select("settings")
			task.wait(0.6)
			local label = string.format("%s @ scale %.1f w%.1f h%.1f", p[1], combo[1], combo[2], combo[3])
			check(label .. ": navbar on screen", inside(nav, stage), tostring(nav.AbsoluteSize))
			check(label .. ": panel on screen", inside(panel, stage), tostring(panel.AbsolutePosition) .. " " .. tostring(panel.AbsoluteSize))
			UI.close()
			task.wait(0.35)
		end
	end
	ctx.cfg.uiScale, ctx.cfg.panelW, ctx.cfg.panelH = nil, nil, nil
	UI.layout()
	setPreview(presets[3][2], presets[3][1])

	-- Click TP gives a tool
	ctx.features.setClickTp(true)
	task.wait(0.3)
	local backpack = LP:WaitForChild("Backpack")
	check("Click TP tool is in the backpack", backpack:FindFirstChild("Click TP") ~= nil)
	ctx.features.setClickTp(false)
	task.wait(0.2)
	check("Click TP tool removed when turned off", backpack:FindFirstChild("Click TP") == nil)

	-- View flips to Stop
	UI.select("players")
	task.wait(0.6)
	local viewBtn = findButtonByText(UI.panel, "View")
	check("Players page shows View buttons", viewBtn ~= nil)
	if viewBtn then
		UI.tap(viewBtn)
		task.wait(0.4)
		check("View becomes Stop after viewing", findButtonByText(UI.panel, "Stop") ~= nil)
		check("Camera is on a bot", workspace.CurrentCamera.CameraSubject ~= LP.Character.Humanoid)
		local stopBtn = findButtonByText(UI.panel, "Stop")
		if stopBtn then
			UI.tap(stopBtn)
			task.wait(0.4)
			check("Stop returns to View", findButtonByText(UI.panel, "Stop") == nil)
			check("Camera returns to own character", workspace.CurrentCamera.CameraSubject == LP.Character.Humanoid)
		end
	end
	UI.close()

	-- Server browser: cards, Join buttons, sorting, footer
	UI.select("server")
	task.wait(1)
	local function countText(txt)
		local n = 0
		for _, d in ipairs(UI.panel:GetDescendants()) do
			if d:IsA("TextButton") and d.Text == txt then
				n += 1
			end
		end
		return n
	end
	check("Server page lists servers with Join buttons", countText("Join") >= 5, tostring(countText("Join")))
	local mostBtn = findButtonByText(UI.panel, "Most")
	check("Server page has Ping/Most/Fewest tabs", mostBtn ~= nil and findButtonByText(UI.panel, "Ping") ~= nil and findButtonByText(UI.panel, "Fewest") ~= nil)
	local function firstPlayers()
		local best, bestY
		for _, d in ipairs(UI.panel:GetDescendants()) do
			if d:IsA("TextLabel") and string.find(d.Text, "players") then
				if not bestY or d.AbsolutePosition.Y < bestY then
					best, bestY = d.Text, d.AbsolutePosition.Y
				end
			end
		end
		return tonumber(string.match(best or "", "^(%d+)"))
	end
	if mostBtn then
		UI.tap(mostBtn)
		task.wait(1)
		local top = firstPlayers()
		local maxPlayers = 0
		for _, sv in ipairs(shared.CHILLZ_SERVERS) do
			maxPlayers = math.max(maxPlayers, sv.playing)
		end
		check("Most tab puts the fullest server first", top == maxPlayers, tostring(top) .. " vs " .. tostring(maxPlayers))
	end
	local hasFooter = false
	for _, d in ipairs(UI.panel:GetDescendants()) do
		if d:IsA("TextButton") and string.find(d.Text, "tap to refresh") then
			hasFooter = true
		end
	end
	check("Server page has refresh footer", hasFooter)
	UI.close()

	-- Search finds options across pages
	UI.select("home")
	task.wait(0.5)
	local searchBox
	for _, d in ipairs(UI.panel:GetDescendants()) do
		if d:IsA("TextBox") then
			searchBox = d
		end
	end
	searchBox.Text = "gravity"
	task.wait(0.6)
	local found = false
	for _, d in ipairs(UI.panel:GetDescendants()) do
		if d:IsA("TextLabel") and d.Text == "Gravity" then
			found = true
		end
	end
	check("Search 'gravity' finds the World option", found)
	searchBox.Text = ""
	UI.close()

	log(string.format("DONE passed=%d failed=%d", passed, failed))
end

if workspace:GetAttribute("AutoTest") then
	task.spawn(function()
		local ok, err = pcall(runChecks)
		if not ok then
			log("ERROR", err)
		end
	end)
end

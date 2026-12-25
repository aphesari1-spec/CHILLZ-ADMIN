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
local function weld(name, p0, p1)
	local j = Instance.new("Motor6D")
	j.Name = name
	j.Part0 = p0
	j.Part1 = p1
	j.Parent = p0
	return j
end

-- rootAlias: optional extra part name ("HiddenRootPart" or "PhysicsRepRootPart") that the mimic
-- reads as the target's physics root. nil builds a bot without one, to test the warning.
local function makeBot(name, display, pos, rootAlias)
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
	-- A minimal Motor6D rig (root -> LowerTorso -> Head) so the mimic can read the bot as a body.
	local torso = Instance.new("Part")
	torso.Name = "LowerTorso"
	torso.Size = Vector3.new(2, 1, 1)
	torso.Anchored = true
	torso.Position = pos
	torso.Color = Color3.fromRGB(120, 170, 255)
	torso.Parent = m
	weld("Root", root, torso)
	weld("Neck", torso, head)
	if rootAlias then
		local alias = Instance.new("Part")
		alias.Name = rootAlias
		alias.Size = Vector3.new(1, 1, 1)
		alias.Anchored = true
		alias.CanCollide = false
		alias.Transparency = 1
		alias.Position = pos + Vector3.new(0, 0.5, 0)
		alias.Parent = m
	end
	local hum = Instance.new("Humanoid")
	hum.Parent = m
	m.PrimaryPart = root
	m.Parent = workspace
	return { Name = name, DisplayName = display, Character = m }
end

shared.CHILLZ_BOTS = {
	makeBot("TestBot1", "Alpha Bot", Vector3.new(30, 4, 0), "HiddenRootPart"),
	makeBot("TestBot2", "Bravo Bot", Vector3.new(-30, 4, 20), "PhysicsRepRootPart"),
	makeBot("TestBot3", "Charlie Bot", Vector3.new(0, 4, -40), nil), -- no root part: mimic should warn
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

	-- Favorites: star an option, see it on the Favorites page, unstar it, see it gone again
	local function findStarButton(pageId, rowName)
		UI.select(pageId)
		task.wait(0.6)
		for _, d in ipairs(UI.panel:GetDescendants()) do
			if d:IsA("TextLabel") and d.Text == rowName then
				local row = d.Parent
				for _, sib in ipairs(row:GetChildren()) do
					if sib:IsA("TextButton") and sib.AbsoluteSize.X < 24 then
						return sib
					end
				end
			end
		end
		return nil
	end
	local star = findStarButton("world", "Gravity")
	check("Gravity row renders a favorite star", star ~= nil)

	-- Drive the actual toggle through UI.toggleFavorite (what the star button itself calls),
	-- since an RBXScriptSignal can't be fired by hand to simulate a real tap.
	local nowOn = UI.toggleFavorite("world:Gravity")
	check("Starring sets a favorites entry", nowOn == true and ctx.cfg.favorites["world:Gravity"] == true)
	UI.close()
	UI.select("favorites")
	task.wait(0.6)
	local onFavPage = false
	for _, d in ipairs(UI.panel:GetDescendants()) do
		if d:IsA("TextLabel") and d.Text == "Gravity" then
			onFavPage = true
		end
	end
	check("Favorites page lists the starred option", onFavPage)

	local nowOff = UI.toggleFavorite("world:Gravity")
	check("Unstarring clears the favorites entry", nowOff == false and ctx.cfg.favorites["world:Gravity"] == nil)
	UI.select("favorites")
	task.wait(0.6)
	local empty = false
	for _, d in ipairs(UI.panel:GetDescendants()) do
		if d:IsA("TextLabel") and string.find(d.Text, "No favorites yet") then
			empty = true
		end
	end
	check("Favorites page shows the empty state again", empty)
	UI.close()

	-- Fly up/down controls appear only while Fly is on, and drive flyVertical
	UI.select("home")
	task.wait(0.5)
	local flyControls = UI.screenGui.Stage.Root:FindFirstChild("FlyControls")
	check("FlyControls exist", flyControls ~= nil)
	check("FlyControls hidden while Fly is off", flyControls and flyControls.Visible == false)
	ctx.features.setFly(true)
	check("setFly(true) turns the toggle on and saves it", ctx.S.fly == true and ctx.cfg.fly == true)
	task.wait(0.2)
	check("FlyControls show once Fly is toggled on", flyControls.Visible == true)
	local upBtn, downBtn
	for _, c in ipairs(flyControls:GetChildren()) do
		if c:IsA("TextButton") then
			if not upBtn then
				upBtn = c
			else
				downBtn = c
			end
		end
	end
	check("Fly has an up and a down button", upBtn ~= nil and downBtn ~= nil)
	-- The buttons wire straight to ctx.features.setFlyVertical on press/release (see modules/ui.lua);
	-- RBXScriptSignal can't be fired by hand, so this exercises the same function they call.
	ctx.features.setFlyVertical(1)
	check("Holding up sets flyVertical to 1", ctx.F.flyVertical == 1)
	ctx.features.setFlyVertical(0)
	check("Releasing up resets flyVertical to 0", ctx.F.flyVertical == 0)
	ctx.features.setFlyVertical(-1)
	check("Holding down sets flyVertical to -1", ctx.F.flyVertical == -1)
	ctx.features.setFlyVertical(0)
	check("Releasing down resets flyVertical to 0", ctx.F.flyVertical == 0)
	ctx.features.setFly(false)
	check("setFly(false) turns the toggle off and saves it", ctx.S.fly == false and ctx.cfg.fly == false)
	task.wait(0.2)
	check("FlyControls hide once Fly is toggled off", flyControls.Visible == false)

	-- Noclip / infinite jump / click-tp toggles also persist into cfg
	ctx.features.setNoclip(true)
	check("setNoclip(true) saves cfg.noclip", ctx.S.noclip == true and ctx.cfg.noclip == true)
	ctx.features.setNoclip(false)
	check("setNoclip(false) saves cfg.noclip", ctx.S.noclip == false and ctx.cfg.noclip == false)
	ctx.features.setInfJump(true)
	check("setInfJump(true) saves cfg.infjump", ctx.S.infjump == true and ctx.cfg.infjump == true)
	ctx.features.setInfJump(false)
	check("setInfJump(false) saves cfg.infjump", ctx.S.infjump == false and ctx.cfg.infjump == false)
	ctx.features.setClickTp(true)
	check("setClickTp(true) saves cfg.clicktp", ctx.S.clicktp == true and ctx.cfg.clicktp == true)
	ctx.features.setClickTp(false)
	check("setClickTp(false) saves cfg.clicktp", ctx.S.clicktp == false and ctx.cfg.clicktp == false)

	-- Remembering the last page: selecting a page updates cfg.lastPage
	UI.select("player")
	task.wait(0.3)
	check("Selecting a page remembers it as cfg.lastPage", ctx.cfg.lastPage == "player")
	UI.close()

	-- Navbar is narrower, and its rows shrink (plain size math, no UIScale) so every
	-- tab stays visible and the navbar never needs to scroll, no matter how short the screen is.
	local nav = UI.screenGui.Stage.Root.NavBar
	check("Navbar is the new, thinner width", nav.Size.X.Offset == 32)
	for _, preset in ipairs({
		{ name = "iPhone SE landscape", size = Vector2.new(667, 375) },
		{ name = "Phone small landscape", size = Vector2.new(640, 360) },
		{ name = "an extremely short screen", size = Vector2.new(844, 240) },
	}) do
		UI.setPreviewSize(preset.size)
		task.wait(0.3)
		local navH = nav.AbsoluteSize.Y
		local scrollFrame = nav:FindFirstChildWhichIsA("ScrollingFrame")
		local canvasH = scrollFrame and scrollFrame.CanvasSize.Y.Offset
		check(
			"Navbar needs no scroll on " .. preset.name,
			type(canvasH) == "number" and canvasH <= navH + 1,
			string.format("canvas=%s nav=%s", tostring(canvasH), tostring(navH))
		)

		-- Every nav button (brand, pages, chevron) must be fully within the visible navbar,
		-- not clipped off by it (nav.ClipsDescendants is on, so a clipped row is invisible).
		local navTop = nav.AbsolutePosition.Y
		local allVisible = true
		local worstOffender = ""
		for _, child in ipairs(scrollFrame:GetChildren()) do
			if child:IsA("TextButton") then
				local top = child.AbsolutePosition.Y - navTop
				local bottom = top + child.AbsoluteSize.Y
				if bottom > navH + 1 or top < -1 then
					allVisible = false
					worstOffender = child.Name ~= "" and child.Name or tostring(child)
				end
			end
		end
		check(
			"Every nav row stays inside the visible navbar on " .. preset.name,
			allVisible,
			"offender=" .. worstOffender
		)

		-- The fly up/down buttons must never overlap the navbar, even while Fly is on
		ctx.features.setFly(true)
		task.wait(0.2)
		local navPos, navSize = nav.AbsolutePosition, nav.AbsoluteSize
		local flyPos, flySize = flyControls.AbsolutePosition, flyControls.AbsoluteSize
		local overlaps = navPos.X < flyPos.X + flySize.X
			and navPos.X + navSize.X > flyPos.X
			and navPos.Y < flyPos.Y + flySize.Y
			and navPos.Y + navSize.Y > flyPos.Y
		check(
			"FlyControls don't overlap the navbar on " .. preset.name,
			not overlaps,
			string.format("nav=%s..%s fly=%s..%s", tostring(navPos), tostring(navPos + navSize), tostring(flyPos), tostring(flyPos + flySize))
		)
		ctx.features.setFly(false)
	end
	UI.setPreviewSize(nil)
	task.wait(0.3)

	-- Reanimate: actually drive the new API against the real local character, the way the
	-- Reanimate page's toggles/buttons do, instead of only checking that the page lays out.
	do
		local R = ctx.reanim
		check("ctx.reanim exists", R ~= nil)
		if R then
			local ok1, err1 = pcall(function()
				return R.reanimate(true)
			end)
			log("reanimate(true) ->", ok1, err1)
			check("reanimate(true) does not throw", ok1, tostring(err1))
			task.wait(0.5)
			local ok2, isR = pcall(function()
				return R.is_reanimated()
			end)
			log("is_reanimated() ->", ok2, isR)
			check("is_reanimated() true after reanimate(true)", ok2 and isR == true, tostring(isR))

			local ok3, err3 = pcall(function()
				return R.set_noclip(true)
			end)
			check("set_noclip(true) does not throw", ok3, tostring(err3))

			local ok4, err4 = pcall(function()
				return R.trick_head(true, "camera", false)
			end)
			log("trick_head(true) ->", ok4, err4)
			check("trick_head(true) does not throw", ok4, tostring(err4))

			local ok5, err5 = pcall(function()
				return R.set_arm_poles(true, 40)
			end)
			log("set_arm_poles(true) ->", ok5, err5)
			check("set_arm_poles(true) does not throw", ok5, tostring(err5))

			local ok6, err6 = pcall(function()
				R.trick_head(false, "camera", false)
				R.set_arm_poles(false, 40)
				R.set_noclip(false)
				return R.reanimate(false)
			end)
			log("cleanup/reanimate(false) ->", ok6, err6)
			check("reanimate(false) does not throw", ok6, tostring(err6))
		end
	end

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

-- ESP / Chams settings panel, opened from the Commands tab.
-- Dark rounded panel: two tinted feature cards (ESP teal, Chams purple) with switches and a live
-- On/Off line, a settings card (Hitboxes / Team colors / Tracers) and an expandable Hide-teams list.
-- Mobile: compact sizes + a UIScale that targets a small fraction of the viewport (so it never
-- dominates a phone screen). Draggable by the header. Minimizing slides it off and leaves a tab in
-- the shared side-tab stack (ctx.miniTabs); tapping the tab restores it. All toggles go through
-- ctx.features; this file only draws UI.
local ctx = ...
assert(type(ctx) == "table", "modules/esp_panel.lua expected context table")

local TweenService = ctx.services.TweenService or game:GetService("TweenService")
local UIS = ctx.services.UserInputService or game:GetService("UserInputService")

-- Palette
local PANEL_TOP = Color3.fromRGB(14, 15, 20)
local PANEL_BOT = Color3.fromRGB(10, 10, 14)
local EDGE = Color3.fromRGB(40, 44, 52)
local CARD_BG = Color3.fromRGB(20, 21, 26)
local WHITE = Color3.fromRGB(230, 232, 240)
local GRAY = Color3.fromRGB(120, 124, 135)
local DIVIDER = Color3.fromRGB(34, 36, 42)
local SW_OFF = Color3.fromRGB(38, 40, 48)
local ESP_T1 = Color3.fromRGB(16, 22, 30)
local ESP_T2 = Color3.fromRGB(12, 16, 22)
local ESP_ACC = Color3.fromRGB(50, 190, 255)
local CH_T1 = Color3.fromRGB(22, 16, 32)
local CH_T2 = Color3.fromRGB(16, 12, 24)
local CH_ACC = Color3.fromRGB(175, 110, 255)
local GREEN = Color3.fromRGB(90, 220, 160)

local PANEL_W = 300
local F_BOLD = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
local F_SEMI = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.SemiBold)
local F_MED = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Medium)

local screen, panel, scale
local minimized = false
local tabHandle
local shownPos = UDim2.fromScale(0.5, 0.5)
-- card handles kept so open() can re-sync the switches with real feature state
local espCard, chCard, hitCard, teamCard, tracCard

local function corner(o, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = o
	return c
end

local function pill(o)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = o
	return c
end

local function gradient(o, a, b, rot)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(a, b)
	g.Rotation = rot or 90
	g.Parent = o
	return g
end

local GUI_TAG = "CZ_ESP_" .. string.sub(game:GetService("HttpService"):GenerateGUID(false), 1, 8)
local function getScreen()
	if screen and screen.Parent then
		return screen
	end
	local root = (gethui and gethui()) or game:GetService("CoreGui")
	for _, ch in ipairs(root:GetChildren()) do
		if ch:IsA("ScreenGui") and string.sub(ch.Name, 1, 7) == "CZ_ESP_" then
			ch:Destroy()
		end
	end
	screen = Instance.new("ScreenGui")
	screen.Name = GUI_TAG
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.DisplayOrder = 110
	screen.Parent = root
	return screen
end

local function makeSwitch(parent, accentOn, onToggle)
	local track = Instance.new("TextButton")
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, 0, 0.5, 0)
	track.Size = UDim2.fromOffset(36, 20)
	track.BackgroundColor3 = SW_OFF
	track.AutoButtonColor = false
	track.Text = ""
	track.BorderSizePixel = 0
	track.Parent = parent
	pill(track)
	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Position = UDim2.new(0, 3, 0.5, 0)
	knob.Size = UDim2.fromOffset(14, 14)
	knob.BackgroundColor3 = Color3.new(1, 1, 1)
	knob.BorderSizePixel = 0
	knob.Parent = track
	pill(knob)

	local on = false
	local function Set(v, silent)
		on = v and true or false
		TweenService:Create(knob, TweenInfo.new(0.14, Enum.EasingStyle.Quart), {
			Position = on and UDim2.new(1, -17, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
		}):Play()
		TweenService:Create(track, TweenInfo.new(0.14), {
			BackgroundColor3 = on and accentOn or SW_OFF,
		}):Play()
		if onToggle and not silent then
			onToggle(on)
		end
	end
	track.MouseButton1Click:Connect(function()
		Set(not on)
	end)
	return { Set = Set, Get = function() return on end }, track
end

local function makeFeatureCard(parent, order, name, t1, t2, accent, kind, onToggle)
	local cardBtn = Instance.new("TextButton")
	cardBtn.Name = name
	cardBtn.Size = UDim2.new(0.5, -5, 1, 0)
	cardBtn.LayoutOrder = order
	cardBtn.BackgroundColor3 = CARD_BG
	cardBtn.AutoButtonColor = false
	cardBtn.Text = ""
	cardBtn.BorderSizePixel = 0
	cardBtn.Parent = parent
	corner(cardBtn, 12)
	local cStroke = Instance.new("UIStroke")
	cStroke.Color = EDGE
	cStroke.Thickness = 1
	cStroke.Transparency = 0.5
	cStroke.Parent = cardBtn

	-- accent bar on left
	local bar = Instance.new("Frame")
	bar.Size = UDim2.new(0, 3, 1, -16)
	bar.Position = UDim2.new(0, 8, 0, 8)
	bar.BackgroundColor3 = accent
	bar.BorderSizePixel = 0
	bar.Parent = cardBtn
	corner(bar, 2)

	-- status dot
	local statusDot = Instance.new("Frame")
	statusDot.AnchorPoint = Vector2.new(1, 0)
	statusDot.Position = UDim2.new(1, -14, 0, 14)
	statusDot.Size = UDim2.fromOffset(8, 8)
	statusDot.BackgroundColor3 = GRAY
	statusDot.BorderSizePixel = 0
	statusDot.Parent = cardBtn
	pill(statusDot)

	local title = Instance.new("TextLabel")
	title.Position = UDim2.new(0, 20, 0, 14)
	title.Size = UDim2.new(1, -48, 0, 20)
	title.BackgroundTransparency = 1
	title.FontFace = F_BOLD
	title.TextSize = 15
	title.TextColor3 = WHITE
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = name
	title.Parent = cardBtn
	-- Lucide icon before the title
	local cardIcon = kind == "esp" and "scan-eye" or "scan-face"
	local iconBox = Instance.new("Frame")
	iconBox.Position = UDim2.new(0, 20, 0, 16)
	iconBox.Size = UDim2.fromOffset(16, 16)
	iconBox.BackgroundTransparency = 1
	iconBox.Parent = cardBtn
	local ic = ctx.ui and ctx.ui.newIcon and ctx.ui.newIcon(cardIcon, 16, iconBox)
	if ic then
		ic.setColor(accent, false)
		title.Position = UDim2.new(0, 42, 0, 14)
		title.Size = UDim2.new(1, -70, 0, 20)
	else
		iconBox:Destroy()
	end

	local status = Instance.new("TextLabel")
	status.Position = UDim2.new(0, 20, 0, 36)
	status.Size = UDim2.new(1, -28, 0, 14)
	status.BackgroundTransparency = 1
	status.FontFace = F_MED
	status.TextSize = 11
	status.TextColor3 = GRAY
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.Text = "Off"
	status.Parent = cardBtn

	local sw, track = makeSwitch(cardBtn, accent, function(v)
		status.Text = v and "Active" or "Off"
		status.TextColor3 = v and accent or GRAY
		statusDot.BackgroundColor3 = v and accent or GRAY
		bar.BackgroundTransparency = v and 0 or 0.5
		if onToggle then
			onToggle(v)
		end
	end)
	track.AnchorPoint = Vector2.new(1, 1)
	track.Position = UDim2.new(1, -12, 1, -12)

	cardBtn.MouseButton1Click:Connect(function()
		sw.Set(not sw.Get())
	end)

	local handle = {}
	function handle.set(v, silent)
		sw.Set(v, silent)
		status.Text = v and "Active" or "Off"
		status.TextColor3 = v and accent or GRAY
		statusDot.BackgroundColor3 = v and accent or GRAY
		bar.BackgroundTransparency = v and 0 or 0.5
	end
	function handle.sync(v)
		sw.Set(v, true)
		status.Text = v and "Active" or "Off"
		status.TextColor3 = v and accent or GRAY
		statusDot.BackgroundColor3 = v and accent or GRAY
		bar.BackgroundTransparency = v and 0 or 0.5
	end
	function handle.get()
		return sw.Get()
	end
	return handle
end

local function makeSettingRow(parent, order, name, subtitle, onToggle)
	local row = Instance.new("TextButton")
	row.Name = name
	row.Size = UDim2.new(1, 0, 0, subtitle and 44 or 36)
	row.LayoutOrder = order
	row.BackgroundTransparency = 1
	row.AutoButtonColor = false
	row.Text = ""
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Position = UDim2.new(0, 0, 0, subtitle and 5 or 0)
	lbl.Size = UDim2.new(1, -44, 0, 18)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = F_SEMI
	lbl.TextSize = 13
	lbl.TextColor3 = WHITE
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextYAlignment = subtitle and Enum.TextYAlignment.Bottom or Enum.TextYAlignment.Center
	lbl.Text = name
	lbl.Parent = row

	if subtitle then
		local sub = Instance.new("TextLabel")
		sub.Position = UDim2.new(0, 0, 0, 24)
		sub.Size = UDim2.new(1, -44, 0, 13)
		sub.BackgroundTransparency = 1
		sub.FontFace = F_MED
		sub.TextSize = 10
		sub.TextColor3 = GRAY
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.Text = subtitle
		sub.Parent = row
	end

	local sw = makeSwitch(row, GREEN, onToggle)
	row.MouseButton1Click:Connect(function()
		sw.Set(not sw.Get())
	end)
	return { sync = function(v) sw.Set(v, true) end }
end

local function divider(parent, order)
	local d = Instance.new("Frame")
	d.Size = UDim2.new(1, 0, 0, 1)
	d.LayoutOrder = order
	d.BackgroundColor3 = DIVIDER
	d.BorderSizePixel = 0
	d.Parent = parent
	return d
end

-- Scale the panel to a small fraction of the viewport, so it stays compact on phones.
local function fit()
	if not panel or not scale then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local cur = scale.Scale
	if cur <= 0 then
		cur = 1
	end
	local natW = panel.AbsoluteSize.X / cur
	local natH = panel.AbsoluteSize.Y / cur
	if natW < 1 or natH < 1 then
		return
	end
	local vp = cam.ViewportSize
	-- target ~44% of width and ~68% of height, whichever is smaller; never upscale past natural
	local target = math.min(vp.X * 0.44 / natW, vp.Y * 0.68 / natH, 1)
	target = math.clamp(target, 0.2, 1)
	if math.abs(target - scale.Scale) > 0.001 then
		scale.Scale = target
	end
end

-- Drag the panel by a handle. Updates shownPos so restore keeps the moved position.
local function makeDraggable(handle)
	handle.Active = true
	local dragging, startInput, startPos
	handle.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			startInput = inp.Position
			startPos = panel.Position
			inp.Changed:Connect(function()
				if inp.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	UIS.InputChanged:Connect(function(inp)
		if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local d = inp.Position - startInput
			panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
			if not minimized then
				shownPos = panel.Position
			end
		end
	end)
end

local function buildPanel()
	if panel and panel.Parent then
		return
	end
	local scr = getScreen()

	panel = Instance.new("Frame")
	panel.Name = "Main"
	panel.Active = true
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = shownPos
	panel.Size = UDim2.fromOffset(PANEL_W, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = PANEL_TOP
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = scr
	corner(panel, 14)
	local edge = Instance.new("UIStroke")
	edge.Color = EDGE
	edge.Thickness = 1
	edge.Transparency = 0.4
	edge.Parent = panel
	scale = Instance.new("UIScale")
	scale.Parent = panel
	local panelList = Instance.new("UIListLayout")
	panelList.FillDirection = Enum.FillDirection.Vertical
	panelList.SortOrder = Enum.SortOrder.LayoutOrder
	panelList.Parent = panel

	-- Header (drag handle)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 42)
	header.LayoutOrder = 1
	header.BackgroundTransparency = 1
	header.Parent = panel

	local hTitle = Instance.new("TextLabel")
	hTitle.Position = UDim2.fromOffset(16, 0)
	hTitle.Size = UDim2.new(1, -88, 1, 0)
	hTitle.BackgroundTransparency = 1
	hTitle.FontFace = F_BOLD
	hTitle.TextSize = 15
	hTitle.TextColor3 = WHITE
	hTitle.TextXAlignment = Enum.TextXAlignment.Left
	hTitle.Text = "ESP / Chams"
	hTitle.Parent = header

	local minBtn = Instance.new("TextButton")
	minBtn.AnchorPoint = Vector2.new(1, 0.5)
	minBtn.Position = UDim2.new(1, -48, 0.5, 0)
	minBtn.Size = UDim2.fromOffset(24, 24)
	minBtn.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
	minBtn.BorderSizePixel = 0
	minBtn.AutoButtonColor = false
	minBtn.FontFace = F_BOLD
	minBtn.TextSize = 16
	minBtn.TextColor3 = GRAY
	minBtn.Text = "-"
	minBtn.Parent = header
	corner(minBtn, 6)
	local glyph = ctx.ui and ctx.ui.glyph
	if glyph then
		glyph(minBtn, "minus", 14, GRAY)
	end

	local closeBtn = Instance.new("TextButton")
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -16, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(24, 24)
	closeBtn.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = false
	closeBtn.FontFace = F_BOLD
	closeBtn.TextSize = 14
	closeBtn.TextColor3 = GRAY
	closeBtn.Text = "x"
	closeBtn.Parent = header
	corner(closeBtn, 6)
	if glyph then
		glyph(closeBtn, "x", 14, GRAY)
	end

	-- Body
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.LayoutOrder = 2
	body.BackgroundTransparency = 1
	body.Parent = panel
	local bodyPad = Instance.new("UIPadding")
	bodyPad.PaddingLeft = UDim.new(0, 12)
	bodyPad.PaddingRight = UDim.new(0, 12)
	bodyPad.PaddingBottom = UDim.new(0, 12)
	bodyPad.Parent = body
	local bodyList = Instance.new("UIListLayout")
	bodyList.FillDirection = Enum.FillDirection.Vertical
	bodyList.Padding = UDim.new(0, 10)
	bodyList.SortOrder = Enum.SortOrder.LayoutOrder
	bodyList.Parent = body

	-- Feature tiles
	local tiles = Instance.new("Frame")
	tiles.Name = "Tiles"
	tiles.Size = UDim2.new(1, 0, 0, 80)
	tiles.LayoutOrder = 1
	tiles.BackgroundTransparency = 1
	tiles.Parent = body
	local tilesList = Instance.new("UIListLayout")
	tilesList.FillDirection = Enum.FillDirection.Horizontal
	tilesList.Padding = UDim.new(0, 8)
	tilesList.SortOrder = Enum.SortOrder.LayoutOrder
	tilesList.Parent = tiles

	espCard = makeFeatureCard(tiles, 1, "ESP", ESP_T1, ESP_T2, ESP_ACC, "esp", function(on)
		if on and chCard then
			chCard.sync(false)
			ctx.features.setChams(false)
		end
		ctx.features.setEsp(on)
		ctx.notify("ESP", on and "On" or "Off", 2)
	end)
	chCard = makeFeatureCard(tiles, 2, "Chams", CH_T1, CH_T2, CH_ACC, "charms", function(on)
		if on and espCard then
			espCard.sync(false)
			ctx.features.setEsp(false)
		end
		ctx.features.setChams(on)
		ctx.notify("Chams", on and "On" or "Off", 2)
	end)

	-- Settings card
	local settings = Instance.new("Frame")
	settings.Name = "Settings"
	settings.Size = UDim2.new(1, 0, 0, 0)
	settings.AutomaticSize = Enum.AutomaticSize.Y
	settings.LayoutOrder = 2
	settings.BackgroundColor3 = CARD_BG
	settings.BorderSizePixel = 0
	settings.Parent = body
	corner(settings, 10)
	local sStroke = Instance.new("UIStroke")
	sStroke.Color = EDGE
	sStroke.Thickness = 1
	sStroke.Transparency = 0.6
	sStroke.Parent = settings
	local sPad = Instance.new("UIPadding")
	sPad.PaddingLeft = UDim.new(0, 12)
	sPad.PaddingRight = UDim.new(0, 12)
	sPad.PaddingTop = UDim.new(0, 4)
	sPad.PaddingBottom = UDim.new(0, 4)
	sPad.Parent = settings
	local sList = Instance.new("UIListLayout")
	sList.FillDirection = Enum.FillDirection.Vertical
	sList.SortOrder = Enum.SortOrder.LayoutOrder
	sList.Parent = settings

	hitCard = makeSettingRow(settings, 1, "Hitboxes", nil, function(on)
		ctx.features.setHitboxes(on)
		ctx.notify("Hitboxes", on and "On" or "Off", 2)
	end)
	divider(settings, 2)
	teamCard = makeSettingRow(settings, 3, "Team colors", nil, function(on)
		ctx.features.setTeamColors(on)
		ctx.notify("Team colors", on and "On" or "Off", 2)
	end)
	divider(settings, 4)
	tracCard = makeSettingRow(settings, 5, "Tracers", "Lines to every player", function(on)
		ctx.features.setTracers(on)
		ctx.notify("Tracers", on and "On" or "Off", 2)
	end)

	-- Hide teams card
	local hide = Instance.new("Frame")
	hide.Name = "HideTeams"
	hide.Size = UDim2.new(1, 0, 0, 0)
	hide.AutomaticSize = Enum.AutomaticSize.Y
	hide.LayoutOrder = 3
	hide.BackgroundColor3 = CARD_BG
	hide.BorderSizePixel = 0
	hide.Parent = body
	corner(hide, 10)
	local htStroke = Instance.new("UIStroke")
	htStroke.Color = EDGE
	htStroke.Thickness = 1
	htStroke.Transparency = 0.6
	htStroke.Parent = hide
	local hPad = Instance.new("UIPadding")
	hPad.PaddingLeft = UDim.new(0, 12)
	hPad.PaddingRight = UDim.new(0, 12)
	hPad.PaddingTop = UDim.new(0, 4)
	hPad.PaddingBottom = UDim.new(0, 8)
	hPad.Parent = hide
	local hList = Instance.new("UIListLayout")
	hList.FillDirection = Enum.FillDirection.Vertical
	hList.Padding = UDim.new(0, 6)
	hList.SortOrder = Enum.SortOrder.LayoutOrder
	hList.Parent = hide

	local hHeader = Instance.new("TextButton")
	hHeader.Size = UDim2.new(1, 0, 0, 44)
	hHeader.LayoutOrder = 1
	hHeader.BackgroundTransparency = 1
	hHeader.AutoButtonColor = false
	hHeader.Text = ""
	hHeader.Parent = hide

	local hhTitle = Instance.new("TextLabel")
	hhTitle.Position = UDim2.new(0, 0, 0, 8)
	hhTitle.Size = UDim2.new(1, -36, 0, 18)
	hhTitle.BackgroundTransparency = 1
	hhTitle.FontFace = F_SEMI
	hhTitle.TextSize = 14
	hhTitle.TextColor3 = WHITE
	hhTitle.TextXAlignment = Enum.TextXAlignment.Left
	hhTitle.TextYAlignment = Enum.TextYAlignment.Bottom
	hhTitle.Text = "Hide teams"
	hhTitle.Parent = hHeader

	local hhSub = Instance.new("TextLabel")
	hhSub.Position = UDim2.new(0, 0, 0, 26)
	hhSub.Size = UDim2.new(1, -36, 0, 13)
	hhSub.BackgroundTransparency = 1
	hhSub.FontFace = F_MED
	hhSub.TextSize = 11
	hhSub.TextColor3 = GRAY
	hhSub.TextXAlignment = Enum.TextXAlignment.Left
	hhSub.Text = "Pick which teams ESP shows"
	hhSub.Parent = hHeader

	local hhChevron = Instance.new("TextLabel")
	hhChevron.AnchorPoint = Vector2.new(1, 0.5)
	hhChevron.Position = UDim2.new(1, 0, 0.5, 0)
	hhChevron.Size = UDim2.fromOffset(24, 24)
	hhChevron.BackgroundTransparency = 1
	hhChevron.FontFace = F_BOLD
	hhChevron.TextSize = 18
	hhChevron.TextColor3 = GRAY
	hhChevron.Text = "⌄"
	hhChevron.Parent = hHeader
	local hhChevronIcon = glyph and glyph(hhChevron, "chevron-down", 16, GRAY)

	local teamList = Instance.new("Frame")
	teamList.Name = "TeamList"
	teamList.Size = UDim2.new(1, 0, 0, 0)
	teamList.AutomaticSize = Enum.AutomaticSize.Y
	teamList.LayoutOrder = 2
	teamList.BackgroundTransparency = 1
	teamList.Visible = false
	teamList.Parent = hide
	local tlList = Instance.new("UIListLayout")
	tlList.FillDirection = Enum.FillDirection.Vertical
	tlList.Padding = UDim.new(0, 6)
	tlList.SortOrder = Enum.SortOrder.LayoutOrder
	tlList.Parent = teamList
	local tlPad = Instance.new("UIPadding")
	tlPad.PaddingBottom = UDim.new(0, 6)
	tlPad.Parent = teamList

	local function clearList()
		for _, ch in ipairs(teamList:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
	end

	local function populate()
		clearList()
		local teams = ctx.features.listTeams()
		if #teams == 0 then
			local empty = Instance.new("TextLabel")
			empty.Size = UDim2.new(1, 0, 0, 28)
			empty.BackgroundTransparency = 1
			empty.FontFace = F_MED
			empty.TextSize = 13
			empty.TextColor3 = GRAY
			empty.TextXAlignment = Enum.TextXAlignment.Left
			empty.Text = "No teams in this server."
			empty.Parent = teamList
			return
		end
		for i, team in ipairs(teams) do
			local tr = Instance.new("TextButton")
			tr.Size = UDim2.new(1, 0, 0, 32)
			tr.LayoutOrder = i
			tr.BackgroundColor3 = Color3.fromRGB(26, 28, 34)
			tr.AutoButtonColor = false
			tr.Text = ""
			tr.Parent = teamList
			corner(tr, 8)
			local trPad = Instance.new("UIPadding")
			trPad.PaddingLeft = UDim.new(0, 10)
			trPad.PaddingRight = UDim.new(0, 10)
			trPad.Parent = tr

			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0, 0.5)
			dot.Position = UDim2.new(0, 0, 0.5, 0)
			dot.Size = UDim2.fromOffset(8, 8)
			dot.BackgroundColor3 = team.color or Color3.new(1, 1, 1)
			dot.BorderSizePixel = 0
			dot.Parent = tr
			pill(dot)

			local nm = Instance.new("TextLabel")
			nm.Position = UDim2.new(0, 16, 0, 0)
			nm.Size = UDim2.new(1, -56, 1, 0)
			nm.BackgroundTransparency = 1
			nm.FontFace = F_MED
			nm.TextSize = 12
			nm.TextColor3 = WHITE
			nm.TextXAlignment = Enum.TextXAlignment.Left
			nm.TextTruncate = Enum.TextTruncate.AtEnd
			nm.Text = team.name
			nm.Parent = tr

			-- switch ON = ESP shows this team (default); OFF = hidden
			local shown = not ctx.features.isTeamHidden(team.name)
			local sw = makeSwitch(tr, ESP_ACC, function(v)
				ctx.features.setTeamHidden(team.name, not v)
			end)
			sw.Set(shown, true)
			tr.MouseButton1Click:Connect(function()
				sw.Set(not sw.Get())
			end)
		end
	end

	local expanded = false
	hHeader.MouseButton1Click:Connect(function()
		expanded = not expanded
		if hhChevronIcon then
			hhChevronIcon.setName(expanded and "chevron-up" or "chevron-down")
		else
			hhChevron.Rotation = expanded and 180 or 0
		end
		if expanded then
			populate()
			teamList.Visible = true
		else
			teamList.Visible = false
			clearList()
		end
		task.defer(fit)
	end)

	-- Minimize / restore
	local function minimize()
		if minimized then
			return
		end
		minimized = true
		tabHandle.show()
		local t = TweenService:Create(panel, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
			Position = UDim2.fromScale(1.7, 0.5),
		})
		t:Play()
		t.Completed:Connect(function()
			if minimized then
				panel.Visible = false
			end
		end)
	end

	local function restore()
		if not minimized then
			return
		end
		minimized = false
		panel.Visible = true
		panel.Position = UDim2.fromScale(1.7, 0.5)
		TweenService:Create(panel, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Position = shownPos,
		}):Play()
		tabHandle.hide()
		task.defer(fit)
	end

	tabHandle = ctx.miniTabs.create({ label = "ESP / Chams", iconName = "scan-eye", accent = ESP_ACC, onRestore = restore })

	makeDraggable(header)
	minBtn.MouseButton1Click:Connect(minimize)
	closeBtn.MouseButton1Click:Connect(function()
		panel.Visible = false
		if minimized then
			minimized = false
			tabHandle.hide()
		end
	end)

	-- keep the panel fitted to the screen
	panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		local c = workspace.CurrentCamera
		if c then
			c:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
		end
		fit()
	end)
end

local function resync()
	if espCard then espCard.sync(ctx.features.espOn()) end
	if chCard then chCard.sync(ctx.features.chamsOn()) end
	if hitCard then hitCard.sync(ctx.features.hitboxesOn()) end
	if teamCard then teamCard.sync(ctx.features.teamColorsOn()) end
	if tracCard then tracCard.sync(ctx.features.tracersOn()) end
end

local M = {}

function M.open()
	buildPanel()
	resync()
	if minimized then
		minimized = false
		if tabHandle then
			tabHandle.hide()
		end
	end
	-- re-center on open so it can never be stuck off-screen
	shownPos = UDim2.fromScale(0.5, 0.5)
	panel.Position = shownPos
	panel.Visible = true
	task.defer(fit)
	task.delay(0.05, fit)
end

function M.close()
	if panel then
		panel.Visible = false
	end
	if minimized then
		minimized = false
		if tabHandle then
			tabHandle.hide()
		end
	end
end

function M.toggle()
	buildPanel()
	if panel.Visible then
		M.close()
	else
		M.open()
	end
end

function M.isOpen()
	return panel and panel.Visible
end

if ctx.config and ctx.config.onThemeChanged then
	ctx.config.onThemeChanged(function(newC)
		PANEL_TOP = newC.bg
		PANEL_BOT = newC.bg
		CARD_BG = newC.panel
		WHITE = newC.text
		GRAY = newC.subtext
		DIVIDER = newC.border
		SW_OFF = newC.border
		EDGE = newC.accent
		GREEN = newC.accent
		if panel and panel.Parent then
			panel.BackgroundColor3 = PANEL_TOP
		end
	end)
end
if ctx.config and ctx.config.onTransparencyChanged then
	ctx.config.onTransparencyChanged(function(alpha)
		if panel and panel.Parent then
			panel.BackgroundTransparency = alpha
		end
	end)
end

ctx.espPanel = M

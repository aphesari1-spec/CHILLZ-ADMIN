-- ESP / Chams settings panel: a floating, draggable window opened from the Commands tab.
-- Layout: title bar (minimize + close), two feature tiles (ESP teal, Chams purple) with a switch
-- and live state, a grouped card of Hitboxes / Team colors / Tracers, and an expandable Hide teams
-- list. All wiring goes through ctx.features (setEsp / setChams / setHitboxes / setTeamColors /
-- setTracers and the hide-teams API); this file only draws the UI.
local ctx = ...
assert(type(ctx) == "table", "modules/esp_panel.lua expected context table")

local TweenService = ctx.services.TweenService or game:GetService("TweenService")
local UIS = ctx.services.UserInputService
local Players = ctx.services.Players or game:GetService("Players")

-- Palette (fixed, matches the mockup; ESP is always teal, Chams always purple)
local PANEL_BG = Color3.fromRGB(12, 12, 14)
local CARD_BG = Color3.fromRGB(24, 24, 28)
local WHITE = Color3.fromRGB(240, 240, 245)
local SUB = Color3.fromRGB(150, 150, 158)
local TOGGLE_OFF = Color3.fromRGB(55, 55, 62)
local DIVIDER = Color3.fromRGB(40, 40, 46)
local ESP_TINT = Color3.fromRGB(16, 36, 44)
local ESP_ACCENT = Color3.fromRGB(60, 180, 220)
local CHAMS_TINT = Color3.fromRGB(34, 24, 54)
local CHAMS_ACCENT = Color3.fromRGB(160, 90, 255)

local PANEL_W = 300
local HEADER_H = 46
local TILE_H = 104

local F_BOLD = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
local F_SEMI = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.SemiBold)
local F_MED = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Medium)

local FAST = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local function tween(obj, props)
	TweenService:Create(obj, FAST, props):Play()
end

local screen, panel, body = nil, nil, nil
local collapsed = false
-- Setters kept so M.open() can re-sync the UI with the real feature state.
local espSet, chamsSet, hitboxSet, teamColorsSet, tracersSet

local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = obj
	return c
end

local function pill(obj)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = obj
	return c
end

local function getScreen()
	if screen and screen.Parent then
		return screen
	end
	screen = Instance.new("ScreenGui")
	screen.Name = "CHILLZ_ESP_Panel"
	screen.ResetOnSpawn = false
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.DisplayOrder = 100
	screen.IgnoreGuiInset = true
	screen.Parent = (gethui and gethui()) or game:GetService("CoreGui")
	return screen
end

local function makeDraggable(frame, handle)
	local dragging, dragStart, startPos
	handle.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = inp.Position
			startPos = frame.Position
			inp.Changed:Connect(function()
				if inp.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)
	UIS.InputChanged:Connect(function(inp)
		if dragging and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			local delta = inp.Position - dragStart
			frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
end

-- A visual on/off switch (no input of its own; the containing button drives set()).
local function addSwitch(parent, accent, initial)
	local track = Instance.new("Frame")
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, 0, 0.5, 0)
	track.Size = UDim2.fromOffset(46, 26)
	track.BackgroundColor3 = initial and accent or TOGGLE_OFF
	track.BorderSizePixel = 0
	track.Parent = parent
	pill(track)
	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Position = UDim2.new(0, initial and 23 or 3, 0.5, 0)
	knob.Size = UDim2.fromOffset(20, 20)
	knob.BackgroundColor3 = Color3.new(1, 1, 1)
	knob.BorderSizePixel = 0
	knob.Parent = track
	pill(knob)
	local function set(v)
		tween(track, { BackgroundColor3 = v and accent or TOGGLE_OFF })
		tween(knob, { Position = UDim2.new(0, v and 23 or 3, 0.5, 0) })
	end
	return set, track
end

-- ESP icon: a rounded-square bracket with a centre dot. Chams icon: a ring with a centre dot.
local function makeIcon(parent, kind, accent)
	local box = Instance.new("Frame")
	box.Size = UDim2.fromOffset(26, 26)
	box.Position = UDim2.fromOffset(16, 16)
	box.BackgroundTransparency = 1
	box.Parent = parent
	local shell = Instance.new("Frame")
	shell.AnchorPoint = Vector2.new(0.5, 0.5)
	shell.Position = UDim2.fromScale(0.5, 0.5)
	shell.Size = UDim2.fromOffset(22, 22)
	shell.BackgroundTransparency = 1
	shell.Parent = box
	local sc = Instance.new("UICorner")
	sc.CornerRadius = kind == "esp" and UDim.new(0, 7) or UDim.new(1, 0)
	sc.Parent = shell
	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 2.4
	stroke.Parent = shell
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(7, 7)
	dot.BackgroundColor3 = accent
	dot.BorderSizePixel = 0
	dot.Parent = box
	pill(dot)
	return box
end

-- Big feature tile (ESP / Chams): tinted card, icon + switch on top, title + state below.
local function makeTile(parent, order, titleText, tint, accent, kind, initialOn, onToggle)
	local tile = Instance.new("TextButton")
	tile.Name = titleText .. "Tile"
	tile.Size = UDim2.new(0.5, -5, 1, 0)
	tile.LayoutOrder = order
	tile.BackgroundColor3 = tint
	tile.BackgroundTransparency = initialOn and 0 or 0.25
	tile.AutoButtonColor = false
	tile.Text = ""
	tile.BorderSizePixel = 0
	tile.Parent = parent
	corner(tile, 16)
	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 1.2
	stroke.Transparency = initialOn and 0.15 or 0.6
	stroke.Parent = tile

	makeIcon(tile, kind, accent)

	local switchSet, track = addSwitch(tile, accent, initialOn)
	track.AnchorPoint = Vector2.new(1, 0)
	track.Position = UDim2.new(1, -14, 0, 16)

	local title = Instance.new("TextLabel")
	title.Position = UDim2.new(0, 16, 0, 54)
	title.Size = UDim2.new(1, -28, 0, 24)
	title.BackgroundTransparency = 1
	title.FontFace = F_BOLD
	title.TextSize = 19
	title.TextColor3 = WHITE
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = titleText
	title.Parent = tile

	local state = Instance.new("TextLabel")
	state.Position = UDim2.new(0, 16, 0, 80)
	state.Size = UDim2.new(1, -28, 0, 16)
	state.BackgroundTransparency = 1
	state.FontFace = F_MED
	state.TextSize = 13
	state.TextColor3 = SUB
	state.TextXAlignment = Enum.TextXAlignment.Left
	state.Text = initialOn and "On" or "Off"
	state.Parent = tile

	local on = initialOn
	local function set(v, fire)
		on = v
		switchSet(v)
		state.Text = v and "On" or "Off"
		tween(tile, { BackgroundTransparency = v and 0 or 0.25 })
		tween(stroke, { Transparency = v and 0.15 or 0.6 })
		if fire ~= false and onToggle then
			onToggle(v)
		end
	end
	tile.Activated:Connect(function()
		set(not on)
	end)
	return set, function() return on end
end

-- A plain toggle row inside the grouped card.
local function makeRow(parent, order, title, subtitle, initial, onToggle)
	local row = Instance.new("TextButton")
	row.Name = title
	row.Size = UDim2.new(1, 0, 0, subtitle and 56 or 50)
	row.LayoutOrder = order
	row.BackgroundTransparency = 1
	row.AutoButtonColor = false
	row.Text = ""
	row.Parent = parent

	local name = Instance.new("TextLabel")
	name.Position = UDim2.new(0, 0, 0, subtitle and 10 or 0)
	name.Size = UDim2.new(1, -60, 0, subtitle and 20 or 50)
	name.BackgroundTransparency = 1
	name.FontFace = F_SEMI
	name.TextSize = 16
	name.TextColor3 = WHITE
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextYAlignment = subtitle and Enum.TextYAlignment.Bottom or Enum.TextYAlignment.Center
	name.Text = title
	name.Parent = row

	if subtitle then
		local sub = Instance.new("TextLabel")
		sub.Position = UDim2.new(0, 0, 0, 32)
		sub.Size = UDim2.new(1, -60, 0, 14)
		sub.BackgroundTransparency = 1
		sub.FontFace = F_MED
		sub.TextSize = 12
		sub.TextColor3 = SUB
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.Text = subtitle
		sub.Parent = row
	end

	local switchSet = addSwitch(row, Color3.fromRGB(0, 200, 150), initial)
	local on = initial
	local function set(v, fire)
		on = v
		switchSet(v)
		if fire ~= false and onToggle then
			onToggle(v)
		end
	end
	row.Activated:Connect(function()
		set(not on)
	end)
	return set, function() return on end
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

local function card(parent, order)
	local c = Instance.new("Frame")
	c.Size = UDim2.new(1, 0, 0, 0)
	c.AutomaticSize = Enum.AutomaticSize.Y
	c.LayoutOrder = order
	c.BackgroundColor3 = CARD_BG
	c.BorderSizePixel = 0
	c.Parent = parent
	corner(c, 14)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingBottom = UDim.new(0, 2)
	pad.Parent = c
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = c
	return c
end

local function buildPanel()
	if panel and panel.Parent then
		return
	end
	local scr = getScreen()

	panel = Instance.new("Frame")
	panel.Name = "ESP_Settings"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.fromOffset(PANEL_W, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = PANEL_BG
	panel.BorderSizePixel = 0
	panel.ClipsDescendants = true
	panel.Visible = false
	panel.Parent = scr
	corner(panel, 18)
	local pStroke = Instance.new("UIStroke")
	pStroke.Color = Color3.new(1, 1, 1)
	pStroke.Thickness = 1
	pStroke.Transparency = 0.9
	pStroke.Parent = panel
	local panelLayout = Instance.new("UIListLayout")
	panelLayout.FillDirection = Enum.FillDirection.Vertical
	panelLayout.SortOrder = Enum.SortOrder.LayoutOrder
	panelLayout.Parent = panel

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, HEADER_H)
	header.LayoutOrder = 1
	header.BackgroundTransparency = 1
	header.Parent = panel

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(18, 0)
	title.Size = UDim2.new(1, -96, 1, 0)
	title.BackgroundTransparency = 1
	title.FontFace = F_BOLD
	title.TextSize = 18
	title.TextColor3 = WHITE
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "ESP / Chams"
	title.Parent = header

	local minBtn = Instance.new("TextButton")
	minBtn.AnchorPoint = Vector2.new(1, 0.5)
	minBtn.Position = UDim2.new(1, -50, 0.5, 0)
	minBtn.Size = UDim2.fromOffset(28, 28)
	minBtn.BackgroundTransparency = 1
	minBtn.AutoButtonColor = false
	minBtn.FontFace = F_BOLD
	minBtn.TextSize = 20
	minBtn.TextColor3 = SUB
	minBtn.Text = "⌄"
	minBtn.Parent = header

	local closeBtn = Instance.new("TextButton")
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -14, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = false
	closeBtn.FontFace = F_BOLD
	closeBtn.TextSize = 15
	closeBtn.TextColor3 = Color3.fromRGB(20, 20, 24)
	closeBtn.Text = "✕"
	closeBtn.Parent = header
	pill(closeBtn)

	makeDraggable(panel, header)
	closeBtn.Activated:Connect(function()
		panel.Visible = false
	end)

	-- Body (everything under the header; collapsing hides this)
	body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.LayoutOrder = 2
	body.BackgroundTransparency = 1
	body.Parent = panel
	local bodyPad = Instance.new("UIPadding")
	bodyPad.PaddingLeft = UDim.new(0, 14)
	bodyPad.PaddingRight = UDim.new(0, 14)
	bodyPad.PaddingBottom = UDim.new(0, 14)
	bodyPad.Parent = body
	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.Padding = UDim.new(0, 12)
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Parent = body

	minBtn.Activated:Connect(function()
		collapsed = not collapsed
		body.Visible = not collapsed
		minBtn.Rotation = collapsed and 180 or 0
		if collapsed then
			panel.AutomaticSize = Enum.AutomaticSize.None
			panel.Size = UDim2.fromOffset(PANEL_W, HEADER_H)
		else
			panel.AutomaticSize = Enum.AutomaticSize.Y
			panel.Size = UDim2.fromOffset(PANEL_W, 0)
		end
	end)

	-- Tiles row
	local tilesRow = Instance.new("Frame")
	tilesRow.Name = "Tiles"
	tilesRow.Size = UDim2.new(1, 0, 0, TILE_H)
	tilesRow.LayoutOrder = 1
	tilesRow.BackgroundTransparency = 1
	tilesRow.Parent = body
	local tilesLayout = Instance.new("UIListLayout")
	tilesLayout.FillDirection = Enum.FillDirection.Horizontal
	tilesLayout.Padding = UDim.new(0, 10)
	tilesLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tilesLayout.Parent = tilesRow

	espSet = makeTile(tilesRow, 1, "ESP", ESP_TINT, ESP_ACCENT, "esp", ctx.features.espOn(), function(on)
		if on and chamsSet then
			chamsSet(false, false)
			ctx.features.setChams(false)
		end
		ctx.features.setEsp(on)
		ctx.notify("ESP", on and "On" or "Off", 2)
	end)

	chamsSet = makeTile(tilesRow, 2, "Chams", CHAMS_TINT, CHAMS_ACCENT, "chams", ctx.features.chamsOn(), function(on)
		if on and espSet then
			espSet(false, false)
			ctx.features.setEsp(false)
		end
		ctx.features.setChams(on)
		ctx.notify("Chams", on and "On" or "Off", 2)
	end)

	-- Options card: Hitboxes / Team colors / Tracers
	local opts = card(body, 2)
	hitboxSet = makeRow(opts, 1, "Hitboxes", nil, ctx.features.hitboxesOn(), function(on)
		ctx.features.setHitboxes(on)
		ctx.notify("Hitboxes", on and "On" or "Off", 2)
	end)
	divider(opts, 2)
	teamColorsSet = makeRow(opts, 3, "Team colors", nil, ctx.features.teamColorsOn(), function(on)
		ctx.features.setTeamColors(on)
		ctx.notify("Team colors", on and "On" or "Off", 2)
	end)
	divider(opts, 4)
	tracersSet = makeRow(opts, 5, "Tracers", "Lines to every player", ctx.features.tracersOn(), function(on)
		ctx.features.setTracers(on)
		ctx.notify("Tracers", on and "On" or "Off", 2)
	end)

	-- Hide teams card (expandable)
	local hideCard = Instance.new("Frame")
	hideCard.Name = "HideTeams"
	hideCard.Size = UDim2.new(1, 0, 0, 0)
	hideCard.AutomaticSize = Enum.AutomaticSize.Y
	hideCard.LayoutOrder = 3
	hideCard.BackgroundColor3 = CARD_BG
	hideCard.BorderSizePixel = 0
	hideCard.Parent = body
	corner(hideCard, 14)
	local hcPad = Instance.new("UIPadding")
	hcPad.PaddingLeft = UDim.new(0, 14)
	hcPad.PaddingRight = UDim.new(0, 14)
	hcPad.PaddingTop = UDim.new(0, 2)
	hcPad.PaddingBottom = UDim.new(0, 8)
	hcPad.Parent = hideCard
	local hcLayout = Instance.new("UIListLayout")
	hcLayout.FillDirection = Enum.FillDirection.Vertical
	hcLayout.Padding = UDim.new(0, 6)
	hcLayout.SortOrder = Enum.SortOrder.LayoutOrder
	hcLayout.Parent = hideCard

	local hideHeader = Instance.new("TextButton")
	hideHeader.Size = UDim2.new(1, 0, 0, 56)
	hideHeader.LayoutOrder = 1
	hideHeader.BackgroundTransparency = 1
	hideHeader.AutoButtonColor = false
	hideHeader.Text = ""
	hideHeader.Parent = hideCard

	local hhTitle = Instance.new("TextLabel")
	hhTitle.Position = UDim2.new(0, 0, 0, 10)
	hhTitle.Size = UDim2.new(1, -40, 0, 20)
	hhTitle.BackgroundTransparency = 1
	hhTitle.FontFace = F_SEMI
	hhTitle.TextSize = 16
	hhTitle.TextColor3 = WHITE
	hhTitle.TextXAlignment = Enum.TextXAlignment.Left
	hhTitle.TextYAlignment = Enum.TextYAlignment.Bottom
	hhTitle.Text = "Hide teams"
	hhTitle.Parent = hideHeader

	local hhSub = Instance.new("TextLabel")
	hhSub.Position = UDim2.new(0, 0, 0, 32)
	hhSub.Size = UDim2.new(1, -40, 0, 14)
	hhSub.BackgroundTransparency = 1
	hhSub.FontFace = F_MED
	hhSub.TextSize = 12
	hhSub.TextColor3 = SUB
	hhSub.TextXAlignment = Enum.TextXAlignment.Left
	hhSub.Text = "Pick which teams ESP shows"
	hhSub.Parent = hideHeader

	local hhChevron = Instance.new("TextLabel")
	hhChevron.AnchorPoint = Vector2.new(1, 0.5)
	hhChevron.Position = UDim2.new(1, 0, 0.5, 0)
	hhChevron.Size = UDim2.fromOffset(24, 24)
	hhChevron.BackgroundTransparency = 1
	hhChevron.FontFace = F_BOLD
	hhChevron.TextSize = 18
	hhChevron.TextColor3 = SUB
	hhChevron.Text = "⌄"
	hhChevron.Parent = hideHeader

	local teamList = Instance.new("Frame")
	teamList.Name = "TeamList"
	teamList.Size = UDim2.new(1, 0, 0, 0)
	teamList.AutomaticSize = Enum.AutomaticSize.Y
	teamList.LayoutOrder = 2
	teamList.BackgroundTransparency = 1
	teamList.Visible = false
	teamList.Parent = hideCard
	local tlLayout = Instance.new("UIListLayout")
	tlLayout.FillDirection = Enum.FillDirection.Vertical
	tlLayout.Padding = UDim.new(0, 6)
	tlLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tlLayout.Parent = teamList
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
			empty.Size = UDim2.new(1, 0, 0, 30)
			empty.BackgroundTransparency = 1
			empty.FontFace = F_MED
			empty.TextSize = 13
			empty.TextColor3 = SUB
			empty.TextXAlignment = Enum.TextXAlignment.Left
			empty.Text = "No teams in this server."
			empty.Parent = teamList
			return
		end
		for i, team in ipairs(teams) do
			local tr = Instance.new("TextButton")
			tr.Size = UDim2.new(1, 0, 0, 36)
			tr.LayoutOrder = i
			tr.BackgroundTransparency = 1
			tr.AutoButtonColor = false
			tr.Text = ""
			tr.Parent = teamList

			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0, 0.5)
			dot.Position = UDim2.new(0, 0, 0.5, 0)
			dot.Size = UDim2.fromOffset(12, 12)
			dot.BackgroundColor3 = team.color or Color3.new(1, 1, 1)
			dot.BorderSizePixel = 0
			dot.Parent = tr
			pill(dot)

			local nm = Instance.new("TextLabel")
			nm.Position = UDim2.new(0, 22, 0, 0)
			nm.Size = UDim2.new(1, -72, 1, 0)
			nm.BackgroundTransparency = 1
			nm.FontFace = F_MED
			nm.TextSize = 14
			nm.TextColor3 = WHITE
			nm.TextXAlignment = Enum.TextXAlignment.Left
			nm.TextTruncate = Enum.TextTruncate.AtEnd
			nm.Text = team.name
			nm.Parent = tr

			-- Switch ON = ESP shows this team (default). OFF = hidden.
			local shown = not ctx.features.isTeamHidden(team.name)
			local sset = addSwitch(tr, ESP_ACCENT, shown)
			local function setTeam(v)
				sset(v)
				ctx.features.setTeamHidden(team.name, not v)
			end
			tr.Activated:Connect(function()
				shown = not shown
				setTeam(shown)
			end)
		end
	end

	local expanded = false
	hideHeader.Activated:Connect(function()
		expanded = not expanded
		hhChevron.Rotation = expanded and 180 or 0
		if expanded then
			populate()
			teamList.Visible = true
		else
			teamList.Visible = false
			clearList()
		end
	end)
end

local M = {}

function M.open()
	buildPanel()
	if not panel then
		return
	end
	-- Re-sync with the real feature state before showing.
	if espSet then espSet(ctx.features.espOn(), false) end
	if chamsSet then chamsSet(ctx.features.chamsOn(), false) end
	if hitboxSet then hitboxSet(ctx.features.hitboxesOn(), false) end
	if teamColorsSet then teamColorsSet(ctx.features.teamColorsOn(), false) end
	if tracersSet then tracersSet(ctx.features.tracersOn(), false) end
	if collapsed then
		-- always open expanded
		collapsed = false
		if body then body.Visible = true end
		panel.AutomaticSize = Enum.AutomaticSize.Y
		panel.Size = UDim2.fromOffset(PANEL_W, 0)
	end
	panel.Visible = true
end

function M.close()
	if panel then
		panel.Visible = false
	end
end

function M.toggle()
	buildPanel()
	if panel then
		if panel.Visible then
			panel.Visible = false
		else
			M.open()
		end
	end
end

function M.isOpen()
	return panel and panel.Visible
end

ctx.espPanel = M

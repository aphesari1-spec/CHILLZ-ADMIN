-- ESP / Chams settings panel: a floating draggable window opened from the Commands tab.
-- Layout modeled after Novoline's ESP panel: two feature tiles at top, toggle rows below.
local ctx = ...
assert(type(ctx) == "table", "modules/esp_panel.lua expected context table")

local TweenService = ctx.services.TweenService or game:GetService("TweenService")
local UIS = ctx.services.UserInputService
local Players = ctx.services.Players or game:GetService("Players")

local C = ctx.C
local WHITE = C.text
local SUB = C.subtext
local CARD = C.panel
local PANEL = C.bg
local ACCENT = C.accent
local OFF = C.border

local PANEL_W = 280
local PANEL_H = 340
local TITLE_H = 36
local TILE_H = 78
local TILE_GAP = 10
local ROW_H = 44
local PAD = 14

local ESP_BLUE = Color3.fromRGB(60, 130, 255)
local CHAMS_PURPLE = Color3.fromRGB(150, 80, 255)
local TOGGLE_ON = Color3.fromRGB(0, 200, 150)
local TOGGLE_OFF = Color3.fromRGB(60, 60, 68)

local screen = nil
local panel = nil
local espTile, chamsTile = nil, nil
local tracersToggle, teamColorsToggle, hitboxToggle = nil, nil, nil

local function tween(obj, info, props)
	TweenService:Create(obj, info, props):Play()
end
local FAST = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local function getScreen()
	if screen and screen.Parent then return screen end
	screen = Instance.new("ScreenGui")
	screen.Name = "CHILLZ_ESP_Panel"
	screen.ResetOnSpawn = false
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.DisplayOrder = 100
	screen.Parent = game:GetService("CoreGui")
	return screen
end

-- Dragging
local function makeDraggable(frame, handle)
	local dragging, dragStart, startPos
	handle.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = inp.Position
			startPos = frame.Position
			inp.Changed:Connect(function()
				if inp.UserInputState == Enum.UserInputState.End then dragging = false end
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

-- Feature tile: big clickable card with icon text and active state
local function makeTile(parent, x, w, label, tint, isOn, callback)
	local tile = Instance.new("TextButton")
	tile.Name = label
	tile.Position = UDim2.fromOffset(x, 0)
	tile.Size = UDim2.fromOffset(w, TILE_H)
	tile.BackgroundColor3 = isOn and tint or TOGGLE_OFF
	tile.BackgroundTransparency = isOn and 0.15 or 0.4
	tile.BorderSizePixel = 0
	tile.AutoButtonColor = false
	tile.Text = ""
	tile.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = tile

	local icon = Instance.new("TextLabel")
	icon.Name = "Icon"
	icon.Position = UDim2.new(0.5, 0, 0, 14)
	icon.Size = UDim2.fromOffset(28, 28)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.BackgroundTransparency = 1
	icon.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
	icon.TextSize = 22
	icon.TextColor3 = WHITE
	icon.Text = label == "ESP" and "👁" or "✦"
	icon.Parent = tile

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.Position = UDim2.new(0.5, 0, 1, -22)
	lbl.Size = UDim2.new(1, 0, 0, 16)
	lbl.AnchorPoint = Vector2.new(0.5, 0)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
	lbl.TextSize = 13
	lbl.TextColor3 = WHITE
	lbl.Text = label
	lbl.Parent = tile

	local active = isOn
	local function setState(on, fire)
		active = on
		tween(tile, FAST, {
			BackgroundColor3 = on and tint or TOGGLE_OFF,
			BackgroundTransparency = on and 0.15 or 0.4,
		})
		if fire ~= false and callback then callback(on) end
	end

	tile.Activated:Connect(function()
		setState(not active)
	end)

	return setState, function() return active end
end

-- Toggle row
local function makeToggleRow(parent, y, label, desc, default, callback)
	local row = Instance.new("Frame")
	row.Name = label
	row.Position = UDim2.fromOffset(0, y)
	row.Size = UDim2.new(1, 0, 0, ROW_H)
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.Parent = parent

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Position = UDim2.fromOffset(0, 4)
	nameLabel.Size = UDim2.new(1, -56, 0, 16)
	nameLabel.BackgroundTransparency = 1
	nameLabel.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.SemiBold)
	nameLabel.TextSize = 13
	nameLabel.TextColor3 = WHITE
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Text = label
	nameLabel.Parent = row

	if desc then
		local subLabel = Instance.new("TextLabel")
		subLabel.Position = UDim2.fromOffset(0, 22)
		subLabel.Size = UDim2.new(1, -56, 0, 12)
		subLabel.BackgroundTransparency = 1
		subLabel.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Medium)
		subLabel.TextSize = 10
		subLabel.TextColor3 = SUB
		subLabel.TextXAlignment = Enum.TextXAlignment.Left
		subLabel.Text = desc
		subLabel.Parent = row
	end

	local track = Instance.new("TextButton")
	track.Name = "Track"
	track.AnchorPoint = Vector2.new(1, 0.5)
	track.Position = UDim2.new(1, 0, 0.5, 0)
	track.Size = UDim2.fromOffset(44, 24)
	track.BackgroundColor3 = default and TOGGLE_ON or TOGGLE_OFF
	track.BorderSizePixel = 0
	track.AutoButtonColor = false
	track.Text = ""
	track.Parent = row

	local tCorner = Instance.new("UICorner")
	tCorner.CornerRadius = UDim.new(1, 0)
	tCorner.Parent = track

	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Position = UDim2.new(0, default and 22 or 3, 0.5, 0)
	knob.Size = UDim2.fromOffset(18, 18)
	knob.BackgroundColor3 = Color3.new(1, 1, 1)
	knob.BorderSizePixel = 0
	knob.Parent = track

	local kCorner = Instance.new("UICorner")
	kCorner.CornerRadius = UDim.new(1, 0)
	kCorner.Parent = knob

	local on = default
	local function setState(v)
		on = v
		tween(track, FAST, { BackgroundColor3 = v and TOGGLE_ON or TOGGLE_OFF })
		tween(knob, FAST, { Position = UDim2.new(0, v and 22 or 3, 0.5, 0) })
	end

	track.Activated:Connect(function()
		on = not on
		setState(on)
		if callback then callback(on) end
	end)

	return setState, function() return on end
end

local function buildPanel()
	if panel and panel.Parent then return end
	local scr = getScreen()

	panel = Instance.new("Frame")
	panel.Name = "ESP_Settings"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.fromOffset(PANEL_W, PANEL_H)
	panel.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
	panel.BackgroundTransparency = 0.04
	panel.BorderSizePixel = 0
	panel.ClipsDescendants = true
	panel.Visible = false
	panel.Parent = scr

	local pCorner = Instance.new("UICorner")
	pCorner.CornerRadius = UDim.new(0, 14)
	pCorner.Parent = panel

	local pStroke = Instance.new("UIStroke")
	pStroke.Color = Color3.new(1, 1, 1)
	pStroke.Thickness = 1
	pStroke.Transparency = 0.88
	pStroke.Parent = panel

	-- Title bar
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.Size = UDim2.new(1, 0, 0, TITLE_H)
	titleBar.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
	titleBar.BorderSizePixel = 0
	titleBar.Parent = panel

	local tbCorner = Instance.new("UICorner")
	tbCorner.CornerRadius = UDim.new(0, 14)
	tbCorner.Parent = titleBar

	local tbFill = Instance.new("Frame")
	tbFill.Size = UDim2.new(1, 0, 0.5, 0)
	tbFill.Position = UDim2.new(0, 0, 0.5, 0)
	tbFill.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
	tbFill.BorderSizePixel = 0
	tbFill.Parent = titleBar

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(PAD, 0)
	title.Size = UDim2.new(1, -60, 1, 0)
	title.BackgroundTransparency = 1
	title.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
	title.TextSize = 15
	title.TextColor3 = WHITE
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "ESP Settings"
	title.Parent = titleBar

	local closeBtn = Instance.new("TextButton")
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -8, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.BackgroundColor3 = Color3.fromRGB(255, 70, 70)
	closeBtn.BackgroundTransparency = 0.7
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = false
	closeBtn.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
	closeBtn.TextSize = 14
	closeBtn.TextColor3 = WHITE
	closeBtn.Text = "✕"
	closeBtn.Parent = titleBar

	local cCorner = Instance.new("UICorner")
	cCorner.CornerRadius = UDim.new(1, 0)
	cCorner.Parent = closeBtn

	closeBtn.Activated:Connect(function()
		panel.Visible = false
	end)

	makeDraggable(panel, titleBar)

	-- Body
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(0, TITLE_H)
	body.Size = UDim2.new(1, 0, 1, -TITLE_H)
	body.BackgroundTransparency = 1
	body.Parent = panel

	-- Feature tiles
	local tilesFrame = Instance.new("Frame")
	tilesFrame.Name = "Tiles"
	tilesFrame.Position = UDim2.fromOffset(PAD, PAD)
	tilesFrame.Size = UDim2.fromOffset(PANEL_W - PAD * 2, TILE_H)
	tilesFrame.BackgroundTransparency = 1
	tilesFrame.Parent = body

	local tileW = math.floor((PANEL_W - PAD * 2 - TILE_GAP) / 2)

	local setEspTile, getEspTile
	local setChamsTile, getChamsTile

	setEspTile, getEspTile = makeTile(tilesFrame, 0, tileW, "ESP", ESP_BLUE, ctx.features.espOn(), function(on)
		if on then
			setChamsTile(false, false)
			ctx.features.setEsp(true)
			ctx.notify("ESP", "On", 2)
		else
			ctx.features.setEsp(false)
			ctx.notify("ESP", "Off", 2)
		end
	end)

	setChamsTile, getChamsTile = makeTile(tilesFrame, tileW + TILE_GAP, tileW, "Chams", CHAMS_PURPLE, ctx.features.chamsOn(), function(on)
		if on then
			setEspTile(false, false)
			ctx.features.setChams(true)
			ctx.notify("Chams", "On", 2)
		else
			ctx.features.setChams(false)
			ctx.notify("Chams", "Off", 2)
		end
	end)

	espTile = setEspTile
	chamsTile = setChamsTile

	-- Options section
	local optY = PAD + TILE_H + 16
	local optFrame = Instance.new("Frame")
	optFrame.Name = "Options"
	optFrame.Position = UDim2.fromOffset(PAD, optY)
	optFrame.Size = UDim2.new(1, -PAD * 2, 0, ROW_H * 3 + 8)
	optFrame.BackgroundColor3 = Color3.fromRGB(26, 26, 30)
	optFrame.BackgroundTransparency = 0.3
	optFrame.BorderSizePixel = 0
	optFrame.Parent = body

	local oCorner = Instance.new("UICorner")
	oCorner.CornerRadius = UDim.new(0, 10)
	oCorner.Parent = optFrame

	local innerPad = Instance.new("UIPadding")
	innerPad.PaddingLeft = UDim.new(0, 12)
	innerPad.PaddingRight = UDim.new(0, 12)
	innerPad.Parent = optFrame

	local setTracers, getTracers = makeToggleRow(optFrame, 4, "Tracers", "Lines from screen to players", false, function(on)
		ctx.features.setTracers(on)
		ctx.notify("Tracers", on and "On" or "Off", 2)
	end)
	tracersToggle = setTracers

	local setTeamColors, getTeamColors = makeToggleRow(optFrame, 4 + ROW_H, "Team Colors", "Color by team instead of friend/enemy", false, function(on)
		ctx.features.setTeamColors(on)
		ctx.notify("Team Colors", on and "On" or "Off", 2)
	end)
	teamColorsToggle = setTeamColors

	local setHitbox, getHitbox = makeToggleRow(optFrame, 4 + ROW_H * 2, "Hitboxes", "Show player hitbox outlines", false, function(on)
		ctx.features.setHitboxes(on)
		ctx.notify("Hitboxes", on and "On" or "Off", 2)
	end)
	hitboxToggle = setHitbox

	-- Adjust panel height
	local totalH = TITLE_H + optY + ROW_H * 3 + 8 + PAD
	panel.Size = UDim2.fromOffset(PANEL_W, totalH)
end

local M = {}

function M.open()
	buildPanel()
	if panel then
		panel.Visible = true
		-- Sync tile states with features
		if espTile then espTile(ctx.features.espOn(), false) end
		if chamsTile then chamsTile(ctx.features.chamsOn(), false) end
	end
end

function M.close()
	if panel then panel.Visible = false end
end

function M.toggle()
	buildPanel()
	if panel then panel.Visible = not panel.Visible end
end

function M.isOpen()
	return panel and panel.Visible
end

ctx.espPanel = M

-- UI module: mobile-first shell with a vertical navbar on the right, a sliding panel,
-- global search, animated option rows (toggle / slider / button / choice / actions) and toasts.
local ctx = ...
assert(type(ctx) == "table", "modules/ui.lua expected context table")

local C = ctx.C
local TweenService = ctx.services.TweenService
local UserInputService = ctx.services.UserInputService
local RunService = ctx.services.RunService
local LP = ctx.LP

local UI = {}

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local SMOOTH = TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local QUICK = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SPRING = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local function tween(inst, info, props)
	local t = TweenService:Create(inst, info, props)
	t:Play()
	return t
end

function UI.tween(inst, info, props)
	return tween(inst, info or QUICK, props)
end

function UI.new(className, props, children)
	local inst = Instance.new(className)
	if props then
		for k, v in pairs(props) do
			if k ~= "Parent" then
				inst[k] = v
			end
		end
	end
	if children then
		for _, child in ipairs(children) do
			if child then
				child.Parent = inst
			end
		end
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function UI.corner(parent, radius)
	return UI.new("UICorner", {
		CornerRadius = typeof(radius) == "UDim" and radius or UDim.new(0, radius or 8),
		Parent = parent,
	})
end

function UI.pad(parent, all, top, bottom, left, right)
	return UI.new("UIPadding", {
		PaddingTop = UDim.new(0, top or all or 0),
		PaddingBottom = UDim.new(0, bottom or all or 0),
		PaddingLeft = UDim.new(0, left or all or 0),
		PaddingRight = UDim.new(0, right or all or 0),
		Parent = parent,
	})
end

-- Theme binding: map = { PropertyName = "colorKey" }. Re-tweened on theme change.
local themed = {}
function UI.themed(inst, map)
	for prop, key in pairs(map) do
		inst[prop] = C[key]
	end
	themed[#themed + 1] = { inst, map }
	return inst
end

local function text(parent, props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or Enum.Font.GothamMedium
	props.TextSize = props.TextSize or 14
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.Parent = parent
	local lbl = UI.new("TextLabel", props)
	return lbl
end

-- Connection tied to the lifetime of an instance (rows are rebuilt often).
local function track(inst, signal, fn)
	local conn = signal:Connect(fn)
	inst.Destroying:Connect(function()
		conn:Disconnect()
	end)
	return conn
end

----------------------------------------------------------------------
-- Lucide icons (https://lucide.dev, ISC License), using the Roblox uploads made by lucide-roblox
-- 0.1.3 (https://github.com/latte-soft/lucide-roblox, MIT License, Copyright (c) 2023 Latte
-- Softworks) of Lucide 0.363.0. Full notices: LICENSES/lucide-roblox.md.
-- Each entry is { sheet, x, y }: a 48x48 white icon on LUCIDE_SHEETS[sheet], tinted with
-- ImageColor3. Only the icons this script uses are listed.
----------------------------------------------------------------------
local LUCIDE_SHEETS = { 16898612629, 16898612819, 16898613044, 16898613353, 16898613509, 16898613613, 16898613699, 16898613777, 16898613869 }
local LUCIDE = {
	["angry"] = { 1, 257, 918 },
	["armchair"] = { 1, 820, 147 },
	["arrow-big-up"] = { 1, 918, 306 },
	["arrow-left"] = { 1, 98, 918 },
	["arrow-right"] = { 1, 453, 820 },
	["baby"] = { 1, 771, 808 },
	["backpack"] = { 1, 710, 869 },
	["ban"] = { 1, 196, 967 },
	["bed"] = { 2, 771, 0 },
	["bell"] = { 2, 820, 257 },
	["bomb"] = { 2, 257, 869 },
	["chevron-down"] = { 2, 196, 918 },
	["chevron-up"] = { 2, 710, 918 },
	["cross"] = { 3, 869, 453 },
	["crown"] = { 3, 404, 918 },
	["dog"] = { 3, 869, 808 },
	["droplet"] = { 3, 820, 955 },
	["droplets"] = { 3, 967, 857 },
	["dumbbell"] = { 3, 967, 906 },
	["eye"] = { 4, 771, 563 },
	["eye-off"] = { 4, 820, 514 },
	["flame"] = { 4, 967, 306 },
	["flip-vertical"] = { 4, 918, 612 },
	["flip-vertical-2"] = { 4, 967, 563 },
	["frown"] = { 4, 967, 196 },
	["ghost"] = { 4, 869, 906 },
	["globe"] = { 5, 771, 563 },
	["hand"] = { 5, 563, 820 },
	["hand-heart"] = { 5, 869, 514 },
	["handshake"] = { 5, 514, 869 },
	["heart"] = { 5, 661, 771 },
	["heart-handshake"] = { 5, 869, 563 },
	["home"] = { 5, 820, 147 },
	["lollipop"] = { 5, 967, 857 },
	["map-pin"] = { 6, 820, 257 },
	["message-circle-heart"] = { 6, 771, 355 },
	["message-square"] = { 6, 355, 820 },
	["mic"] = { 6, 820, 612 },
	["minus"] = { 6, 771, 196 },
	["monitor"] = { 6, 404, 820 },
	["mouse-pointer-click"] = { 6, 771, 710 },
	["music"] = { 6, 967, 563 },
	["orbit"] = { 6, 967, 612 },
	["palette"] = { 6, 453, 918 },
	["pause"] = { 7, 0, 771 },
	["person-standing"] = { 7, 563, 771 },
	["piggy-bank"] = { 7, 820, 563 },
	["play"] = { 7, 918, 257 },
	["plus"] = { 7, 257, 918 },
	["power"] = { 7, 820, 147 },
	["repeat"] = { 7, 820, 710 },
	["repeat-1"] = { 7, 918, 612 },
	["rotate-cw"] = { 7, 869, 453 },
	["save"] = { 7, 918, 453 },
	["search"] = { 7, 918, 857 },
	["server"] = { 8, 771, 0 },
	["shuffle"] = { 8, 257, 869 },
	["skip-back"] = { 8, 147, 771 },
	["skip-forward"] = { 8, 98, 820 },
	["skull"] = { 8, 49, 869 },
	["sliders-horizontal"] = { 8, 820, 355 },
	["sparkle"] = { 8, 967, 0 },
	["sparkles"] = { 8, 918, 49 },
	["star"] = { 8, 967, 147 },
	["tag"] = { 8, 967, 906 },
	["user"] = { 9, 661, 869 },
	["users"] = { 9, 967, 98 },
	["video"] = { 9, 355, 967 },
	["volume-2"] = { 9, 771, 808 },
	["volume-x"] = { 9, 710, 869 },
	["x"] = { 9, 869, 906 },
	["zap"] = { 9, 918, 906 },
	["activity"] = { 1, 514, 771 },
	["clapperboard"] = { 3, 257, 869 },
	["copy"] = { 3, 918, 612 },
	["scan-eye"] = { 7, 869, 759 },
	["scan-face"] = { 7, 820, 808 },
	["smile"] = { 8, 869, 563 },
	["wand-sparkles"] = { 9, 453, 918 },
}

-- Older icon names used by pages and panels, mapped to their Lucide icons.
local ICON_ALIASES = {
	person = "user",
	players = "users",
	figure = "person-standing",
	sliders = "sliders-horizontal",
	chevronUp = "chevron-up",
	chevronDown = "chevron-down",
}

local function lucideOf(name)
	if type(name) ~= "string" then
		return nil
	end
	return LUCIDE[ICON_ALIASES[name] or name]
end

function UI.hasIcon(name)
	return lucideOf(name) ~= nil
end

----------------------------------------------------------------------
-- Line icons drawn from UI shapes (22x22 grid), so they stay crisp and tint with the theme
----------------------------------------------------------------------
local ICONS = {}

ICONS.home = function(b)
	local roof = b.clip(2, 1, 18, 10)
	b.ring(roof, 3, 3, 12, 12, 2, 45)
	b.ring(b.root, 5, 10, 12, 10, 2)
	b.ring(b.root, 9, 14, 4, 6, 1)
end

ICONS.person = function(b)
	b.ring(b.root, 7, 2, 8, 8, 4)
	local sh = b.clip(4, 12, 14, 8)
	b.ring(sh, 0, 0, 14, 14, 7)
end

ICONS.players = function(b)
	b.ring(b.root, 3, 4, 7, 7, 3.5)
	local a = b.clip(1, 13, 11, 6)
	b.ring(a, 0, 0, 11, 11, 5.5)
	b.ring(b.root, 13, 4, 6, 6, 3)
	local c = b.clip(12, 12, 9, 6)
	b.ring(c, 0, 0, 9, 9, 4.5)
end

ICONS.globe = function(b)
	b.ring(b.root, 2, 2, 18, 18, 9)
	b.ring(b.root, 7, 2, 8, 18, 4)
	b.fill(b.root, 2, 10.2, 18, 1.6)
end

ICONS.server = function(b)
	b.ring(b.root, 3, 3, 16, 7, 2.5)
	b.ring(b.root, 3, 12, 16, 7, 2.5)
	b.fill(b.root, 6, 5.5, 2, 2, 1)
	b.fill(b.root, 6, 14.5, 2, 2, 1)
end

ICONS.mic = function(b)
	b.ring(b.root, 7.5, 1.5, 7, 11, 3.5)
	local u = b.clip(4, 10, 14, 6)
	b.ring(u, 0, -8, 14, 14, 7)
	b.fill(b.root, 10.2, 16, 1.6, 3)
	b.fill(b.root, 7.5, 19, 7, 1.6, 0.8)
end

ICONS.figure = function(b)
	b.ring(b.root, 8, 1.5, 6, 6, 3)
	b.fill(b.root, 10.2, 8, 1.6, 6)
	b.fill(b.root, 4.5, 9.5, 13, 1.6, 0.8)
	b.fill(b.root, 8.4, 14, 1.6, 7, 0.8, 18)
	b.fill(b.root, 12, 14, 1.6, 7, 0.8, -18)
end

ICONS.sliders = function(b)
	b.fill(b.root, 3, 3.2, 16, 1.6, 0.8)
	b.fill(b.root, 3, 10.2, 16, 1.6, 0.8)
	b.fill(b.root, 3, 17.2, 16, 1.6, 0.8)
	b.knob(b.root, 12.5, 1.2, 5.6, 5.6)
	b.knob(b.root, 4, 8.2, 5.6, 5.6)
	b.knob(b.root, 9.5, 15.2, 5.6, 5.6)
end

ICONS.search = function(b)
	b.ring(b.root, 2, 2, 12, 12, 6)
	b.fill(b.root, 12, 15, 8, 1.8, 0.9, 45)
end

ICONS.star = function(b)
	b.ring(b.root, 3, 3, 16, 16, 3, 0)
	b.ring(b.root, 3, 3, 16, 16, 3, 45)
end

ICONS.chevronUp = function(b)
	b.fill(b.root, 4, 10, 9, 2, 1, -40)
	b.fill(b.root, 9, 10, 9, 2, 1, 40)
end

ICONS.chevronDown = function(b)
	b.fill(b.root, 4, 10, 9, 2, 1, 40)
	b.fill(b.root, 9, 10, 9, 2, 1, -40)
end

-- Returns { root, setColor(color, animate), setSize(size) } or nil if the name is unknown.
-- Lucide icons also have setName(name), to swap the picture in place (play / pause and so on).
local function newIcon(name, size, parent)
	local lu = lucideOf(name)
	if lu then
		local px = size or 20
		local img = UI.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(px, px),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Image = "rbxassetid://" .. LUCIDE_SHEETS[lu[1]],
			ImageRectSize = Vector2.new(48, 48),
			ImageRectOffset = Vector2.new(lu[2], lu[3]),
			ImageColor3 = C.subtext,
			Parent = parent,
		})
		local icon = { root = img, name = name }
		function icon.setColor(color, animate)
			if animate then
				tween(img, QUICK, { ImageColor3 = color })
			else
				img.ImageColor3 = color
			end
		end
		function icon.setSize(newSize)
			img.Size = UDim2.fromOffset(newSize, newSize)
		end
		function icon.setName(newName)
			local l = lucideOf(newName)
			if l and newName ~= icon.name then
				icon.name = newName
				img.Image = "rbxassetid://" .. LUCIDE_SHEETS[l[1]]
				img.ImageRectOffset = Vector2.new(l[2], l[3])
			end
		end
		return icon
	end
	local draw = ICONS[name]
	if not draw then
		return nil
	end
	local root = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	local iconScale = UI.new("UIScale", { Scale = (size or 20) / 22, Parent = root })
	local strokes, fills = {}, {}

	local b = { root = root }
	function b.ring(par, x, y, w, h, r, rot)
		local f = UI.new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			Rotation = rot or 0,
			BorderSizePixel = 0,
			Parent = par,
		})
		UI.new("UICorner", { CornerRadius = UDim.new(0, r or 0), Parent = f })
		strokes[#strokes + 1] = UI.new("UIStroke", { Thickness = 1.7, Parent = f })
		return f
	end
	function b.fill(par, x, y, w, h, r, rot)
		local f = UI.new("Frame", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			Rotation = rot or 0,
			BorderSizePixel = 0,
			Parent = par,
		})
		UI.new("UICorner", { CornerRadius = UDim.new(0, r or 0), Parent = f })
		fills[#fills + 1] = f
		return f
	end
	function b.clip(x, y, w, h)
		return UI.new("Frame", {
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			Parent = root,
		})
	end
	function b.knob(par, x, y, w, h)
		local f = b.ring(par, x, y, w, h, w / 2)
		f.BackgroundTransparency = 0
		UI.themed(f, { BackgroundColor3 = "panel" })
		return f
	end

	draw(b)

	local icon = { root = root }
	function icon.setColor(color, animate)
		for _, st in ipairs(strokes) do
			if animate then
				tween(st, QUICK, { Color = color })
			else
				st.Color = color
			end
		end
		for _, f in ipairs(fills) do
			if animate then
				tween(f, QUICK, { BackgroundColor3 = color })
			else
				f.BackgroundColor3 = color
			end
		end
	end
	function icon.setSize(newSize)
		iconScale.Scale = newSize / 22
	end
	icon.setColor(C.subtext, false)
	return icon
end
UI.newIcon = newIcon

-- Puts a Lucide icon on a text button or label in place of its text symbol, centered. Returns the
-- icon, or nil when the name has no Lucide icon (the text is then left as it was). themeKey keeps
-- the color in step with the theme; otherwise color is used as is.
local function glyph(target, name, size, color, themeKey)
	if not (target and lucideOf(name)) then
		return nil
	end
	local ic = newIcon(name, size, target)
	if target:IsA("TextButton") or target:IsA("TextLabel") then
		target.Text = ""
	end
	if themeKey then
		UI.themed(ic.root, { ImageColor3 = themeKey })
	elseif color then
		ic.setColor(color, false)
	end
	return ic
end
UI.glyph = glyph

-- Tap handlers are remembered so tests can trigger a "tap" (Activated cannot be fired by hand).
local tapHandlers = setmetatable({}, { __mode = "k" })
local function onTap(inst, fn)
	tapHandlers[inst] = fn
	return track(inst, inst.Activated, fn)
end
function UI.tap(inst)
	local fn = tapHandlers[inst]
	if fn then
		fn()
		return true
	end
	return false
end

----------------------------------------------------------------------
-- Shell
----------------------------------------------------------------------
local NAV_W = 32
local TAB_H_MAX = 44
local TAB_H_MIN = 12 -- low enough that clamping never overrides the no-scroll fit math below
local tabH = TAB_H_MAX
local NAV_PAD = 4 -- space above the first row / below the last row
local NAV_DIVIDER_GAP = 6 -- extra vertical space a group divider takes
local HEADER_H = 96
local MARGIN = 8
local NAV_MARGIN = 4 -- the navbar is allowed closer to the top/bottom edges than other UI

local playerGui = LP:WaitForChild("PlayerGui")

local screenGui = UI.new("ScreenGui", {
	Name = "ModularUI_Gui",
	ResetOnSpawn = false,
	DisplayOrder = 50,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})

-- Stage: full screen normally, or a fixed-size "device" when previewing a phone size.
local stage = UI.new("Frame", {
	Name = "Stage",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Parent = screenGui,
})
local stageStroke = UI.new("UIStroke", { Thickness = 2, Enabled = false, Color = Color3.fromRGB(120, 120, 130), Parent = stage })

-- Root: scaled by the user's UI scale setting.
local uiScale = UI.new("UIScale", {})
local root = UI.new("Frame", {
	Name = "Root",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Parent = stage,
})
uiScale.Parent = root

-- Navbar (right edge, vertical, always visible)
local nav = UI.new("Frame", {
	Name = "NavBar",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -MARGIN, 0.5, 0),
	Size = UDim2.fromOffset(NAV_W, 200),
	BorderSizePixel = 0,
	ClipsDescendants = true,
	Parent = root,
})
UI.themed(nav, { BackgroundColor3 = "panel" })
UI.corner(nav, 20)
local navStroke = UI.new("UIStroke", { Thickness = 1, Transparency = 0.3, Parent = nav })
UI.themed(navStroke, { Color = "border" })

local navScroll = UI.new("ScrollingFrame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 0,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	ScrollingDirection = Enum.ScrollingDirection.Y,
	Parent = nav,
})

local indicator = UI.new("Frame", {
	Size = UDim2.new(1, -8, 0, tabH - 4),
	Position = UDim2.new(0, 4, 0, 6),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Visible = false,
	Parent = navScroll,
})
UI.themed(indicator, { BackgroundColor3 = "accent" })
UI.corner(indicator, 14)
local indicatorStroke = UI.new("UIStroke", { Thickness = 1, Transparency = 1, Parent = indicator })
UI.themed(indicatorStroke, { Color = "accent" })

-- Panel (slides in from the right, left of the navbar). Size is set by UI.layout().
local PANEL_OPEN = UDim2.new(1, -(NAV_W + MARGIN * 2), 0.5, 0)
local PANEL_CLOSED = UDim2.new(1, 500, 0.5, 0)

-- The open panel can be dragged anywhere by its header; this is how far it sits from its normal
-- spot (unscaled px, saved as cfg.panelX / cfg.panelY). A "Reset position" button shows while moved.
local panelXOff = tonumber(ctx.cfg.panelX) or 0
local panelYOff = tonumber(ctx.cfg.panelY) or 0
local function panelOpenPos()
	return UDim2.new(1, -(NAV_W + MARGIN * 2) + panelXOff, 0.5, panelYOff)
end
local updateResetBtn = function() end -- set once the reset button exists

local panel = UI.new("Frame", {
	Name = "Panel",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = PANEL_CLOSED,
	Size = UDim2.fromOffset(300, 400),
	BorderSizePixel = 0,
	Visible = false,
	Parent = root,
})
UI.themed(panel, { BackgroundColor3 = "bg" })
UI.corner(panel, 18)
local panelStroke = UI.new("UIStroke", { Thickness = 1, Parent = panel })
UI.themed(panelStroke, { Color = "border" })

local handle = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 6),
	Size = UDim2.fromOffset(34, 4),
	BorderSizePixel = 0,
	Parent = panel,
})
UI.themed(handle, { BackgroundColor3 = "border" })
UI.corner(handle, 2)

local titleLbl = text(panel, {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 16),
	Size = UDim2.new(1, -100, 0, 28),
	Text = "",
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextTruncate = Enum.TextTruncate.AtEnd,
})
UI.themed(titleLbl, { TextColor3 = "text" })

local headerIconHolder = UI.new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, -40, 0, 30),
	Size = UDim2.fromOffset(20, 20),
	BackgroundTransparency = 1,
	Parent = panel,
})
local headerIconName
local function setHeaderIcon(name)
	if headerIconName == name then
		return
	end
	headerIconName = name
	headerIconHolder:ClearAllChildren()
	local ic = name and newIcon(name, 16, headerIconHolder)
	if ic then
		ic.setColor(C.text, false)
	end
end
local function placeHeaderIcon()
	local w = titleLbl.TextBounds.X
	headerIconHolder.Position = UDim2.new(0.5, -(w / 2) - 16, 0, 30)
end

-- Kept for API compatibility; the compact header has no subtitle row.
local subLbl = text(panel, { Visible = false, Text = "" })

local closeBtn = UI.new("TextButton", {
	Position = UDim2.new(0, 10, 0, 16),
	Size = UDim2.fromOffset(30, 30),
	Text = "×",
	Font = Enum.Font.GothamBold,
	TextSize = 20,
	AutoButtonColor = false,
	BorderSizePixel = 0,
	Parent = panel,
})
UI.themed(closeBtn, { BackgroundColor3 = "panel", TextColor3 = "subtext" })
UI.corner(closeBtn, 15)
glyph(closeBtn, "x", 16, nil, "subtext")

-- Search
local searchBar = UI.new("Frame", {
	Position = UDim2.new(0, 10, 0, 50),
	Size = UDim2.new(1, -20, 0, 38),
	BorderSizePixel = 0,
	Parent = panel,
})
UI.themed(searchBar, { BackgroundColor3 = "panel" })
UI.corner(searchBar, 12)
local searchStroke = UI.new("UIStroke", { Thickness = 1, Parent = searchBar })
UI.themed(searchStroke, { Color = "border" })

local searchIconHolder = UI.new("Frame", {
	Position = UDim2.new(0, 8, 0, 0),
	Size = UDim2.new(0, 24, 1, 0),
	BackgroundTransparency = 1,
	Parent = searchBar,
})
glyph(searchIconHolder, "search", 16, nil, "subtext")

local searchBox = UI.new("TextBox", {
	Position = UDim2.new(0, 34, 0, 0),
	Size = UDim2.new(1, -68, 1, 0),
	BackgroundTransparency = 1,
	Text = "",
	PlaceholderText = "Search options…",
	ClearTextOnFocus = false,
	Font = Enum.Font.GothamMedium,
	TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = searchBar,
})
UI.themed(searchBox, { TextColor3 = "text", PlaceholderColor3 = "subtext" })

local clearBtn = UI.new("TextButton", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -6, 0.5, 0),
	Size = UDim2.fromOffset(28, 28),
	Text = "×",
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	Visible = false,
	AutoButtonColor = false,
	BorderSizePixel = 0,
	Parent = searchBar,
})
UI.themed(clearBtn, { BackgroundColor3 = "border", TextColor3 = "text" })
UI.corner(clearBtn, 14)
glyph(clearBtn, "x", 14, nil, "text")

-- Scrolling content
local list = UI.new("ScrollingFrame", {
	Position = UDim2.new(0, 0, 0, HEADER_H),
	Size = UDim2.new(1, 0, 1, -(HEADER_H + 4)),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageTransparency = 0.4,
	CanvasSize = UDim2.new(0, 0, 0, 0),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y,
	Parent = panel,
})
UI.themed(list, { ScrollBarImageColor3 = "accent" })
UI.pad(list, 0, 2, 10, 10, 10)
local listLayout = UI.new("UIListLayout", {
	Padding = UDim.new(0, 6),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = list,
})

----------------------------------------------------------------------
-- Row factory + renderers
----------------------------------------------------------------------
local function makeRow(height, order, idx)
	local holder = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = list,
	})
	local row = UI.new("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.new(0, 20, 0, 0),
		GroupTransparency = 1,
		BorderSizePixel = 0,
		Parent = holder,
	})
	UI.themed(row, { BackgroundColor3 = "panel" })
	UI.corner(row, 14)
	local stroke = UI.new("UIStroke", { Thickness = 1, Transparency = 0.35, Parent = row })
	UI.themed(stroke, { Color = "border" })

	task.delay(math.min(idx, 12) * 0.03, function()
		if row.Parent then
			tween(row, SMOOTH, { GroupTransparency = 0, Position = UDim2.new(0, 0, 0, 0) })
		end
	end)
	return holder, row
end

-- Star "favorite" marker: an outlined star when off, a filled accent star when on. Tap to
-- pin/unpin an option onto the Favorites page.
local function makeFavStar(row, favId)
	local btn = UI.new("TextButton", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(20, 20),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 6,
		Parent = row,
	})
	-- Off: Lucide's outlined star (falls back to a dimmed text star if the icon is missing).
	local outline = lucideOf("star") and newIcon("star", 15, btn) or nil
	local outlineText
	if not outline then
		outlineText = UI.new("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "★",
			TextSize = 16,
			TextTransparency = 0.45,
			Font = Enum.Font.GothamBold,
			ZIndex = 7,
			Parent = btn,
		})
	end
	-- On: a solid star in the accent color.
	local filled = UI.new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "★",
		TextSize = 18,
		Font = Enum.Font.GothamBold,
		TextTransparency = 1,
		ZIndex = 7,
		Parent = btn,
	})

	local function isOn()
		return ctx.cfg.favorites ~= nil and ctx.cfg.favorites[favId] == true
	end
	local function paint(animate)
		local on = isOn()
		filled.TextColor3 = C.accent
		if animate then
			tween(filled, QUICK, { TextTransparency = on and 0 or 1 })
		else
			filled.TextTransparency = on and 0 or 1
		end
		if outline then
			outline.root.Visible = not on
			outline.setColor(C.subtext)
		elseif outlineText then
			outlineText.Visible = not on
			outlineText.TextColor3 = C.subtext
		end
	end
	paint(false)

	onTap(btn, function()
		UI.toggleFavorite(favId)
		paint(true)
	end)
	return btn
end

local function titleBlock(row, def, sub, inset)
	local hasSub = sub and sub ~= ""
	local leftX = 12
	if def.favId then
		makeFavStar(row, def.favId)
		leftX = 34
	end
	local t = text(row, {
		Position = UDim2.new(0, leftX, 0, hasSub and 7 or 0),
		Size = UDim2.new(1, -(leftX + inset), hasSub and 0 or 1, hasSub and 20 or 0),
		Text = def.name or "",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	UI.themed(t, { TextColor3 = "text" })
	if hasSub then
		local s = text(row, {
			Position = UDim2.new(0, leftX, 0, 28),
			Size = UDim2.new(1, -(leftX + inset), 0, 18),
			Text = sub,
			TextSize = 12,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		UI.themed(s, { TextColor3 = "subtext" })
	end
end

-- Full-row invisible button with press feedback
local function pressable(row, onClick)
	local b = UI.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 5,
		Parent = row,
	})
	track(b, b.MouseButton1Down, function()
		tween(row, QUICK, { BackgroundColor3 = C.border })
	end)
	local function release()
		tween(row, QUICK, { BackgroundColor3 = C.panel })
	end
	track(b, b.MouseButton1Up, release)
	track(b, b.MouseLeave, release)
	onTap(b, onClick)
	return b
end

local builders = {}

function builders.toggle(def, sub, order, idx)
	local holder, row = makeRow(sub ~= "" and 54 or 46, order, idx)
	titleBlock(row, def, sub, 64)

	local on = def.get() and true or false
	local trackF = UI.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(46, 26),
		BackgroundColor3 = on and C.accent or C.border,
		BorderSizePixel = 0,
		Parent = row,
	})
	UI.corner(trackF, 13)
	local knob = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = on and UDim2.new(0, 23, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(20, 20),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = trackF,
	})
	UI.corner(knob, 10)

	pressable(row, function()
		on = not on
		def.set(on)
		tween(trackF, QUICK, { BackgroundColor3 = on and C.accent or C.border })
		tween(knob, SPRING, { Position = on and UDim2.new(0, 23, 0.5, 0) or UDim2.new(0, 3, 0.5, 0) })
	end)
end

function builders.button(def, sub, order, idx)
	local holder, row = makeRow(sub ~= "" and 54 or 46, order, idx)
	titleBlock(row, def, sub, 36)
	local arrow = text(row, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(20, 26),
		Text = def.glyph or "›",
		Font = Enum.Font.GothamBold,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	UI.themed(arrow, { TextColor3 = "accent" })
	pressable(row, function()
		if def.run then
			def.run()
		end
	end)
end

function builders.slider(def, sub, order, idx)
	local holder, row = makeRow(68, order, idx)
	titleBlock(row, def, nil, 90)
	local min, max, step = def.min, def.max, def.step or 1
	local fmt = def.format or function(v)
		return tostring(v)
	end
	local value = math.clamp(def.get(), min, max)

	local valLbl = text(row, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 8),
		Size = UDim2.fromOffset(84, 20),
		Text = fmt(value),
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	UI.themed(valLbl, { TextColor3 = "accent" })

	local hit = UI.new("TextButton", {
		Position = UDim2.new(0, 12, 0, 30),
		Size = UDim2.new(1, -24, 0, 32),
		BackgroundTransparency = 1,
		Text = "",
		Parent = row,
	})
	local bar = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 6),
		BackgroundColor3 = C.border,
		BorderSizePixel = 0,
		Parent = hit,
	})
	UI.corner(bar, 3)
	local fill = UI.new("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = C.accent,
		BorderSizePixel = 0,
		Parent = bar,
	})
	UI.corner(fill, 3)
	local knob = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(20, 20),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = bar,
	})
	UI.corner(knob, 10)

	local function visual(v, animate)
		local a = max > min and math.clamp((v - min) / (max - min), 0, 1) or 0
		local info = animate and QUICK or TweenInfo.new(0)
		tween(fill, info, { Size = UDim2.new(a, 0, 1, 0) })
		tween(knob, info, { Position = UDim2.new(a, 0, 0.5, 0) })
	end
	visual(value, false)

	local dragging = false
	local function applyX(x)
		local w = hit.AbsoluteSize.X
		if w <= 0 then
			return
		end
		local a = math.clamp((x - hit.AbsolutePosition.X) / w, 0, 1)
		local v = min + (max - min) * a
		v = math.floor(v / step + 0.5) * step
		v = tonumber(string.format("%.3f", math.clamp(v, min, max)))
		if v ~= value then
			value = v
			valLbl.Text = fmt(v)
			if not def.deferred then
				def.set(v)
			end
		end
		visual(value, true)
	end

	track(hit, hit.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			list.ScrollingEnabled = false
			tween(knob, QUICK, { Size = UDim2.fromOffset(26, 26) })
			applyX(input.Position.X)
		end
	end)
	track(row, UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			applyX(input.Position.X)
		end
	end)
	track(row, UserInputService.InputEnded, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			list.ScrollingEnabled = true
			tween(knob, SPRING, { Size = UDim2.fromOffset(20, 20) })
			if def.deferred then
				def.set(value)
			end
		end
	end)
end

function builders.choice(def, sub, order, idx)
	local holder, row = makeRow(88, order, idx)
	titleBlock(row, def, sub ~= "" and sub or nil, 14)
	local scroller = UI.new("ScrollingFrame", {
		Position = UDim2.new(0, 12, 0, 44),
		Size = UDim2.new(1, -24, 0, 34),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollingDirection = Enum.ScrollingDirection.X,
		Parent = row,
	})
	UI.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Parent = scroller,
	})
	local chips = {}
	local current = def.get()
	local function paint()
		for opt, chip in pairs(chips) do
			local sel = opt == current
			tween(chip, QUICK, {
				BackgroundColor3 = sel and C.accent or C.border,
				TextColor3 = sel and Color3.new(1, 1, 1) or C.subtext,
			})
		end
	end
	for _, opt in ipairs(def.options) do
		local chip = UI.new("TextButton", {
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 0, 30),
			Text = tostring(opt),
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			AutoButtonColor = false,
			BackgroundColor3 = C.border,
			TextColor3 = C.subtext,
			BorderSizePixel = 0,
			Parent = scroller,
		})
		UI.corner(chip, 15)
		UI.pad(chip, 0, 0, 0, 14, 14)
		chips[opt] = chip
		track(chip, chip.Activated, function()
			current = opt
			paint()
			def.set(opt)
		end)
	end
	for opt, chip in pairs(chips) do
		local sel = opt == current
		chip.BackgroundColor3 = sel and C.accent or C.border
		chip.TextColor3 = sel and Color3.new(1, 1, 1) or C.subtext
	end
end

local liveActions = {}

local function paintAction(entry)
	local txt = entry.act.text
	if type(txt) == "function" then
		txt = txt()
	end
	local active = entry.act.active and entry.act.active() or false
	entry.btn.Text = txt
	tween(entry.btn, QUICK, {
		BackgroundColor3 = active and C.accent or C.border,
		TextColor3 = active and Color3.new(1, 1, 1) or C.text,
	})
end

local expandedCards = {}

function UI.hasExpandedCards()
	return next(expandedCards) ~= nil
end

function builders.player_card(def, sub, order, idx)
	local ICON_SIZE = 28
	local ICON_GAP = 8
	local quickCount = def.quickActions and #def.quickActions or 0
	local NAME_ROW_H = 42
	local ICON_ROW_H = 36
	local HEADER_H = NAME_ROW_H + ICON_ROW_H
	local COLS = 3
	local CAT_BTN_H = 44
	local CAT_BTN_GAP = 6
	local TAB_BAR_H = 30
	local TAB_GAP = 6

	-- Lucide icon per quick action: "on" while the action is active (player hidden, muted...).
	local QUICK_ICONS = {
		eye = { on = "eye-off", off = "eye" },
		sound = { on = "volume-x", off = "volume-2" },
		waypoint = { on = "map-pin", off = "map-pin" },
		star = { on = "sparkles", off = "sparkles" },
		camera = { on = "video", off = "video" },
	}

	local cardKey = def.userId
	local wasExpanded = expandedCards[cardKey] or false
	local selectedCatKey = cardKey .. "_cat"
	local selectedCat = expandedCards[selectedCatKey] or 1

	local categories = nil
	for _, qa in ipairs(def.quickActions or {}) do
		if qa.expandsMenu and qa.categories then
			categories = qa.categories
			break
		end
	end

	local function catGridH(catIdx)
		if not categories or not categories[catIdx] then return 0 end
		local n = #categories[catIdx].items
		local r = math.ceil(n / COLS)
		return r * CAT_BTN_H + math.max(0, r - 1) * CAT_BTN_GAP
	end

	local function expandedH()
		if not categories then return HEADER_H + 60 end
		return HEADER_H + TAB_GAP + TAB_BAR_H + TAB_GAP + catGridH(selectedCat) + 10
	end

	local holder, row = makeRow(wasExpanded and expandedH() or HEADER_H, order, idx)
	row.ClipsDescendants = true
	local expanded = wasExpanded

	local avatar = UI.new("ImageLabel", {
		Position = UDim2.fromOffset(10, 7),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = C.border,
		BorderSizePixel = 0,
		Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(def.userId) .. "&w=48&h=48",
		ZIndex = 2,
		Parent = row,
	})
	UI.corner(avatar, 14)

	local nameT = text(row, {
		Position = UDim2.fromOffset(46, 6),
		Size = UDim2.new(1, -56, 0, 16),
		Text = def.name or "",
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 2,
	})
	UI.themed(nameT, { TextColor3 = "text" })

	local userT = text(row, {
		Position = UDim2.fromOffset(46, 23),
		Size = UDim2.new(1, -56, 0, 14),
		Text = def.username or "",
		TextSize = 10,
		ZIndex = 2,
	})
	UI.themed(userT, { TextColor3 = "subtext" })

	local menuFrame = UI.new("Frame", {
		Position = UDim2.new(0, 8, 0, HEADER_H + TAB_GAP),
		Size = UDim2.new(1, -16, 0, 0),
		BackgroundTransparency = 1,
		Visible = wasExpanded,
		ZIndex = 3,
		Parent = row,
	})

	local tabBar = UI.new("Frame", {
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, TAB_BAR_H),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = menuFrame,
	})

	local gridContainer = UI.new("Frame", {
		Position = UDim2.fromOffset(0, TAB_BAR_H + TAB_GAP),
		Size = UDim2.new(1, 0, 0, catGridH(selectedCat)),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = menuFrame,
	})

	local tabBtns = {}

	-- The running pair action on this player lights up in the accent color.
	local gridPaints, activeConn, lastActive = {}, nil, false
	local function currentActionFor()
		local feat = ctx.features
		if not (feat and feat.pairTarget and feat.pairActionId and def.player) then return nil end
		if feat.pairTarget() ~= def.player then return nil end
		return feat.pairActionId()
	end
	local function paintActive(force)
		local id = currentActionFor()
		if id == lastActive and not force then return end
		lastActive = id
		for itemId, p in pairs(gridPaints) do
			local on = itemId == id
			tween(p.btn, QUICK, { BackgroundColor3 = on and C.accent or C.border })
			p.stroke.Enabled = on
			p.label.TextColor3 = on and Color3.new(1, 1, 1) or C.subtext
			if p.icon then
				p.icon.setColor(on and Color3.new(1, 1, 1) or C.text, true)
			else
				p.iconLbl.TextColor3 = on and Color3.new(1, 1, 1) or C.text
			end
		end
	end

	local function renderCatGrid(catIdx)
		for _, ch in ipairs(gridContainer:GetChildren()) do ch:Destroy() end
		table.clear(gridPaints)
		if activeConn then
			activeConn:Disconnect()
			activeConn = nil
		end
		selectedCat = catIdx
		expandedCards[selectedCatKey] = catIdx
		if not categories or not categories[catIdx] then return end
		local cat = categories[catIdx]
		local gh = catGridH(catIdx)
		gridContainer.Size = UDim2.new(1, 0, 0, gh)
		menuFrame.Size = UDim2.new(1, -16, 0, TAB_BAR_H + TAB_GAP + gh)
		if expanded then
			holder.Size = UDim2.new(1, 0, 0, expandedH())
		end
		for ti, tb in ipairs(tabBtns) do
			tb.BackgroundColor3 = ti == catIdx and C.accent or C.border
			tb.TextColor3 = ti == catIdx and Color3.new(1, 1, 1) or C.subtext
		end
		for i, item in ipairs(cat.items) do
			local col = (i - 1) % COLS
			local gridRow = math.floor((i - 1) / COLS)
			local xPos = col * (1 / COLS)
			local xPad = col > 0 and CAT_BTN_GAP / 2 or 0
			local xPadRight = col < COLS - 1 and CAT_BTN_GAP / 2 or 0
			local yPos = gridRow * (CAT_BTN_H + CAT_BTN_GAP)
			local btn = UI.new("TextButton", {
				Position = UDim2.new(xPos, xPad, 0, yPos),
				Size = UDim2.new(1 / COLS, -(xPad + xPadRight), 0, CAT_BTN_H),
				BackgroundColor3 = C.border,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Text = "",
				ZIndex = 5,
				Parent = gridContainer,
			})
			UI.corner(btn, 10)
			local itemIcon = UI.new("TextLabel", {
				Position = UDim2.new(0.5, 0, 0, 4),
				Size = UDim2.new(1, 0, 0, 18),
				AnchorPoint = Vector2.new(0.5, 0),
				BackgroundTransparency = 1,
				Text = item.icon or "",
				TextSize = 15,
				Font = Enum.Font.GothamBold,
				TextColor3 = C.text,
				ZIndex = 6,
				Parent = btn,
			})
			local itemGlyph = glyph(itemIcon, item.icon, 16, C.text)
			local activeStroke = UI.new("UIStroke", { Thickness = 1.5, Enabled = false, Parent = btn })
			UI.themed(activeStroke, { Color = "accent" })
			local itemLabel = UI.new("TextLabel", {
				Position = UDim2.new(0.5, 0, 1, -16),
				Size = UDim2.new(1, -4, 0, 14),
				AnchorPoint = Vector2.new(0.5, 0),
				BackgroundTransparency = 1,
				Text = item.label or "",
				TextSize = 9,
				Font = Enum.Font.GothamBold,
				TextColor3 = C.subtext,
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = 6,
				Parent = btn,
			})
			gridPaints[item.id] = { btn = btn, stroke = activeStroke, label = itemLabel, icon = itemGlyph, iconLbl = itemIcon }
			onTap(btn, function()
				local feat = ctx.features
				if feat and feat.runPairAction and def.player then
					feat.runPairAction(def.player, item.id)
				end
			end)
		end
		paintActive(true)
		-- Actions start, switch and stop on their own (reanimate warming up, the target leaving),
		-- so keep watching while this grid is on screen.
		activeConn = RunService.Heartbeat:Connect(function()
			if not gridContainer:IsDescendantOf(game) then
				activeConn:Disconnect()
				activeConn = nil
				return
			end
			paintActive(false)
		end)
	end

	if categories then
		local tabW = 1 / #categories
		for ci, cat in ipairs(categories) do
			local tb = UI.new("TextButton", {
				Position = UDim2.new((ci - 1) * tabW, ci > 1 and 2 or 0, 0, 0),
				Size = UDim2.new(tabW, ci > 1 and -4 or -2, 1, 0),
				BackgroundColor3 = ci == selectedCat and C.accent or C.border,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Text = cat.name,
				TextSize = 11,
				Font = Enum.Font.GothamBold,
				TextColor3 = ci == selectedCat and Color3.new(1, 1, 1) or C.subtext,
				ZIndex = 5,
				Parent = tabBar,
			})
			UI.corner(tb, 8)
			tabBtns[#tabBtns + 1] = tb
			onTap(tb, function()
				renderCatGrid(ci)
			end)
		end
		renderCatGrid(selectedCat)
	end

	local liveQuickBtns = {}

	local totalIconsW = quickCount * ICON_SIZE + math.max(0, quickCount - 1) * ICON_GAP
	local iconStartX = math.floor((row.AbsoluteSize.X - totalIconsW) / 2)
	if iconStartX < 10 then iconStartX = 10 end

	for i, qa in ipairs(def.quickActions or {}) do
		local xPos = 10 + (i - 1) * (ICON_SIZE + ICON_GAP)
		local isActive = qa.active and qa.active() or false
		local iconSet = QUICK_ICONS[qa.icon] or { on = "?", off = "?" }
		local qBtn = UI.new("TextButton", {
			Position = UDim2.fromOffset(xPos, NAME_ROW_H + (ICON_ROW_H - ICON_SIZE) / 2),
			Size = UDim2.fromOffset(ICON_SIZE, ICON_SIZE),
			BackgroundColor3 = isActive and C.accent or C.border,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = isActive and iconSet.on or iconSet.off,
			TextSize = 14,
			Font = Enum.Font.GothamBold,
			TextColor3 = isActive and Color3.new(1, 1, 1) or C.subtext,
			ZIndex = 4,
			Parent = row,
		})
		UI.corner(qBtn, ICON_SIZE / 2)
		local qIcon = glyph(qBtn, isActive and iconSet.on or iconSet.off, 15,
			isActive and Color3.new(1, 1, 1) or C.subtext)
		local entry = { btn = qBtn, qa = qa, iconSet = iconSet, icon = qIcon }
		liveQuickBtns[#liveQuickBtns + 1] = entry
		if qa.expandsMenu then
			onTap(qBtn, function()
				expanded = not expanded
				expandedCards[cardKey] = expanded or nil
				menuFrame.Visible = expanded
				tween(holder, QUICK, { Size = UDim2.new(1, 0, 0, expanded and expandedH() or HEADER_H) })
			end)
		elseif qa.run then
			onTap(qBtn, function()
				qa.run()
				for _, e in ipairs(liveQuickBtns) do
					local newActive = e.qa.active and e.qa.active() or false
					tween(e.btn, QUICK, {
						BackgroundColor3 = newActive and C.accent or C.border,
					})
					if e.icon then
						e.icon.setName(newActive and e.iconSet.on or e.iconSet.off)
						e.icon.setColor(newActive and Color3.new(1, 1, 1) or C.subtext, true)
					else
						e.btn.Text = newActive and e.iconSet.on or e.iconSet.off
						e.btn.TextColor3 = newActive and Color3.new(1, 1, 1) or C.subtext
					end
				end
			end)
		end
	end

end

function builders.actions(def, sub, order, idx)
	local holder, row = makeRow(54, order, idx)
	local inset = #def.actions * 56 + 12
	titleBlock(row, def, sub, inset)
	for i, act in ipairs(def.actions) do
		local b = UI.new("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -(12 + (#def.actions - i) * 56), 0.5, 0),
			Size = UDim2.fromOffset(50, 34),
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = C.border,
			TextColor3 = C.text,
			BorderSizePixel = 0,
			Parent = row,
		})
		UI.corner(b, 10)
		local entry = { btn = b, act = act }
		liveActions[#liveActions + 1] = entry
		paintAction(entry)
		b.BackgroundColor3 = (act.active and act.active()) and C.accent or C.border
		onTap(b, function()
			act.run()
			for _, e in ipairs(liveActions) do
				if e.btn.Parent then
					paintAction(e)
				end
			end
		end)
	end
end

function builders.segmented(def, sub, order, idx)
	local holder, row = makeRow(40, order, idx)
	local n = #def.options
	local cur = def.get()
	local curIndex = 1
	for i, opt in ipairs(def.options) do
		if opt == cur then
			curIndex = i
		end
	end
	local sel = UI.new("Frame", {
		Position = UDim2.new((curIndex - 1) / n, 3, 0, 3),
		Size = UDim2.new(1 / n, -6, 1, -6),
		BorderSizePixel = 0,
		Parent = row,
	})
	UI.themed(sel, { BackgroundColor3 = "border" })
	UI.corner(sel, 9)
	local buttons = {}
	for i, opt in ipairs(def.options) do
		local b = UI.new("TextButton", {
			Position = UDim2.new((i - 1) / n, 0, 0, 0),
			Size = UDim2.new(1 / n, 0, 1, 0),
			BackgroundTransparency = 1,
			Text = tostring(opt),
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = i == curIndex and C.text or C.subtext,
			Parent = row,
		})
		buttons[i] = b
		onTap(b, function()
			if cur == opt then
				return
			end
			cur = opt
			tween(sel, SMOOTH, { Position = UDim2.new((i - 1) / n, 3, 0, 3) })
			for j, other in ipairs(buttons) do
				tween(other, QUICK, { TextColor3 = j == i and C.text or C.subtext })
			end
			def.set(opt)
		end)
	end
end

function builders.server(def, sub, order, idx)
	local holder, row = makeRow(58, order, idx)
	local t = text(row, {
		Position = UDim2.new(0, 12, 0, 8),
		Size = UDim2.new(1, -90, 0, 20),
		Text = def.name or "",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	UI.themed(t, { TextColor3 = "text" })
	local dot = UI.new("Frame", {
		Position = UDim2.new(0, 12, 0, 37),
		Size = UDim2.fromOffset(7, 7),
		BackgroundColor3 = def.dotColor or C.subtext,
		BorderSizePixel = 0,
		Parent = row,
	})
	UI.corner(dot, 4)
	local m = text(row, {
		Position = UDim2.new(0, 26, 0, 30),
		Size = UDim2.new(1, -104, 0, 20),
		Text = def.meta or "",
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	UI.themed(m, { TextColor3 = "subtext" })
	local join = UI.new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(58, 32),
		Text = def.here and "Here" or "Join",
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		AutoButtonColor = false,
		BackgroundColor3 = def.here and C.border or Color3.fromRGB(244, 244, 248),
		TextColor3 = def.here and C.subtext or Color3.fromRGB(20, 20, 26),
		BorderSizePixel = 0,
		Parent = row,
	})
	UI.corner(join, 16)
	track(join, join.MouseButton1Down, function()
		tween(join, QUICK, { Size = UDim2.fromOffset(54, 30) })
	end)
	local function release()
		tween(join, SPRING, { Size = UDim2.fromOffset(58, 32) })
	end
	track(join, join.MouseButton1Up, release)
	track(join, join.MouseLeave, release)
	onTap(join, function()
		if def.run then
			def.run()
		end
	end)
end

function builders.custom(def, sub, order)
	if def.frame then
		def.frame.LayoutOrder = order
		def.frame.Parent = list
	end
end

function builders.footer(def, sub, order)
	local b = UI.new("TextButton", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Text = def.text or "",
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		Parent = list,
	})
	UI.themed(b, { TextColor3 = "subtext" })
	onTap(b, function()
		if def.run then
			def.run()
		end
	end)
end

function builders.label(def, sub, order, idx)
	local lines = def.text
	if type(lines) == "function" then
		lines = lines()
	end
	local holder, row = makeRow(40, order, idx)
	local t = text(row, {
		Position = UDim2.new(0, 14, 0, 0),
		Size = UDim2.new(1, -28, 1, 0),
		Text = tostring(lines),
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	UI.themed(t, { TextColor3 = "subtext" })
end

-- Free-text row: a title/desc plus an inline TextBox, committing on FocusLost. An optional
-- buttonText/buttonRun pair adds an action button beside the field (e.g. "Wear", "Play").
function builders.input(def, sub, order, idx)
	local hasButton = def.buttonText ~= nil
	local holder, row = makeRow(sub ~= "" and 92 or 84, order, idx)
	titleBlock(row, def, sub, 16)
	local fieldY = sub ~= "" and 50 or 34
	local box = UI.new("TextBox", {
		Position = UDim2.new(0, 12, 0, fieldY),
		Size = UDim2.new(1, (hasButton and -96 or -24), 0, 34),
		Text = tostring((def.get and def.get()) or ""),
		PlaceholderText = def.placeholder or "",
		ClearTextOnFocus = false,
		Font = Enum.Font.GothamMedium,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		BorderSizePixel = 0,
		Parent = row,
	})
	UI.themed(box, { BackgroundColor3 = "border", TextColor3 = "text", PlaceholderColor3 = "subtext" })
	UI.corner(box, 9)
	UI.pad(box, 0, 0, 0, 10, 10)
	track(box, box.FocusLost, function()
		if def.set then
			def.set(box.Text)
		end
	end)
	if hasButton then
		local btn = UI.new("TextButton", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, fieldY),
			Size = UDim2.fromOffset(72, 34),
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			Text = def.buttonText,
			TextColor3 = Color3.new(1, 1, 1),
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Parent = row,
		})
		UI.themed(btn, { BackgroundColor3 = "accent" })
		UI.corner(btn, 9)
		onTap(btn, function()
			if def.buttonRun then
				def.buttonRun(box.Text)
			end
		end)
	end
end

-- A row of tab pills that scrolls sideways when they don't fit. def.options, def.get, def.set;
-- def.key remembers how far the row was scrolled across refreshes.
local tabScroll = {}
function builders.tabs(def, sub, order)
	local holder = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = list,
	})
	local strip = UI.new("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		ScrollBarThickness = 0,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		Parent = holder,
	})
	UI.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = strip,
	})
	UI.pad(strip, 0, 0, 0, 2, 2)
	local cur = def.get()
	for i, opt in ipairs(def.options) do
		local on = opt == cur
		local b = UI.new("TextButton", {
			Size = UDim2.new(0, 0, 0, 30),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = i,
			Text = tostring(opt),
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			AutoButtonColor = false,
			BorderSizePixel = 0,
			Parent = strip,
		})
		UI.pad(b, 0, 0, 0, 14, 14)
		UI.corner(b, 15)
		if on then
			UI.themed(b, { BackgroundColor3 = "accent" })
			b.TextColor3 = Color3.new(1, 1, 1)
		else
			UI.themed(b, { BackgroundColor3 = "border", TextColor3 = "subtext" })
		end
		onTap(b, function()
			if def.key then tabScroll[def.key] = strip.CanvasPosition end
			if opt ~= cur and def.set then
				def.set(opt)
			end
		end)
	end
	if def.key and tabScroll[def.key] then
		local at = tabScroll[def.key]
		task.defer(function()
			if strip.Parent then strip.CanvasPosition = at end
		end)
	end
end

function builders.section(def, sub, order)
	local holder = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = list,
	})
	local t = text(holder, {
		Position = UDim2.new(0, 4, 0, 6),
		Size = UDim2.new(1, -8, 1, -6),
		Text = string.upper(def.name or ""),
		Font = Enum.Font.GothamBold,
		TextSize = 11,
	})
	UI.themed(t, { TextColor3 = "accent" })
end

function builders.settings_back(def, sub, order)
	local holder = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = list,
	})
	local row = UI.new("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BorderSizePixel = 0,
	})
	UI.themed(row, { BackgroundColor3 = "panel" })
	UI.corner(row, 14)
	row.Parent = holder
	local arrow = text(row, {
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(0, 20, 1, 0),
		Text = "\xE2\x97\x80",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	UI.themed(arrow, { TextColor3 = "accent" })
	local titleL = text(row, {
		Position = UDim2.fromOffset(36, 0),
		Size = UDim2.new(1, -48, 1, 0),
		Text = def.name or "Back",
		Font = Enum.Font.GothamBold,
		TextSize = 14,
	})
	UI.themed(titleL, { TextColor3 = "text" })
	local btn = UI.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 5,
		Parent = row,
	})
	track(btn, btn.MouseButton1Down, function()
		tween(row, QUICK, { BackgroundColor3 = C.border })
	end)
	local function release()
		tween(row, QUICK, { BackgroundColor3 = C.panel })
	end
	track(btn, btn.MouseButton1Up, release)
	track(btn, btn.MouseLeave, release)
	if def.run then
		onTap(btn, def.run)
	end
end

function builders.settings_grid(def, sub, order)
	-- Compact two-column cards: small icon top-left, bold title and a dim status line under it,
	-- all left-aligned, on a dark card with a faint outline.
	local cards = def.cards or {}
	local GAP = 6
	local CARD_H = 74
	local PAD = 12
	local rows = math.ceil(#cards / 2)
	local totalH = rows * CARD_H + (rows - 1) * GAP
	local holder = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, totalH),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = list,
	})
	for i, card in ipairs(cards) do
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local cardFrame = UI.new("Frame", {
			Position = UDim2.new(col * 0.5, col == 0 and 0 or (GAP / 2), 0, row * (CARD_H + GAP)),
			Size = UDim2.new(0.5, -(GAP / 2), 0, CARD_H),
			BorderSizePixel = 0,
			ClipsDescendants = true,
		})
		UI.themed(cardFrame, { BackgroundColor3 = "panel" })
		UI.corner(cardFrame, 12)
		local cardStroke = UI.new("UIStroke", { Thickness = 1, Transparency = 0.45, Parent = cardFrame })
		UI.themed(cardStroke, { Color = "border" })
		cardFrame.Parent = holder
		local iconLabel = UI.new("TextLabel", {
			Position = UDim2.fromOffset(PAD, PAD),
			Size = UDim2.fromOffset(16, 16),
			BackgroundTransparency = 1,
			Text = card.icon or "",
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = cardFrame,
		})
		UI.themed(iconLabel, { TextColor3 = "subtext" })
		local ic = glyph(iconLabel, card.icon, 16, nil, "subtext")
		if ic and ic.root then
			-- Pin the icon to the card's top-left corner instead of centring it in its box.
			ic.root.AnchorPoint = Vector2.new(0, 0)
			ic.root.Position = UDim2.fromOffset(0, 0)
		end
		local titleLabel = text(cardFrame, {
			Position = UDim2.fromOffset(PAD, 36),
			Size = UDim2.new(1, -PAD * 2, 0, 16),
			Text = card.name or "",
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		UI.themed(titleLabel, { TextColor3 = "text" })
		local subLabel = text(cardFrame, {
			Position = UDim2.fromOffset(PAD, 52),
			Size = UDim2.new(1, -PAD * 2, 0, 14),
			Text = type(card.subtitle) == "function" and card.subtitle() or (card.subtitle or ""),
			TextSize = 10,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		UI.themed(subLabel, { TextColor3 = "subtext" })
		local btn = UI.new("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 5,
			Parent = cardFrame,
		})
		track(btn, btn.MouseButton1Down, function()
			tween(cardFrame, QUICK, { BackgroundColor3 = C.border })
		end)
		local function release()
			tween(cardFrame, QUICK, { BackgroundColor3 = C.panel })
		end
		track(btn, btn.MouseButton1Up, release)
		track(btn, btn.MouseLeave, release)
		if card.run then
			onTap(btn, card.run)
		end
	end
end

----------------------------------------------------------------------
-- Pages, selection and search
----------------------------------------------------------------------
local pages = {}
local pageById = {}
local tabs = {}
local current = nil
local isOpen = false
local query = ""
local openToken = 0

local function resolve(page)
	local items = page.items
	if type(items) == "function" then
		local ok, res = pcall(items)
		items = ok and res or {}
	end
	return items or {}
end

local function clearList(preserveScroll)
	table.clear(liveActions)
	list.ScrollingEnabled = true
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") and not child:GetAttribute("Persistent") then
			child:Destroy()
		elseif child:IsA("GuiObject") and child:GetAttribute("Persistent") then
			child.Parent = nil
		end
	end
	if not preserveScroll then
		list.CanvasPosition = Vector2.new(0, 0)
	end
end

-- Row types a star can be pinned on (shown on the built-in Favorites page).
local FAVORITABLE = { toggle = true, slider = true, button = true, choice = true }

local function matches(def, page, words)
	local t = def.type
	if t == "section" or t == "label" or t == "segmented" or t == "footer" or t == "server" then
		return false
	end
	local hay = string.lower((def.name or "") .. " " .. (def.desc or "") .. " " .. (def.keywords or "") .. " " .. page.title)
	for _, w in ipairs(words) do
		if not string.find(hay, w, 1, true) then
			return false
		end
	end
	return true
end

local function build(def, sub, order, idx, pageId)
	local fn = builders[def.type]
	if not fn then
		return false
	end
	if pageId and not def.favId and not def.noFav and FAVORITABLE[def.type] and def.name then
		def.favId = pageId .. ":" .. tostring(def.name)
	end
	local ok, err = pcall(fn, def, sub or "", order, idx)
	if not ok then
		warn("[ui] failed to build '" .. tostring(def.name) .. "': " .. tostring(err))
	end
	return ok
end

function UI.refresh(preserveScroll)
	local savedScroll = preserveScroll and list.CanvasPosition or nil
	clearList(preserveScroll)
	local page = pageById[current]
	local order = 0

	if query ~= "" then
		local words = {}
		for w in string.gmatch(query, "%S+") do
			words[#words + 1] = w
		end
		local n = 0
		-- Players and Servers search only their own list. Every other tab searches the commands,
		-- and leaves out Players and Servers.
		local isolated = current == "players" or current == "server"
		for _, p in ipairs(pages) do
			local inScope
			if isolated then
				inScope = p.id == current
			else
				inScope = p.id ~= "players" and p.id ~= "server"
			end
			if p.id ~= "favorites" and inScope then
				for _, def in ipairs(resolve(p)) do
					if matches(def, p, words) then
						n += 1
						order += 1
						local sub = p.title .. (def.desc and (" · " .. def.desc) or "")
						build(def, sub, order, n, p.id)
					end
				end
			end
		end
		titleLbl.Text = "SEARCH"
		setHeaderIcon("search")
		task.defer(placeHeaderIcon)
		subLbl.Text = n .. (n == 1 and " result" or " results")
		if n == 0 then
			builders.label({ text = "Nothing matches “" .. query .. "”" }, "", 1, 1)
		end
		return
	end

	if not page then
		return
	end
	titleLbl.Text = string.upper(page.title)
	setHeaderIcon(page.icon)
	task.defer(placeHeaderIcon)
	subLbl.Text = type(page.subtitle) == "function" and page.subtitle() or (page.subtitle or "")
	local n = 0
	for _, def in ipairs(resolve(page)) do
		-- hidden rows (another tab's commands) are left out of the page, but search,
		-- Favorites and Auto Execute still see them
		if not def.hidden then
			order += 1
			n += 1
			build(def, def.desc, order, n, page.id)
		end
	end
	if savedScroll then
		task.defer(function()
			list.CanvasPosition = savedScroll
		end)
	end
end

local panelW, maxPanelH = 300, 500
local navContentH = 0
local fitToken = 0

-- The panel is a compact card: it grows/shrinks to fit its content (up to maxPanelH).
local function fitPanel(animate)
	-- AbsoluteContentSize is in screen pixels, after the UI scale; the panel's size is set before
	-- it, so convert back or the panel comes out too short (scale < 1) or too tall (scale > 1).
	local want = HEADER_H + listLayout.AbsoluteContentSize.Y / uiScale.Scale + 16
	local size = UDim2.fromOffset(panelW, math.clamp(want, 150, maxPanelH))
	if animate and panel.Visible then
		tween(panel, SMOOTH, { Size = size })
	else
		panel.Size = size
	end
end

ctx.bind(listLayout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
	fitToken += 1
	local t = fitToken
	task.delay(0.05, function()
		if t == fitToken then
			fitPanel(true)
		end
	end)
end)

local function moveIndicator(id, animate)
	local tab = tabs[id]
	if not tab or not tab.y then
		return
	end
	indicator.Visible = true
	local pos = UDim2.new(0, 4, 0, tab.y)
	if animate then
		tween(indicator, SPRING, { Position = pos })
	else
		indicator.Position = pos
	end
end

local function setOpen(open)
	if open == isOpen then
		return
	end
	isOpen = open
	updateResetBtn()
	tween(indicator, QUICK, { BackgroundTransparency = open and 0.78 or 1 })
	tween(indicatorStroke, QUICK, { Transparency = open and 0.2 or 1 })
	openToken += 1
	local token = openToken
	if open then
		local alpha = math.clamp((ctx.cfg.panelTransparency or 0) / 100, 0, 0.9)
		panel.BackgroundTransparency = alpha
		if nav then nav.BackgroundTransparency = alpha end
		panel.Visible = true
		tween(panel, SMOOTH, { Position = panelOpenPos() })
	else
		searchBox:ReleaseFocus()
		local t = tween(panel, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.In), { Position = PANEL_CLOSED })
		t.Completed:Connect(function()
			if token == openToken then
				panel.Visible = false
			end
		end)
	end
end

local function paintTabs()
	for id, tab in pairs(tabs) do
		local active = id == current and isOpen
		local color = active and Color3.new(1, 1, 1) or C.subtext
		if tab.iconObj then
			tab.iconObj.setColor(color, true)
		else
			tween(tab.icon, QUICK, { TextColor3 = color })
		end
	end
end

function UI.close()
	setOpen(false)
	paintTabs()
end

----------------------------------------------------------------------
-- Moving the panel around, and the reset button
----------------------------------------------------------------------
-- Keeps the whole panel on screen (unscaled px). Its right edge normally sits left of the navbar;
-- moved, it may go anywhere from the left edge to the right edge, over the navbar too.
local function clampPanel(x, y, logicalW, logicalH)
	local k = math.max(uiScale.Scale, 0.01)
	local w = logicalW or (root.AbsoluteSize.X / k)
	local h = logicalH or (root.AbsoluteSize.Y / k)
	if not (w and w > 50 and h and h > 50) then
		return x, y
	end
	local limY = math.max(0, (h - panel.Size.Y.Offset) / 2 - MARGIN)
	local minX = math.min(0, MARGIN + panel.Size.X.Offset - w + NAV_W + MARGIN * 2)
	local maxX = NAV_W + MARGIN
	return math.clamp(x, minX, maxX), math.clamp(y, -limY, limY)
end

local function isMoved()
	return math.abs(panelXOff) > 0.5 or math.abs(panelYOff) > 0.5
end

local function savePanelPos()
	ctx.cfg.panelX = math.abs(panelXOff) > 0.5 and math.floor(panelXOff + 0.5) or nil
	ctx.cfg.panelY = math.abs(panelYOff) > 0.5 and math.floor(panelYOff + 0.5) or nil
	ctx.config.autosave()
end

-- Top-right of the screen, just left of the navbar, only while the panel is open and moved.
local resetBtn = UI.new("TextButton", {
	Name = "ResetPanelPosition",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -(NAV_W + MARGIN * 2), 0, MARGIN),
	Size = UDim2.fromOffset(134, 30),
	AutoButtonColor = false,
	Text = "",
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 20,
	Parent = root,
})
UI.themed(resetBtn, { BackgroundColor3 = "panel" })
UI.corner(resetBtn, 15)
local resetStroke = UI.new("UIStroke", { Thickness = 1, Parent = resetBtn })
UI.themed(resetStroke, { Color = "border" })
local resetIconHolder = UI.new("Frame", {
	Position = UDim2.fromOffset(8, 7),
	Size = UDim2.fromOffset(16, 16),
	BackgroundTransparency = 1,
	ZIndex = 21,
	Parent = resetBtn,
})
local resetIcon = lucideOf("rotate-cw") and newIcon("rotate-cw", 14, resetIconHolder) or nil
if resetIcon then
	UI.themed(resetIcon.root, { ImageColor3 = "accent" })
end
local resetLbl = text(resetBtn, {
	Position = UDim2.fromOffset(resetIcon and 28 or 12, 0),
	Size = UDim2.new(1, resetIcon and -34 or -24, 1, 0),
	Text = "Reset position",
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 21,
})
UI.themed(resetLbl, { TextColor3 = "text" })

updateResetBtn = function()
	resetBtn.Visible = isOpen and isMoved()
end

function UI.resetPanelPosition()
	panelXOff, panelYOff = 0, 0
	savePanelPos()
	if isOpen then
		tween(panel, SMOOTH, { Position = panelOpenPos() })
	end
	updateResetBtn()
end

onTap(resetBtn, function()
	UI.resetPanelPosition()
end)

-- Drag strip over the header (right of the close button, above the search bar).
local dragZone = UI.new("TextButton", {
	Name = "PanelDrag",
	Position = UDim2.fromOffset(46, 0),
	Size = UDim2.new(1, -56, 0, 48),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 5,
	Parent = panel,
})
local dragInput, dragStart, dragStartX, dragStartY = nil, Vector2.zero, 0, 0
ctx.bind(dragZone.InputBegan, function(input)
	local t = input.UserInputType
	if isOpen and (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) then
		dragInput = input
		dragStart = Vector2.new(input.Position.X, input.Position.Y)
		dragStartX, dragStartY = panelXOff, panelYOff
	end
end)
ctx.bind(UserInputService.InputChanged, function(input)
	if not dragInput then return end
	if input ~= dragInput and input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
	local k = math.max(uiScale.Scale, 0.01)
	local dx = (input.Position.X - dragStart.X) / k
	local dy = (input.Position.Y - dragStart.Y) / k
	panelXOff, panelYOff = clampPanel(dragStartX + dx, dragStartY + dy)
	panel.Position = panelOpenPos()
	updateResetBtn()
end)
ctx.bind(UserInputService.InputEnded, function(input)
	if not dragInput then return end
	if input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 then
		dragInput = nil
		savePanelPos()
	end
end)

function UI.select(id)
	if not pageById[id] then
		return
	end
	if isOpen and current == id then
		UI.close()
		return
	end
	local changed = current ~= id
	current = id
	ctx.cfg.lastPage = id
	ctx.config.autosave()
	moveIndicator(id, true)
	if changed or not isOpen then
		UI.refresh()
	end
	setOpen(true)
	paintTabs()
end

function UI.currentPage()
	return isOpen and current or nil
end

function UI.isSearching()
	return query ~= ""
end

-- Every on/off toggle on the pages, in page order, as { id = "page:name", page = title, def = def }.
-- Settings and Favorites are always skipped (Settings lists these itself), plus any ids in skip.
function UI.listToggles(skip)
	local out = {}
	for _, p in ipairs(pages) do
		if p.id ~= "settings" and p.id ~= "favorites" and not (skip and skip[p.id]) then
			for _, def in ipairs(resolve(p)) do
				if def.type == "toggle" and type(def.name) == "string" and def.get and def.set then
					out[#out + 1] = { id = p.id .. ":" .. def.name, page = p.title or p.id, def = def }
				end
			end
		end
	end
	return out
end

-- Pins/unpins favId on the Favorites page; returns the new state (true = now favorited).
function UI.toggleFavorite(favId)
	ctx.cfg.favorites = ctx.cfg.favorites or {}
	local now = not (ctx.cfg.favorites[favId] == true)
	ctx.cfg.favorites[favId] = now or nil
	ctx.config.autosave()
	if UI.currentPage() == "favorites" and not UI.isSearching() then
		UI.refresh()
	end
	return now
end

-- Number of group-divider gaps the nav will draw: one per group change, plus one before the chevron.
local function countDividers()
	local n = 1
	local lastGroup
	for _, p in ipairs(pages) do
		if lastGroup ~= nil and (p.group or 0) ~= lastGroup then
			n += 1
		end
		lastGroup = p.group or 0
	end
	return n
end

-- Shrinks row height just enough that every tab fits without the navbar needing to scroll.
local function computeTabH(h)
	local rowCount = #pages + 2 -- brand + chevron
	if rowCount <= 0 then
		return TAB_H_MAX
	end
	local fixed = NAV_PAD * 2 + countDividers() * NAV_DIVIDER_GAP
	local avail = math.max(0, h - NAV_MARGIN * 2 - fixed)
	return math.clamp(math.floor(avail / rowCount), TAB_H_MIN, TAB_H_MAX)
end

local navDividers = {}
local brandBtn, chevronBtn

local function rebuildNav()
	for _, d in ipairs(navDividers) do
		d:Destroy()
	end
	table.clear(navDividers)

	local function divider(y)
		local d = UI.new("Frame", {
			Position = UDim2.new(0, 10, 0, y + NAV_DIVIDER_GAP / 2 - 0.5),
			Size = UDim2.new(1, -20, 0, 1),
			BorderSizePixel = 0,
			Parent = navScroll,
		})
		UI.themed(d, { BackgroundColor3 = "border" })
		navDividers[#navDividers + 1] = d
	end

	local rowSize = UDim2.new(1, -8, 0, tabH - 4)
	local iconSize = math.clamp(tabH - 10, 14, 20)
	local y = NAV_PAD
	brandBtn.Position = UDim2.new(0, 4, 0, y)
	brandBtn.Size = rowSize
	brandBtn.TextSize = math.clamp(tabH - 10, 12, 18)
	y += tabH
	local lastGroup
	for _, p in ipairs(pages) do
		if lastGroup ~= nil and (p.group or 0) ~= lastGroup then
			divider(y)
			y += NAV_DIVIDER_GAP
		end
		lastGroup = p.group or 0
		local tab = tabs[p.id]
		tab.y = y
		tab.button.Position = UDim2.new(0, 4, 0, y)
		tab.button.Size = rowSize
		if tab.iconObj and tab.iconObj.setSize then
			tab.iconObj.setSize(iconSize)
		end
		y += tabH
	end
	divider(y)
	y += NAV_DIVIDER_GAP
	chevronBtn.Position = UDim2.new(0, 4, 0, y)
	chevronBtn.Size = rowSize
	chevronBtn.TextSize = math.clamp(tabH - 6, 16, 24)
	y += tabH

	indicator.Size = rowSize
	navContentH = y + NAV_PAD
	navScroll.CanvasSize = UDim2.new(0, 0, 0, navContentH)
	if current then
		moveIndicator(current, false)
	end
end

function UI.registerPage(def)
	pages[#pages + 1] = def
	pageById[def.id] = def

	local btn = UI.new("TextButton", {
		Size = UDim2.new(1, -8, 0, tabH - 4),
		BackgroundTransparency = 1,
		Text = "",
		Parent = navScroll,
	})
	local holder = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = btn,
	})
	local iconObj = newIcon(def.icon, 20, holder)
	local icon = iconObj and iconObj.root or text(holder, {
		Size = UDim2.fromScale(1, 1),
		Text = def.icon or "•",
		Font = Enum.Font.GothamBold,
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = C.subtext,
	})
	local scale = UI.new("UIScale", { Parent = holder })
	track(btn, btn.MouseButton1Down, function()
		tween(scale, QUICK, { Scale = 0.8 })
	end)
	local function release()
		tween(scale, SPRING, { Scale = 1 })
	end
	track(btn, btn.MouseButton1Up, release)
	track(btn, btn.MouseLeave, release)
	track(btn, btn.Activated, function()
		UI.select(def.id)
	end)
	tabs[def.id] = { button = btn, icon = icon, iconObj = iconObj }
	rebuildNav()
	UI.layout()
end

-- Brand button (top): opens/closes the panel. Chevron (bottom): collapses the navbar off-screen.
brandBtn = UI.new("TextButton", {
	Size = UDim2.new(1, -8, 0, tabH - 4),
	Text = "C",
	Font = Enum.Font.GothamBold,
	TextSize = 18,
	AutoButtonColor = false,
	BorderSizePixel = 0,
	Parent = navScroll,
})
UI.themed(brandBtn, { BackgroundColor3 = "accent" })
brandBtn.TextColor3 = Color3.new(1, 1, 1)
UI.corner(brandBtn, 20)
track(brandBtn, brandBtn.Activated, function()
	if isOpen then
		UI.close()
	elseif pages[1] then
		local remembered = ctx.cfg.lastPage
		UI.select(current or (remembered and pageById[remembered] and remembered) or pages[1].id)
	end
end)

chevronBtn = UI.new("TextButton", {
	Size = UDim2.new(1, -8, 0, tabH - 4),
	BackgroundTransparency = 1,
	Text = "›",
	Font = Enum.Font.GothamBold,
	TextSize = 24,
	Parent = navScroll,
})
UI.themed(chevronBtn, { TextColor3 = "subtext" })

-- Minimized state: a tab attached to the right screen edge. The right part of it sits past the
-- edge, so it reads as a handle sticking out of the screen rather than a floating button.
local SIDE_TAB_W = 22
local SIDE_TAB_H = 84
local SIDE_TAB_SHOWN = UDim2.new(1, 8, 0.5, 0) -- 14 px of the tab visible
local SIDE_TAB_HIDDEN = UDim2.new(1, SIDE_TAB_W + 12, 0.5, 0)

local reopenTab = UI.new("TextButton", {
	Name = "SideTab",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = SIDE_TAB_HIDDEN,
	Size = UDim2.fromOffset(SIDE_TAB_W, SIDE_TAB_H),
	Text = "‹",
	Font = Enum.Font.GothamBold,
	TextSize = 18,
	TextXAlignment = Enum.TextXAlignment.Left,
	AutoButtonColor = false,
	BorderSizePixel = 0,
	Visible = false,
	Parent = root,
})
UI.themed(reopenTab, { BackgroundColor3 = "accent", TextColor3 = "text" })
UI.corner(reopenTab, 12)
UI.pad(reopenTab, 0, 0, 0, 4, 0)

local navCollapsed = false
local function setNavCollapsed(v)
	navCollapsed = v
	if v then
		UI.close()
		tween(nav, SMOOTH, { Position = UDim2.new(1, NAV_W + 24, 0.5, 0) })
		reopenTab.Visible = true
		tween(reopenTab, SMOOTH, { Position = SIDE_TAB_SHOWN })
	else
		tween(nav, SMOOTH, { Position = UDim2.new(1, -MARGIN, 0.5, 0) })
		local t = tween(reopenTab, SMOOTH, { Position = SIDE_TAB_HIDDEN })
		t.Completed:Connect(function()
			if not navCollapsed then
				reopenTab.Visible = false
			end
		end)
	end
end
track(chevronBtn, chevronBtn.Activated, function()
	setNavCollapsed(true)
end)
track(reopenTab, reopenTab.Activated, function()
	setNavCollapsed(false)
end)

----------------------------------------------------------------------
-- Fly up/down controls: shown whenever Fly is on, independent of the panel
----------------------------------------------------------------------
local flyControls = UI.new("Frame", {
	Name = "FlyControls",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0, 16, 1, -16),
	Size = UDim2.fromOffset(52, 112),
	BackgroundTransparency = 1,
	Visible = false,
	Parent = root,
})

local function flyButton(y, iconName, dir)
	local b = UI.new("TextButton", {
		Position = UDim2.new(0, 0, 0, y),
		Size = UDim2.fromOffset(52, 52),
		Text = "",
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Parent = flyControls,
	})
	UI.themed(b, { BackgroundColor3 = "panel" })
	UI.corner(b, 26)
	local stroke = UI.new("UIStroke", { Thickness = 1, Parent = b })
	UI.themed(stroke, { Color = "border" })
	local holder = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1,
		Parent = b,
	})
	local ic = newIcon(iconName, 20, holder)

	local function press()
		ctx.features.setFlyVertical(dir)
		tween(b, QUICK, { BackgroundColor3 = C.accent })
		if ic then
			ic.setColor(Color3.new(1, 1, 1), true)
		end
	end
	local function release()
		ctx.features.setFlyVertical(0)
		tween(b, QUICK, { BackgroundColor3 = C.panel })
		if ic then
			ic.setColor(C.subtext, true)
		end
	end
	track(b, b.MouseButton1Down, press)
	track(b, b.MouseButton1Up, release)
	track(b, b.MouseLeave, release)
	return b
end

flyButton(0, "chevronUp", 1)
flyButton(60, "chevronDown", -1)

function UI.setFlyControlsVisible(v)
	flyControls.Visible = v
	if not v then
		ctx.features.setFlyVertical(0)
	end
end

-- Search wiring
local searchToken = 0
ctx.bind(searchBox:GetPropertyChangedSignal("Text"), function()
	searchToken += 1
	local t = searchToken
	clearBtn.Visible = searchBox.Text ~= ""
	task.delay(0.12, function()
		if t == searchToken then
			query = string.lower((searchBox.Text:gsub("^%s+", ""):gsub("%s+$", "")))
			UI.refresh()
		end
	end)
end)

ctx.bind(searchBox.Focused, function()
	tween(searchStroke, QUICK, { Color = C.accent })
end)
ctx.bind(searchBox.FocusLost, function()
	tween(searchStroke, QUICK, { Color = C.border })
end)
ctx.bind(clearBtn.Activated, function()
	searchBox.Text = ""
end)
ctx.bind(closeBtn.Activated, function()
	UI.close()
end)

-- Desktop shortcut: RightShift toggles the panel
ctx.bind(UserInputService.InputBegan, function(input, processed)
	if processed or input.KeyCode ~= Enum.KeyCode.RightShift then
		return
	end
	if isOpen then
		UI.close()
	elseif pages[1] then
		UI.select(current or pages[1].id)
	end
end)

----------------------------------------------------------------------
-- Toasts
----------------------------------------------------------------------
local toastHolder = UI.new("Frame", {
	Name = "ToastHolder",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 10),
	Size = UDim2.new(0, 280, 0, 240),
	BackgroundTransparency = 1,
	Parent = root,
})
UI.new("UIListLayout", {
	Padding = UDim.new(0, 6),
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = toastHolder,
})

local toastCount = 0
local function dismissToast(toast, holder)
	if not toast or not toast.Parent then return end
	local t = tween(toast, QUICK, { GroupTransparency = 1, Position = UDim2.new(0, 0, 0, -16) })
	t.Completed:Connect(function()
		if holder and holder.Parent then holder:Destroy() end
	end)
end

function UI.notify(title, message, duration)
	if ctx.cfg.notifications == false then return end
	local life = duration or 2.5
	toastCount += 1

	local oldest
	for _, child in ipairs(toastHolder:GetChildren()) do
		if child:IsA("Frame") and (not oldest or child.LayoutOrder < oldest.LayoutOrder) then
			oldest = child
		end
	end
	if oldest and #toastHolder:GetChildren() > 4 then
		oldest:Destroy()
	end

	local holder = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundTransparency = 1,
		LayoutOrder = toastCount,
		Parent = toastHolder,
	})
	local toast = UI.new("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.new(0, 0, 0, -24),
		GroupTransparency = 1,
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		Parent = holder,
	})
	UI.corner(toast, 14)
	UI.new("UIStroke", { Color = C.border, Thickness = 1, Parent = toast })
	UI.new("Frame", {
		Size = UDim2.new(0, 4, 1, 0),
		BackgroundColor3 = C.accent,
		BorderSizePixel = 0,
		Parent = toast,
	})
	text(toast, {
		Position = UDim2.new(0, 16, 0, 8),
		Size = UDim2.new(1, -28, 0, 20),
		Text = title or "Notice",
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = C.text,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	text(toast, {
		Position = UDim2.new(0, 16, 0, 30),
		Size = UDim2.new(1, -28, 0, 20),
		Text = message or "",
		TextSize = 13,
		TextColor3 = C.subtext,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local tapBtn = Instance.new("TextButton")
	tapBtn.Size = UDim2.fromScale(1, 1)
	tapBtn.BackgroundTransparency = 1
	tapBtn.Text = ""
	tapBtn.ZIndex = 10
	tapBtn.Parent = toast
	tapBtn.MouseButton1Click:Connect(function()
		dismissToast(toast, holder)
	end)

	tween(toast, SMOOTH, { GroupTransparency = 0, Position = UDim2.new(0, 0, 0, 0) })
	task.delay(life, function()
		dismissToast(toast, holder)
	end)
end

----------------------------------------------------------------------
-- Status bubble: one persistent pill for long-running work (server join retries).
-- It lives in root with the toasts, so it follows the UI scale, panel layout and device preview.
----------------------------------------------------------------------
local bubbleFrame = UI.new("Frame", {
	Name = "StatusBubble",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 10),
	Size = UDim2.fromOffset(300, 58),
	BackgroundColor3 = C.panel,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 40,
	Parent = root,
})
UI.corner(bubbleFrame, 16)
UI.new("UIStroke", { Color = C.border, Thickness = 1, Parent = bubbleFrame })
UI.new("Frame", {
	Size = UDim2.new(0, 4, 1, 0),
	BackgroundColor3 = C.accent,
	BorderSizePixel = 0,
	ZIndex = 41,
	Parent = bubbleFrame,
})

local bubbleTitle = text(bubbleFrame, {
	Position = UDim2.new(0, 16, 0, 8),
	Size = UDim2.new(1, -106, 0, 20),
	Font = Enum.Font.GothamBold,
	TextSize = 15,
	TextColor3 = C.text,
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 41,
	Text = "",
})
local bubbleDetail = text(bubbleFrame, {
	Position = UDim2.new(0, 16, 0, 30),
	Size = UDim2.new(1, -106, 0, 20),
	TextSize = 13,
	TextColor3 = C.subtext,
	TextTruncate = Enum.TextTruncate.AtEnd,
	ZIndex = 41,
	Text = "",
})

local bubbleCancel = UI.new("TextButton", {
	Name = "Cancel",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -10, 0.5, 0),
	Size = UDim2.fromOffset(80, 30),
	BackgroundColor3 = C.border,
	BorderSizePixel = 0,
	AutoButtonColor = true,
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextColor3 = C.text,
	Text = "Cancel",
	ZIndex = 41,
	Parent = bubbleFrame,
})
UI.corner(bubbleCancel, 10)

local bubbleOnCancel = nil
ctx.bind(bubbleCancel.MouseButton1Click, function()
	local fn = bubbleOnCancel
	bubbleOnCancel = nil
	if fn then
		fn()
	end
end)

-- Show (or replace) the bubble and move the toasts below it. onCancel runs when Cancel is tapped.
function UI.bubbleShow(title, detail, onCancel)
	bubbleTitle.Text = title or ""
	bubbleDetail.Text = detail or ""
	bubbleOnCancel = onCancel
	if not bubbleFrame.Visible then
		bubbleFrame.Visible = true
		tween(toastHolder, SMOOTH, { Position = UDim2.new(0.5, 0, 0, 76) })
	end
end

function UI.bubbleUpdate(detail)
	bubbleDetail.Text = detail or ""
end

function UI.bubbleHide()
	bubbleOnCancel = nil
	if bubbleFrame.Visible then
		bubbleFrame.Visible = false
		tween(toastHolder, SMOOTH, { Position = UDim2.new(0.5, 0, 0, 10) })
	end
end

----------------------------------------------------------------------
-- Responsive layout, UI scale and device preview
----------------------------------------------------------------------
local isOpenRef = function()
	return isOpen
end

function UI.layout()
	local scale = math.clamp(tonumber(ctx.cfg.uiScale) or 1, 0.6, 1.6)
	uiScale.Scale = scale
	root.Size = UDim2.fromScale(1 / scale, 1 / scale)

	local abs = stage.AbsoluteSize
	if abs.X < 50 or abs.Y < 50 then
		local cam = workspace.CurrentCamera
		abs = cam and cam.ViewportSize or Vector2.new(800, 600)
	end
	local w, h = abs.X / scale, abs.Y / scale

	-- Shrink nav rows just enough to avoid the navbar needing to scroll, when space is tight.
	local newTabH = computeTabH(h)
	if newTabH ~= tabH then
		tabH = newTabH
		rebuildNav()
	end

	-- Compact card: up to 320px wide, as tall as its content (max 560 / screen height).
	local avail = w - NAV_W - MARGIN * 3
	panelW = math.floor(math.max(120, math.min(avail, 320)) * math.clamp(tonumber(ctx.cfg.panelW) or 1, 0.5, 1))
	maxPanelH = math.floor(math.min(math.max(160, h - MARGIN * 2) * math.clamp(tonumber(ctx.cfg.panelH) or 1, 0.5, 1), 560))
	fitPanel(false)
	PANEL_CLOSED = UDim2.new(1, panelW + 60, 0.5, 0)
	panelXOff, panelYOff = clampPanel(panelXOff, panelYOff, w, h)
	panel.Position = isOpenRef() and panelOpenPos() or PANEL_CLOSED
	updateResetBtn()

	-- The navbar is allowed almost the full screen height; rows already shrink (down to
	-- TAB_H_MIN) so the full content height should always fit within that.
	local navAvail = math.max(1, h - NAV_MARGIN * 2)
	nav.Size = UDim2.fromOffset(NAV_W, math.max(80, math.min(navContentH, navAvail)))
	toastHolder.Size = UDim2.fromOffset(math.min(300, w - 24), 240)
	bubbleFrame.Size = UDim2.fromOffset(math.min(300, w - 24), 58)
end

-- size = Vector2 to preview that device size inside the screen, nil for full screen
function UI.setPreviewSize(size)
	if size then
		stage.Size = UDim2.fromOffset(size.X, size.Y)
		stage.ClipsDescendants = true
		stage.BackgroundTransparency = 0.35
		stage.BackgroundColor3 = Color3.fromRGB(8, 8, 10)
		stageStroke.Enabled = true
	else
		stage.Size = UDim2.fromScale(1, 1)
		stage.ClipsDescendants = false
		stage.BackgroundTransparency = 1
		stageStroke.Enabled = false
	end
	task.defer(UI.layout)
end

-- The user's UI scale. Absolute sizes (AbsoluteSize, AbsoluteContentSize) inside the panel are
-- this many times their Size offsets; divide by it before feeding one back into a Size.
function UI.getScale()
	local s = uiScale.Scale
	return s > 0 and s or 1
end

function UI.getLogicalSize()
	local s = uiScale.Scale
	return stage.AbsoluteSize / s
end

ctx.bind(stage:GetPropertyChangedSignal("AbsoluteSize"), function()
	UI.layout()
end)
if ctx.previewSize then
	UI.setPreviewSize(ctx.previewSize)
end
UI.layout()

-- Favorites: a built-in page that collects every starred option from every other page.
-- Registered here (not earlier) because UI.layout, which registerPage relies on, must exist first.
UI.registerPage({
	id = "favorites",
	group = 0,
	icon = "star",
	title = "Favorites",
	subtitle = "Pinned options",
	items = function()
		local items = {}
		local favs = ctx.cfg.favorites
		if favs then
			for _, p in ipairs(pages) do
				if p.id ~= "favorites" then
					for _, def in ipairs(resolve(p)) do
						if FAVORITABLE[def.type] and def.name then
							local fid = p.id .. ":" .. tostring(def.name)
							if favs[fid] then
								def.favId = fid
								items[#items + 1] = def
							end
						end
					end
				end
			end
		end
		if #items == 0 then
			items[#items + 1] = {
				type = "label",
				text = "No favorites yet. Tap the ★ on any option to pin it here.",
			}
		end
		return items
	end,
})

----------------------------------------------------------------------
-- Theme + lifecycle
----------------------------------------------------------------------
if ctx.config and ctx.config.onThemeChanged then
	ctx.config.onThemeChanged(function()
		local alive = {}
		for _, e in ipairs(themed) do
			local inst, map = e[1], e[2]
			if inst.Parent then
				local goal = {}
				for prop, key in pairs(map) do
					goal[prop] = C[key]
				end
				tween(inst, TweenInfo.new(0.3), goal)
				alive[#alive + 1] = e
			end
		end
		themed = alive
		if screenGui.Parent then
			paintTabs()
			UI.refresh()
		end
	end)
end
if ctx.config and ctx.config.onTransparencyChanged then
	ctx.config.onTransparencyChanged(function(alpha)
		if panel and panel.Parent then
			tween(panel, TweenInfo.new(0.15), { BackgroundTransparency = alpha })
		end
		if nav and nav.Parent then
			tween(nav, TweenInfo.new(0.15), { BackgroundTransparency = alpha })
		end
	end)
end

UI.screenGui = screenGui
UI.panel = panel
ctx.ui = UI

ctx.onCleanup(function()
	if screenGui and screenGui.Parent then
		screenGui:Destroy()
	end
end)

return UI

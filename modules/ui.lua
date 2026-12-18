-- UI module: mobile-first shell with a vertical navbar on the right, a sliding panel,
-- global search, animated option rows (toggle / slider / button / choice / actions) and toasts.
local ctx = ...
assert(type(ctx) == "table", "modules/ui.lua expected context table")

local C = ctx.C
local TweenService = ctx.services.TweenService
local UserInputService = ctx.services.UserInputService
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
local NAV_W = 60
local TAB_H = 52
local MARGIN = 8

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
	Parent = root,
})
UI.themed(nav, { BackgroundColor3 = "panel" })
UI.corner(nav, 30)
local navStroke = UI.new("UIStroke", { Thickness = 1, Parent = nav })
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
	Size = UDim2.new(1, -12, 0, TAB_H - 6),
	Position = UDim2.new(0, 6, 0, 6),
	BorderSizePixel = 0,
	Visible = false,
	Parent = navScroll,
})
UI.themed(indicator, { BackgroundColor3 = "accent" })
UI.corner(indicator, 22)

-- Panel (slides in from the right, left of the navbar). Size is set by UI.layout().
local PANEL_OPEN = UDim2.new(1, -(NAV_W + MARGIN * 2), 0.5, 0)
local PANEL_CLOSED = UDim2.new(1, 500, 0.5, 0)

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
UI.corner(panel, 22)
local panelStroke = UI.new("UIStroke", { Thickness = 1, Parent = panel })
UI.themed(panelStroke, { Color = "border" })

local titleLbl = text(panel, {
	Position = UDim2.new(0, 18, 0, 12),
	Size = UDim2.new(1, -76, 0, 26),
	Text = "",
	Font = Enum.Font.GothamBold,
	TextSize = 22,
	TextTruncate = Enum.TextTruncate.AtEnd,
})
UI.themed(titleLbl, { TextColor3 = "text" })

local subLbl = text(panel, {
	Position = UDim2.new(0, 18, 0, 40),
	Size = UDim2.new(1, -76, 0, 18),
	Text = "",
	TextSize = 13,
	TextTruncate = Enum.TextTruncate.AtEnd,
})
UI.themed(subLbl, { TextColor3 = "subtext" })

local closeBtn = UI.new("TextButton", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 12),
	Size = UDim2.fromOffset(42, 42),
	Text = "×",
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	AutoButtonColor = false,
	BorderSizePixel = 0,
	Parent = panel,
})
UI.themed(closeBtn, { BackgroundColor3 = "panel", TextColor3 = "subtext" })
UI.corner(closeBtn, 21)

-- Search
local searchBar = UI.new("Frame", {
	Position = UDim2.new(0, 14, 0, 66),
	Size = UDim2.new(1, -28, 0, 46),
	BorderSizePixel = 0,
	Parent = panel,
})
UI.themed(searchBar, { BackgroundColor3 = "panel" })
UI.corner(searchBar, 14)
local searchStroke = UI.new("UIStroke", { Thickness = 1, Parent = searchBar })
UI.themed(searchStroke, { Color = "border" })

local searchIcon = text(searchBar, {
	Position = UDim2.new(0, 12, 0, 0),
	Size = UDim2.new(0, 20, 1, 0),
	Text = "🔍",
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Center,
})

local searchBox = UI.new("TextBox", {
	Position = UDim2.new(0, 38, 0, 0),
	Size = UDim2.new(1, -76, 1, 0),
	BackgroundTransparency = 1,
	Text = "",
	PlaceholderText = "Search options…",
	ClearTextOnFocus = false,
	Font = Enum.Font.GothamMedium,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = searchBar,
})
UI.themed(searchBox, { TextColor3 = "text", PlaceholderColor3 = "subtext" })

local clearBtn = UI.new("TextButton", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.fromOffset(32, 32),
	Text = "×",
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	Visible = false,
	AutoButtonColor = false,
	BorderSizePixel = 0,
	Parent = searchBar,
})
UI.themed(clearBtn, { BackgroundColor3 = "border", TextColor3 = "text" })
UI.corner(clearBtn, 16)

-- Scrolling content
local list = UI.new("ScrollingFrame", {
	Position = UDim2.new(0, 0, 0, 120),
	Size = UDim2.new(1, 0, 1, -128),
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
UI.pad(list, 0, 2, 12, 14, 14)
UI.new("UIListLayout", {
	Padding = UDim.new(0, 8),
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
		Position = UDim2.new(0, 26, 0, 0),
		GroupTransparency = 1,
		BorderSizePixel = 0,
		Parent = holder,
	})
	UI.themed(row, { BackgroundColor3 = "panel" })
	UI.corner(row, 14)
	local stroke = UI.new("UIStroke", { Thickness = 1, Parent = row })
	UI.themed(stroke, { Color = "border" })

	task.delay(math.min(idx, 12) * 0.03, function()
		if row.Parent then
			tween(row, SMOOTH, { GroupTransparency = 0, Position = UDim2.new(0, 0, 0, 0) })
		end
	end)
	return holder, row
end

local function titleBlock(row, def, sub, inset)
	local hasSub = sub and sub ~= ""
	local t = text(row, {
		Position = UDim2.new(0, 14, 0, hasSub and 10 or 0),
		Size = UDim2.new(1, -(14 + inset), hasSub and 0 or 1, hasSub and 22 or 0),
		Text = def.name or "",
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	UI.themed(t, { TextColor3 = "text" })
	if hasSub then
		local s = text(row, {
			Position = UDim2.new(0, 14, 0, 33),
			Size = UDim2.new(1, -(14 + inset), 0, 20),
			Text = sub,
			TextSize = 13,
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
	local holder, row = makeRow(sub ~= "" and 64 or 54, order, idx)
	titleBlock(row, def, sub, 78)

	local on = def.get() and true or false
	local trackF = UI.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(54, 30),
		BackgroundColor3 = on and C.accent or C.border,
		BorderSizePixel = 0,
		Parent = row,
	})
	UI.corner(trackF, 15)
	local knob = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = on and UDim2.new(0, 27, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = trackF,
	})
	UI.corner(knob, 12)

	pressable(row, function()
		on = not on
		def.set(on)
		tween(trackF, QUICK, { BackgroundColor3 = on and C.accent or C.border })
		tween(knob, SPRING, { Position = on and UDim2.new(0, 27, 0.5, 0) or UDim2.new(0, 3, 0.5, 0) })
	end)
end

function builders.button(def, sub, order, idx)
	local holder, row = makeRow(sub ~= "" and 64 or 54, order, idx)
	titleBlock(row, def, sub, 44)
	local arrow = text(row, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(24, 28),
		Text = def.glyph or "›",
		Font = Enum.Font.GothamBold,
		TextSize = 26,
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
	local holder, row = makeRow(84, order, idx)
	titleBlock(row, def, nil, 96)
	local min, max, step = def.min, def.max, def.step or 1
	local fmt = def.format or function(v)
		return tostring(v)
	end
	local value = math.clamp(def.get(), min, max)

	local valLbl = text(row, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.fromOffset(90, 22),
		Text = fmt(value),
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	UI.themed(valLbl, { TextColor3 = "accent" })

	local hit = UI.new("TextButton", {
		Position = UDim2.new(0, 14, 0, 40),
		Size = UDim2.new(1, -28, 0, 36),
		BackgroundTransparency = 1,
		Text = "",
		Parent = row,
	})
	local bar = UI.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 8),
		BackgroundColor3 = C.border,
		BorderSizePixel = 0,
		Parent = hit,
	})
	UI.corner(bar, 4)
	local fill = UI.new("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = C.accent,
		BorderSizePixel = 0,
		Parent = bar,
	})
	UI.corner(fill, 4)
	local knob = UI.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = bar,
	})
	UI.corner(knob, 12)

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
			tween(knob, QUICK, { Size = UDim2.fromOffset(30, 30) })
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
			tween(knob, SPRING, { Size = UDim2.fromOffset(24, 24) })
			if def.deferred then
				def.set(value)
			end
		end
	end)
end

function builders.choice(def, sub, order, idx)
	local holder, row = makeRow(104, order, idx)
	titleBlock(row, def, sub ~= "" and sub or nil, 14)
	local scroller = UI.new("ScrollingFrame", {
		Position = UDim2.new(0, 14, 0, 56),
		Size = UDim2.new(1, -28, 0, 38),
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
			Size = UDim2.new(0, 0, 0, 36),
			Text = tostring(opt),
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			AutoButtonColor = false,
			BackgroundColor3 = C.border,
			TextColor3 = C.subtext,
			BorderSizePixel = 0,
			Parent = scroller,
		})
		UI.corner(chip, 18)
		UI.pad(chip, 0, 0, 0, 16, 16)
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

function builders.actions(def, sub, order, idx)
	local holder, row = makeRow(64, order, idx)
	local inset = #def.actions * 66 + 14
	titleBlock(row, def, sub, inset)
	for i, act in ipairs(def.actions) do
		local b = UI.new("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -(14 + (#def.actions - i) * 66), 0.5, 0),
			Size = UDim2.fromOffset(58, 40),
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = C.border,
			TextColor3 = C.text,
			BorderSizePixel = 0,
			Parent = row,
		})
		UI.corner(b, 12)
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

function builders.label(def, sub, order, idx)
	local lines = def.text
	if type(lines) == "function" then
		lines = lines()
	end
	local holder, row = makeRow(46, order, idx)
	local t = text(row, {
		Position = UDim2.new(0, 14, 0, 0),
		Size = UDim2.new(1, -28, 1, 0),
		Text = tostring(lines),
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	UI.themed(t, { TextColor3 = "subtext" })
end

function builders.section(def, sub, order)
	local holder = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, 28),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = list,
	})
	local t = text(holder, {
		Position = UDim2.new(0, 4, 0, 6),
		Size = UDim2.new(1, -8, 1, -6),
		Text = string.upper(def.name or ""),
		Font = Enum.Font.GothamBold,
		TextSize = 12,
	})
	UI.themed(t, { TextColor3 = "accent" })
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

local function clearList()
	table.clear(liveActions)
	list.ScrollingEnabled = true
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	list.CanvasPosition = Vector2.new(0, 0)
end

local function matches(def, page, words)
	if def.type == "section" or def.type == "label" then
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

local function build(def, sub, order, idx)
	local fn = builders[def.type]
	if not fn then
		return false
	end
	local ok, err = pcall(fn, def, sub or "", order, idx)
	if not ok then
		warn("[ui] failed to build '" .. tostring(def.name) .. "': " .. tostring(err))
	end
	return ok
end

function UI.refresh()
	clearList()
	local page = pageById[current]
	local order = 0

	if query ~= "" then
		local words = {}
		for w in string.gmatch(query, "%S+") do
			words[#words + 1] = w
		end
		local n = 0
		for _, p in ipairs(pages) do
			for _, def in ipairs(resolve(p)) do
				if matches(def, p, words) then
					n += 1
					order += 1
					local sub = p.title .. (def.desc and (" · " .. def.desc) or "")
					build(def, sub, order, n)
				end
			end
		end
		titleLbl.Text = "Search"
		subLbl.Text = n .. (n == 1 and " result" or " results")
		if n == 0 then
			builders.label({ text = "Nothing matches “" .. query .. "”" }, "", 1, 1)
		end
		return
	end

	if not page then
		return
	end
	titleLbl.Text = page.title
	subLbl.Text = page.subtitle or ""
	local n = 0
	for _, def in ipairs(resolve(page)) do
		order += 1
		n += 1
		build(def, def.desc, order, n)
	end
end

local function moveIndicator(i, animate)
	indicator.Visible = true
	local pos = UDim2.new(0, 6, 0, 6 + (i - 1) * TAB_H)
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
	openToken += 1
	local token = openToken
	if open then
		panel.Visible = true
		tween(panel, SMOOTH, { Position = PANEL_OPEN })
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
		tween(tab.icon, QUICK, { TextColor3 = active and Color3.new(1, 1, 1) or C.subtext })
	end
end

function UI.close()
	setOpen(false)
	paintTabs()
end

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
	for i, p in ipairs(pages) do
		if p.id == id then
			moveIndicator(i, true)
		end
	end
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

function UI.registerPage(def)
	pages[#pages + 1] = def
	pageById[def.id] = def
	local i = #pages

	local btn = UI.new("TextButton", {
		Position = UDim2.new(0, 6, 0, 6 + (i - 1) * TAB_H),
		Size = UDim2.new(1, -12, 0, TAB_H - 6),
		BackgroundTransparency = 1,
		Text = "",
		Parent = navScroll,
	})
	local icon = text(btn, {
		Size = UDim2.fromScale(1, 1),
		Text = def.icon or "•",
		Font = Enum.Font.GothamBold,
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = C.subtext,
	})
	local scale = UI.new("UIScale", { Parent = icon })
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
	tabs[def.id] = { button = btn, icon = icon }

	navScroll.CanvasSize = UDim2.new(0, 0, 0, #pages * TAB_H + 12)
	UI.layout()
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
function UI.notify(title, message, duration)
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

	tween(toast, SMOOTH, { GroupTransparency = 0, Position = UDim2.new(0, 0, 0, 0) })
	task.delay(life, function()
		if toast.Parent then
			local t = tween(toast, QUICK, { GroupTransparency = 1, Position = UDim2.new(0, 0, 0, -16) })
			t.Completed:Connect(function()
				if holder.Parent then
					holder:Destroy()
				end
			end)
		end
	end)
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

	-- Panel fills the space left of the navbar (up to 460px on big screens).
	local avail = w - NAV_W - MARGIN * 3
	local pw = math.max(120, math.min(avail, 460)) * math.clamp(tonumber(ctx.cfg.panelW) or 1, 0.5, 1)
	local ph = math.max(200, h - MARGIN * 2) * math.clamp(tonumber(ctx.cfg.panelH) or 1, 0.5, 1)
	ph = math.min(ph, 640)
	panel.Size = UDim2.fromOffset(math.floor(pw), math.floor(ph))
	PANEL_CLOSED = UDim2.new(1, math.floor(pw) + 60, 0.5, 0)
	panel.Position = isOpenRef() and PANEL_OPEN or PANEL_CLOSED

	local contentH = #pages * TAB_H + 12
	nav.Size = UDim2.fromOffset(NAV_W, math.max(80, math.min(contentH, h - MARGIN * 2)))
	toastHolder.Size = UDim2.fromOffset(math.min(300, w - 24), 240)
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

UI.screenGui = screenGui
UI.panel = panel
ctx.ui = UI

ctx.onCleanup(function()
	if screenGui and screenGui.Parent then
		screenGui:Destroy()
	end
end)

return UI

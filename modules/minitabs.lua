-- Shared minimized-tab system. Each tab is independently draggable up/down (X stays locked at the
-- right edge). A quick tap restores its panel. Tabs start below the navbar, stacked vertically;
-- once dragged, each remembers its own Y position.
local ctx = ...
assert(type(ctx) == "table", "modules/minitabs.lua expected context table")

local TweenService = ctx.services.TweenService or game:GetService("TweenService")
local UIS = ctx.services.UserInputService or game:GetService("UserInputService")
local C = ctx.C

local TAB_W = 92
local TAB_H = 26
local GAP = 6
local OFF_X = TAB_W + 60
local DRAG_THRESHOLD = 6

local EASE_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local EASE_IN = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

local PlayerGui = ctx.LP:FindFirstChildOfClass("PlayerGui") or ctx.LP:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "CHILLZ_MiniTabs"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 40
gui.Parent = PlayerGui

local handles = {}
local activeDrag = nil
local stackX = -14

local function defaultStartY()
	local vp = gui.AbsoluteSize
	if vp.Y > 1 then
		return math.floor(vp.Y * 0.55)
	end
	return 380
end

local navRef = nil
local function getNav()
	if navRef and navRef.Parent then return navRef end
	local root = PlayerGui:FindFirstChild("ModularUI_Gui")
	if root then navRef = root:FindFirstChild("NavBar", true) end
	return navRef
end

local function computeX()
	local vp = gui.AbsoluteSize
	if vp.X < 1 then return stackX end
	local nav = getNav()
	if nav and nav.AbsoluteSize.Y > 1 then
		return nav.AbsolutePosition.X - 8 - vp.X
	end
	return -70
end

local function clampY(y)
	local vp = gui.AbsoluteSize
	if vp.Y < 1 then return y end
	return math.clamp(y, 4, math.max(4, vp.Y - TAB_H - 4))
end

local function nextSlotY()
	local y = defaultStartY()
	for _, h in ipairs(handles) do
		if h.shown then
			local bottom = h.posY + TAB_H + GAP
			if bottom > y then y = bottom end
		end
	end
	return y
end

local M = {}

function M.create(def)
	local accent = def.accent or C.accent

	local btn = Instance.new("TextButton")
	btn.Name = "MiniTab_" .. tostring(def.label or "")
	btn.AnchorPoint = Vector2.new(1, 0)
	btn.Size = UDim2.fromOffset(TAB_W, TAB_H)
	btn.Position = UDim2.new(1, OFF_X, 0, defaultStartY())
	btn.BackgroundColor3 = C.bg
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.Visible = false
	btn.Parent = gui
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 13)
	bc.Parent = btn
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.border
	stroke.Thickness = 1
	stroke.Transparency = 0.2
	stroke.Parent = btn

	local iconHolder = Instance.new("Frame")
	iconHolder.Position = UDim2.fromOffset(4, 4)
	iconHolder.Size = UDim2.fromOffset(18, 18)
	iconHolder.BackgroundColor3 = accent
	iconHolder.BorderSizePixel = 0
	iconHolder.Parent = btn
	local ic2 = Instance.new("UICorner")
	ic2.CornerRadius = UDim.new(0, 9)
	ic2.Parent = iconHolder
	if def.iconName and ctx.ui and ctx.ui.newIcon then
		local ic = ctx.ui.newIcon(def.iconName, 11, iconHolder)
		if ic and ic.setColor then
			ic.setColor(C.text, false)
		end
	end

	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Position = UDim2.fromOffset(27, 0)
	lbl.Size = UDim2.new(1, -31, 1, 0)
	lbl.Font = Enum.Font.GothamBold
	lbl.Text = def.label or "Panel"
	lbl.TextColor3 = C.text
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = btn

	local handle = { button = btn, shown = false, onRestore = def.onRestore, posY = defaultStartY() }

	function handle.show()
		if handle.shown then return end
		handle.shown = true
		handles[#handles + 1] = handle
		btn.Visible = true
		stackX = computeX()
		handle.posY = clampY(nextSlotY())
		btn.Position = UDim2.new(1, OFF_X, 0, handle.posY)
		TweenService:Create(btn, EASE_OUT, { Position = UDim2.new(1, stackX, 0, handle.posY) }):Play()
	end

	function handle.hide()
		if not handle.shown then return end
		handle.shown = false
		for i, h in ipairs(handles) do
			if h == handle then
				table.remove(handles, i)
				break
			end
		end
		local out = TweenService:Create(btn, EASE_IN, { Position = UDim2.new(1, OFF_X, 0, handle.posY) })
		out:Play()
		out.Completed:Connect(function()
			if not handle.shown then btn.Visible = false end
		end)
	end

	function handle.destroy()
		handle.hide()
		task.delay(0.25, function()
			if btn then btn:Destroy() end
		end)
	end

	btn.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			activeDrag = { start = inp.Position, startY = handle.posY, moved = false, handle = handle }
		end
	end)

	return handle
end

UIS.InputChanged:Connect(function(inp)
	if not activeDrag then return end
	if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
		local d = inp.Position - activeDrag.start
		if math.abs(d.X) > DRAG_THRESHOLD or math.abs(d.Y) > DRAG_THRESHOLD then
			activeDrag.moved = true
		end
		if activeDrag.moved then
			local newY = clampY(activeDrag.startY + d.Y)
			activeDrag.handle.posY = newY
			activeDrag.handle.button.Position = UDim2.new(1, stackX, 0, newY)
		end
	end
end)

UIS.InputEnded:Connect(function(inp)
	if not activeDrag then return end
	if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
		local drag = activeDrag
		activeDrag = nil
		if not drag.moved and drag.handle.shown and drag.handle.onRestore then
			drag.handle.onRestore()
		end
	end
end)

ctx.miniTabs = M

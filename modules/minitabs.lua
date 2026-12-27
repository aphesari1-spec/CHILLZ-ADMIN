-- Shared minimized-tab stack. Any panel that minimizes creates a tab here; all tabs live in one
-- ScreenGui, stacked vertically under the main menu. The stack is draggable up/down (drag any tab
-- to move them all vertically; the X stays locked); a quick tap on a tab restores its panel.
-- Newly minimized tabs append to the bottom; restoring one slides the rest up to close the gap.
local ctx = ...
assert(type(ctx) == "table", "modules/minitabs.lua expected context table")

local TweenService = ctx.services.TweenService or game:GetService("TweenService")
local UIS = ctx.services.UserInputService or game:GetService("UserInputService")
local C = ctx.C
local WHITE = C.text

local TAB_W = 92
local TAB_H = 26
local GAP = 6
local OFF_X = TAB_W + 60 -- fully off-screen to the right
local DRAG_THRESHOLD = 6 -- px of movement before a press counts as a drag, not a tap

local EASE_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local EASE_IN = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

local gui = Instance.new("ScreenGui")
gui.Name = "CHILLZ_MiniTabs"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 120
gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")

local order = {} -- handles currently shown, top-to-bottom
-- Stack position as an offset from the top-right corner (anchor 1,0). Default sits directly under
-- the main menu navbar; dragging a tab moves the stack up/down only (its X stays locked).
local stackX = -14
local stackY = 120
local activeDrag = nil
local navRef = nil
local userMoved = false -- once the user drags vertically, stop auto-placing under the menu

-- Find the main menu navbar so the tab stack can sit directly under it.
local function getNav()
	if navRef and navRef.Parent then
		return navRef
	end
	local host = (gethui and gethui()) or game:GetService("CoreGui")
	local root = host:FindFirstChild("ModularUI_Gui")
	if root then
		navRef = root:FindFirstChild("NavBar", true)
	end
	return navRef
end

-- Default position: tab stack's right edge under the navbar's right edge, just below its bottom.
local function applyDefault()
	local vp = gui.AbsoluteSize
	if vp.X < 1 then
		return
	end
	local nav = getNav()
	if nav and nav.AbsoluteSize.Y > 1 then
		stackX = (nav.AbsolutePosition.X + nav.AbsoluteSize.X) - vp.X
		stackY = nav.AbsolutePosition.Y + nav.AbsoluteSize.Y + 10
	else
		stackX = -14
		stackY = math.floor(vp.Y * 0.5) + 120
	end
end

local function clampStack()
	local vp = gui.AbsoluteSize
	if vp.X < 1 or vp.Y < 1 then
		return
	end
	stackX = math.clamp(stackX, -(vp.X - 108), 14)
	local n = math.max(#order, 1)
	local stackH = n * TAB_H + (n - 1) * GAP
	stackY = math.clamp(stackY, 4, math.max(4, vp.Y - stackH - 4))
end

local function slotPos(i)
	return UDim2.new(1, stackX, 0, stackY + (i - 1) * (TAB_H + GAP))
end

local function reflow(animate)
	clampStack()
	for i, h in ipairs(order) do
		if animate == false then
			h.button.Position = slotPos(i)
		else
			TweenService:Create(h.button, EASE_OUT, { Position = slotPos(i) }):Play()
		end
	end
end

local M = {}

-- def: { label = string, iconName = string (ctx.ui.newIcon name), accent = Color3, onRestore = fn }
function M.create(def)
	local accent = def.accent or C.accent

	local btn = Instance.new("TextButton")
	btn.Name = "MiniTab_" .. tostring(def.label or "")
	btn.AnchorPoint = Vector2.new(1, 0)
	btn.Size = UDim2.fromOffset(TAB_W, TAB_H)
	btn.Position = UDim2.new(1, OFF_X, 0, stackY)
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
			ic.setColor(WHITE, false)
		end
	end

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(27, 0)
	label.Size = UDim2.new(1, -31, 1, 0)
	label.Font = Enum.Font.GothamBold
	label.Text = def.label or "Panel"
	label.TextColor3 = WHITE
	label.TextSize = 11
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = btn

	local handle = { button = btn, shown = false, onRestore = def.onRestore }

	function handle.show()
		if handle.shown then
			return
		end
		handle.shown = true
		order[#order + 1] = handle
		btn.Visible = true
		if not userMoved then
			applyDefault()
		end
		clampStack()
		btn.Position = UDim2.new(1, OFF_X, 0, stackY + (#order - 1) * (TAB_H + GAP))
		reflow(true)
	end

	function handle.hide()
		if not handle.shown then
			return
		end
		handle.shown = false
		for i, h in ipairs(order) do
			if h == handle then
				table.remove(order, i)
				break
			end
		end
		local out = TweenService:Create(btn, EASE_IN, { Position = UDim2.new(1, OFF_X, 0, btn.Position.Y.Offset) })
		out:Play()
		out.Completed:Connect(function()
			if not handle.shown then
				btn.Visible = false
			end
		end)
		reflow(true)
	end

	function handle.destroy()
		handle.hide()
		task.delay(0.25, function()
			if btn then
				btn:Destroy()
			end
		end)
	end

	-- Press = begin a potential drag of the whole stack; a small press that doesn't move is a tap.
	btn.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			activeDrag = { start = inp.Position, sy = stackY, moved = false, handle = handle }
		end
	end)

	return handle
end

UIS.InputChanged:Connect(function(inp)
	if not activeDrag then
		return
	end
	if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
		local d = inp.Position - activeDrag.start
		if math.abs(d.X) > DRAG_THRESHOLD or math.abs(d.Y) > DRAG_THRESHOLD then
			activeDrag.moved = true
		end
		if math.abs(d.Y) > DRAG_THRESHOLD then
			userMoved = true
		end
		-- Vertical-only: the stack stays locked to its X, it only moves up and down.
		stackY = activeDrag.sy + d.Y
		reflow(false)
	end
end)

UIS.InputEnded:Connect(function(inp)
	if not activeDrag then
		return
	end
	if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
		local drag = activeDrag
		activeDrag = nil
		if not drag.moved and drag.handle.shown and drag.handle.onRestore then
			drag.handle.onRestore()
		else
			reflow(true)
		end
	end
end)

ctx.miniTabs = M

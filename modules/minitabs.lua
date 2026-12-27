-- Shared minimized-tab stack. Any panel that minimizes creates a tab here; all tabs live in one
-- ScreenGui and are stacked vertically down the right edge, near the top. Newly minimized tabs go
-- to the bottom of the stack; when one is restored the tabs below it slide up to close the gap.
local ctx = ...
assert(type(ctx) == "table", "modules/minitabs.lua expected context table")

local TweenService = ctx.services.TweenService or game:GetService("TweenService")
local C = ctx.C
local WHITE = C.text

local TAB_W = 124
local TAB_H = 34
local GAP = 8
local BASE_Y = 64 -- first slot's Y, clear of the game's top bar
local SHOWN_X = 14 -- px of the pill hanging past the right edge (most of it on screen)
local OFF_X = TAB_W + 48 -- fully off-screen to the right

local EASE_OUT = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local EASE_IN = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

local gui = Instance.new("ScreenGui")
gui.Name = "CHILLZ_MiniTabs"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 120
gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")

local order = {} -- handles currently shown, top-to-bottom

local function slotY(i)
	return BASE_Y + (i - 1) * (TAB_H + GAP)
end

local function reflow()
	for i, h in ipairs(order) do
		TweenService:Create(h.button, EASE_OUT, { Position = UDim2.new(1, SHOWN_X, 0, slotY(i)) }):Play()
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
	btn.Position = UDim2.new(1, OFF_X, 0, BASE_Y)
	btn.BackgroundColor3 = C.bg
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.Visible = false
	btn.Parent = gui
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 16)
	bc.Parent = btn
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.border
	stroke.Thickness = 1
	stroke.Transparency = 0.2
	stroke.Parent = btn

	local iconHolder = Instance.new("Frame")
	iconHolder.Position = UDim2.fromOffset(5, 5)
	iconHolder.Size = UDim2.fromOffset(24, 24)
	iconHolder.BackgroundColor3 = accent
	iconHolder.BorderSizePixel = 0
	iconHolder.Parent = btn
	local ic2 = Instance.new("UICorner")
	ic2.CornerRadius = UDim.new(0, 12)
	ic2.Parent = iconHolder
	if def.iconName and ctx.ui and ctx.ui.newIcon then
		local ic = ctx.ui.newIcon(def.iconName, 14, iconHolder)
		if ic and ic.setColor then
			ic.setColor(WHITE, false)
		end
	end

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(35, 0)
	label.Size = UDim2.new(1, -40, 1, 0)
	label.Font = Enum.Font.GothamBold
	label.Text = def.label or "Panel"
	label.TextColor3 = WHITE
	label.TextSize = 12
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
		btn.Position = UDim2.new(1, OFF_X, 0, slotY(#order))
		reflow()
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
		reflow()
	end

	function handle.destroy()
		handle.hide()
		task.delay(0.25, function()
			if btn then
				btn:Destroy()
			end
		end)
	end

	btn.MouseButton1Click:Connect(function()
		if handle.onRestore then
			handle.onRestore()
		end
	end)

	return handle
end

ctx.miniTabs = M

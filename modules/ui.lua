-- UI module: builds core GUI containers, styling helpers, and notifications.
local ctx = ...
assert(type(ctx) == "table", "modules/ui.lua expected context table")

local C = ctx.C
local TweenService = ctx.services.TweenService
local LP = ctx.LP

local UI = {}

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
		CornerRadius = UDim.new(0, radius or 8),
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

function UI.label(parent, text, size, color, bold)
	return UI.new("TextLabel", {
		BackgroundTransparency = 1,
		Text = text or "",
		TextSize = size or 14,
		TextColor3 = color or C.text,
		Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		Size = UDim2.new(1, 0, 0, (size or 14) + 6),
		Parent = parent,
	})
end

function UI.button(parent, text, onClick)
	local btn = UI.new("TextButton", {
		BackgroundColor3 = C.panel,
		Text = text or "Button",
		TextSize = 14,
		TextColor3 = C.text,
		Font = Enum.Font.GothamMedium,
		Size = UDim2.new(1, 0, 0, 34),
		AutoButtonColor = false,
		Parent = parent,
	})
	UI.corner(btn, 6)
	UI.new("UIStroke", {
		Color = C.border,
		Thickness = 1,
		Parent = btn,
	})

	ctx.bind(btn.MouseEnter, function()
		TweenService:Create(btn, TweenInfo.new(0.12), {
			BackgroundColor3 = C.accent,
		}):Play()
	end)

	ctx.bind(btn.MouseLeave, function()
		TweenService:Create(btn, TweenInfo.new(0.12), {
			BackgroundColor3 = C.panel,
		}):Play()
	end)

	if type(onClick) == "function" then
		ctx.bind(btn.MouseButton1Click, function()
			onClick(btn)
		end)
	end

	return btn
end

local playerGui = LP:WaitForChild("PlayerGui")

local screenGui = UI.new("ScreenGui", {
	Name = "ModularUI_Gui",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = playerGui,
})

local rootFrame = UI.new("Frame", {
	Name = "RootPanel",
	Size = UDim2.fromOffset(320, 220),
	Position = UDim2.new(0.5, -160, 0.5, -110),
	BackgroundColor3 = C.bg,
	BorderSizePixel = 0,
	Parent = screenGui,
})
UI.corner(rootFrame, 10)
UI.pad(rootFrame, 12)

UI.new("UIListLayout", {
	Padding = UDim.new(0, 8),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = rootFrame,
})

local toastHolder = UI.new("Frame", {
	Name = "ToastHolder",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -16, 1, -16),
	Size = UDim2.fromOffset(280, 140),
	BackgroundTransparency = 1,
	Parent = screenGui,
})

UI.new("UIListLayout", {
	VerticalAlignment = Enum.VerticalAlignment.Bottom,
	HorizontalAlignment = Enum.HorizontalAlignment.Right,
	Padding = UDim.new(0, 6),
	Parent = toastHolder,
})

function UI.notify(title, message, duration)
	local life = duration or 2.5
	local toast = UI.new("Frame", {
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		Parent = toastHolder,
	})
	UI.corner(toast, 8)
	UI.pad(toast, 8)

	UI.label(toast, title or "Notice", 13, C.accent, true).Position = UDim2.fromOffset(0, 0)
	local body = UI.label(toast, message or "", 12, C.subtext, false)
	body.Position = UDim2.fromOffset(0, 16)

	task.delay(life, function()
		if toast and toast.Parent then
			toast:Destroy()
		end
	end)
end

UI.screenGui = screenGui
UI.rootFrame = rootFrame
ctx.ui = UI

ctx.onCleanup(function()
	if screenGui and screenGui.Parent then
		screenGui:Destroy()
	end
end)

return UI

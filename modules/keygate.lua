-- Key gate: verifies a CHILLZ key before the admin loads.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local ctx = ...
local LP = ctx.LP
local RENDER_URL = "https://chillz-keys.onrender.com"
local LINKVERTISE_URL = "https://link-target.net/8936357/v4LthQO49FUz"
local DISCORD_URL = "https://discord.gg/UramGfszM3"
local SHOP_URL = "https://chillz-admin.mysellauth.com"
local KEY_FILE = "ChillzAdmin/key.txt"
local API = {}

local ACCENT = Color3.fromRGB(90, 220, 160)
local ACCENT_HOVER = Color3.fromRGB(120, 240, 180)
local BG_DARK = Color3.fromRGB(14, 15, 20)
local BG_CARD = Color3.fromRGB(20, 21, 28)
local BG_HEADER = Color3.fromRGB(24, 25, 34)
local BG_INPUT = Color3.fromRGB(12, 13, 18)
local TEXT_MAIN = Color3.fromRGB(230, 235, 250)
local TEXT_DIM = Color3.fromRGB(100, 105, 125)
local TEXT_MUTED = Color3.fromRGB(60, 65, 80)
local RED = Color3.fromRGB(255, 80, 80)
local YELLOW = Color3.fromRGB(255, 180, 50)
local CYAN = Color3.fromRGB(50, 190, 255)
local BORDER = Color3.fromRGB(40, 42, 55)

local function isMobile()
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function getScale()
	local vp = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
	return math.clamp(math.min(vp.X, vp.Y) / 900, 0.7, 1.2)
end

local function tween(obj, dur, props, style, dir)
	TweenService:Create(obj, TweenInfo.new(dur, style or Enum.EasingStyle.Quart, dir or Enum.EasingDirection.Out), props):Play()
end

local function checkServerConfig()
	local branch = ctx.branch or "main"
	local ok, res = pcall(function()
		return game:HttpGet(RENDER_URL .. "/config?branch=" .. HttpService:UrlEncode(branch))
	end)
	if not ok or not res then return false end
	local ok2, parsed = pcall(function() return HttpService:JSONDecode(res) end)
	if not ok2 or not parsed then return false end
	return parsed.key_required == true
end

local function readSaved()
	local ok, data = pcall(function()
		if readfile then return readfile(KEY_FILE) end
		return nil
	end)
	if ok and data and type(data) == "string" and #data > 10 then
		return data:match("^%s*(.-)%s*$")
	end
	return nil
end

local function saveKey(key)
	pcall(function()
		if writefile then
			if makefolder then makefolder("ChillzAdmin") end
			writefile(KEY_FILE, key)
		end
	end)
end

local function getHWID()
	local ok, hwid = pcall(function()
		if gethwid then return gethwid() end
		if getexecutorname and game.PlaceId then
			return HttpService:GenerateGUID(false) .. "-" .. tostring(game.PlaceId)
		end
		return nil
	end)
	if ok and hwid and #hwid > 4 then return hwid end
	local fallback = tostring(LP.UserId) .. "_" .. tostring(game.PlaceId) .. "_" .. tostring(game.JobId):sub(1, 8)
	return fallback
end

local function verifyKey(key)
	local hwid = getHWID()
	local uid = tostring(LP.UserId)
	local url = RENDER_URL .. "/verify?key=" .. HttpService:UrlEncode(key) .. "&hwid=" .. HttpService:UrlEncode(hwid) .. "&user_id=" .. uid
	local ok, res = pcall(function()
		return game:HttpGet(url)
	end)
	if not ok or not res then return false, "network_error" end
	local ok2, parsed = pcall(function() return HttpService:JSONDecode(res) end)
	if not ok2 or not parsed then return false, "parse_error" end
	if parsed.success then return true, "active" end
	return false, parsed.status or "unknown", parsed.message
end

local function openLink()
	pcall(function()
		if setclipboard then setclipboard(LINKVERTISE_URL) end
	end)
	pcall(function()
		if openurl then openurl(LINKVERTISE_URL) end
	end)
end

local function createCheckpoint()
	local hwid = getHWID()
	local uid = tostring(LP.UserId)
	local ok, res = pcall(function()
		local reqFn = (syn and syn.request) or (http and http.request) or http_request or request
		if not reqFn then return nil end
		local r = reqFn({
			Url = RENDER_URL .. "/checkpoint",
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = HttpService:JSONEncode({ hwid = hwid, user_id = uid }),
		})
		return r and r.Body or nil
	end)
	if not ok or not res then return nil, nil end
	local ok2, parsed = pcall(function() return HttpService:JSONDecode(res) end)
	if not ok2 or not parsed or not parsed.success then return nil, nil end
	return parsed.checkpoint_id, parsed.verify_code
end

local function pollCheckpoint(cpId)
	local url = RENDER_URL .. "/checkkey?id=" .. HttpService:UrlEncode(cpId)
	local ok, res = pcall(function() return game:HttpGet(url) end)
	if not ok or not res then return nil end
	local ok2, parsed = pcall(function() return HttpService:JSONDecode(res) end)
	if not ok2 or not parsed then return nil end
	if parsed.success and parsed.key then return parsed.key end
	return nil
end

local function setupDragging(dragHandle, moveTarget)
	local dragging = false
	local dragStart, startPos

	dragHandle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = moveTarget.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if not dragging then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			local delta = input.Position - dragStart
			moveTarget.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end)
end

local function createGateUI()
	local mobile = isMobile()
	local scale = getScale()
	local pad = mobile and 14 or 18
	local cardW = mobile and math.clamp(360 * scale, 300, 400) or 400
	local btnH = mobile and math.clamp(42 * scale, 36, 46) or 44
	local headerH = 50
	local statusH = 44
	local inputH = 42

	-- ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "CZ_KeyGate_" .. HttpService:GenerateGUID(false):sub(1, 8)
	gui.DisplayOrder = 999
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.IgnoreGuiInset = true
	gui.Parent = LP:WaitForChild("PlayerGui")

	-- Blur
	local oldBlur = Lighting:FindFirstChild("CZ_KeyGateBlur")
	if oldBlur then oldBlur:Destroy() end
	local blur = Instance.new("BlurEffect")
	blur.Name = "CZ_KeyGateBlur"
	blur.Size = 0
	blur.Parent = Lighting

	-- === DOOR INTRO: split panels with glow line ===
	local doorHolder = Instance.new("Frame")
	doorHolder.Size = UDim2.fromScale(1, 1)
	doorHolder.BackgroundTransparency = 1
	doorHolder.BorderSizePixel = 0
	doorHolder.Parent = gui

	-- Top half panel
	local doorTop = Instance.new("Frame")
	doorTop.Size = UDim2.fromScale(1, 0.5)
	doorTop.Position = UDim2.fromScale(0, 0)
	doorTop.BackgroundColor3 = BG_DARK
	doorTop.BorderSizePixel = 0
	doorTop.ZIndex = 2
	doorTop.Parent = doorHolder

	-- Bottom half panel
	local doorBot = Instance.new("Frame")
	doorBot.Size = UDim2.fromScale(1, 0.5)
	doorBot.Position = UDim2.fromScale(0, 0.5)
	doorBot.BackgroundColor3 = BG_DARK
	doorBot.BorderSizePixel = 0
	doorBot.ZIndex = 2
	doorBot.Parent = doorHolder

	-- Accent glow line in the center seam
	local glowLine = Instance.new("Frame")
	glowLine.Size = UDim2.new(0, 0, 0, 2)
	glowLine.AnchorPoint = Vector2.new(0.5, 0.5)
	glowLine.Position = UDim2.fromScale(0.5, 0.5)
	glowLine.BackgroundColor3 = ACCENT
	glowLine.BorderSizePixel = 0
	glowLine.ZIndex = 4
	glowLine.Parent = doorHolder

	-- Glow aura behind the line
	local glowAura = Instance.new("Frame")
	glowAura.Size = UDim2.new(0, 0, 0, 20)
	glowAura.AnchorPoint = Vector2.new(0.5, 0.5)
	glowAura.Position = UDim2.fromScale(0.5, 0.5)
	glowAura.BackgroundColor3 = ACCENT
	glowAura.BackgroundTransparency = 0.7
	glowAura.BorderSizePixel = 0
	glowAura.ZIndex = 3
	glowAura.Parent = doorHolder

	-- Title text on door
	local doorTitle = Instance.new("TextLabel")
	doorTitle.Size = UDim2.fromScale(1, 0.1)
	doorTitle.AnchorPoint = Vector2.new(0.5, 0.5)
	doorTitle.Position = UDim2.fromScale(0.5, 0.44)
	doorTitle.BackgroundTransparency = 1
	doorTitle.Text = "CHILLZ ADMIN"
	doorTitle.TextSize = mobile and 28 or 38
	doorTitle.Font = Enum.Font.GothamBlack
	doorTitle.TextColor3 = ACCENT
	doorTitle.TextTransparency = 1
	doorTitle.ZIndex = 5
	doorTitle.Parent = doorHolder

	-- Subtitle on door
	local doorSub = Instance.new("TextLabel")
	doorSub.Size = UDim2.fromScale(1, 0.06)
	doorSub.AnchorPoint = Vector2.new(0.5, 0.5)
	doorSub.Position = UDim2.fromScale(0.5, 0.52)
	doorSub.BackgroundTransparency = 1
	doorSub.Text = "Key System"
	doorSub.TextSize = mobile and 12 or 15
	doorSub.Font = Enum.Font.GothamMedium
	doorSub.TextColor3 = TEXT_DIM
	doorSub.TextTransparency = 1
	doorSub.ZIndex = 5
	doorSub.Parent = doorHolder

	-- Phase 1: blur in + glow line expands from center
	tween(blur, 0.3, { Size = 24 })
	tween(glowLine, 0.5, { Size = UDim2.new(0.6, 0, 0, 2) }, Enum.EasingStyle.Expo)
	tween(glowAura, 0.5, { Size = UDim2.new(0.6, 0, 0, 20) }, Enum.EasingStyle.Expo)
	task.wait(0.3)

	-- Phase 2: title fades in
	tween(doorTitle, 0.4, { TextTransparency = 0 })
	tween(doorSub, 0.4, { TextTransparency = 0 })
	task.wait(0.8)

	-- Phase 3: line expands full width, glow intensifies
	tween(glowLine, 0.3, { Size = UDim2.new(1, 0, 0, 3) })
	tween(glowAura, 0.3, { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 0.5 })
	task.wait(0.35)

	-- Phase 4: top half slides up, bottom half slides down
	tween(doorTop, 0.6, { Position = UDim2.fromScale(0, -0.5) }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	tween(doorBot, 0.6, { Position = UDim2.fromScale(0, 1) }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	tween(doorTitle, 0.3, { TextTransparency = 1 })
	tween(doorSub, 0.3, { TextTransparency = 1 })
	tween(glowLine, 0.4, { BackgroundTransparency = 1 })
	tween(glowAura, 0.4, { BackgroundTransparency = 1 })
	tween(blur, 0.5, { Size = 20 })
	task.wait(0.65)

	-- Cleanup door elements
	pcall(function() doorHolder:Destroy() end)

	-- === END DOOR INTRO ===

	-- Dim overlay
	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.5
	overlay.BorderSizePixel = 0
	overlay.Parent = gui

	-- Container (this gets dragged and animated)
	local container = Instance.new("Frame")
	container.AnchorPoint = Vector2.new(0.5, 0.5)
	container.Position = UDim2.new(0.5, 0, -0.5, 0) -- starts offscreen top
	container.Size = UDim2.fromOffset(cardW, 0)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Parent = overlay

	-- Main card
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = BG_CARD
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.Parent = container
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = BORDER
	cardStroke.Thickness = 1
	cardStroke.Parent = card

	-- Header (draggable)
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, headerH)
	header.BackgroundColor3 = BG_HEADER
	header.BorderSizePixel = 0
	header.Active = true
	header.Parent = card
	-- fix bottom corners (header is top only rounded)
	local headerFix = Instance.new("Frame")
	headerFix.Size = UDim2.new(1, 0, 0, 6)
	headerFix.Position = UDim2.new(0, 0, 1, -6)
	headerFix.BackgroundColor3 = BG_HEADER
	headerFix.BorderSizePixel = 0
	headerFix.Parent = header
	Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

	-- Accent line under header
	local headerLine = Instance.new("Frame")
	headerLine.Size = UDim2.new(1, 0, 0, 1)
	headerLine.Position = UDim2.new(0, 0, 1, 0)
	headerLine.BackgroundColor3 = ACCENT
	headerLine.BackgroundTransparency = 0.6
	headerLine.BorderSizePixel = 0
	headerLine.Parent = header

	-- Title
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -70, 1, 0)
	title.Position = UDim2.fromOffset(pad, 0)
	title.BackgroundTransparency = 1
	title.Text = "CHILLZ ADMIN"
	title.TextSize = mobile and 18 or 22
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = ACCENT
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = header

	-- Close button (top right)
	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.Position = UDim2.new(1, -pad, 0.5, 0)
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.BackgroundColor3 = RED
	closeBtn.BackgroundTransparency = 0.88
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = "X"
	closeBtn.TextSize = 13
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextColor3 = RED
	closeBtn.AutoButtonColor = false
	closeBtn.ZIndex = 10
	closeBtn.Parent = header
	Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)
	closeBtn.MouseEnter:Connect(function() tween(closeBtn, 0.15, { BackgroundTransparency = 0.5 }) end)
	closeBtn.MouseLeave:Connect(function() tween(closeBtn, 0.15, { BackgroundTransparency = 0.88 }) end)

	-- Body container (below header)
	local body = Instance.new("Frame")
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.Parent = card

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	bodyLayout.Padding = UDim.new(0, 8)
	bodyLayout.Parent = body

	local bodyPad = Instance.new("UIPadding")
	bodyPad.PaddingTop = UDim.new(0, 14)
	bodyPad.PaddingBottom = UDim.new(0, pad)
	bodyPad.PaddingLeft = UDim.new(0, pad)
	bodyPad.PaddingRight = UDim.new(0, pad)
	bodyPad.Parent = body

	-- Status bar
	local statusBar = Instance.new("Frame")
	statusBar.Size = UDim2.new(1, 0, 0, statusH)
	statusBar.BackgroundColor3 = BG_DARK
	statusBar.BorderSizePixel = 0
	statusBar.LayoutOrder = 1
	statusBar.Parent = body
	Instance.new("UICorner", statusBar).CornerRadius = UDim.new(0, 8)

	local statusDot = Instance.new("Frame")
	statusDot.Size = UDim2.fromOffset(8, 8)
	statusDot.Position = UDim2.new(0, 12, 0.5, 0)
	statusDot.AnchorPoint = Vector2.new(0, 0.5)
	statusDot.BackgroundColor3 = TEXT_DIM
	statusDot.BorderSizePixel = 0
	statusDot.Parent = statusBar
	Instance.new("UICorner", statusDot).CornerRadius = UDim.new(1, 0)

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, -32, 1, 0)
	statusLabel.Position = UDim2.fromOffset(28, 0)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = "No key detected"
	statusLabel.TextSize = mobile and 12 or 13
	statusLabel.Font = Enum.Font.GothamMedium
	statusLabel.TextColor3 = TEXT_DIM
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.Parent = statusBar

	-- Subtitle
	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, 0, 0, 14)
	subtitle.BackgroundTransparency = 1
	subtitle.Text = "Enter your key to continue"
	subtitle.TextSize = mobile and 10 or 11
	subtitle.Font = Enum.Font.Gotham
	subtitle.TextColor3 = TEXT_MUTED
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.LayoutOrder = 2
	subtitle.Parent = body

	-- Input field
	local inputFrame = Instance.new("Frame")
	inputFrame.Size = UDim2.new(1, 0, 0, inputH)
	inputFrame.BackgroundColor3 = BG_INPUT
	inputFrame.BorderSizePixel = 0
	inputFrame.LayoutOrder = 3
	inputFrame.Parent = body
	Instance.new("UICorner", inputFrame).CornerRadius = UDim.new(0, 8)
	local inputStroke = Instance.new("UIStroke")
	inputStroke.Color = BORDER
	inputStroke.Thickness = 1
	inputStroke.Parent = inputFrame

	local input = Instance.new("TextBox")
	input.Size = UDim2.new(1, -16, 1, 0)
	input.Position = UDim2.fromOffset(8, 0)
	input.BackgroundTransparency = 1
	input.Text = ""
	input.PlaceholderText = "CHILLZ-XXXX-XXXX-XXXX"
	input.PlaceholderColor3 = Color3.fromRGB(55, 58, 75)
	input.TextSize = mobile and 13 or 14
	input.Font = Enum.Font.GothamMedium
	input.TextColor3 = TEXT_MAIN
	input.TextXAlignment = Enum.TextXAlignment.Left
	input.ClearTextOnFocus = false
	input.Parent = inputFrame

	-- focus glow on input
	input.Focused:Connect(function()
		tween(inputStroke, 0.2, { Color = ACCENT, Transparency = 0.3 })
	end)
	input.FocusLost:Connect(function()
		tween(inputStroke, 0.2, { Color = BORDER, Transparency = 0 })
	end)

	-- Button builder
	local function makeButton(text, order, primary)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, 0, 0, btnH)
		btn.BackgroundColor3 = primary and ACCENT or Color3.fromRGB(28, 30, 40)
		btn.BorderSizePixel = 0
		btn.Text = text
		btn.TextSize = mobile and 13 or 14
		btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = primary and BG_DARK or Color3.fromRGB(170, 175, 195)
		btn.AutoButtonColor = false
		btn.LayoutOrder = order
		btn.Parent = body
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
		if not primary then
			local s = Instance.new("UIStroke")
			s.Color = Color3.fromRGB(45, 48, 60)
			s.Thickness = 1
			s.Parent = btn
		end

		local origBg = btn.BackgroundColor3
		local hoverBg = primary and ACCENT_HOVER or Color3.fromRGB(38, 40, 52)
		btn.MouseEnter:Connect(function() tween(btn, 0.15, { BackgroundColor3 = hoverBg }) end)
		btn.MouseLeave:Connect(function() tween(btn, 0.15, { BackgroundColor3 = origBg }) end)
		return btn
	end

	local verifyBtn = makeButton("Verify Key", 4, true)
	local getKeyBtn = makeButton("Get Key (Linkvertise)", 5, false)
	local pasteBtn = nil
	if mobile then
		pasteBtn = makeButton("Paste from Clipboard", 6, false)
	end

	-- Divider
	local divider = Instance.new("Frame")
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.BackgroundColor3 = BORDER
	divider.BorderSizePixel = 0
	divider.LayoutOrder = 7
	divider.Parent = body

	-- Bottom row: Discord | Buy Key
	local bottomRow = Instance.new("Frame")
	bottomRow.Size = UDim2.new(1, 0, 0, 34)
	bottomRow.BackgroundTransparency = 1
	bottomRow.LayoutOrder = 8
	bottomRow.Parent = body

	local bottomLayout = Instance.new("UIListLayout")
	bottomLayout.FillDirection = Enum.FillDirection.Horizontal
	bottomLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bottomLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	bottomLayout.Padding = UDim.new(0, 10)
	bottomLayout.Parent = bottomRow

	local function makeLinkBtn(text, order, color)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.48, 0, 1, 0)
		btn.BackgroundColor3 = Color3.fromRGB(24, 25, 34)
		btn.BorderSizePixel = 0
		btn.Text = text
		btn.TextSize = mobile and 11 or 12
		btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = color
		btn.AutoButtonColor = false
		btn.LayoutOrder = order
		btn.Parent = bottomRow
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
		local s = Instance.new("UIStroke")
		s.Color = Color3.fromRGB(40, 42, 55)
		s.Thickness = 1
		s.Parent = btn
		local hoverC = Color3.fromRGB(34, 36, 48)
		local origC = btn.BackgroundColor3
		btn.MouseEnter:Connect(function() tween(btn, 0.15, { BackgroundColor3 = hoverC }) end)
		btn.MouseLeave:Connect(function() tween(btn, 0.15, { BackgroundColor3 = origC }) end)
		return btn
	end

	local discordBtn = makeLinkBtn("Discord", 1, Color3.fromRGB(114, 137, 218))
	local buyBtn = makeLinkBtn("Buy Key", 2, ACCENT)

	discordBtn.MouseButton1Click:Connect(function()
		pcall(function() if setclipboard then setclipboard(DISCORD_URL) end end)
		pcall(function() if openurl then openurl(DISCORD_URL) end end)
	end)

	buyBtn.MouseButton1Click:Connect(function()
		pcall(function() if setclipboard then setclipboard(SHOP_URL) end end)
		pcall(function() if openurl then openurl(SHOP_URL) end end)
	end)

	-- Footer
	local footer = Instance.new("TextLabel")
	footer.Size = UDim2.new(1, 0, 0, 12)
	footer.BackgroundTransparency = 1
	footer.Text = "chillzadmin.com"
	footer.TextSize = 10
	footer.Font = Enum.Font.Gotham
	footer.TextColor3 = TEXT_MUTED
	footer.LayoutOrder = 9
	footer.Parent = body

	-- Dragging
	setupDragging(header, container)

	-- Slide-in animation
	tween(container, 0.5, { Position = UDim2.new(0.5, 0, 0.45, 0) })

	-- Status helpers
	local spinConn = nil
	local dotsThread = nil

	local function setStatus(state, customText)
		if spinConn then spinConn:Disconnect() spinConn = nil end
		if dotsThread then task.cancel(dotsThread) dotsThread = nil end

		if state == "idle" then
			tween(statusDot, 0.2, { BackgroundColor3 = TEXT_DIM })
			tween(statusLabel, 0.2, { TextColor3 = TEXT_DIM })
			statusLabel.Text = customText or "No key detected"
		elseif state == "verifying" then
			tween(statusDot, 0.2, { BackgroundColor3 = ACCENT })
			tween(statusLabel, 0.2, { TextColor3 = ACCENT })
			statusLabel.Text = "Verifying"
			local dots = { ".", "..", "...", "" }
			local i = 1
			dotsThread = task.spawn(function()
				while statusLabel and statusLabel.Parent do
					statusLabel.Text = "Verifying" .. dots[i]
					i = (i % #dots) + 1
					task.wait(0.4)
				end
			end)
			local angle = 0
			spinConn = RunService.Heartbeat:Connect(function(dt)
				angle = (angle + dt * 300) % 360
				if statusDot and statusDot.Parent then
					statusDot.BackgroundTransparency = 0.3 + 0.4 * math.abs(math.sin(math.rad(angle)))
				end
			end)
		elseif state == "success" then
			tween(statusDot, 0.2, { BackgroundColor3 = ACCENT })
			tween(statusLabel, 0.2, { TextColor3 = ACCENT })
			statusLabel.Text = customText or "Access granted"
			statusDot.BackgroundTransparency = 0
		elseif state == "error" then
			tween(statusDot, 0.2, { BackgroundColor3 = RED })
			tween(statusLabel, 0.2, { TextColor3 = RED })
			statusLabel.Text = customText or "Invalid key"
			statusDot.BackgroundTransparency = 0
		elseif state == "info" then
			tween(statusDot, 0.2, { BackgroundColor3 = CYAN })
			tween(statusLabel, 0.2, { TextColor3 = CYAN })
			statusLabel.Text = customText or ""
			statusDot.BackgroundTransparency = 0
		elseif state == "warn" then
			tween(statusDot, 0.2, { BackgroundColor3 = YELLOW })
			tween(statusLabel, 0.2, { TextColor3 = YELLOW })
			statusLabel.Text = customText or ""
			statusDot.BackgroundTransparency = 0
		end
	end

	-- Close animation helper (reverse door)
	local function animateClose(callback)
		if spinConn then spinConn:Disconnect() end
		if dotsThread then task.cancel(dotsThread) end

		-- Slide card out
		tween(container, 0.3, { Position = UDim2.new(0.5, 0, -0.5, 0) })
		task.wait(0.3)

		-- Reverse doors: two panels slam back together
		local closeHolder = Instance.new("Frame")
		closeHolder.Size = UDim2.fromScale(1, 1)
		closeHolder.BackgroundTransparency = 1
		closeHolder.BorderSizePixel = 0
		closeHolder.ClipsDescendants = true
		closeHolder.Parent = gui

		local cDoorTop = Instance.new("Frame")
		cDoorTop.Size = UDim2.fromScale(1, 1)
		cDoorTop.Position = UDim2.fromScale(0, -1)
		cDoorTop.BackgroundColor3 = BG_DARK
		cDoorTop.BorderSizePixel = 0
		cDoorTop.Parent = closeHolder

		local cDoorBot = Instance.new("Frame")
		cDoorBot.Size = UDim2.fromScale(1, 1)
		cDoorBot.Position = UDim2.fromScale(0, 1)
		cDoorBot.BackgroundColor3 = BG_DARK
		cDoorBot.BorderSizePixel = 0
		cDoorBot.Parent = closeHolder

		-- Doors slam shut
		tween(cDoorTop, 0.4, { Position = UDim2.fromScale(0, 0) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		tween(cDoorBot, 0.4, { Position = UDim2.fromScale(0, 0) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		task.wait(0.45)

		-- Flash the accent line
		local closeLine = Instance.new("Frame")
		closeLine.Size = UDim2.new(1, 0, 0, 3)
		closeLine.AnchorPoint = Vector2.new(0.5, 0.5)
		closeLine.Position = UDim2.fromScale(0.5, 0.5)
		closeLine.BackgroundColor3 = ACCENT
		closeLine.BorderSizePixel = 0
		closeLine.Parent = closeHolder
		task.wait(0.15)

		-- Fade everything out
		tween(cDoorTop, 0.3, { BackgroundTransparency = 1 })
		tween(cDoorBot, 0.3, { BackgroundTransparency = 1 })
		tween(closeLine, 0.3, { BackgroundTransparency = 1 })
		tween(overlay, 0.3, { BackgroundTransparency = 1 })
		tween(blur, 0.3, { Size = 0 })
		task.wait(0.35)

		pcall(function() closeHolder:Destroy() end)
		pcall(function() blur:Destroy() end)
		if callback then callback() end
	end

	return {
		gui = gui,
		input = input,
		verifyBtn = verifyBtn,
		getKeyBtn = getKeyBtn,
		pasteBtn = pasteBtn,
		closeBtn = closeBtn,
		setStatus = setStatus,
		animateClose = animateClose,
	}
end

function API.gate()
	local keyRequired = checkServerConfig()
	if not keyRequired then
		return true
	end

	local saved = readSaved()
	if saved then
		local ok, status = verifyKey(saved)
		if ok then
			return true
		end
	end

	local ui = createGateUI()
	local passed = false
	local closed = false

	ui.closeBtn.MouseButton1Click:Connect(function()
		ui.animateClose(function()
			pcall(function() ui.gui:Destroy() end)
		end)
		closed = true
	end)

	if saved then
		ui.input.Text = saved
	end

	ui.verifyBtn.MouseButton1Click:Connect(function()
		local key = ui.input.Text:match("^%s*(.-)%s*$")
		if not key or #key < 10 then
			ui.setStatus("error", "Please enter a valid key")
			return
		end
		ui.setStatus("verifying")
		ui.verifyBtn.Text = "..."

		task.spawn(function()
			local ok, status, message = verifyKey(key)
			if ok then
				ui.setStatus("success", "Key valid!")
				saveKey(key)
				task.wait(0.8)
				passed = true
				ui.animateClose(function()
					pcall(function() ui.gui:Destroy() end)
				end)
				closed = true
			else
				local msgs = {
					invalid = "Invalid key. Check and try again.",
					expired = "Key has expired. Get a new one.",
					disabled = "Key has been revoked.",
					max_devices = message or "Device limit reached.",
					network_error = "Could not reach server. Try again.",
				}
				ui.setStatus("error", msgs[status] or ("Error: " .. tostring(status)))
			end
			ui.verifyBtn.Text = "Verify Key"
		end)
	end)

	ui.input.FocusLost:Connect(function(enter)
		if enter then
			ui.verifyBtn.MouseButton1Click:Fire()
		end
	end)

	local polling = false
	ui.getKeyBtn.MouseButton1Click:Connect(function()
		if polling then return end
		ui.getKeyBtn.Text = "Creating checkpoint..."
		ui.setStatus("idle", "Preparing...")

		task.spawn(function()
			local cpId, code = createCheckpoint()
			if not cpId or not code then
				ui.setStatus("error", "Could not create checkpoint")
				ui.getKeyBtn.Text = "Get Key (Linkvertise)"
				return
			end

			ui.setStatus("info", "Code: " .. code .. "  |  Enter on webpage")
			ui.getKeyBtn.Text = "Waiting for key..."

			openLink()

			polling = true
			local attempts = 0
			while not closed and attempts < 120 do
				task.wait(3)
				attempts = attempts + 1
				local key = pollCheckpoint(cpId)
				if key then
					ui.input.Text = key
					saveKey(key)
					ui.setStatus("verifying", "Key received! Verifying...")
					task.wait(0.5)
					local ok = verifyKey(key)
					if ok then
						ui.setStatus("success", "Key valid!")
						task.wait(0.8)
						passed = true
						ui.animateClose(function()
							pcall(function() ui.gui:Destroy() end)
						end)
						closed = true
					else
						ui.setStatus("warn", "Key received but verification failed")
					end
					polling = false
					ui.getKeyBtn.Text = "Get Key (Linkvertise)"
					return
				end
			end
			polling = false
			ui.getKeyBtn.Text = "Get Key (Linkvertise)"
			if not closed then
				ui.setStatus("error", "Timed out. Try again.")
			end
		end)
	end)

	if ui.pasteBtn then
		ui.pasteBtn.MouseButton1Click:Connect(function()
			pcall(function()
				if getclipboard then
					local clip = getclipboard()
					if clip and #clip > 5 then
						ui.input.Text = clip
					end
				end
			end)
		end)
	end

	while not closed do
		task.wait(0.1)
	end

	pcall(function() ui.gui:Destroy() end)
	return passed
end

function API.isRequired()
	return checkServerConfig()
end

function API.setRequired()
	return checkServerConfig()
end

return API

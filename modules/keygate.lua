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

local CAPTCHA_POOL = {
	{ name = "Bloxy Cola", id = "rbxassetid://1647059087" },
	{ name = "Dominus", id = "rbxassetid://3845429679" },
	{ name = "Sword", id = "rbxassetid://6969268066" },
	{ name = "Shield", id = "rbxassetid://6969302266" },
	{ name = "Crown", id = "rbxassetid://5134781085" },
	{ name = "Top Hat", id = "rbxassetid://7140796936" },
	{ name = "Guitar", id = "rbxassetid://6969306610" },
	{ name = "Potion", id = "rbxassetid://6969267024" },
	{ name = "Bomb", id = "rbxassetid://6969264543" },
	{ name = "Pizza", id = "rbxassetid://6969272241" },
	{ name = "Cookie", id = "rbxassetid://6969265692" },
	{ name = "Donut", id = "rbxassetid://6969266261" },
	{ name = "Rocket", id = "rbxassetid://6969273670" },
	{ name = "Star", id = "rbxassetid://6969275478" },
	{ name = "Heart", id = "rbxassetid://6969269366" },
	{ name = "Diamond", id = "rbxassetid://6969265948" },
	{ name = "Gem", id = "rbxassetid://6969268780" },
	{ name = "Key", id = "rbxassetid://6969270042" },
}

local function showCaptcha(parentGui, onPass, onFail)
	local pool = {}
	for i, v in ipairs(CAPTCHA_POOL) do pool[i] = v end
	for i = #pool, 2, -1 do
		local j = math.random(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	local chosen = {}
	for i = 1, 6 do chosen[i] = pool[i] end
	local correctIdx = math.random(1, 6)
	local correctItem = chosen[correctIdx]

	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.4
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 8000
	overlay.Parent = parentGui

	local isMobile = UIS.TouchEnabled and not UIS.KeyboardEnabled
	local panelW = isMobile and 300 or 360
	local panelH = isMobile and 340 or 380
	local panel = Instance.new("Frame")
	panel.Size = UDim2.fromOffset(panelW, panelH)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundColor3 = Color3.fromRGB(14, 15, 20)
	panel.BorderSizePixel = 0
	panel.ZIndex = 8001
	panel.Parent = overlay
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 14)
	local ps = Instance.new("UIStroke")
	ps.Color = ACCENT
	ps.Thickness = 1.5
	ps.Parent = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 30)
	title.Position = UDim2.fromOffset(0, 14)
	title.BackgroundTransparency = 1
	title.Text = "Tap the " .. correctItem.name
	title.TextSize = isMobile and 16 or 18
	title.Font = Enum.Font.GothamBold
	title.TextColor3 = ACCENT
	title.ZIndex = 8002
	title.Parent = panel

	local gridTop = 54
	local cols = 3
	local rows = 2
	local gap = isMobile and 8 or 10
	local cellW = math.floor((panelW - gap * (cols + 1)) / cols)
	local cellH = math.floor((panelH - gridTop - 60 - gap * (rows + 1)) / rows)

	for i, item in ipairs(chosen) do
		local row = math.floor((i - 1) / cols)
		local col = (i - 1) % cols
		local x = gap + col * (cellW + gap)
		local y = gridTop + gap + row * (cellH + gap)

		local cell = Instance.new("TextButton")
		cell.Size = UDim2.fromOffset(cellW, cellH)
		cell.Position = UDim2.fromOffset(x, y)
		cell.BackgroundColor3 = Color3.fromRGB(26, 28, 38)
		cell.BorderSizePixel = 0
		cell.Text = ""
		cell.AutoButtonColor = false
		cell.ZIndex = 8002
		cell.Parent = panel
		Instance.new("UICorner", cell).CornerRadius = UDim.new(0, 10)
		local cs = Instance.new("UIStroke")
		cs.Color = Color3.fromRGB(50, 54, 68)
		cs.Thickness = 1.5
		cs.Parent = cell

		local img = Instance.new("ImageLabel")
		img.Size = UDim2.new(1, -16, 1, -16)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.BackgroundTransparency = 1
		img.Image = item.id
		img.ScaleType = Enum.ScaleType.Fit
		img.ZIndex = 8003
		img.Parent = cell

		cell.MouseEnter:Connect(function()
			tween(cs, 0.15, { Color = ACCENT })
		end)
		cell.MouseLeave:Connect(function()
			tween(cs, 0.15, { Color = Color3.fromRGB(50, 54, 68) })
		end)

		cell.MouseButton1Click:Connect(function()
			if item.name == correctItem.name then
				tween(cs, 0.15, { Color = ACCENT })
				tween(cell, 0.15, { BackgroundColor3 = Color3.fromRGB(30, 60, 40) })

				local pass = Instance.new("TextLabel")
				pass.Size = UDim2.new(1, 0, 0, 30)
				pass.Position = UDim2.new(0, 0, 1, -50)
				pass.BackgroundTransparency = 1
				pass.Text = "Verified!"
				pass.TextSize = isMobile and 14 or 16
				pass.Font = Enum.Font.GothamBold
				pass.TextColor3 = ACCENT
				pass.ZIndex = 8002
				pass.Parent = panel

				task.delay(0.6, function()
					pcall(function() overlay:Destroy() end)
					if onPass then onPass() end
				end)
			else
				tween(cs, 0.15, { Color = Color3.fromRGB(255, 80, 80) })
				tween(cell, 0.15, { BackgroundColor3 = Color3.fromRGB(60, 25, 25) })

				local fail = Instance.new("TextLabel")
				fail.Size = UDim2.new(1, 0, 0, 30)
				fail.Position = UDim2.new(0, 0, 1, -50)
				fail.BackgroundTransparency = 1
				fail.Text = "Wrong! Try again..."
				fail.TextSize = isMobile and 14 or 16
				fail.Font = Enum.Font.GothamBold
				fail.TextColor3 = Color3.fromRGB(255, 80, 80)
				fail.ZIndex = 8002
				fail.Parent = panel

				task.delay(1, function()
					pcall(function() overlay:Destroy() end)
					if onFail then onFail() end
				end)
			end
		end)
	end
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

	local execName = "Unknown"
	pcall(function()
		if getexecutorname then execName = getexecutorname() end
	end)
	local deviceStr = mobile and "Mobile" or "PC"
	local rawHWID = getHWID()
	local maskedHWID = rawHWID
	if #rawHWID > 6 then
		maskedHWID = rawHWID:sub(1, 6)
		for _i = 1, math.min(18, #rawHWID - 6) do
			maskedHWID = maskedHWID .. "."
		end
	end

	local thumbUrl = ""
	pcall(function()
		thumbUrl = Players:GetUserThumbnailAsync(LP.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
	end)

	local hdrH = mobile and 38 or 42
	local leftW = 230
	local centerW = mobile and math.clamp(math.floor(340 * scale), 300, 370) or 270
	local rightW = 230
	local panelH = mobile and 320 or 360
	local bottomH = mobile and 40 or 46
	local gap = mobile and 6 or 8
	local totalW = mobile and centerW or (leftW + centerW + rightW + gap * 2)
	local totalH = panelH + gap + bottomH

	local gui = Instance.new("ScreenGui")
	gui.Name = "CZ_KeyGate_" .. HttpService:GenerateGUID(false):sub(1, 8)
	gui.DisplayOrder = 999
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.IgnoreGuiInset = true
	gui.Parent = LP:WaitForChild("PlayerGui")

	local oldBlur = Lighting:FindFirstChild("CZ_KeyGateBlur")
	if oldBlur then oldBlur:Destroy() end
	local blur = Instance.new("BlurEffect")
	blur.Name = "CZ_KeyGateBlur"
	blur.Size = 0
	blur.Parent = Lighting

	pcall(function()
		local dh = Instance.new("Frame")
		dh.Size = UDim2.fromScale(1, 1)
		dh.BackgroundTransparency = 1
		dh.BorderSizePixel = 0
		dh.Parent = gui
		local dTop = Instance.new("Frame")
		dTop.Size = UDim2.fromScale(1, 0.5)
		dTop.Position = UDim2.fromScale(0, 0)
		dTop.BackgroundColor3 = BG_DARK
		dTop.BorderSizePixel = 0
		dTop.Parent = dh
		local dBot = Instance.new("Frame")
		dBot.Size = UDim2.fromScale(1, 0.5)
		dBot.Position = UDim2.fromScale(0, 0.5)
		dBot.BackgroundColor3 = BG_DARK
		dBot.BorderSizePixel = 0
		dBot.Parent = dh
		local gLine = Instance.new("Frame")
		gLine.Size = UDim2.new(0, 0, 0, 2)
		gLine.AnchorPoint = Vector2.new(0.5, 0.5)
		gLine.Position = UDim2.fromScale(0.5, 0.5)
		gLine.BackgroundColor3 = ACCENT
		gLine.BorderSizePixel = 0
		gLine.Parent = dh
		local dTitle = Instance.new("TextLabel")
		dTitle.Size = UDim2.new(1, 0, 0, 40)
		dTitle.AnchorPoint = Vector2.new(0.5, 0.5)
		dTitle.Position = UDim2.fromScale(0.5, 0.46)
		dTitle.BackgroundTransparency = 1
		dTitle.Text = "CHILLZ ADMIN"
		dTitle.TextSize = mobile and 26 or 36
		dTitle.Font = Enum.Font.GothamBlack
		dTitle.TextColor3 = ACCENT
		dTitle.TextTransparency = 1
		dTitle.Parent = dh
		local dSub = Instance.new("TextLabel")
		dSub.Size = UDim2.new(1, 0, 0, 20)
		dSub.AnchorPoint = Vector2.new(0.5, 0.5)
		dSub.Position = UDim2.fromScale(0.5, 0.54)
		dSub.BackgroundTransparency = 1
		dSub.Text = "Key System"
		dSub.TextSize = mobile and 12 or 14
		dSub.Font = Enum.Font.GothamMedium
		dSub.TextColor3 = TEXT_DIM
		dSub.TextTransparency = 1
		dSub.Parent = dh
		tween(blur, 0.3, { Size = 24 })
		TweenService:Create(gLine, TweenInfo.new(0.4, Enum.EasingStyle.Quart), { Size = UDim2.new(0.5, 0, 0, 2) }):Play()
		task.wait(0.25)
		TweenService:Create(dTitle, TweenInfo.new(0.35), { TextTransparency = 0 }):Play()
		TweenService:Create(dSub, TweenInfo.new(0.35), { TextTransparency = 0 }):Play()
		task.wait(0.7)
		TweenService:Create(gLine, TweenInfo.new(0.25), { Size = UDim2.new(1, 0, 0, 3) }):Play()
		task.wait(0.3)
		TweenService:Create(dTop, TweenInfo.new(0.5, Enum.EasingStyle.Quart), { Position = UDim2.fromScale(0, -0.5) }):Play()
		TweenService:Create(dBot, TweenInfo.new(0.5, Enum.EasingStyle.Quart), { Position = UDim2.fromScale(0, 1) }):Play()
		TweenService:Create(dTitle, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
		TweenService:Create(dSub, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
		TweenService:Create(gLine, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(blur, TweenInfo.new(0.4), { Size = 20 }):Play()
		task.wait(0.55)
		dh:Destroy()
	end)

	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.4
	overlay.BorderSizePixel = 0
	overlay.Parent = gui

	local mainHolder = Instance.new("Frame")
	mainHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	mainHolder.Position = UDim2.new(0.5, 0, -0.5, 0)
	mainHolder.Size = UDim2.fromOffset(totalW, totalH)
	mainHolder.BackgroundTransparency = 1
	mainHolder.BorderSizePixel = 0
	mainHolder.Parent = overlay

	local panelRow = Instance.new("Frame")
	panelRow.Size = UDim2.new(1, 0, 0, panelH)
	panelRow.BackgroundTransparency = 1
	panelRow.BorderSizePixel = 0
	panelRow.Parent = mainHolder

	if not mobile then
		local panelLayout = Instance.new("UIListLayout")
		panelLayout.FillDirection = Enum.FillDirection.Horizontal
		panelLayout.Padding = UDim.new(0, gap)
		panelLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		panelLayout.SortOrder = Enum.SortOrder.LayoutOrder
		panelLayout.Parent = panelRow
	end

	local function makePanel(w, title, parent, order, accentTitle)
		local p = Instance.new("Frame")
		p.Size = UDim2.fromOffset(w, panelH)
		p.BackgroundColor3 = BG_CARD
		p.BorderSizePixel = 0
		p.LayoutOrder = order
		p.ClipsDescendants = true
		p.Parent = parent
		Instance.new("UICorner", p).CornerRadius = UDim.new(0, 8)
		local st = Instance.new("UIStroke")
		st.Color = BORDER
		st.Thickness = 1
		st.Parent = p

		local hdr = Instance.new("Frame")
		hdr.Size = UDim2.new(1, 0, 0, hdrH)
		hdr.BackgroundColor3 = BG_HEADER
		hdr.BorderSizePixel = 0
		hdr.Parent = p
		local hdrFix = Instance.new("Frame")
		hdrFix.Size = UDim2.new(1, 0, 0, 6)
		hdrFix.Position = UDim2.new(0, 0, 1, -6)
		hdrFix.BackgroundColor3 = BG_HEADER
		hdrFix.BorderSizePixel = 0
		hdrFix.Parent = hdr
		Instance.new("UICorner", hdr).CornerRadius = UDim.new(0, 8)

		local hdrLine = Instance.new("Frame")
		hdrLine.Size = UDim2.new(1, 0, 0, 1)
		hdrLine.Position = UDim2.new(0, 0, 1, 0)
		hdrLine.BackgroundColor3 = ACCENT
		hdrLine.BackgroundTransparency = 0.7
		hdrLine.BorderSizePixel = 0
		hdrLine.Parent = hdr

		local tl = Instance.new("TextLabel")
		tl.Size = UDim2.new(1, -50, 1, 0)
		tl.Position = UDim2.fromOffset(14, 0)
		tl.BackgroundTransparency = 1
		tl.Text = title
		tl.TextSize = 14
		tl.Font = Enum.Font.GothamBold
		tl.TextColor3 = accentTitle and ACCENT or TEXT_MAIN
		tl.TextXAlignment = Enum.TextXAlignment.Left
		tl.Parent = hdr

		local cl = Instance.new("TextButton")
		cl.Size = UDim2.fromOffset(22, 22)
		cl.Position = UDim2.new(1, -32, 0.5, 0)
		cl.AnchorPoint = Vector2.new(0, 0.5)
		cl.BackgroundColor3 = Color3.fromRGB(50, 52, 65)
		cl.BackgroundTransparency = 0.5
		cl.BorderSizePixel = 0
		cl.Text = "X"
		cl.TextSize = 11
		cl.Font = Enum.Font.GothamBold
		cl.TextColor3 = TEXT_DIM
		cl.AutoButtonColor = false
		cl.Parent = hdr
		Instance.new("UICorner", cl).CornerRadius = UDim.new(1, 0)
		cl.MouseEnter:Connect(function() tween(cl, 0.15, { BackgroundTransparency = 0, TextColor3 = RED }) end)
		cl.MouseLeave:Connect(function() tween(cl, 0.15, { BackgroundTransparency = 0.5, TextColor3 = TEXT_DIM }) end)

		local ct = Instance.new("Frame")
		ct.Size = UDim2.new(1, 0, 1, -hdrH)
		ct.Position = UDim2.fromOffset(0, hdrH)
		ct.BackgroundTransparency = 1
		ct.BorderSizePixel = 0
		ct.Parent = p

		return p, hdr, cl, ct
	end

	local clockConn = nil
	local leftClose = nil
	local rightClose = nil

	-- === LEFT PANEL: User Info ===
	if not mobile then
		local _, leftHdr, lc, leftContent = makePanel(leftW, "User Info", panelRow, 1, false)
		leftClose = lc

		local avatarHolder = Instance.new("Frame")
		avatarHolder.Size = UDim2.fromOffset(80, 80)
		avatarHolder.AnchorPoint = Vector2.new(0.5, 0)
		avatarHolder.Position = UDim2.new(0.5, 0, 0, 16)
		avatarHolder.BackgroundColor3 = Color3.fromRGB(30, 32, 42)
		avatarHolder.BorderSizePixel = 0
		avatarHolder.Parent = leftContent
		Instance.new("UICorner", avatarHolder).CornerRadius = UDim.new(0, 8)
		local avStroke = Instance.new("UIStroke")
		avStroke.Color = ACCENT
		avStroke.Transparency = 0.5
		avStroke.Thickness = 2
		avStroke.Parent = avatarHolder

		if thumbUrl ~= "" then
			local avImg = Instance.new("ImageLabel")
			avImg.Size = UDim2.fromScale(1, 1)
			avImg.BackgroundTransparency = 1
			avImg.Image = thumbUrl
			avImg.ScaleType = Enum.ScaleType.Crop
			avImg.Parent = avatarHolder
			Instance.new("UICorner", avImg).CornerRadius = UDim.new(0, 8)
		end

		local welcomeLabel = Instance.new("TextLabel")
		welcomeLabel.Size = UDim2.new(1, 0, 0, 20)
		welcomeLabel.AnchorPoint = Vector2.new(0.5, 0)
		welcomeLabel.Position = UDim2.new(0.5, 0, 0, 102)
		welcomeLabel.BackgroundTransparency = 1
		welcomeLabel.Text = "Welcome, " .. LP.DisplayName
		welcomeLabel.TextSize = 14
		welcomeLabel.Font = Enum.Font.GothamBold
		welcomeLabel.TextColor3 = TEXT_MAIN
		welcomeLabel.Parent = leftContent

		local function makeSep(parent, yPos)
			local s = Instance.new("Frame")
			s.Size = UDim2.new(0.85, 0, 0, 1)
			s.AnchorPoint = Vector2.new(0.5, 0)
			s.Position = UDim2.new(0.5, 0, 0, yPos)
			s.BackgroundColor3 = BORDER
			s.BorderSizePixel = 0
			s.Parent = parent
		end

		local function makeInfoPair(parent, label, value, yLabel, yValue)
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -24, 0, 13)
			lbl.Position = UDim2.fromOffset(12, yLabel)
			lbl.BackgroundTransparency = 1
			lbl.Text = label
			lbl.TextSize = 10
			lbl.Font = Enum.Font.Gotham
			lbl.TextColor3 = TEXT_DIM
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.Parent = parent

			local val = Instance.new("TextLabel")
			val.Size = UDim2.new(1, -24, 0, 16)
			val.Position = UDim2.fromOffset(12, yValue)
			val.BackgroundTransparency = 1
			val.Text = value
			val.TextSize = 12
			val.Font = Enum.Font.GothamBold
			val.TextColor3 = ACCENT
			val.TextXAlignment = Enum.TextXAlignment.Left
			val.Parent = parent
		end

		makeSep(leftContent, 128)
		makeInfoPair(leftContent, "Executor", execName, 136, 150)
		makeInfoPair(leftContent, "Device", deviceStr, 172, 186)
		makeSep(leftContent, 208)

		local hwidLbl = Instance.new("TextLabel")
		hwidLbl.Size = UDim2.new(1, -24, 0, 13)
		hwidLbl.Position = UDim2.fromOffset(12, 216)
		hwidLbl.BackgroundTransparency = 1
		hwidLbl.Text = "HWID"
		hwidLbl.TextSize = 10
		hwidLbl.Font = Enum.Font.Gotham
		hwidLbl.TextColor3 = TEXT_DIM
		hwidLbl.TextXAlignment = Enum.TextXAlignment.Left
		hwidLbl.Parent = leftContent

		local hwidVal = Instance.new("TextLabel")
		hwidVal.Size = UDim2.new(1, -44, 0, 14)
		hwidVal.Position = UDim2.fromOffset(12, 230)
		hwidVal.BackgroundTransparency = 1
		hwidVal.Text = maskedHWID
		hwidVal.TextSize = 10
		hwidVal.Font = Enum.Font.GothamMedium
		hwidVal.TextColor3 = TEXT_MAIN
		hwidVal.TextXAlignment = Enum.TextXAlignment.Left
		hwidVal.TextTruncate = Enum.TextTruncate.AtEnd
		hwidVal.Parent = leftContent

		local copyHwidBtn = Instance.new("TextButton")
		copyHwidBtn.Size = UDim2.fromOffset(16, 16)
		copyHwidBtn.Position = UDim2.new(1, -28, 0, 229)
		copyHwidBtn.BackgroundTransparency = 1
		copyHwidBtn.BorderSizePixel = 0
		copyHwidBtn.Text = "C"
		copyHwidBtn.TextSize = 10
		copyHwidBtn.Font = Enum.Font.GothamBold
		copyHwidBtn.TextColor3 = TEXT_DIM
		copyHwidBtn.AutoButtonColor = false
		copyHwidBtn.Parent = leftContent
		copyHwidBtn.MouseButton1Click:Connect(function()
			pcall(function() if setclipboard then setclipboard(rawHWID) end end)
			copyHwidBtn.TextColor3 = ACCENT
			task.delay(1, function()
				if copyHwidBtn and copyHwidBtn.Parent then
					copyHwidBtn.TextColor3 = TEXT_DIM
				end
			end)
		end)

		makeSep(leftContent, 252)

		local clockLabel = Instance.new("TextLabel")
		clockLabel.Size = UDim2.new(1, 0, 0, 20)
		clockLabel.AnchorPoint = Vector2.new(0.5, 0)
		clockLabel.Position = UDim2.new(0.5, 0, 0, 264)
		clockLabel.BackgroundTransparency = 1
		clockLabel.Text = ""
		clockLabel.TextSize = 16
		clockLabel.Font = Enum.Font.GothamBold
		clockLabel.TextColor3 = ACCENT
		clockLabel.Parent = leftContent

		local dateLabel = Instance.new("TextLabel")
		dateLabel.Size = UDim2.new(1, 0, 0, 14)
		dateLabel.AnchorPoint = Vector2.new(0.5, 0)
		dateLabel.Position = UDim2.new(0.5, 0, 0, 286)
		dateLabel.BackgroundTransparency = 1
		dateLabel.Text = ""
		dateLabel.TextSize = 11
		dateLabel.Font = Enum.Font.Gotham
		dateLabel.TextColor3 = TEXT_DIM
		dateLabel.Parent = leftContent

		local lastSec = -1
		clockConn = RunService.Heartbeat:Connect(function()
			if not clockLabel or not clockLabel.Parent then
				if clockConn then clockConn:Disconnect() end
				return
			end
			local t = os.date("*t")
			if t.sec == lastSec then return end
			lastSec = t.sec
			local h = t.hour > 12 and (t.hour - 12) or (t.hour == 0 and 12 or t.hour)
			local ap = t.hour >= 12 and "PM" or "AM"
			clockLabel.Text = string.format("%d:%02d:%02d %s", h, t.min, t.sec, ap)
			local months = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
			dateLabel.Text = months[t.month] .. " " .. string.format("%02d", t.day) .. ", " .. t.year
		end)
	end

	-- === CENTER PANEL: Key Entry ===
	local centerPanel, centerHdr, centerClose, centerContent = makePanel(centerW, "CHILLZ ADMIN", panelRow, 2, true)
	if mobile then
		centerPanel.Position = UDim2.fromOffset(0, 0)
	end
	local closeBtn = centerClose

	centerHdr.Active = true
	setupDragging(centerHdr, mainHolder)

	local keyPrompt = Instance.new("TextLabel")
	keyPrompt.Size = UDim2.new(1, -24, 0, mobile and 18 or 22)
	keyPrompt.Position = UDim2.fromOffset(12, mobile and 10 or 14)
	keyPrompt.BackgroundTransparency = 1
	keyPrompt.Text = "Enter your key to continue"
	keyPrompt.TextSize = mobile and 12 or 13
	keyPrompt.Font = Enum.Font.GothamMedium
	keyPrompt.TextColor3 = ACCENT
	keyPrompt.TextXAlignment = Enum.TextXAlignment.Left
	keyPrompt.Parent = centerContent

	local inputY = mobile and 32 or 44
	local inputH = mobile and 34 or 40
	local inputFrame = Instance.new("Frame")
	inputFrame.Size = UDim2.new(1, -24, 0, inputH)
	inputFrame.Position = UDim2.fromOffset(12, inputY)
	inputFrame.BackgroundColor3 = BG_INPUT
	inputFrame.BorderSizePixel = 0
	inputFrame.Parent = centerContent
	Instance.new("UICorner", inputFrame).CornerRadius = UDim.new(0, 6)
	local inputStroke = Instance.new("UIStroke")
	inputStroke.Color = BORDER
	inputStroke.Thickness = 1
	inputStroke.Parent = inputFrame

	local input = Instance.new("TextBox")
	input.Size = UDim2.new(1, -16, 1, 0)
	input.Position = UDim2.fromOffset(8, 0)
	input.BackgroundTransparency = 1
	input.Text = ""
	input.PlaceholderText = "Enter your key..."
	input.PlaceholderColor3 = Color3.fromRGB(55, 58, 75)
	input.TextSize = mobile and 12 or 13
	input.Font = Enum.Font.GothamMedium
	input.TextColor3 = TEXT_MAIN
	input.TextXAlignment = Enum.TextXAlignment.Left
	input.ClearTextOnFocus = false
	input.Parent = inputFrame

	input.Focused:Connect(function()
		tween(inputStroke, 0.2, { Color = ACCENT, Transparency = 0.3 })
	end)
	input.FocusLost:Connect(function()
		tween(inputStroke, 0.2, { Color = BORDER, Transparency = 0 })
	end)

	local btnH = mobile and 34 or 40
	local function makeCenterBtn(text, yPos, primary)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, -24, 0, btnH)
		btn.Position = UDim2.fromOffset(12, yPos)
		btn.BackgroundColor3 = primary and ACCENT or Color3.fromRGB(28, 30, 40)
		btn.BorderSizePixel = 0
		btn.Text = text
		btn.TextSize = mobile and 12 or 13
		btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = primary and BG_DARK or Color3.fromRGB(170, 175, 195)
		btn.AutoButtonColor = false
		btn.Parent = centerContent
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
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

	local getKeyY = inputY + inputH + (mobile and 6 or 10)
	local getKeyBtn = makeCenterBtn("Get Key", getKeyY, false)

	local pasteBtn = nil
	local pasteY = getKeyY + btnH + 6
	if mobile then
		pasteBtn = makeCenterBtn("Paste from Clipboard", pasteY, false)
	end

	local verifyY = mobile and (pasteY + btnH + 6) or (getKeyY + btnH + 8)
	local verifyBtn = makeCenterBtn("Verify Key", verifyY, true)

	local statusY = verifyY + btnH + (mobile and 8 or 12)
	local statusH2 = mobile and 26 or 30
	local statusBar = Instance.new("Frame")
	statusBar.Size = UDim2.new(1, -24, 0, statusH2)
	statusBar.Position = UDim2.fromOffset(12, statusY)
	statusBar.BackgroundColor3 = BG_DARK
	statusBar.BorderSizePixel = 0
	statusBar.Parent = centerContent
	Instance.new("UICorner", statusBar).CornerRadius = UDim.new(0, 6)

	local statusDot = Instance.new("Frame")
	statusDot.Size = UDim2.fromOffset(6, 6)
	statusDot.Position = UDim2.new(0, 10, 0.5, 0)
	statusDot.AnchorPoint = Vector2.new(0, 0.5)
	statusDot.BackgroundColor3 = TEXT_DIM
	statusDot.BorderSizePixel = 0
	statusDot.Parent = statusBar
	Instance.new("UICorner", statusDot).CornerRadius = UDim.new(1, 0)

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, -26, 1, 0)
	statusLabel.Position = UDim2.fromOffset(22, 0)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = "No key detected"
	statusLabel.TextSize = mobile and 10 or 11
	statusLabel.Font = Enum.Font.GothamMedium
	statusLabel.TextColor3 = TEXT_DIM
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.Parent = statusBar

	local socialY = statusY + statusH2 + (mobile and 8 or 12)
	local socialBtnSize = mobile and 32 or 34
	local socialRow = Instance.new("Frame")
	socialRow.Size = UDim2.new(1, -24, 0, socialBtnSize)
	socialRow.Position = UDim2.fromOffset(12, socialY)
	socialRow.BackgroundTransparency = 1
	socialRow.BorderSizePixel = 0
	socialRow.Parent = centerContent

	local socialLayout = Instance.new("UIListLayout")
	socialLayout.FillDirection = Enum.FillDirection.Horizontal
	socialLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	socialLayout.Padding = UDim.new(0, 10)
	socialLayout.SortOrder = Enum.SortOrder.LayoutOrder
	socialLayout.Parent = socialRow

	local ICON_COPY = "rbxassetid://125851897718493"
	local ICON_DISCORD = "rbxassetid://83278450537116"
	local ICON_REFRESH = "rbxassetid://116535712789945"

	local function makeSocialBtn(iconId, order)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(socialBtnSize, socialBtnSize)
		btn.BackgroundColor3 = Color3.fromRGB(22, 24, 32)
		btn.BackgroundTransparency = 0.2
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.LayoutOrder = order
		btn.Parent = socialRow
		Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
		local s = Instance.new("UIStroke")
		s.Color = Color3.fromRGB(45, 48, 62)
		s.Thickness = 1.5
		s.Transparency = 0.2
		s.Parent = btn
		local iconSize = math.floor(socialBtnSize * 0.5)
		local ico = Instance.new("ImageLabel")
		ico.Size = UDim2.fromOffset(iconSize, iconSize)
		ico.Position = UDim2.fromScale(0.5, 0.5)
		ico.AnchorPoint = Vector2.new(0.5, 0.5)
		ico.BackgroundTransparency = 1
		ico.Image = iconId
		ico.ImageColor3 = TEXT_DIM
		ico.ScaleType = Enum.ScaleType.Fit
		ico.Parent = btn
		btn.MouseEnter:Connect(function()
			tween(btn, 0.2, { BackgroundColor3 = ACCENT, BackgroundTransparency = 0.85 })
			tween(s, 0.2, { Color = ACCENT, Transparency = 0 })
			tween(ico, 0.2, { ImageColor3 = ACCENT })
		end)
		btn.MouseLeave:Connect(function()
			tween(btn, 0.2, { BackgroundColor3 = Color3.fromRGB(22, 24, 32), BackgroundTransparency = 0.2 })
			tween(s, 0.2, { Color = Color3.fromRGB(45, 48, 62), Transparency = 0.2 })
			tween(ico, 0.2, { ImageColor3 = TEXT_DIM })
		end)
		return btn
	end

	local clipSocial = makeSocialBtn(ICON_COPY, 1)
	local discSocial = makeSocialBtn(ICON_DISCORD, 2)
	local refSocial = makeSocialBtn(ICON_REFRESH, 3)

	clipSocial.MouseButton1Click:Connect(function()
		pcall(function()
			if getclipboard then
				local clip = getclipboard()
				if clip and #clip > 5 then input.Text = clip end
			end
		end)
	end)
	local function showToast(msg, color, iconId)
		local c = color or ACCENT
		local tw = mobile and 280 or 320
		local th = mobile and 50 or 54
		local toast = Instance.new("Frame")
		toast.Size = UDim2.fromOffset(tw, th)
		toast.AnchorPoint = Vector2.new(0.5, 0)
		toast.Position = UDim2.new(0.5, 0, 0, -70)
		toast.BackgroundColor3 = Color3.fromRGB(14, 15, 20)
		toast.BorderSizePixel = 0
		toast.ZIndex = 9999
		toast.Parent = gui
		Instance.new("UICorner", toast).CornerRadius = UDim.new(0, 12)
		local ts = Instance.new("UIStroke")
		ts.Color = c
		ts.Thickness = 2
		ts.Parent = toast
		Instance.new("UIPadding", toast).PaddingLeft = UDim.new(0, 14)

		local iconSz = mobile and 20 or 22
		local txtOff = 14
		if iconId then
			local ico = Instance.new("ImageLabel")
			ico.Size = UDim2.fromOffset(iconSz, iconSz)
			ico.Position = UDim2.new(0, 0, 0.5, 0)
			ico.AnchorPoint = Vector2.new(0, 0.5)
			ico.BackgroundTransparency = 1
			ico.Image = iconId
			ico.ImageColor3 = c
			ico.ScaleType = Enum.ScaleType.Fit
			ico.ZIndex = 10000
			ico.Parent = toast
			txtOff = iconSz + 10
		end

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -(txtOff + 14), 1, 0)
		lbl.Position = UDim2.fromOffset(txtOff, 0)
		lbl.BackgroundTransparency = 1
		lbl.Text = msg
		lbl.TextSize = mobile and 14 or 15
		lbl.Font = Enum.Font.GothamBold
		lbl.TextColor3 = c
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 10000
		lbl.Parent = toast

		tween(toast, 0.3, { Position = UDim2.new(0.5, 0, 0, 16) })
		task.delay(2.5, function()
			tween(toast, 0.3, { Position = UDim2.new(0.5, 0, 0, -70) })
			task.delay(0.35, function()
				pcall(function() toast:Destroy() end)
			end)
		end)
	end

	discSocial.MouseButton1Click:Connect(function()
		pcall(function() if setclipboard then setclipboard(DISCORD_URL) end end)
		pcall(function() if openurl then openurl(DISCORD_URL) end end)
		showToast("Discord link copied!", CYAN, ICON_DISCORD)
	end)
	refSocial.MouseButton1Click:Connect(function()
		local saved = readSaved()
		if saved and #saved > 5 then input.Text = saved end
	end)

	-- === RIGHT PANEL: Changelog ===
	if not mobile then
		local _, _, rc, rightContent = makePanel(rightW, "Changelog", panelRow, 3, false)
		rightClose = rc

		local changelog = {
			{ ver = "v1.0.0", date = "2026", notes = { "Initial release", "Key system", "Reanim panel" } },
		}

		local yPos = 12
		for _, entry in ipairs(changelog) do
			local verLabel = Instance.new("TextLabel")
			verLabel.Size = UDim2.new(1, -24, 0, 16)
			verLabel.Position = UDim2.fromOffset(12, yPos)
			verLabel.BackgroundTransparency = 1
			verLabel.Text = entry.ver .. "  •  " .. entry.date
			verLabel.TextSize = 12
			verLabel.Font = Enum.Font.GothamBold
			verLabel.TextColor3 = ACCENT
			verLabel.TextXAlignment = Enum.TextXAlignment.Left
			verLabel.Parent = rightContent
			yPos = yPos + 20

			for _, note in ipairs(entry.notes) do
				local noteLabel = Instance.new("TextLabel")
				noteLabel.Size = UDim2.new(1, -32, 0, 14)
				noteLabel.Position = UDim2.fromOffset(20, yPos)
				noteLabel.BackgroundTransparency = 1
				noteLabel.Text = "* " .. note
				noteLabel.TextSize = 11
				noteLabel.Font = Enum.Font.Gotham
				noteLabel.TextColor3 = TEXT_DIM
				noteLabel.TextXAlignment = Enum.TextXAlignment.Left
				noteLabel.Parent = rightContent
				yPos = yPos + 18
			end
			yPos = yPos + 10

			local sep = Instance.new("Frame")
			sep.Size = UDim2.new(0.85, 0, 0, 1)
			sep.AnchorPoint = Vector2.new(0.5, 0)
			sep.Position = UDim2.new(0.5, 0, 0, yPos)
			sep.BackgroundColor3 = BORDER
			sep.BorderSizePixel = 0
			sep.Parent = rightContent
			yPos = yPos + 10
		end
	end

	-- === BOTTOM BAR: Get Premium ===
	local bottomBar = Instance.new("Frame")
	bottomBar.Size = UDim2.new(1, 0, 0, bottomH)
	bottomBar.Position = UDim2.fromOffset(0, panelH + gap)
	bottomBar.BackgroundColor3 = BG_CARD
	bottomBar.BorderSizePixel = 0
	bottomBar.Parent = mainHolder
	Instance.new("UICorner", bottomBar).CornerRadius = UDim.new(0, 8)
	local bottomStroke = Instance.new("UIStroke")
	bottomStroke.Color = BORDER
	bottomStroke.Thickness = 1
	bottomStroke.Parent = bottomBar

	local premTitle = Instance.new("TextLabel")
	premTitle.Size = UDim2.new(0.5, 0, 0, 16)
	premTitle.Position = UDim2.fromOffset(14, mobile and 5 or 7)
	premTitle.BackgroundTransparency = 1
	premTitle.Text = "Get Premium"
	premTitle.TextSize = mobile and 12 or 13
	premTitle.Font = Enum.Font.GothamBold
	premTitle.TextColor3 = TEXT_MAIN
	premTitle.TextXAlignment = Enum.TextXAlignment.Left
	premTitle.Parent = bottomBar

	local premSub = Instance.new("TextLabel")
	premSub.Size = UDim2.new(0.6, 0, 0, 12)
	premSub.Position = UDim2.fromOffset(14, mobile and 22 or 25)
	premSub.BackgroundTransparency = 1
	premSub.Text = "Instant delivery * 24/7 support"
	premSub.TextSize = mobile and 9 or 10
	premSub.Font = Enum.Font.Gotham
	premSub.TextColor3 = TEXT_DIM
	premSub.TextXAlignment = Enum.TextXAlignment.Left
	premSub.Parent = bottomBar

	local buyBtn = Instance.new("TextButton")
	buyBtn.Size = UDim2.fromOffset(mobile and 50 or 60, mobile and 24 or 28)
	buyBtn.Position = UDim2.new(1, mobile and -60 or -74, 0.5, 0)
	buyBtn.AnchorPoint = Vector2.new(0, 0.5)
	buyBtn.BackgroundColor3 = ACCENT
	buyBtn.BorderSizePixel = 0
	buyBtn.Text = "Buy"
	buyBtn.TextSize = mobile and 11 or 12
	buyBtn.Font = Enum.Font.GothamBold
	buyBtn.TextColor3 = BG_DARK
	buyBtn.AutoButtonColor = false
	buyBtn.Parent = bottomBar
	Instance.new("UICorner", buyBtn).CornerRadius = UDim.new(0, 6)

	buyBtn.MouseEnter:Connect(function() tween(buyBtn, 0.15, { BackgroundColor3 = ACCENT_HOVER }) end)
	buyBtn.MouseLeave:Connect(function() tween(buyBtn, 0.15, { BackgroundColor3 = ACCENT }) end)
	buyBtn.MouseButton1Click:Connect(function()
		pcall(function() if setclipboard then setclipboard(SHOP_URL) end end)
		pcall(function() if openurl then openurl(SHOP_URL) end end)
		showToast("Shop link copied!", ACCENT, "rbxassetid://114754518183872")
	end)

	-- Slide in
	tween(mainHolder, 0.5, { Position = UDim2.fromScale(0.5, 0.5) })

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

	local function animateClose(callback)
		if spinConn then spinConn:Disconnect() end
		if dotsThread then task.cancel(dotsThread) end
		if clockConn then clockConn:Disconnect() end

		tween(mainHolder, 0.3, { Position = UDim2.new(0.5, 0, -0.5, 0) })
		task.wait(0.3)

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

		tween(cDoorTop, 0.4, { Position = UDim2.fromScale(0, 0) }, Enum.EasingStyle.Quart)
		tween(cDoorBot, 0.4, { Position = UDim2.fromScale(0, 0) }, Enum.EasingStyle.Quart)
		task.wait(0.45)

		local closeLine = Instance.new("Frame")
		closeLine.Size = UDim2.new(1, 0, 0, 3)
		closeLine.AnchorPoint = Vector2.new(0.5, 0.5)
		closeLine.Position = UDim2.fromScale(0.5, 0.5)
		closeLine.BackgroundColor3 = ACCENT
		closeLine.BorderSizePixel = 0
		closeLine.Parent = closeHolder
		task.wait(0.15)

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

	local sideButtons = {}
	if leftClose then table.insert(sideButtons, leftClose) end
	if rightClose then table.insert(sideButtons, rightClose) end

	return {
		gui = gui,
		input = input,
		verifyBtn = verifyBtn,
		getKeyBtn = getKeyBtn,
		pasteBtn = pasteBtn,
		closeBtn = closeBtn,
		sideCloseButtons = sideButtons,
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

	for _, sideBtn in ipairs(ui.sideCloseButtons or {}) do
		sideBtn.MouseButton1Click:Connect(function()
			ui.animateClose(function()
				pcall(function() ui.gui:Destroy() end)
			end)
			closed = true
		end)
	end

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

	local captchaActive = false
	ui.getKeyBtn.MouseButton1Click:Connect(function()
		if captchaActive then return end
		captchaActive = true
		ui.getKeyBtn.Text = "Solve captcha..."

		showCaptcha(ui.gui, function()
			captchaActive = false
			ui.getKeyBtn.Text = "Get Key"
			ui.setStatus("success", "Captcha passed! Opening link...")
			openLink()
			task.delay(2, function()
				pcall(function() ui.setStatus("idle", "Paste your key above") end)
			end)
		end, function()
			captchaActive = false
			ui.getKeyBtn.Text = "Get Key"
			ui.setStatus("error", "Captcha failed. Try again.")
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

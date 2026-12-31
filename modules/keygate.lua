-- Key gate: verifies a CHILLZ key before the admin loads.
-- Checks /config on the server to see if keys are required (controlled from admin dashboard).
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ctx = ...
local LP = ctx.LP
local RENDER_URL = "https://chillz-keys.onrender.com"
local LINKVERTISE_URL = "https://link-target.net/8936357/v4LthQO49FUz"
local KEY_FILE = "ChillzAdmin/key.txt"
local API = {}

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
		if setclipboard then
			setclipboard(LINKVERTISE_URL)
		end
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

local function createGateUI()
	local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local cardW = isMobile and 300 or 360
	local pad = isMobile and 16 or 20
	local btnH = isMobile and 38 or 40
	local gap = 8

	local gui = Instance.new("ScreenGui")
	gui.Name = "CZ_KeyGate_" .. HttpService:GenerateGUID(false):sub(1, 8)
	gui.DisplayOrder = 999
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = LP:WaitForChild("PlayerGui")

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	bg.BackgroundTransparency = 0.45
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.Size = UDim2.fromOffset(cardW, 0)
	card.BackgroundColor3 = Color3.fromRGB(18, 19, 26)
	card.BorderSizePixel = 0
	card.Parent = bg
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 12)
	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = Color3.fromRGB(40, 42, 55)
	cardStroke.Thickness = 1
	cardStroke.Parent = card

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, gap)
	layout.Parent = card

	local topPad = Instance.new("UIPadding")
	topPad.PaddingTop = UDim.new(0, pad)
	topPad.PaddingBottom = UDim.new(0, pad)
	topPad.PaddingLeft = UDim.new(0, pad)
	topPad.PaddingRight = UDim.new(0, pad)
	topPad.Parent = card

	-- X close button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.Position = UDim2.new(1, -6, 0, 6)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.BackgroundColor3 = Color3.fromRGB(255, 80, 80)
	closeBtn.BackgroundTransparency = 0.85
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = "X"
	closeBtn.TextSize = 14
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextColor3 = Color3.fromRGB(255, 100, 100)
	closeBtn.AutoButtonColor = true
	closeBtn.ZIndex = 10
	closeBtn.Parent = card
	Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

	-- Header row
	local headerRow = Instance.new("Frame")
	headerRow.Size = UDim2.new(1, 0, 0, 36)
	headerRow.BackgroundTransparency = 1
	headerRow.LayoutOrder = 1
	headerRow.Parent = card

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -36, 1, 0)
	title.BackgroundTransparency = 1
	title.Text = "CHILLZ ADMIN"
	title.TextSize = isMobile and 18 or 20
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = Color3.fromRGB(90, 220, 160)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = headerRow

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, 0, 0, 16)
	subtitle.BackgroundTransparency = 1
	subtitle.Text = "Enter your key to continue"
	subtitle.TextSize = 11
	subtitle.Font = Enum.Font.Gotham
	subtitle.TextColor3 = Color3.fromRGB(100, 105, 125)
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.LayoutOrder = 2
	subtitle.Parent = card

	-- Spacer
	local sp1 = Instance.new("Frame")
	sp1.Size = UDim2.new(1, 0, 0, 2)
	sp1.BackgroundTransparency = 1
	sp1.LayoutOrder = 3
	sp1.Parent = card

	-- Input
	local inputFrame = Instance.new("Frame")
	inputFrame.Size = UDim2.new(1, 0, 0, 40)
	inputFrame.BackgroundColor3 = Color3.fromRGB(12, 13, 18)
	inputFrame.BorderSizePixel = 0
	inputFrame.LayoutOrder = 4
	inputFrame.Parent = card
	Instance.new("UICorner", inputFrame).CornerRadius = UDim.new(0, 8)
	local inputStroke = Instance.new("UIStroke")
	inputStroke.Color = Color3.fromRGB(50, 52, 65)
	inputStroke.Thickness = 1
	inputStroke.Parent = inputFrame

	local input = Instance.new("TextBox")
	input.Size = UDim2.new(1, -14, 1, 0)
	input.Position = UDim2.fromOffset(7, 0)
	input.BackgroundTransparency = 1
	input.Text = ""
	input.PlaceholderText = "CHILLZ-XXXX-XXXX-XXXX"
	input.PlaceholderColor3 = Color3.fromRGB(65, 68, 85)
	input.TextSize = isMobile and 13 or 14
	input.Font = Enum.Font.GothamMedium
	input.TextColor3 = Color3.fromRGB(220, 225, 240)
	input.TextXAlignment = Enum.TextXAlignment.Left
	input.ClearTextOnFocus = false
	input.Parent = inputFrame

	-- Status
	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, 0, 0, 14)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = ""
	statusLabel.TextSize = 11
	statusLabel.Font = Enum.Font.Gotham
	statusLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.LayoutOrder = 5
	statusLabel.Parent = card

	local function makeButton(text, order, primary)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, 0, 0, btnH)
		btn.BackgroundColor3 = primary and Color3.fromRGB(90, 220, 160) or Color3.fromRGB(28, 30, 40)
		btn.BorderSizePixel = 0
		btn.Text = text
		btn.TextSize = isMobile and 13 or 14
		btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = primary and Color3.fromRGB(10, 12, 18) or Color3.fromRGB(160, 165, 180)
		btn.AutoButtonColor = true
		btn.LayoutOrder = order
		btn.Parent = card
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
		if not primary then
			local s = Instance.new("UIStroke")
			s.Color = Color3.fromRGB(45, 48, 60)
			s.Thickness = 1
			s.Parent = btn
		end
		return btn
	end

	local verifyBtn = makeButton("Verify Key", 6, true)
	local getKeyBtn = makeButton("Get Key (Linkvertise)", 7, false)
	local pasteBtn = nil
	if isMobile then
		pasteBtn = makeButton("Paste from Clipboard", 8, false)
	end

	return {
		gui = gui,
		input = input,
		status = statusLabel,
		verifyBtn = verifyBtn,
		getKeyBtn = getKeyBtn,
		pasteBtn = pasteBtn,
		closeBtn = closeBtn,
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
		closed = true
	end)

	if saved then
		ui.input.Text = saved
	end

	ui.verifyBtn.MouseButton1Click:Connect(function()
		local key = ui.input.Text:match("^%s*(.-)%s*$")
		if not key or #key < 10 then
			ui.status.Text = "Please enter a valid key."
			ui.status.TextColor3 = Color3.fromRGB(255, 80, 80)
			return
		end
		ui.status.Text = "Verifying..."
		ui.status.TextColor3 = Color3.fromRGB(180, 185, 200)
		ui.verifyBtn.Text = "..."

		task.spawn(function()
			local ok, status, message = verifyKey(key)
			if ok then
				ui.status.Text = "Key valid!"
				ui.status.TextColor3 = Color3.fromRGB(90, 220, 160)
				saveKey(key)
				task.wait(0.5)
				passed = true
				closed = true
			else
				local msgs = {
					invalid = "Invalid key. Check your key and try again.",
					expired = "This key has expired. Get a new one.",
					disabled = "This key has been revoked.",
					max_devices = message or "This key has reached its device limit.",
					network_error = "Could not reach the server. Try again.",
				}
				ui.status.Text = msgs[status] or ("Error: " .. tostring(status))
				ui.status.TextColor3 = Color3.fromRGB(255, 80, 80)
			end
			ui.verifyBtn.Text = "Verify Key"
		end)
	end)

	local polling = false
	ui.getKeyBtn.MouseButton1Click:Connect(function()
		if polling then return end
		ui.getKeyBtn.Text = "Creating checkpoint..."
		ui.status.Text = ""

		task.spawn(function()
			local cpId, code = createCheckpoint()
			if not cpId or not code then
				ui.status.Text = "Could not create checkpoint. Try again."
				ui.status.TextColor3 = Color3.fromRGB(255, 80, 80)
				ui.getKeyBtn.Text = "Get Key (Linkvertise)"
				return
			end

			ui.status.Text = "Your code: " .. code .. "  |  Enter this on the webpage."
			ui.status.TextColor3 = Color3.fromRGB(50, 190, 255)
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
					ui.status.Text = "Key received! Verifying..."
					ui.status.TextColor3 = Color3.fromRGB(90, 220, 160)
					task.wait(0.5)
					local ok = verifyKey(key)
					if ok then
						ui.status.Text = "Key valid!"
						task.wait(0.5)
						passed = true
						closed = true
					else
						ui.status.Text = "Key received but verification failed. Try pasting it."
						ui.status.TextColor3 = Color3.fromRGB(255, 180, 50)
					end
					polling = false
					ui.getKeyBtn.Text = "Get Key (Linkvertise)"
					return
				end
			end
			polling = false
			ui.getKeyBtn.Text = "Get Key (Linkvertise)"
			if not closed then
				ui.status.Text = "Timed out. Try again."
				ui.status.TextColor3 = Color3.fromRGB(255, 80, 80)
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

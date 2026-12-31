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

	local gui = Instance.new("ScreenGui")
	gui.Name = "CZ_KeyGate_" .. HttpService:GenerateGUID(false):sub(1, 8)
	gui.DisplayOrder = 999
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = LP:WaitForChild("PlayerGui")

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(10, 11, 16)
	bg.BackgroundTransparency = 0
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = isMobile and UDim2.fromOffset(320, 340) or UDim2.fromOffset(380, 360)
	card.BackgroundColor3 = Color3.fromRGB(20, 21, 28)
	card.BorderSizePixel = 0
	card.Parent = bg
	local cardCorner = Instance.new("UICorner")
	cardCorner.CornerRadius = UDim.new(0, 14)
	cardCorner.Parent = card
	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = Color3.fromRGB(90, 220, 160)
	cardStroke.Transparency = 0.75
	cardStroke.Thickness = 1
	cardStroke.Parent = card

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 40)
	title.Position = UDim2.fromOffset(0, 24)
	title.BackgroundTransparency = 1
	title.Text = "CHILLZ ADMIN"
	title.TextSize = 26
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = Color3.fromRGB(90, 220, 160)
	title.Parent = card

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, 0, 0, 20)
	subtitle.Position = UDim2.fromOffset(0, 68)
	subtitle.BackgroundTransparency = 1
	subtitle.Text = "Enter your key to continue"
	subtitle.TextSize = 13
	subtitle.Font = Enum.Font.Gotham
	subtitle.TextColor3 = Color3.fromRGB(140, 145, 165)
	subtitle.Parent = card

	local inputFrame = Instance.new("Frame")
	inputFrame.Size = UDim2.new(1, -40, 0, 42)
	inputFrame.Position = UDim2.fromOffset(20, 104)
	inputFrame.BackgroundColor3 = Color3.fromRGB(14, 15, 20)
	inputFrame.BorderSizePixel = 0
	inputFrame.Parent = card
	local inputCorner = Instance.new("UICorner")
	inputCorner.CornerRadius = UDim.new(0, 10)
	inputCorner.Parent = inputFrame
	local inputStroke = Instance.new("UIStroke")
	inputStroke.Color = Color3.fromRGB(90, 220, 160)
	inputStroke.Transparency = 0.85
	inputStroke.Thickness = 1
	inputStroke.Parent = inputFrame

	local input = Instance.new("TextBox")
	input.Size = UDim2.new(1, -16, 1, 0)
	input.Position = UDim2.fromOffset(8, 0)
	input.BackgroundTransparency = 1
	input.Text = ""
	input.PlaceholderText = "CHILLZ-XXXXXXXXXXXX..."
	input.PlaceholderColor3 = Color3.fromRGB(80, 85, 100)
	input.TextSize = 14
	input.Font = Enum.Font.GothamMedium
	input.TextColor3 = Color3.fromRGB(220, 225, 240)
	input.TextXAlignment = Enum.TextXAlignment.Left
	input.ClearTextOnFocus = false
	input.Parent = inputFrame

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, -40, 0, 18)
	statusLabel.Position = UDim2.fromOffset(20, 154)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = ""
	statusLabel.TextSize = 12
	statusLabel.Font = Enum.Font.Gotham
	statusLabel.TextColor3 = Color3.fromRGB(255, 80, 80)
	statusLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusLabel.Parent = card

	local function makeButton(text, yPos, primary)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, -40, 0, 40)
		btn.Position = UDim2.fromOffset(20, yPos)
		btn.BackgroundColor3 = primary and Color3.fromRGB(90, 220, 160) or Color3.fromRGB(30, 32, 42)
		btn.BorderSizePixel = 0
		btn.Text = text
		btn.TextSize = 15
		btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = primary and Color3.fromRGB(14, 15, 20) or Color3.fromRGB(180, 185, 200)
		btn.AutoButtonColor = true
		btn.Parent = card
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 10)
		c.Parent = btn
		if not primary then
			local s = Instance.new("UIStroke")
			s.Color = Color3.fromRGB(50, 55, 70)
			s.Thickness = 1
			s.Parent = btn
		end
		return btn
	end

	local verifyBtn = makeButton("Verify Key", 184, true)
	local getKeyBtn = makeButton("Get Key (Linkvertise)", 234, false)

	local pasteBtn = nil
	if isMobile then
		pasteBtn = makeButton("Paste from Clipboard", 284, false)
	end

	local footer = Instance.new("TextLabel")
	footer.Size = UDim2.new(1, 0, 0, 16)
	footer.Position = UDim2.new(0, 0, 1, -24)
	footer.BackgroundTransparency = 1
	footer.Text = "chillzadmin.com"
	footer.TextSize = 11
	footer.Font = Enum.Font.Gotham
	footer.TextColor3 = Color3.fromRGB(60, 65, 80)
	footer.Parent = card

	return {
		gui = gui,
		input = input,
		status = statusLabel,
		verifyBtn = verifyBtn,
		getKeyBtn = getKeyBtn,
		pasteBtn = pasteBtn,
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

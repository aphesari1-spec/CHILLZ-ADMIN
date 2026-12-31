-- Nametags: a CHILLZ ADMIN pill above players who are also running this script in the same server.
-- The tag is a screen element, so taps on it register on phones. Tap it to teleport to that player.
-- Far away (about 75+ studs) the pill shrinks into a circle with the CHILLZ logo.
-- Presence is shared through Supabase (see presence.sql). Until SUPABASE_URL and
-- SUPABASE_ANON_KEY are set, no tags show at all.
local ctx = ...
assert(type(ctx) == "table", "modules/nametags.lua expected context table")

local Players = ctx.services.Players
local RunService = ctx.services.RunService
local HttpService = game:GetService("HttpService")
local LP = ctx.LP

local CONFIG = {
	-- Your Supabase project URL and the publishable/anon key. Never put a service_role or secret key here.
	SUPABASE_URL = "https://orclpooissmfegcryqke.supabase.co",
	SUPABASE_ANON_KEY = "sb_publishable_ZCF9bCxZeRC-ZXbs_sqVhQ_bppyy-Ff",
	HEARTBEAT_EVERY = 60, -- seconds between "I am running the script"
	CHECK_EVERY = 30, -- seconds between "who is running it" checks (only when others are here)
	MAX_BACKOFF = 300, -- longest wait after failed requests
	MINIMIZE_DISTANCE = 75, -- studs: beyond this the pill becomes a circle
	RENDER_URL = "https://chillz-keys.onrender.com", -- your Render server, for custom tag lookups
	-- CHILLZ logo for the circle. Upload the logo image to Roblox as a Decal and paste its id here,
	-- for example "rbxassetid://123456789". Until then the circle shows the player's headshot.
	LOGO_IMAGE = "rbxassetid://118259767646837", -- texture id
}

local TAG_GUI = "CZ_NT_" .. HttpService:GenerateGUID(false):sub(1, 8)
local enabled = ctx.cfg.nametags ~= false
local running = true
local online = {} -- [userId] = true for players running the script in this server
local tags = {} -- [player] = { frame, pill, circle, ... }
local customTags = {} -- [userId] = { display_name, image_asset } from the server

-- Kill any leftover nametag GUIs from previous executions
local pg = LP:WaitForChild("PlayerGui")
for _, child in pg:GetChildren() do
	if child:IsA("ScreenGui") and child.Name:match("^CZ_NT_") then
		child:Destroy()
	end
end

local gui = Instance.new("ScreenGui")
gui.Name = TAG_GUI
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 50
gui.Parent = pg

ctx.onCleanup(function()
	running = false
	pcall(function() gui:Destroy() end)
	pcall(function()
		for _, child in pg:GetChildren() do
			if child:IsA("ScreenGui") and child.Name:match("^CZ_NT_") then
				child:Destroy()
			end
		end
	end)
end)

local function headshot(userId)
	return "rbxthumb://type=AvatarHeadShot&id=" .. tostring(userId) .. "&w=150&h=150"
end

-- The logo is used directly. If LOGO_IMAGE is empty, the headshot is used instead.
-- The logo is requested through Roblox's thumbnail service, the same way the headshot is.
-- The rbxassetid:// form loads blank on some executors. If LOGO_IMAGE is empty, the headshot is used.
local logoId = CONFIG.LOGO_IMAGE:match("(%d+)")
local logoReady = logoId and ("rbxthumb://type=Asset&id=" .. logoId .. "&w=420&h=420") or nil

local function logoOrHeadshot(userId)
	return logoReady or headshot(userId)
end

local TextService = game:GetService("TextService")
local ACCENT = Color3.fromRGB(90, 220, 160)
local ACCENT_DIM = Color3.fromRGB(50, 140, 100)

local PILL_PAD_LEFT = 54
local PILL_PAD_RIGHT = 8
local PILL_MIN_W = 140
local PILL_MAX_W = 320
local PILL_H = 52
local PFP_AREA = 48

local function measurePillWidth(roleText, handleText)
	local roleSize = TextService:GetTextSize(roleText, 20, Enum.Font.GothamBlack, Vector2.new(1000, 28))
	local handleSize = TextService:GetTextSize(handleText, 15, Enum.Font.GothamBold, Vector2.new(1000, 22))
	local textW = math.max(roleSize.X, handleSize.X)
	local total = PILL_PAD_LEFT + textW + PILL_PAD_RIGHT
	return math.clamp(total, PILL_MIN_W, PILL_MAX_W)
end


local function corner(parent, radius)
	local c = Instance.new("UICorner")
	if radius <= 1 then
		c.CornerRadius = UDim.new(radius, 0)
	else
		c.CornerRadius = UDim.new(0, radius)
	end
	c.Parent = parent
	return c
end

local function stroke(parent, color, thick)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.fromRGB(55, 58, 68)
	s.Thickness = thick or 1
	s.Transparency = 0.4
	s.Parent = parent
	return s
end

-- Tapping a tag teleports you to that player. The cooldown stops one tap from firing twice.
local function tapTeleport(plr)
	local last = tags[plr] and tags[plr].lastTap or -math.huge
	if tick() - last < 0.5 then
		return
	end
	if tags[plr] then
		tags[plr].lastTap = tick()
	end
	if not plr.Parent or not plr.Character or not plr.Character:FindFirstChild("HumanoidRootPart") then
		ctx.notify("Teleport", plr.DisplayName .. " is not in the server right now.", 2)
		return
	end
	ctx.features.gotoPlayer(plr)
end

-- Pill size as a multiplier, from the saved percentage (100 = normal)
local function sizeScale()
	return (ctx.cfg.nametagSize or 100) / 100
end

-- Turns a stored asset id like "rbxassetid://123" into a thumbnail address that loads for everyone
local function assetToImage(asset)
	local id = tostring(asset):match("(%d+)")
	if not id then
		return asset
	end
	return "rbxthumb://type=Asset&id=" .. id .. "&w=420&h=420"
end

-- Shows the custom name and image for a player, or the defaults if they have none
local function applyCustom(plr)
	local t = tags[plr]
	if not t then
		return
	end
	local c = customTags[plr.UserId]
	local name = plr.DisplayName
	if c and c.display_name and c.display_name ~= "" then
		name = c.display_name
	end
	local handleText = "@" .. name
	t.handle.Text = handleText
	local roleText = "CHILLZ USER"
	if c and c.role and c.role ~= "" and t.badge then
		roleText = c.role
		t.badge.Text = roleText
	end
	local img = logoOrHeadshot(plr.UserId)
	if c and c.image_asset and c.image_asset ~= "" then
		img = assetToImage(c.image_asset)
	end
	t.pfp.Image = img
	t.logo.Image = img
	if t.bgImage then
		local bgId = (c and c.bg_image and c.bg_image ~= "") and c.bg_image or "rbxassetid://89292281343682"
		local bgSrc = assetToImage(bgId)
		t.bgImage.Image = bgSrc
		t.pill.BackgroundTransparency = 1
		if t.circleBg then
			t.circleBg.Image = bgSrc
			t.circle.BackgroundTransparency = 1
		end
	end
	local newW = measurePillWidth(roleText, handleText)
	t.frame.Size = UDim2.fromOffset(newW, PILL_H)
end

local function buildTag(plr, isSelf)
	if tags[plr] then
		return
	end

	local initRole = "CHILLZ USER"
	local initHandle = "@" .. plr.DisplayName
	local initW = measurePillWidth(initRole, initHandle)

	local frame = Instance.new("Frame")
	frame.Name = "Tag_" .. plr.Name
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Size = UDim2.fromOffset(initW, PILL_H)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.Parent = gui

	-- Pill container
	local pill = Instance.new("Frame")
	pill.Size = UDim2.fromScale(1, 1)
	pill.AnchorPoint = Vector2.new(0.5, 1)
	pill.Position = UDim2.new(0.5, 0, 1, 0)
	pill.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
	pill.BackgroundTransparency = 0
	pill.BorderSizePixel = 0
	pill.ClipsDescendants = true
	pill.Parent = frame
	local pillScale = Instance.new("UIScale")
	pillScale.Scale = sizeScale()
	pillScale.Parent = pill
	corner(pill, 10)
	stroke(pill, Color3.fromRGB(60, 62, 72), 1.2)

	-- Background image with its own rounded corners so it never leaks
	local bgImage = Instance.new("ImageLabel")
	bgImage.Size = UDim2.fromScale(1, 1)
	bgImage.BackgroundTransparency = 1
	bgImage.BorderSizePixel = 0
	bgImage.ScaleType = Enum.ScaleType.Crop
	bgImage.ImageTransparency = 0
	bgImage.ZIndex = 0
	bgImage.Parent = pill
	corner(bgImage, 10)

	-- Light overlay so text stays readable but banner shows through
	local textOverlay = Instance.new("Frame")
	textOverlay.Size = UDim2.fromScale(1, 1)
	textOverlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	textOverlay.BackgroundTransparency = 0.65
	textOverlay.BorderSizePixel = 0
	textOverlay.ZIndex = 1
	textOverlay.Parent = pill
	corner(textOverlay, 10)

	-- Profile picture: circular with ring
	local pfpOuter = Instance.new("Frame")
	pfpOuter.Position = UDim2.fromOffset(8, 6)
	pfpOuter.Size = UDim2.fromOffset(40, 40)
	pfpOuter.BackgroundColor3 = Color3.fromRGB(40, 42, 50)
	pfpOuter.BorderSizePixel = 0
	pfpOuter.ZIndex = 3
	pfpOuter.Parent = pill
	corner(pfpOuter, 20)

	local pfp = Instance.new("ImageLabel")
	pfp.AnchorPoint = Vector2.new(0.5, 0.5)
	pfp.Position = UDim2.fromScale(0.5, 0.5)
	pfp.Size = UDim2.fromOffset(36, 36)
	pfp.BackgroundColor3 = Color3.fromRGB(30, 32, 40)
	pfp.BorderSizePixel = 0
	pfp.Image = logoOrHeadshot(plr.UserId)
	pfp.ZIndex = 4
	pfp.Parent = pfpOuter
	corner(pfp, 18)

	-- Role text — bold, upper, fills the tag
	local badge = Instance.new("TextLabel")
	badge.BackgroundTransparency = 1
	badge.Position = UDim2.fromOffset(54, 2)
	badge.Size = UDim2.new(1, -60, 0, 28)
	badge.Font = Enum.Font.GothamBlack
	badge.Text = "CHILLZ USER"
	badge.TextColor3 = Color3.fromRGB(255, 255, 255)
	badge.TextSize = 20
	badge.TextXAlignment = Enum.TextXAlignment.Left
	badge.TextTruncate = Enum.TextTruncate.AtEnd
	badge.ZIndex = 3
	badge.Parent = pill
	local badgeStroke = Instance.new("UIStroke")
	badgeStroke.Thickness = 1.5
	badgeStroke.Color = Color3.fromRGB(0, 0, 0)
	badgeStroke.Transparency = 0.1
	badgeStroke.Parent = badge

	-- @username
	local handle = Instance.new("TextLabel")
	handle.BackgroundTransparency = 1
	handle.Position = UDim2.fromOffset(54, 28)
	handle.Size = UDim2.new(1, -60, 0, 22)
	handle.Font = Enum.Font.GothamBold
	handle.Text = "@" .. plr.DisplayName
	handle.TextColor3 = Color3.fromRGB(210, 215, 230)
	handle.TextSize = 15
	handle.TextXAlignment = Enum.TextXAlignment.Left
	handle.TextTruncate = Enum.TextTruncate.AtEnd
	handle.ZIndex = 3
	handle.Parent = pill
	local handleStroke = Instance.new("UIStroke")
	handleStroke.Thickness = 1.2
	handleStroke.Color = Color3.fromRGB(0, 0, 0)
	handleStroke.Transparency = 0.15
	handleStroke.Parent = handle

	local pillTap = Instance.new("TextButton")
	pillTap.BackgroundTransparency = 1
	pillTap.Size = UDim2.fromScale(1, 1)
	pillTap.Text = ""
	pillTap.ZIndex = 10
	pillTap.Parent = pill
	if not isSelf then
		pillTap.Activated:Connect(function()
			tapTeleport(plr)
		end)
	end

	-- Circle: minimized dot at distance
	local circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(0.5, 1)
	circle.Position = UDim2.new(0.5, 0, 1, 0)
	circle.Size = UDim2.fromOffset(38, 38)
	circle.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
	circle.BackgroundTransparency = 0
	circle.BorderSizePixel = 0
	circle.Visible = false
	circle.ClipsDescendants = true
	circle.Parent = frame
	corner(circle, 19)
	stroke(circle, Color3.fromRGB(60, 62, 72), 1.5)

	-- Circle also gets the background image if set
	local circleBg = Instance.new("ImageLabel")
	circleBg.Size = UDim2.fromScale(1, 1)
	circleBg.BackgroundTransparency = 1
	circleBg.BorderSizePixel = 0
	circleBg.ScaleType = Enum.ScaleType.Crop
	circleBg.ZIndex = 0
	circleBg.Parent = circle
	corner(circleBg, 19)

	local logo = Instance.new("ImageLabel")
	logo.AnchorPoint = Vector2.new(0.5, 0.5)
	logo.Position = UDim2.fromScale(0.5, 0.5)
	logo.Size = UDim2.fromOffset(28, 28)
	logo.BackgroundTransparency = 1
	logo.Image = logoOrHeadshot(plr.UserId)
	logo.ZIndex = 2
	logo.Parent = circle
	corner(logo, 14)

	local circleTap = Instance.new("TextButton")
	circleTap.BackgroundTransparency = 1
	circleTap.Size = UDim2.fromScale(1, 1)
	circleTap.Text = ""
	circleTap.ZIndex = 10
	circleTap.Parent = circle
	if not isSelf then
		circleTap.Activated:Connect(function()
			tapTeleport(plr)
		end)
	end

	tags[plr] = { frame = frame, pill = pill, pillScale = pillScale, circle = circle, handle = handle, pfp = pfp, logo = logo, bgImage = bgImage, circleBg = circleBg, badge = badge, lastTap = -math.huge }
	applyCustom(plr)
end

local function destroyTag(plr)
	local t = tags[plr]
	if t and t.frame then
		t.frame:Destroy()
	end
	tags[plr] = nil
end

-- Shows a tag only when nametags are on and that player is running the script
local function shouldShow(plr)
	if plr == LP then
		return enabled
	end
	return enabled and online[plr.UserId] == true
end

-- Places every tag over its player's head each frame, and switches pill / circle by distance
local RESPAWN_GRACE = 3 -- seconds to hold a tag at its last spot while the char respawns
RunService.RenderStepped:Connect(function()
	if not running then
		return
	end
	local cam = workspace.CurrentCamera
	local now = os.clock()
	for plr, t in pairs(tags) do
		local char = plr.Character
		-- Fall back to the root if the Head hasn't replicated yet (right after a respawn the Head
		-- loads last), so the tag keeps following the body instead of blinking off.
		local head = char and char:FindFirstChild("Head")
		local anchor = head or (char and char:FindFirstChild("HumanoidRootPart"))
		if cam and anchor and shouldShow(plr) then
			local worldPos = anchor.Position + Vector3.new(0, head and 2.8 or 4.3, 0)
			local screenPos, onScreen = cam:WorldToViewportPoint(worldPos)
			if onScreen then
				t.frame.Visible = true
				t.frame.Position = UDim2.fromOffset(screenPos.X, screenPos.Y)
				t.lastDraw = now
				t.lastPos = t.frame.Position
				local distance = (cam.CFrame.Position - worldPos).Magnitude
				local far = distance > CONFIG.MINIMIZE_DISTANCE
				t.pill.Visible = not far
				t.circle.Visible = far
			else
				t.frame.Visible = false
			end
		elseif shouldShow(plr) and t.lastPos and (now - (t.lastDraw or 0)) < RESPAWN_GRACE then
			-- No part to anchor to for a moment (the char is mid-respawn). Keep the tag where it
			-- last was for a short grace instead of blinking it off; it snaps to the new body once
			-- that loads. PlayerRemoving still destroys the tag outright, so a player who truly
			-- left never lingers here.
			t.frame.Visible = true
			t.frame.Position = t.lastPos
		else
			t.frame.Visible = false
		end
	end
end)

local function hookPlayer(plr)
	buildTag(plr, plr == LP)
end

for _, plr in ipairs(Players:GetPlayers()) do
	hookPlayer(plr)
end
ctx.bind(Players.PlayerAdded, hookPlayer)
ctx.bind(Players.PlayerRemoving, destroyTag)

-- Supabase presence -------------------------------------------------------------

local function supabaseRpc(fnName, body)
	local req = request or http_request or (syn and syn.request)
	if not req then
		return nil, "no request function"
	end
	local ok, res = pcall(req, {
		Url = CONFIG.SUPABASE_URL .. "/rest/v1/rpc/" .. fnName,
		Method = "POST",
		Headers = {
			["Content-Type"] = "application/json",
			["apikey"] = CONFIG.SUPABASE_ANON_KEY,
		},
		Body = HttpService:JSONEncode(body),
	})
	if not ok or not res then
		return nil, "request failed"
	end
	local text = res.Body or res.body
	if not text then
		return nil, "empty response"
	end
	local okJ, data = pcall(HttpService.JSONDecode, HttpService, text)
	if not okJ then
		return nil, "bad json"
	end
	if res.StatusCode and res.StatusCode >= 300 then
		return nil, "http " .. tostring(res.StatusCode)
	end
	return data
end

local function presenceReady()
	return CONFIG.SUPABASE_URL:find("YOUR%-PROJECT") == nil and CONFIG.SUPABASE_ANON_KEY:find("YOUR%-ANON") == nil
end

-- Tells Supabase this copy is running, in this server
local function heartbeat()
	local _, err = supabaseRpc("heartbeat", { p_job = game.JobId, p_user = LP.UserId })
	return err == nil
end

-- Pulls the list of users running the script in this server
local function fetchOnline()
	local data, err = supabaseRpc("online_users", { p_job = game.JobId })
	if err or type(data) ~= "table" then
		return false
	end
	local set = {}
	for _, id in ipairs(data) do
		set[tonumber(id)] = true
	end
	online = set
	return true
end

-- Asks the Render server for custom tags of everyone in this server (you included)
local function httpGetJson(url)
	local req = request or http_request or (syn and syn.request)
	if not req then
		return nil
	end
	local ok, res = pcall(req, { Url = url, Method = "GET" })
	if not ok or not res then
		return nil
	end
	local body = res.Body or res.body
	if not body then
		return nil
	end
	local okJ, data = pcall(HttpService.JSONDecode, HttpService, body)
	if not okJ then
		return nil
	end
	return data
end

local function fetchCustomTags()
	local ids = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		ids[#ids + 1] = tostring(plr.UserId)
	end
	if #ids == 0 then
		return
	end
	local data = httpGetJson(CONFIG.RENDER_URL .. "/tags?users=" .. table.concat(ids, ","))
	if not data or type(data.tags) ~= "table" then
		return
	end
	local map = {}
	for _, row in ipairs(data.tags) do
		map[tonumber(row.user_id)] = row
	end
	customTags = map
	for plr in pairs(tags) do
		applyCustom(plr)
	end
end

local lastFetchedPlayerSet = ""

local function playerSetKey()
	local ids = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		ids[#ids + 1] = tostring(plr.UserId)
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

if presenceReady() then
	task.spawn(function()
		fetchCustomTags()
		lastFetchedPlayerSet = playerSetKey()
	end)
	task.spawn(function()
		local wait = CONFIG.HEARTBEAT_EVERY
		while running do
			local ok = heartbeat()
			wait = ok and CONFIG.HEARTBEAT_EVERY or math.min(wait * 2, CONFIG.MAX_BACKOFF)
			task.wait(wait)
		end
	end)
	task.spawn(function()
		local wait = CONFIG.CHECK_EVERY
		while running do
			if enabled then
				local ok = fetchOnline()
				local currentSet = playerSetKey()
				if currentSet ~= lastFetchedPlayerSet then
					fetchCustomTags()
					lastFetchedPlayerSet = currentSet
				end
				if ok then
					wait = CONFIG.CHECK_EVERY
				else
					wait = math.min(wait * 2, CONFIG.MAX_BACKOFF)
				end
			end
			task.wait(wait)
		end
	end)
end

local M = {}

function M.get()
	return enabled
end

function M.set(v)
	enabled = v and true or false
	ctx.cfg.nametags = enabled
	ctx.config.autosave()
end

function M.getSize()
	return ctx.cfg.nametagSize or 100
end

-- Changes only the pill, from 50 to 200 percent. The circle is not affected.
function M.setSize(v)
	local n = math.clamp(tonumber(v) or 100, 50, 200)
	ctx.cfg.nametagSize = n
	ctx.config.autosave()
	for _, t in pairs(tags) do
		if t.pillScale then
			t.pillScale.Scale = n / 100
		end
	end
end

ctx.nametags = M
return M

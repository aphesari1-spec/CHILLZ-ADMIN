-- Reanimate window: a draggable floating window that opens from the Commands tab.
-- It shows the controls from the Reanimate page (ctx.reanimDef), plus a Live follow mode
-- that moves an arm toward your finger on a phone, or toward your mouse on PC.
local ctx = ...
assert(type(ctx) == "table", "modules/reanim_panel.lua expected context table")

local UIS = ctx.services.UserInputService
local RunService = ctx.services.RunService
local TweenService = ctx.services.TweenService or game:GetService("TweenService")
local HttpService = ctx.services.HttpService or game:GetService("HttpService")
local LP = ctx.LP

-- Colors come from the main UI's theme so this window matches the rest of the app.
local C = ctx.C
local WHITE = C.text
local SUB = C.subtext
local CARD = C.panel
local PANEL = C.bg
local ACCENT = C.accent
local OFF = C.border

local TITLE_H = 40
local RAIL_W = 46

-- Icon rail groups. Each group shows the Reanimate page sections it lists, in order.
local GROUPS = {
	{ id = "power", tag = "⌂", icon = "power", title = "Reanimate", sections = { "Reanimate" } },
	{ id = "emotes", tag = "♪", icon = "smile", title = "Emotes", sections = {}, emotes = true },
	{ id = "live", tag = "◉", icon = "activity", title = "Live", sections = { "Arm poles", "Attach a limb to a player" }, live = true },
	{ id = "tricks", tag = "✦", icon = "wand-sparkles", title = "Tricks", sections = { "Fly", "Body tricks" } },
	{ id = "mimic", tag = "◎", icon = "copy", title = "Mimic", sections = { "Mimic" } },
	{ id = "anim", tag = "▤", icon = "clapperboard", title = "Animation", sections = { "Animation", "Recordings", "Saved clips" } },
}
local selectedGroup = "emotes"
local DEFAULT_REACH_RANGE = 400
local INFINITE_REACH_RANGE = 1000000
local FALLBACK_REACH = 40

-- Panel follows the main UI theme (ctx.C), updated live via config.onThemeChanged.
-- Transparency is stored in the main config (cfg.panelTransparency).

local applyTheme -- forward declaration; defined after UI creation

-- Emote registry. Each entry: { id, title, caption, file, custom, userAdded, localPath, managed }
-- where file is relative to the repo root. The live list is pulled from emotes/manifest.lua by
-- loadManifestEmotes(); BUILTIN_EMOTES is only the fallback if that fetch fails. Add new emotes to
-- emotes/manifest.lua, not here.
local BUILTIN_EMOTES = {
	{ id = "october_who_decided_that", title = "October who decided that", caption = "made by October", file = "emotes/WhoDecidedThat.lua", custom = true, managed = true },
	{ id = "jewls_emote", title = "Jewls emote", caption = "made by jewl", file = "emotes/JewlsEmote.lua", custom = true, managed = true },
}
local EMOTES = {}
for _, e in ipairs(BUILTIN_EMOTES) do EMOTES[#EMOTES + 1] = e end
local playingEmote = nil -- id of the currently playing emote, or nil

local USER_EMOTE_FOLDER = "CHILLZ/emotes"
local USER_EMOTE_INDEX = "CHILLZ/emotes/index.json"
local EMOTE_BINDS_PATH = "CHILLZ/emote_binds.json"
local EMOTE_FAVS_PATH = "CHILLZ/emote_favs.json"

local emoteBinds = {}
local favoriteEmotes = {}
local capturingBindFor = nil

local function ensureEmoteFolder()
	pcall(function()
		if not isfolder("CHILLZ") then makefolder("CHILLZ") end
		if not isfolder(USER_EMOTE_FOLDER) then makefolder(USER_EMOTE_FOLDER) end
	end)
end

local function loadEmoteBinds()
	if ctx.cloudSave then
		local cloud = ctx.cloudSave.get("emoteBinds")
		if type(cloud) == "table" then
			emoteBinds = cloud
			return
		end
	end
	local ok, raw = pcall(readfile, EMOTE_BINDS_PATH)
	if ok and raw and raw ~= "" then
		local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
		if ok2 and type(data) == "table" then emoteBinds = data end
	end
end

local function saveEmoteBinds()
	if ctx.cloudSave then
		ctx.cloudSave.set("emoteBinds", emoteBinds)
	end
	pcall(function()
		ensureEmoteFolder()
		writefile(EMOTE_BINDS_PATH, HttpService:JSONEncode(emoteBinds))
	end)
end

local function loadEmoteFavs()
	if ctx.cloudSave then
		local cloud = ctx.cloudSave.get("emoteFavs")
		if type(cloud) == "table" then
			for k, v in pairs(cloud) do favoriteEmotes[k] = v end
			return
		end
	end
	local ok, raw = pcall(readfile, EMOTE_FAVS_PATH)
	if ok and raw and raw ~= "" then
		local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
		if ok2 and type(data) == "table" then
			for k, v in pairs(data) do favoriteEmotes[k] = v end
		end
	end
end

local function saveEmoteFavs()
	if ctx.cloudSave then
		ctx.cloudSave.set("emoteFavs", favoriteEmotes)
	end
	pcall(function()
		ensureEmoteFolder()
		writefile(EMOTE_FAVS_PATH, HttpService:JSONEncode(favoriteEmotes))
	end)
end

local function findEmoteById(id)
	for _, e in ipairs(EMOTES) do
		if e.id == id then return e end
	end
	for _, oe in ipairs(onlineEmotes) do
		local oid = "online_" .. string.gsub(string.lower(oe.name), "[^%w]", "_")
		if oid == id then
			return { id = oid, title = oe.name, url = oe.url, online = true }
		end
	end
	return nil
end

local function keyNameShort(keyName)
	if not keyName then return "?" end
	local s = keyName
	s = s:gsub("^Key", "")
	s = s:gsub("Numpad", "Num")
	return s
end

local function loadUserEmoteIndex()
	local ok, raw = pcall(readfile, USER_EMOTE_INDEX)
	if ok and raw and raw ~= "" then
		local ok2, data = pcall(function() return HttpService:JSONDecode(raw) end)
		if ok2 and type(data) == "table" then return data end
	end
	return {}
end

local function saveUserEmoteIndex(index)
	pcall(function()
		ensureEmoteFolder()
		writefile(USER_EMOTE_INDEX, HttpService:JSONEncode(index))
	end)
end

local function loadUserEmotes()
	ensureEmoteFolder()
	local index = loadUserEmoteIndex()
	for _, entry in ipairs(index) do
		if type(entry) == "table" and entry.id and entry.title and entry.localPath then
			local exists = false
			for _, e in ipairs(EMOTES) do
				if e.id == entry.id then exists = true; break end
			end
			if not exists then
				local ok = pcall(function() return isfile(entry.localPath) end)
				if ok then
					table.insert(EMOTES, {
						id = entry.id,
						title = entry.title,
						caption = entry.caption or "User emote",
						localPath = entry.localPath,
						custom = true,
						userAdded = true,
					})
				end
			end
		end
	end
end

local function addUserEmote(name, source)
	ensureEmoteFolder()
	local safeName = string.gsub(name, "[^%w_ %-]", "")
	if safeName == "" then safeName = "emote_" .. tostring(os.time()) end
	local id = "user_" .. string.lower(string.gsub(safeName, " ", "_")) .. "_" .. tostring(os.time())
	local path = USER_EMOTE_FOLDER .. "/" .. safeName .. ".lua"
	pcall(function() writefile(path, source) end)
	local ok = pcall(function() return isfile(path) end)
	if not ok then return nil, "Failed to save emote file" end
	local entry = {
		id = id,
		title = safeName,
		caption = "User emote",
		localPath = path,
		custom = true,
		userAdded = true,
	}
	table.insert(EMOTES, entry)
	local index = loadUserEmoteIndex()
	table.insert(index, { id = id, title = safeName, caption = "User emote", localPath = path })
	saveUserEmoteIndex(index)
	return entry
end

local function removeUserEmote(emoteId)
	for i = #EMOTES, 1, -1 do
		if EMOTES[i].id == emoteId and EMOTES[i].userAdded then
			local path = EMOTES[i].localPath
			table.remove(EMOTES, i)
			pcall(function() if isfile(path) then delfile(path) end end)
			break
		end
	end
	local index = loadUserEmoteIndex()
	for i = #index, 1, -1 do
		if index[i].id == emoteId then table.remove(index, i) end
	end
	saveUserEmoteIndex(index)
end

local live = false
local minimized = false
local sideTab = nil -- the minimized tab; created below
local infiniteReach = false
local selectedReachLimbs = { right = true }
local reaching = false
local pointer = nil -- last active finger or mouse position on screen
local touching = false
local pointerActive = false
local warned = false
local windowTween = nil
local windowGeneration = 0
local isAnimating = false

local function corner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

-- On mobile a direct tap on a TextBox inside the scrolling panel is often eaten by the scroll /
-- live-reach gesture before it can focus (the "click-through" search). A transparent button laid
-- over the box catches the tap and focuses the box programmatically, which always opens the keyboard.
local function tapToFocus(box)
	local hit = Instance.new("TextButton")
	hit.Name = "TapToFocus"
	hit.BackgroundTransparency = 1
	hit.Text = ""
	hit.Size = UDim2.new(1, 0, 1, 0)
	hit.Position = UDim2.fromScale(0, 0)
	hit.ZIndex = (box.ZIndex or 1) + 5
	hit.AutoButtonColor = false
	hit.Active = true
	hit.Selectable = false
	hit.Parent = box
	hit.Activated:Connect(function()
		pcall(function() box:CaptureFocus() end)
	end)
	return box
end

local gui = Instance.new("ScreenGui")
gui.Name = "CHILLZ_ReanimPanel"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 70
gui.Enabled = false
gui.Parent = LP:WaitForChild("PlayerGui")

ctx.onCleanup(function()
	stopStateAnims()
	gui:Destroy()
end)

local win = Instance.new("Frame")
win.Name = "Window"
win.AnchorPoint = Vector2.new(1, 0.5)
win.Position = UDim2.fromScale(0.96, 0.5)
win.Size = UDim2.fromScale(0.32, 0.74)
win.BackgroundColor3 = PANEL
win.BorderSizePixel = 0
win.Parent = gui
corner(win, 18)

local winSize = Instance.new("UISizeConstraint")
winSize.MinSize = Vector2.new(280, 320)
winSize.MaxSize = Vector2.new(410, 640)
winSize.Parent = win

local winStroke = Instance.new("UIStroke")
winStroke.Color = C.border
winStroke.Thickness = 1
winStroke.Transparency = 0.2
winStroke.Parent = win

-- Title bar. Drag it with a finger or the mouse.
local title = Instance.new("Frame")
title.Name = "TitleBar"
title.Size = UDim2.new(1, 0, 0, TITLE_H)
title.BackgroundTransparency = 1
title.Active = true
title.Parent = win

local titleText = Instance.new("TextLabel")
titleText.BackgroundTransparency = 1
titleText.Position = UDim2.fromOffset(60, 0)
titleText.Size = UDim2.new(1, -120, 1, 0)
titleText.Font = Enum.Font.GothamBold
titleText.Text = "Reanimate"
titleText.TextColor3 = WHITE
titleText.TextSize = 15
titleText.TextXAlignment = Enum.TextXAlignment.Center
titleText.Parent = title

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "Close"
closeBtn.AnchorPoint = Vector2.new(1, 0.5)
closeBtn.Position = UDim2.new(1, -10, 0.5, 0)
closeBtn.Size = UDim2.fromOffset(28, 28)
closeBtn.BackgroundColor3 = CARD
closeBtn.AutoButtonColor = true
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Text = "X"
closeBtn.TextColor3 = SUB
closeBtn.TextSize = 12
closeBtn.Parent = title
corner(closeBtn, 14)

local minBtn = Instance.new("TextButton")
minBtn.Name = "Minimize"
minBtn.AnchorPoint = Vector2.new(1, 0.5)
minBtn.Position = UDim2.new(1, -44, 0.5, 0)
minBtn.Size = UDim2.fromOffset(28, 28)
minBtn.BackgroundColor3 = CARD
minBtn.AutoButtonColor = true
minBtn.Font = Enum.Font.GothamBold
minBtn.Text = "∨"
minBtn.TextColor3 = SUB
minBtn.TextSize = 14
minBtn.Parent = title
corner(minBtn, 14)

-- Lucide icons on the header buttons (ui.lua's glyph); the text stays if the icons are unavailable.
local glyph = ctx.ui and ctx.ui.glyph
local closeIcon = glyph and glyph(closeBtn, "x", 14, SUB)
local minIcon = glyph and glyph(minBtn, "chevron-down", 16, SUB)

local titleDivider = Instance.new("Frame")
titleDivider.Name = "Divider"
titleDivider.Position = UDim2.new(0, 10, 1, -1)
titleDivider.Size = UDim2.new(1, -20, 0, 1)
titleDivider.BackgroundColor3 = C.border
titleDivider.BorderSizePixel = 0
titleDivider.Parent = title

local FOOTER_H = 52

local body = Instance.new("ScrollingFrame")
body.Position = UDim2.fromOffset(RAIL_W, TITLE_H)
body.Size = UDim2.new(1, -RAIL_W, 1, -(TITLE_H + FOOTER_H))
body.BackgroundTransparency = 1
body.BorderSizePixel = 0
body.ScrollBarThickness = 3
body.CanvasSize = UDim2.new(0, 0, 0, 0)
body.AutomaticCanvasSize = Enum.AutomaticSize.Y
body.ScrollingDirection = Enum.ScrollingDirection.Y
body.Parent = win

local footer = Instance.new("Frame")
footer.Name = "EmoteFooter"
footer.Position = UDim2.new(0, RAIL_W, 1, -FOOTER_H)
footer.Size = UDim2.new(1, -RAIL_W, 0, FOOTER_H)
footer.BackgroundColor3 = C.bg
footer.BorderSizePixel = 0
footer.Visible = false
footer.Parent = win
local footerDivider = Instance.new("Frame")
footerDivider.Size = UDim2.new(1, -16, 0, 1)
footerDivider.Position = UDim2.new(0, 8, 0, 0)
footerDivider.BackgroundColor3 = C.border
footerDivider.BorderSizePixel = 0
footerDivider.Parent = footer

local rail = Instance.new("Frame")
rail.Position = UDim2.fromOffset(0, TITLE_H)
rail.Size = UDim2.new(0, RAIL_W, 1, -TITLE_H)
rail.BackgroundColor3 = C.panel
rail.BorderSizePixel = 0
rail.Parent = win
corner(rail, 10)

local railList = Instance.new("UIListLayout")
railList.Padding = UDim.new(0, 6)
railList.HorizontalAlignment = Enum.HorizontalAlignment.Center
railList.SortOrder = Enum.SortOrder.LayoutOrder
railList.Parent = rail

local railPad = Instance.new("UIPadding")
railPad.PaddingTop = UDim.new(0, 8)
railPad.Parent = rail

local railButtons = {}

applyTheme = function()
	WHITE = C.text
	SUB = C.subtext
	CARD = C.panel
	PANEL = C.bg
	ACCENT = C.accent
	OFF = C.border
	local alpha = math.clamp((ctx.cfg.panelTransparency or 0) / 100, 0, 0.9)
	win.BackgroundColor3 = PANEL
	win.BackgroundTransparency = minimized and 1 or alpha
	rail.BackgroundColor3 = C.panel
	winStroke.Color = OFF
	winStroke.Transparency = 0.2 + alpha * 0.3
	titleText.TextColor3 = WHITE
	closeBtn.BackgroundColor3 = CARD
	closeBtn.TextColor3 = SUB
	minBtn.BackgroundColor3 = CARD
	minBtn.TextColor3 = SUB
	if closeIcon then closeIcon.setColor(SUB) end
	if minIcon then minIcon.setColor(SUB) end
	titleDivider.BackgroundColor3 = OFF
	footer.BackgroundColor3 = PANEL
	footerDivider.BackgroundColor3 = OFF
end

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = body

local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 8)
pad.PaddingRight = UDim.new(0, 8)
pad.PaddingTop = UDim.new(0, 2)
pad.PaddingBottom = UDim.new(0, 8)
pad.Parent = body

-- Dragging the window
local dragging = false
local dragStart, startPos
ctx.bind(title.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = win.Position
	end
end)
ctx.bind(UIS.InputChanged, function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local delta = input.Position - dragStart
		win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end
end)
ctx.bind(UIS.InputEnded, function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

ctx.bind(UIS.InputBegan, function(input, gameProcessed)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	local keyName = input.KeyCode.Name
	if keyName == "Unknown" then return end

	if capturingBindFor then
		if keyName == "Escape" then
			capturingBindFor = nil
			rebuild()
			return
		end
		if keyName == "Backspace" then
			emoteBinds[capturingBindFor] = nil
			capturingBindFor = nil
			saveEmoteBinds()
			rebuild()
			return
		end
		emoteBinds[capturingBindFor] = keyName
		capturingBindFor = nil
		saveEmoteBinds()
		rebuild()
		return
	end

	if gameProcessed then return end
	for emoteId, boundKey in pairs(emoteBinds) do
		if boundKey == keyName then
			local emote = findEmoteById(emoteId)
			if emote then playEmote(emote) end
			break
		end
	end
end)

-- Pointer tracking for Live follow
-- Screen areas that belong to Roblox controls or this window, so a touch there never steers
-- the arm. Fractions of the viewport, from the left (x) and the top (y).
local BLOCKED_ZONES = {
	{ x0 = 0, x1 = 0.45, y0 = 0.35, y1 = 1 }, -- thumbstick
	{ x0 = 0.75, x1 = 1, y0 = 0.6, y1 = 1 }, -- jump button
	{ x0 = 0, x1 = 0.35, y0 = 0, y1 = 0.15 }, -- top-left menu and chat
	{ x0 = 0.65, x1 = 1, y0 = 0, y1 = 0.15 }, -- top-right corner
}

local function inBlockedZone(pos)
	local view = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
	if not view or view.X <= 0 or view.Y <= 0 then return false end
	local fx, fy = pos.X / view.X, pos.Y / view.Y
	for _, z in ipairs(BLOCKED_ZONES) do
		if fx >= z.x0 and fx <= z.x1 and fy >= z.y0 and fy <= z.y1 then
			return true
		end
	end
	return false
end

-- True when a touch or click lands on the window, the minimized tab or a blocked zone. A
-- minimized window is off-screen and covers nothing.
local function isBlocked(pos)
	local function inside(obj)
		local a, s = obj.AbsolutePosition, obj.AbsoluteSize
		return pos.X >= a.X and pos.X <= a.X + s.X and pos.Y >= a.Y and pos.Y <= a.Y + s.Y
	end
	if inBlockedZone(pos) then
		return true
	end
	if not minimized and win.Visible and inside(win) then
		return true
	end
	if sideTab and sideTab.Visible and inside(sideTab) then
		return true
	end
	return false
end

local function usesTouchOnly()
	return UIS.TouchEnabled and not UIS.MouseEnabled
end

local activeTouch = nil
ctx.bind(UIS.InputBegan, function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.Touch then
		if not activeTouch and not isBlocked(input.Position) then
			activeTouch = input
			touching = true
			pointerActive = true
			pointer = input.Position
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not usesTouchOnly() then
		local pos = UIS:GetMouseLocation()
		if not isBlocked(pos) then
			pointerActive = true
			pointer = pos
		end
	end
end)
ctx.bind(UIS.InputChanged, function(input)
	if input == activeTouch and input.UserInputType == Enum.UserInputType.Touch then
		pointerActive = not isBlocked(input.Position)
		pointer = pointerActive and input.Position or nil
	elseif input.UserInputType == Enum.UserInputType.MouseMovement and pointerActive and not usesTouchOnly() then
		pointerActive = not isBlocked(input.Position)
		pointer = pointerActive and input.Position or nil
	end
end)
ctx.bind(UIS.InputEnded, function(input)
	if input == activeTouch then
		activeTouch = nil
		touching = false
		pointerActive = false
		pointer = nil
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		pointerActive = false
		pointer = nil
	end
end)

-- The point Live follow aims at: the last finger or mouse position. It is kept when the
-- finger lifts, so the arm stays where it was.
local function activePointer()
	if pointerActive and pointer then
		return pointer
	end
	return nil
end

local lastPoint = nil
local smoothPoint = nil

local function releaseReach()
	lastPoint = nil
	smoothPoint = nil
	if reaching then
		local R = ctx.reanim
		if R and R.reach_set then
			for limb in pairs(selectedReachLimbs) do
				pcall(R.reach_set, limb, nil)
			end
		end
		reaching = false
	end
end

-- Moves the arm toward the pointer every frame while Live follow is on
ctx.bind(RunService.RenderStepped, function(dt)
	if not live then
		return
	end
	if not pointerActive then
		if reaching then
			releaseReach()
		end
		return
	end
	local R = ctx.reanim
	local cam = workspace.CurrentCamera
	if not R or not cam then
		return
	end
	local p = activePointer()
	if not p then
		if reaching then releaseReach() end
		return
	end
	local ray = cam:ScreenPointToRay(p.X, p.Y)
	local ignore = {}
	if LP.Character then
		ignore[#ignore + 1] = LP.Character
	end
	-- The reanimate copy moves, so aiming at it makes the arm chase itself
	for _, child in ipairs(workspace:GetChildren()) do
		if child.Name == "Reanimation" then
			ignore[#ignore + 1] = child
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local rayRange = infiniteReach and INFINITE_REACH_RANGE or DEFAULT_REACH_RANGE
	local hit = workspace:Raycast(ray.Origin, ray.Direction * rayRange, params)
	-- Infinite reach extends the raycast query, not the miss fallback; otherwise a
	-- miss can send the arm hundreds of thousands of studs away.
	local raw = hit and hit.Position or (ray.Origin + ray.Direction * FALLBACK_REACH)
	-- Exponential smoothing is stable across frame-rate changes.
	local alpha = 1 - math.exp(-math.clamp(dt, 0, 0.1) * 12)
	smoothPoint = smoothPoint and smoothPoint:Lerp(raw, alpha) or raw
	local point = smoothPoint
	if reaching and lastPoint and (point - lastPoint).Magnitude < 0.1 then
		return
	end
	local anyOk = false
	local lastErr = nil
	for limb in pairs(selectedReachLimbs) do
		local ok, err = R.reach_set(limb, point, nil)
		if ok ~= false then
			anyOk = true
		else
			lastErr = err
		end
	end
	lastPoint = point
	if not anyOk then
		live = false
		releaseReach()
		if not warned then
			warned = true
			ctx.notify("Live follow", tostring(lastErr or "Could not reach"), 3)
		end
		return
	end
	reaching = true
end)

-- Rendering -------------------------------------------------------------------

local order = 0

local function nextOrder()
	order += 1
	return order
end

local function label(parent, props)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.Gotham
	t.TextColor3 = SUB
	t.TextSize = 11
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextWrapped = true
	for k, v in pairs(props) do
		t[k] = v
	end
	t.Parent = parent
	return t
end

local function card(height)
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, 0, 0, height)
	f.BackgroundColor3 = CARD
	f.BorderSizePixel = 0
	f.LayoutOrder = nextOrder()
	f.Parent = body
	corner(f, 14)
	local stroke = Instance.new("UIStroke")
	stroke.Color = C.border
	stroke.Thickness = 1
	stroke.Transparency = 0.35
	stroke.Parent = f
	return f
end

local function pill(parent, text, color, width)
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, -10, 0.5, 0)
	b.Size = UDim2.fromOffset(width or 84, 30)
	b.BackgroundColor3 = color or OFF
	b.AutoButtonColor = true
	b.Font = Enum.Font.GothamBold
	b.Text = text
	b.TextColor3 = WHITE
	b.TextSize = 12
	b.TextTruncate = Enum.TextTruncate.AtEnd
	b.Parent = parent
	corner(b, 8)
	return b
end

local function resolve(v)
	if type(v) == "function" then
		local ok, res = pcall(v)
		if ok then
			return res
		end
		return nil
	end
	return v
end

local rebuild

local function header(text)
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, 0, 0, 22)
	f.BackgroundTransparency = 1
	f.LayoutOrder = nextOrder()
	f.Parent = body
	label(f, { Size = UDim2.new(1, 0, 1, 0), Text = string.upper(text), Font = Enum.Font.GothamBold, TextColor3 = ACCENT, TextSize = 11 })
end

local function titleAndDesc(parent, name, desc, rightInset)
	label(parent, {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -(rightInset or 20), 0, 16),
		Text = name or "",
		Font = Enum.Font.GothamBold,
		TextColor3 = WHITE,
		TextSize = 13,
	})
	if desc and desc ~= "" then
		label(parent, {
			Position = UDim2.fromOffset(12, 26),
			Size = UDim2.new(1, -(rightInset or 20), 0, 14),
			Text = tostring(resolve(desc)),
			TextSize = 10,
		})
	end
end

local function renderPlayerSearch(def)
	local holder = Instance.new("Frame")
	holder.Size = UDim2.new(1, 0, 0, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.BackgroundColor3 = CARD
	holder.BorderSizePixel = 0
	holder.LayoutOrder = nextOrder()
	holder.Parent = body
	corner(holder, 10)

	local hl = Instance.new("UIListLayout")
	hl.Padding = UDim.new(0, 6)
	hl.SortOrder = Enum.SortOrder.LayoutOrder
	hl.Parent = holder
	local hp = Instance.new("UIPadding")
	hp.PaddingTop = UDim.new(0, 8)
	hp.PaddingBottom = UDim.new(0, 8)
	hp.PaddingLeft = UDim.new(0, 10)
	hp.PaddingRight = UDim.new(0, 10)
	hp.Parent = holder

	label(holder, { Size = UDim2.new(1, 0, 0, 16), Text = def.name or "", Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextSize = 13, LayoutOrder = 1 })
	label(holder, { Size = UDim2.new(1, 0, 0, 14), Text = "Now: " .. tostring(resolve(def.get) or "None"), TextSize = 10, LayoutOrder = 2 })

	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 30)
	row.BackgroundTransparency = 1
	row.LayoutOrder = 3
	row.Parent = holder

	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -70, 0, 30)
	box.BackgroundColor3 = PANEL
	box.BorderSizePixel = 0
	box.ClearTextOnFocus = false
	box.Font = Enum.Font.Gotham
	box.PlaceholderText = "Username or display name"
	box.PlaceholderColor3 = Color3.fromRGB(110, 116, 128)
	box.Text = ""
	box.TextColor3 = WHITE
	box.TextSize = 12
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Parent = row
	corner(box, 8)
	local boxPad = Instance.new("UIPadding")
	boxPad.PaddingLeft = UDim.new(0, 8)
	boxPad.PaddingRight = UDim.new(0, 8)
	boxPad.Parent = box
	tapToFocus(box)

	local goBtn = Instance.new("TextButton")
	goBtn.AnchorPoint = Vector2.new(1, 0)
	goBtn.Position = UDim2.new(1, 0, 0, 0)
	goBtn.Size = UDim2.fromOffset(62, 30)
	goBtn.BackgroundColor3 = ACCENT
	goBtn.AutoButtonColor = true
	goBtn.Font = Enum.Font.GothamBold
	goBtn.Text = "Go"
	goBtn.TextColor3 = WHITE
	goBtn.TextSize = 12
	goBtn.Parent = row
	corner(goBtn, 8)

	local statusLabel = label(holder, { Size = UDim2.new(1, 0, 0, 14), Text = "", TextSize = 10, LayoutOrder = 4 })

	local options = resolve(def.options) or {}
	local function findPlayer(query)
		local q = string.lower(query)
		if q == "" then return nil end
		for _, opt in ipairs(options) do
			if string.lower(tostring(opt)) == q then return opt end
		end
		for _, opt in ipairs(options) do
			if string.find(string.lower(tostring(opt)), q, 1, true) then return opt end
		end
		local Players = game:GetService("Players")
		for _, plr in ipairs(Players:GetPlayers()) do
			if string.find(string.lower(plr.Name), q, 1, true) or string.find(string.lower(plr.DisplayName), q, 1, true) then
				for _, opt in ipairs(options) do
					if tostring(opt) == plr.Name or tostring(opt) == plr.DisplayName then return opt end
				end
			end
		end
		return nil
	end

	local function submit()
		local query = box.Text
		if query == "" then
			def.set("None")
			rebuild()
			return
		end
		local match = findPlayer(query)
		if match then
			def.set(match)
			rebuild()
		else
			statusLabel.Text = "No player found matching \"" .. query .. "\""
			statusLabel.TextColor3 = Color3.fromRGB(255, 100, 100)
		end
	end

	box.FocusLost:Connect(function(enterPressed)
		if enterPressed then submit() end
	end)
	ctx.bind(goBtn.Activated, submit)

	local clearBtn = Instance.new("TextButton")
	clearBtn.Size = UDim2.new(1, 0, 0, 26)
	clearBtn.BackgroundColor3 = OFF
	clearBtn.AutoButtonColor = true
	clearBtn.Font = Enum.Font.Gotham
	clearBtn.Text = "Clear"
	clearBtn.TextColor3 = SUB
	clearBtn.TextSize = 11
	clearBtn.LayoutOrder = 5
	clearBtn.Parent = holder
	corner(clearBtn, 7)
	ctx.bind(clearBtn.Activated, function()
		def.set("None")
		rebuild()
	end)
end

local function renderItem(def)
	if def.type == "choice" and (def.search or selectedGroup == "mimic" or selectedGroup == "live") then
		renderPlayerSearch(def)
		return
	end
	if def.type == "section" then
		header(def.name or "")
	elseif def.type == "label" then
		local f = Instance.new("Frame")
		f.Size = UDim2.new(1, 0, 0, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		f.BackgroundTransparency = 1
		f.LayoutOrder = nextOrder()
		f.Parent = body
		label(f, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = tostring(resolve(def.text) or "") })
	elseif def.type == "toggle" then
		local f = card(52)
		titleAndDesc(f, def.name, def.desc, 70)
		local on = resolve(def.get) and true or false

		local switch = Instance.new("TextButton")
		switch.AnchorPoint = Vector2.new(1, 0.5)
		switch.Position = UDim2.new(1, -10, 0.5, 0)
		switch.Size = UDim2.fromOffset(44, 24)
		switch.BackgroundColor3 = on and ACCENT or OFF
		switch.AutoButtonColor = false
		switch.Text = ""
		switch.Parent = f
		corner(switch, 12)

		local knob = Instance.new("Frame")
		knob.Size = UDim2.fromOffset(18, 18)
		knob.Position = on and UDim2.new(1, -21, 0, 3) or UDim2.fromOffset(3, 3)
		knob.BackgroundColor3 = WHITE
		knob.Parent = switch
		corner(knob, 9)

		switch.MouseButton1Click:Connect(function()
			def.set(not on)
			rebuild()
		end)
	elseif def.type == "button" then
		local f = card(48)
		titleAndDesc(f, def.name, def.desc, 20)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromScale(1, 1)
		b.BackgroundTransparency = 1
		b.Text = ""
		b.Parent = f
		b.MouseButton1Click:Connect(function()
			if def.run then
				def.run()
			end
			rebuild()
		end)
	elseif def.type == "choice" then
		local f = card(52)
		titleAndDesc(f, def.name, def.desc, 130)
		local current = resolve(def.get)
		local options = resolve(def.options) or {}
		local b = pill(f, tostring(current or "None"), ACCENT, 110)
		b.MouseButton1Click:Connect(function()
			if #options == 0 then
				return
			end
			local idx = 0
			for i, opt in ipairs(options) do
				if opt == current then
					idx = i
				end
			end
			local nextOpt = options[(idx % #options) + 1]
			def.set(nextOpt)
			rebuild()
		end)
	elseif def.type == "input" then
		local f = card(92)
		titleAndDesc(f, def.name, def.desc, 20)
		local box = Instance.new("TextBox")
		box.Position = UDim2.fromOffset(12, 48)
		box.Size = UDim2.new(1, -120, 0, 30)
		box.BackgroundColor3 = PANEL
		box.BorderSizePixel = 0
		box.ClearTextOnFocus = false
		box.Font = Enum.Font.Gotham
		box.PlaceholderText = def.placeholder or ""
		box.PlaceholderColor3 = Color3.fromRGB(110, 116, 128)
		box.Text = tostring(resolve(def.get) or "")
		box.TextColor3 = WHITE
		box.TextSize = 12
		box.TextXAlignment = Enum.TextXAlignment.Left
		box.Parent = f
		corner(box, 8)
		box.FocusLost:Connect(function()
			if def.set then
				def.set(box.Text)
			end
		end)
		local b = Instance.new("TextButton")
		b.AnchorPoint = Vector2.new(1, 0)
		b.Position = UDim2.new(1, -10, 0, 48)
		b.Size = UDim2.fromOffset(96, 30)
		b.BackgroundColor3 = ACCENT
		b.Font = Enum.Font.GothamBold
		b.Text = tostring(resolve(def.buttonText) or "Go")
		b.TextColor3 = WHITE
		b.TextSize = 12
		b.Parent = f
		corner(b, 8)
		b.MouseButton1Click:Connect(function()
			if box:IsFocused() then
				box:ReleaseFocus()
			end
			if def.set then
				def.set(box.Text)
			end
			if def.buttonRun then
				def.buttonRun(box.Text)
			end
			rebuild()
		end)
	elseif def.type == "slider" then
		local f = card(56)
		titleAndDesc(f, def.name, def.desc, 150)
		local min, max = def.min or 0, def.max or 100
		local step = def.step or 1
		local value = tonumber(resolve(def.get)) or min
		local function fmtVal(v)
			if step >= 1 then
				return tostring(math.floor(v + 0.5))
			end
			return string.format("%.2f", v)
		end
		local box = Instance.new("TextBox")
		box.AnchorPoint = Vector2.new(1, 0.5)
		box.Position = UDim2.new(1, -10, 0.5, 0)
		box.Size = UDim2.fromOffset(54, 28)
		box.BackgroundColor3 = PANEL
		box.BorderSizePixel = 0
		box.ClearTextOnFocus = false
		box.Font = Enum.Font.GothamBold
		box.Text = fmtVal(value)
		box.TextColor3 = WHITE
		box.TextSize = 12
		box.Parent = f
		corner(box, 8)
		local function apply(v)
			v = math.clamp(v, min, max)
			value = v
			box.Text = fmtVal(v)
			def.set(v)
		end
		box.FocusLost:Connect(function()
			local n = tonumber(box.Text)
			if n then
				apply(n)
			else
				box.Text = fmtVal(value)
			end
		end)
		local minus = pill(f, "-", OFF, 28)
		minus.AnchorPoint = Vector2.new(1, 0.5)
		minus.Position = UDim2.new(1, -72, 0.5, 0)
		minus.MouseButton1Click:Connect(function()
			apply(value - step)
		end)
		local plus = pill(f, "+", ACCENT, 28)
		plus.AnchorPoint = Vector2.new(1, 0.5)
		plus.Position = UDim2.new(1, -106, 0.5, 0)
		plus.MouseButton1Click:Connect(function()
			apply(value + step)
		end)
	elseif def.type == "actions" then
		local f = card(52)
		titleAndDesc(f, def.name, def.desc, 20 + 84 * #(def.actions or {}))
		local x = -10
		for _, act in ipairs(def.actions or {}) do
			local on = act.active and resolve(act.active) and true or false
			local b = pill(f, tostring(resolve(act.text) or ""), on and ACCENT or OFF, 76)
			b.Position = UDim2.new(1, x, 0.5, 0)
			x -= 82
			b.MouseButton1Click:Connect(function()
				if act.run then
					act.run()
				end
				rebuild()
			end)
		end
	end
end

-- The Live follow controls. They are the panel's own, not part of the Reanimate page.
local function renderLive()
	header("Live follow")
	local f = card(52)
	titleAndDesc(f, "Live follow", "Arm follows your finger, or your mouse on PC", 110)
	local b = pill(f, live and "On" or "Off", live and ACCENT or OFF)
	b.MouseButton1Click:Connect(function()
		live = not live
		if not live then
			releaseReach()
		end
		warned = false
		rebuild()
	end)

	local REACH_LIMBS = {
		{ id = "right",    label = "R Arm" },
		{ id = "left",     label = "L Arm" },
		{ id = "rightLeg", label = "R Leg" },
		{ id = "leftLeg",  label = "L Leg" },
	}

	local g = card(104)
	label(g, { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -20, 0, 16), Text = "Your limbs", Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextSize = 13 })
	label(g, { Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -20, 0, 14), Text = "Select which limbs follow your aim", TextSize = 10 })

	local limbGrid = Instance.new("Frame")
	limbGrid.Position = UDim2.fromOffset(10, 44)
	limbGrid.Size = UDim2.new(1, -20, 0, 52)
	limbGrid.BackgroundTransparency = 1
	limbGrid.Parent = g

	for i, limb in ipairs(REACH_LIMBS) do
		local selected = selectedReachLimbs[limb.id] == true
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local btn = Instance.new("TextButton")
		btn.Position = UDim2.new(col * 0.5, col * 3, 0, row * 28)
		btn.Size = UDim2.new(0.5, -6, 0, 24)
		btn.BackgroundColor3 = selected and ACCENT or OFF
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.GothamBold
		btn.Text = limb.label
		btn.TextColor3 = WHITE
		btn.TextSize = 12
		btn.Parent = limbGrid
		corner(btn, 6)
		btn.MouseButton1Click:Connect(function()
			local lid = limb.id
			if selectedReachLimbs[lid] then
				selectedReachLimbs[lid] = nil
				local R = ctx.reanim
				if R and R.reach_set then
					pcall(R.reach_set, lid, nil)
				end
			else
				selectedReachLimbs[lid] = true
			end
			rebuild()
		end)
	end

	local reachCard = card(52)
	titleAndDesc(reachCard, "Infinite reach", "Extend aim ray beyond the normal range", 110)
	local reachToggle = pill(reachCard, infiniteReach and "On" or "Off", infiniteReach and ACCENT or OFF)
	reachToggle.MouseButton1Click:Connect(function()
		infiniteReach = not infiniteReach
		lastPoint = nil
		smoothPoint = nil
		rebuild()
	end)
end

-- Pole: stretch a limb into a pole you can place anywhere
local POLE_LIMBS_UI = {
	{ id = "rightArm", label = "R Arm" },
	{ id = "leftArm",  label = "L Arm" },
	{ id = "rightLeg", label = "R Leg" },
	{ id = "leftLeg",  label = "L Leg" },
}
local selectedPoleLimbs = { rightArm = true }
local poleHeight = 16
local polePicking = false
local infinitePole = false

local function renderPoles()
	local R = ctx.reanim
	header("Poles")

	local limbCard = card(104)
	label(limbCard, { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -20, 0, 16), Text = "Limbs", Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextSize = 13 })
	label(limbCard, { Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -20, 0, 14), Text = "Pick which limbs become poles", TextSize = 10 })

	local limbGrid = Instance.new("Frame")
	limbGrid.Position = UDim2.fromOffset(10, 44)
	limbGrid.Size = UDim2.new(1, -20, 0, 52)
	limbGrid.BackgroundTransparency = 1
	limbGrid.Parent = limbCard

	for i, limb in ipairs(POLE_LIMBS_UI) do
		local selected = selectedPoleLimbs[limb.id] == true
		local active = R and R.pole_active and R.pole_active(limb.id)
		local color = active and Color3.fromRGB(220, 160, 50) or (selected and ACCENT or OFF)
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local btn = Instance.new("TextButton")
		btn.Position = UDim2.new(col * 0.5, col * 3, 0, row * 28)
		btn.Size = UDim2.new(0.5, -6, 0, 24)
		btn.BackgroundColor3 = color
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.GothamBold
		btn.Text = limb.label
		btn.TextColor3 = WHITE
		btn.TextSize = 12
		btn.Parent = limbGrid
		corner(btn, 6)
		btn.MouseButton1Click:Connect(function()
			selectedPoleLimbs[limb.id] = not selectedPoleLimbs[limb.id] or nil
			rebuild()
		end)
	end

	local heightCard = card(52)
	titleAndDesc(heightCard, "Height", string.format("%d studs", poleHeight), 130)
	local minus = pill(heightCard, "-", OFF, 36)
	minus.Position = UDim2.new(1, -56, 0.5, 0) -- pill anchors at its right middle
	minus.MouseButton1Click:Connect(function()
		poleHeight = math.max(4, poleHeight - 2)
		rebuild()
	end)
	local plus = pill(heightCard, "+", OFF, 36)
	plus.Position = UDim2.new(1, -10, 0.5, 0)
	plus.MouseButton1Click:Connect(function()
		poleHeight = math.min(100, poleHeight + 2)
		rebuild()
	end)

	local infCard = card(52)
	titleAndDesc(infCard, "Infinite length", "Stretch poles to max length", 110)
	local infToggle = pill(infCard, infinitePole and "On" or "Off", infinitePole and ACCENT or OFF)
	infToggle.MouseButton1Click:Connect(function()
		infinitePole = not infinitePole
		rebuild()
	end)

	local anySelected = false
	for _ in pairs(selectedPoleLimbs) do anySelected = true; break end

	local placeCard = card(44)
	local placeBtn = Instance.new("TextButton")
	placeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	placeBtn.Position = UDim2.new(0.5, 0, 0.5, 0)
	placeBtn.Size = UDim2.new(1, -24, 0, 30)
	placeBtn.BackgroundColor3 = polePicking and Color3.fromRGB(180, 60, 60) or (anySelected and ACCENT or OFF)
	placeBtn.AutoButtonColor = true
	placeBtn.Font = Enum.Font.GothamBold
	placeBtn.Text = polePicking and "Cancel" or "Place poles here"
	placeBtn.TextColor3 = WHITE
	placeBtn.TextSize = 13
	placeBtn.Parent = placeCard
	corner(placeBtn, 8)
	placeBtn.MouseButton1Click:Connect(function()
		if not R then return end
		if polePicking then
			polePicking = false
			rebuild()
			return
		end
		if not anySelected then
			ctx.notify("Poles", "Pick at least one limb first", 3)
			return
		end
		local lp = ctx.LP
		local char = lp and lp.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not hrp then
			ctx.notify("Poles", "No character", 3)
			return
		end
		local placed = 0
		local limbList = {}
		for id in pairs(selectedPoleLimbs) do
			limbList[#limbList + 1] = id
		end
		table.sort(limbList)
		local h = infinitePole and 1000000 or poleHeight
		for i, id in ipairs(limbList) do
			local offset = (i - (#limbList + 1) / 2) * 3
			local spot = hrp.CFrame * CFrame.new(offset, 0, -5)
			local ok = R.pole_place(spot, id, h)
			if ok then placed = placed + 1 end
		end
		if placed > 0 then
			ctx.notify("Poles", placed .. " pole(s) placed", 2)
		else
			ctx.notify("Poles", "Could not place poles", 3)
		end
		rebuild()
	end)

	local anyActive = R and R.pole_active and R.pole_active()
	if anyActive then
		local clearCard = card(44)
		local clearBtn = Instance.new("TextButton")
		clearBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		clearBtn.Position = UDim2.new(0.5, 0, 0.5, 0)
		clearBtn.Size = UDim2.new(1, -24, 0, 30)
		clearBtn.BackgroundColor3 = Color3.fromRGB(180, 60, 60)
		clearBtn.AutoButtonColor = true
		clearBtn.Font = Enum.Font.GothamBold
		clearBtn.Text = "Clear all poles"
		clearBtn.TextColor3 = WHITE
		clearBtn.TextSize = 13
		clearBtn.Parent = clearCard
		corner(clearBtn, 8)
		clearBtn.MouseButton1Click:Connect(function()
			if R and R.pole_clear then
				R.pole_clear()
			end
			rebuild()
		end)
	end
end

-- Attach to player: pick limbs, pick target body part, then type a player name
local ATTACH_LIMBS = {
	{ id = "leftArm", label = "L Arm" },
	{ id = "rightArm", label = "R Arm" },
	{ id = "leftLeg", label = "L Leg" },
	{ id = "rightLeg", label = "R Leg" },
}
local TARGET_PART_ROWS = {
	{ { id = "Head", label = "Head" }, { id = "UpperTorso", label = "Torso" }, { id = "LowerTorso", label = "Hips" } },
	{ { id = "LeftUpperArm", label = "L Arm" }, { id = "LeftHand", label = "L Hand" }, { id = "RightUpperArm", label = "R Arm" }, { id = "RightHand", label = "R Hand" } },
	{ { id = "LeftUpperLeg", label = "L Leg" }, { id = "LeftFoot", label = "L Foot" }, { id = "RightUpperLeg", label = "R Leg" }, { id = "RightFoot", label = "R Foot" } },
}
local selectedAttachLimbs = {}
local selectedTargetPart = nil
local attachedPlayer = nil

local function renderAttach(items)
	local R = ctx.reanim
	header("Attach to player")

	local limbCard = card(104)
	label(limbCard, { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -20, 0, 16), Text = "Your limbs", Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextSize = 13 })
	label(limbCard, { Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -20, 0, 14), Text = "Select which of your limbs to attach", TextSize = 10 })

	local limbGrid = Instance.new("Frame")
	limbGrid.Position = UDim2.fromOffset(10, 44)
	limbGrid.Size = UDim2.new(1, -20, 0, 52)
	limbGrid.BackgroundTransparency = 1
	limbGrid.Parent = limbCard

	for i, limb in ipairs(ATTACH_LIMBS) do
		local selected = selectedAttachLimbs[limb.id] == true
		local attached = R and R.trick_attached and R.trick_attached(limb.id)
		local color = selected and ACCENT or (attached and Color3.fromRGB(80, 180, 80) or OFF)
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local btn = Instance.new("TextButton")
		btn.Position = UDim2.new(col * 0.5, col * 3, 0, row * 28)
		btn.Size = UDim2.new(0.5, -6, 0, 24)
		btn.BackgroundColor3 = color
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.GothamBold
		btn.Text = limb.label
		btn.TextColor3 = WHITE
		btn.TextSize = 12
		btn.Parent = limbGrid
		corner(btn, 6)
		local lid = limb.id
		btn.MouseButton1Click:Connect(function()
			selectedAttachLimbs[lid] = not selectedAttachLimbs[lid]
			if R and R.trick_attach and attachedPlayer and attachedPlayer.Parent then
				if selectedAttachLimbs[lid] then
					R.trick_attach(lid, attachedPlayer, selectedTargetPart)
				else
					R.trick_attach(lid, nil)
				end
			end
			rebuild()
		end)
	end

	local rowHeight = #TARGET_PART_ROWS * 28
	local targetCard = card(44 + rowHeight)
	label(targetCard, { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -20, 0, 16), Text = "Their body part", Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextSize = 13 })
	label(targetCard, { Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -20, 0, 14), Text = "Nothing picked: their chest, facing you. Torso: its middle", TextSize = 10 })

	for ri, row in ipairs(TARGET_PART_ROWS) do
		local rowFrame = Instance.new("Frame")
		rowFrame.Position = UDim2.fromOffset(10, 40 + (ri - 1) * 28)
		rowFrame.Size = UDim2.new(1, -20, 0, 24)
		rowFrame.BackgroundTransparency = 1
		rowFrame.Parent = targetCard

		local n = #row
		for ci, part in ipairs(row) do
			local selected = selectedTargetPart == part.id
			local btn = Instance.new("TextButton")
			btn.Position = UDim2.new((ci - 1) / n, 3, 0, 0)
			btn.Size = UDim2.new(1 / n, -6, 1, 0)
			btn.BackgroundColor3 = selected and ACCENT or OFF
			btn.AutoButtonColor = true
			btn.Font = Enum.Font.Gotham
			btn.Text = part.label
			btn.TextColor3 = WHITE
			btn.TextSize = 10
			btn.Parent = rowFrame
			corner(btn, 6)
			local pid = part.id
			btn.MouseButton1Click:Connect(function()
				if selectedTargetPart == pid then
					selectedTargetPart = nil
				else
					selectedTargetPart = pid
				end
				if R and R.trick_attach and attachedPlayer and attachedPlayer.Parent then
					for lid, sel in pairs(selectedAttachLimbs) do
						if sel then
							R.trick_attach(lid, attachedPlayer, selectedTargetPart)
						end
					end
				end
				rebuild()
			end)
		end
	end

	local attachedName = attachedPlayer and attachedPlayer.Parent and attachedPlayer.DisplayName
	local searchCard = card(attachedName and 94 or 80)
	label(searchCard, { Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -20, 0, 16), Text = "Attach to", Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextSize = 13 })
	if attachedName then
		label(searchCard, { Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -20, 0, 14), Text = "Locked to: " .. attachedName .. "  (change limbs/parts live)", TextSize = 10, TextColor3 = Color3.fromRGB(80, 220, 80) })
	else
		label(searchCard, { Position = UDim2.fromOffset(12, 26), Size = UDim2.new(1, -20, 0, 14), Text = "Type a username or display name", TextSize = 10 })
	end

	local searchRow = Instance.new("Frame")
	searchRow.Position = UDim2.fromOffset(10, 44)
	searchRow.Size = UDim2.new(1, -20, 0, 30)
	searchRow.BackgroundTransparency = 1
	searchRow.Parent = searchCard

	local searchBox = Instance.new("TextBox")
	searchBox.Size = UDim2.new(1, -70, 0, 30)
	searchBox.BackgroundColor3 = PANEL
	searchBox.BorderSizePixel = 0
	searchBox.ClearTextOnFocus = false
	searchBox.Font = Enum.Font.Gotham
	searchBox.PlaceholderText = "Username or display name"
	searchBox.PlaceholderColor3 = Color3.fromRGB(110, 116, 128)
	searchBox.Text = ""
	searchBox.TextColor3 = WHITE
	searchBox.TextSize = 12
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.Parent = searchRow
	corner(searchBox, 8)
	tapToFocus(searchBox)
	local sbPad = Instance.new("UIPadding")
	sbPad.PaddingLeft = UDim.new(0, 8)
	sbPad.PaddingRight = UDim.new(0, 8)
	sbPad.Parent = searchBox

	local attachBtn = Instance.new("TextButton")
	attachBtn.AnchorPoint = Vector2.new(1, 0)
	attachBtn.Position = UDim2.new(1, 0, 0, 0)
	attachBtn.Size = UDim2.fromOffset(62, 30)
	attachBtn.BackgroundColor3 = ACCENT
	attachBtn.AutoButtonColor = true
	attachBtn.Font = Enum.Font.GothamBold
	attachBtn.Text = "Attach"
	attachBtn.TextColor3 = WHITE
	attachBtn.TextSize = 12
	attachBtn.Parent = searchRow
	corner(attachBtn, 8)

	local statusFrame = Instance.new("Frame")
	statusFrame.Size = UDim2.new(1, 0, 0, 0)
	statusFrame.AutomaticSize = Enum.AutomaticSize.Y
	statusFrame.BackgroundTransparency = 1
	statusFrame.LayoutOrder = nextOrder()
	statusFrame.Parent = body

	local function doAttach()
		local query = searchBox.Text
		if not R or not R.trick_attach then
			local sl = label(statusFrame, { Size = UDim2.new(1, 0, 0, 14), Text = "Reanimate not loaded", TextSize = 10 })
			sl.TextColor3 = Color3.fromRGB(255, 100, 100)
			return
		end
		if query == "" then
			local sl = label(statusFrame, { Size = UDim2.new(1, 0, 0, 14), Text = "Type a player name first", TextSize = 10 })
			sl.TextColor3 = Color3.fromRGB(255, 100, 100)
			return
		end
		local Players = game:GetService("Players")
		local q = string.lower(query)
		local foundPlayer = nil
		for _, plr in ipairs(Players:GetPlayers()) do
			if string.find(string.lower(plr.Name), q, 1, true) or string.find(string.lower(plr.DisplayName), q, 1, true) then
				foundPlayer = plr
				break
			end
		end
		if not foundPlayer then
			local sl = label(statusFrame, { Size = UDim2.new(1, 0, 0, 14), Text = "No player found matching \"" .. query .. "\"", TextSize = 10 })
			sl.TextColor3 = Color3.fromRGB(255, 100, 100)
			return
		end
		attachedPlayer = foundPlayer
		local errs = {}
		for lid, sel in pairs(selectedAttachLimbs) do
			if sel then
				local ok, err = R.trick_attach(lid, foundPlayer, selectedTargetPart)
				if not ok and err then table.insert(errs, lid .. ": " .. err) end
			end
		end
		if #errs > 0 then
			local sl = label(statusFrame, { Size = UDim2.new(1, 0, 0, 14), Text = table.concat(errs, "; "), TextSize = 10 })
			sl.TextColor3 = Color3.fromRGB(255, 100, 100)
		end
		rebuild()
	end

	searchBox.FocusLost:Connect(function(enterPressed) if enterPressed then doAttach() end end)
	ctx.bind(attachBtn.Activated, doAttach)

	local detachBtn = Instance.new("TextButton")
	detachBtn.Size = UDim2.new(1, 0, 0, 28)
	detachBtn.BackgroundColor3 = OFF
	detachBtn.AutoButtonColor = true
	detachBtn.Font = Enum.Font.Gotham
	detachBtn.Text = "Detach all"
	detachBtn.TextColor3 = SUB
	detachBtn.TextSize = 11
	detachBtn.LayoutOrder = nextOrder()
	detachBtn.Parent = body
	corner(detachBtn, 7)
	ctx.bind(detachBtn.Activated, function()
		if R and R.trick_attach then
			for _, limb in ipairs(ATTACH_LIMBS) do
				R.trick_attach(limb.id, nil)
			end
		end
		selectedAttachLimbs = {}
		attachedPlayer = nil
		selectedTargetPart = nil
		rebuild()
	end)
end

-- Splits the Reanimate page items into buckets keyed by their section name
local function bucketItems(items)
	local buckets = {}
	local current = nil
	for _, def in ipairs(items) do
		if def.type == "section" then
			current = def.name
		end
		if current then
			buckets[current] = buckets[current] or {}
			table.insert(buckets[current], def)
		end
	end
	return buckets
end

local function groupInfo(id)
	for _, g in ipairs(GROUPS) do
		if g.id == id then
			return g
		end
	end
	return GROUPS[1]
end

-- The search group: one search box that finds controls from every reanim section
local searchText = ""

local function renderSearch(items)
	local f = card(44)
	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(10, 7)
	box.Size = UDim2.new(1, -20, 0, 30)
	box.BackgroundColor3 = PANEL
	box.BorderSizePixel = 0
	box.ClearTextOnFocus = false
	box.Font = Enum.Font.Gotham
	box.PlaceholderText = "Search reanimate controls"
	box.PlaceholderColor3 = Color3.fromRGB(110, 116, 128)
	box.Text = searchText
	box.TextColor3 = WHITE
	box.TextSize = 12
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Parent = f
	corner(box, 8)
	tapToFocus(box)
	box.FocusLost:Connect(function()
		searchText = box.Text
		rebuild()
	end)

	local q = string.lower(searchText)
	if q == "" then
		label(body, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = "Type to find a control, for example: fly, leg, spider, mimic" })
		return
	end
	local shown = 0
	for _, def in ipairs(items) do
		if def.type ~= "section" then
			local hay = string.lower((def.name or "") .. " " .. tostring(resolve(def.desc) or "") .. " " .. (def.keywords or ""))
			if string.find(hay, q, 1, true) then
				shown += 1
				renderItem(def)
			end
		end
	end
	if shown == 0 then
		label(body, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = "Nothing matches that." })
	end
end

local emoteQuery = ""
local emoteFilter = "all"
local emoteCategoryFilter = "all"
loadEmoteFavs()
loadEmoteBinds()

local NSFW_KEYWORDS = {
	"thrust", "twerk", "hump", "fuck", "blowjob", "dick", "missionary",
	"cowgirl", "scissor", "grind", "ass slap", "sex", "ride it", "jerk",
	"motorboat", "footjob", "cave dive", "feel up", "meat slap", "suck",
	"lap dance", "pole dance", "strip", "doggy", "gyat", "freaky",
	"devious rub", "face grind", "head fuck", "double rub", "half missionary",
	"wall hump", "hip fuck", "d all in", "og sex", "reverse cowgirl",
	"side fuck", "sgo thrust", "sexy", "nsfw", "rub", "caress",
}
local WALK_KEYWORDS = { "walk", "run", "stride", "step", "jog", "sprint", "strut", "march", "nicki walk", "scared run" }
local IDLE_KEYWORDS = { "idle", "afk", "standing", "rest", "pose", "sit", "lean", "vibe idle", "float", "lay" }

local function classifyEmote(title)
	local low = string.lower(title)
	for _, kw in ipairs(NSFW_KEYWORDS) do
		if string.find(low, kw, 1, true) then return "nsfw" end
	end
	for _, kw in ipairs(WALK_KEYWORDS) do
		if string.find(low, kw, 1, true) then return "walk" end
	end
	for _, kw in ipairs(IDLE_KEYWORDS) do
		if string.find(low, kw, 1, true) then return "idle" end
	end
	return "normal"
end

local stateAnims = { idle = nil, walk = nil, jump = nil }
local stateAnimsEnabled = false
local stateAnimConn = nil
local stateAssigning = nil
local lastStateSwitch = 0

local function getEmoteUrl(emote)
	if emote.online and emote.url then return emote.url end
	if emote.file then return EMOTE_BASE_URL .. emote.file end
	return nil
end

local function stopStateAnims()
	if stateAnimConn then stateAnimConn:Disconnect() stateAnimConn = nil end
end

local function startStateAnims()
	stopStateAnims()
	if not stateAnimsEnabled then return end
	local R = ctx.reanim
	if not R then return end
	local Run = ctx.services.RunService
	local lp = ctx.LP
	local lastState = ""
	local pendingState = ""
	local pendingTime = 0
	local CONFIRM_TIME = 0.15
	stateAnimConn = Run.Heartbeat:Connect(function()
		if not stateAnimsEnabled then stopStateAnims() return end
		local char = lp and lp.Character
		if not char then return end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if not hum then return end
		local now = tick()
		local mag = hum.MoveDirection.Magnitude
		local newState
		if hum.FloorMaterial == Enum.Material.Air then
			newState = "jump"
		elseif lastState == "walk" then
			newState = mag >= 0.05 and "walk" or "idle"
		else
			newState = mag >= 0.1 and "walk" or "idle"
		end
		if newState == lastState then pendingState = "" return end
		if newState ~= pendingState then
			pendingState = newState
			pendingTime = now
			return
		end
		if now - pendingTime < CONFIRM_TIME then return end
		local slot = stateAnims[newState]
		if not slot then
			if newState == "jump" then pendingState = "" return end
			slot = stateAnims["idle"]
			if not slot then pendingState = "" return end
			newState = "idle"
			if newState == lastState then pendingState = "" return end
		end
		lastState = newState
		lastStateSwitch = now
		pendingState = ""
		local url = getEmoteUrl(slot)
		if url then
			task.spawn(function() R.play_animation(url, emoteSpeed) end)
		end
	end)
end
local EMOTE_BASE_URL = "https://raw.githubusercontent.com/aphesari1-spec/CHILLZ-ADMIN/refs/heads/claude/dreamy-meitner-gsnrai/"

local ONLINE_INDEX_URL = EMOTE_BASE_URL .. "emotes/online_index.lua"
local onlineEmotes = {}
local onlineLoaded = false
local onlineLoading = false
local onlineCategoryFilter = "all"
local onlineScrollOffset = 0
local ONLINE_PAGE_SIZE = 60
local emoteScrollOffset = 0
local EMOTE_PAGE_SIZE = 60

local function loadOnlineIndex()
	if onlineLoaded or onlineLoading then return end
	onlineLoading = true
	task.spawn(function()
		local ok, src = pcall(function() return game:HttpGet(ONLINE_INDEX_URL) end)
		if not ok or type(src) ~= "string" or src == "" then
			onlineLoading = false
			return
		end
		local okFn, fn = pcall(loadstring, src)
		if not okFn or type(fn) ~= "function" then
			onlineLoading = false
			return
		end
		local okRun, list = pcall(fn)
		if not okRun or type(list) ~= "table" then
			onlineLoading = false
			return
		end
		local built = {}
		for _, entry in ipairs(list) do
			if type(entry) == "table" and type(entry.n) == "string" and type(entry.u) == "string" then
				built[#built + 1] = {
					name = entry.n,
					url = entry.u,
					category = entry.c or "",
					nameLower = string.lower(entry.n),
				}
			end
		end
		onlineEmotes = built
		onlineLoaded = true
		onlineLoading = false
		if rebuild then pcall(rebuild) end
	end)
end

local onlinePlayingName = nil
local onlinePlayingCategory = nil

local function findEmote(id)
	for _, e in ipairs(EMOTES) do
		if e.id == id then return e end
	end
	if type(id) == "string" and string.sub(id, 1, 7) == "online_" and onlinePlayingName then
		return { id = id, title = onlinePlayingName, caption = onlinePlayingCategory or "Online emote" }
	end
	return nil
end

local EMOTE_MANIFEST_URL = EMOTE_BASE_URL .. "emotes/manifest.lua"

-- Pulls the emote list from the small emotes/manifest.lua so new emotes can be added by editing that
-- one file (plus dropping the clip's .lua in emotes/) with no script change. The manifest is tiny;
-- each clip's (often multi-MB) keyframe file is only fetched when the emote is actually played. If
-- the manifest can't be loaded the built-in list stays. User-imported emotes are never touched.
local function loadManifestEmotes()
	task.spawn(function()
		local ok, src = pcall(function() return game:HttpGet(EMOTE_MANIFEST_URL) end)
		if not ok or type(src) ~= "string" or src == "" then return end
		local okFn, fn = pcall(loadstring, src)
		if not okFn or type(fn) ~= "function" then return end
		local okRun, list = pcall(fn)
		if not okRun or type(list) ~= "table" then return end
		local managed = {}
		for _, c in ipairs(list) do
			if type(c) == "table" and type(c.title) == "string" and type(c.file) == "string" then
				managed[#managed + 1] = {
					id = c.id or ("manifest_" .. string.lower((c.title:gsub("[^%w]+", "_")))),
					title = c.title,
					caption = c.caption or "",
					file = c.file,
					custom = c.custom ~= false,
					managed = true,
				}
			end
		end
		if #managed == 0 then return end
		-- Swap the managed set (built-in or a previous manifest load) for the fresh one; keep
		-- user-imported emotes exactly where they are.
		for i = #EMOTES, 1, -1 do
			if EMOTES[i].managed then table.remove(EMOTES, i) end
		end
		for i = #managed, 1, -1 do
			table.insert(EMOTES, 1, managed[i])
		end
		if rebuild then pcall(rebuild) end
	end)
end

local emotePaused = false
local emoteSpeed = 1.0
local emoteUpdateConn = nil
local SPEED_MIN, SPEED_MAX = 0.25, 3.0
local speedDragging = false
local speedSliderSet = nil
ctx.bind(UIS.InputChanged, function(input)
	if speedDragging and speedSliderSet and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		speedSliderSet(input.Position.X)
	end
end)
ctx.bind(UIS.InputEnded, function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		speedDragging = false
	end
end)

local function formatTime(seconds)
	if not seconds or seconds ~= seconds then return "0:00" end
	local s = math.floor(seconds)
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local stopEmote -- forward decl
local renderFooter

renderFooter = function()
	for _, ch in ipairs(footer:GetChildren()) do
		if ch ~= footerDivider then ch:Destroy() end
	end
	footer.BackgroundColor3 = PANEL
	footerDivider.BackgroundColor3 = OFF

	local nowEmote = playingEmote and findEmote(playingEmote) or nil
	local isOff = not ctx.reanim or not (ctx.reanim.is_reanimated and ctx.reanim.is_reanimated())
	local statusStr = nowEmote and (emotePaused and "Paused" or "Playing") or (isOff and "Off" or "Idle")

	local titleLbl = label(footer, {
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.new(1, -120, 0, 16),
		Font = Enum.Font.GothamBold,
		Text = nowEmote and nowEmote.title or "Nothing playing",
		TextColor3 = WHITE,
		TextSize = 11,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	label(footer, {
		Position = UDim2.fromOffset(10, 21),
		Size = UDim2.new(0, 40, 0, 12),
		Text = statusStr,
		TextSize = 9,
	})

	local btnSz = 22
	local btnY = 6
	local gap = 4
	local function footerBtn(symbol, idx)
		local b = Instance.new("TextButton")
		b.AnchorPoint = Vector2.new(1, 0)
		b.Position = UDim2.new(1, -(8 + (btnSz + gap) * idx), 0, btnY)
		b.Size = UDim2.fromOffset(btnSz, btnSz)
		b.BackgroundColor3 = Color3.fromRGB(55, 60, 70)
		b.BackgroundTransparency = 0
		b.AutoButtonColor = true
		b.Font = Enum.Font.GothamBold
		b.Text = symbol
		b.TextColor3 = WHITE
		b.TextSize = 11
		b.Parent = footer
		corner(b, 4)
		return b
	end

	local skipBtn = footerBtn("\xE2\x8F\xAE", 0)
	local stopBtn = footerBtn("\xE2\x96\xA0", 1)
	local playBtn = footerBtn(emotePaused and "\xE2\x96\xB6" or "\xE2\x8F\xB8", 2)

	ctx.bind(playBtn.Activated, function()
		if not nowEmote then return end
		emotePaused = not emotePaused
		local R = ctx.reanim
		if R then pcall(R.set_animation_paused, emotePaused) end
		renderFooter()
	end)
	ctx.bind(stopBtn.Activated, function()
		stopEmote()
		renderFooter()
	end)
	ctx.bind(skipBtn.Activated, function()
		stopEmote()
		renderFooter()
	end)

	local speedTrack = Instance.new("Frame")
	speedTrack.Position = UDim2.fromOffset(10, 36)
	speedTrack.Size = UDim2.new(1, -60, 0, 4)
	speedTrack.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
	speedTrack.BorderSizePixel = 0
	speedTrack.Parent = footer
	corner(speedTrack, 2)

	local speedFill = Instance.new("Frame")
	speedFill.Size = UDim2.new(0, 0, 1, 0)
	speedFill.BackgroundColor3 = C.accent
	speedFill.BorderSizePixel = 0
	speedFill.Parent = speedTrack
	corner(speedFill, 2)

	local speedThumb = Instance.new("Frame")
	speedThumb.AnchorPoint = Vector2.new(0.5, 0.5)
	speedThumb.Size = UDim2.fromOffset(10, 10)
	speedThumb.Position = UDim2.new(0, 0, 0.5, 0)
	speedThumb.BackgroundColor3 = WHITE
	speedThumb.BorderSizePixel = 0
	speedThumb.ZIndex = 2
	speedThumb.Parent = speedTrack
	corner(speedThumb, 5)

	local speedLbl = label(footer, {
		Position = UDim2.new(1, -48, 0, 32),
		Size = UDim2.fromOffset(38, 12),
		Text = string.format("%.2gx", emoteSpeed),
		TextSize = 10,
		Font = Enum.Font.GothamBold,
		TextColor3 = SUB,
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local function renderSpeed(speed)
		local frac = (speed - SPEED_MIN) / (SPEED_MAX - SPEED_MIN)
		speedFill.Size = UDim2.new(frac, 0, 1, 0)
		speedThumb.Position = UDim2.new(frac, 0, 0.5, 0)
		speedLbl.Text = string.format("%.2gx", speed)
	end
	local function setSpeedFromX(x)
		local width = math.max(speedTrack.AbsoluteSize.X, 1)
		local frac = math.clamp((x - speedTrack.AbsolutePosition.X) / width, 0, 1)
		local speed = math.floor((SPEED_MIN + frac * (SPEED_MAX - SPEED_MIN)) / 0.05 + 0.5) * 0.05
		speed = math.clamp(speed, SPEED_MIN, SPEED_MAX)
		emoteSpeed = speed
		renderSpeed(speed)
		local R = ctx.reanim
		if R then pcall(R.set_animation_speed, speed) end
	end
	renderSpeed(emoteSpeed)
	speedSliderSet = setSpeedFromX

	local speedHit = Instance.new("TextButton")
	speedHit.BackgroundTransparency = 1
	speedHit.Text = ""
	speedHit.AutoButtonColor = false
	speedHit.Size = UDim2.new(1, 0, 0, 24)
	speedHit.Position = UDim2.new(0, 0, 0.5, -12)
	speedHit.ZIndex = 3
	speedHit.Parent = speedTrack
	speedHit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			speedDragging = true
			setSpeedFromX(input.Position.X)
		end
	end)

	if emoteUpdateConn then emoteUpdateConn:Disconnect(); emoteUpdateConn = nil end
	footer.Visible = true
end

stopEmote = function()
	playingEmote = nil
	onlinePlayingName = nil
	onlinePlayingCategory = nil
	emotePaused = false
	speedDragging = false
	speedSliderSet = nil
	local R = ctx.reanim
	if R then pcall(R.stop_animation) end
	if emoteUpdateConn then
		emoteUpdateConn:Disconnect()
		emoteUpdateConn = nil
	end
end

local function playEmote(emote)
	local R = ctx.reanim
	if not R then
		ctx.notify("Emotes", "Reanimate not loaded", 3)
		return
	end
	if playingEmote == emote.id then
		stopEmote()
		rebuild()
		return
	end
	playingEmote = emote.id
	rebuild()
	local err
	if emote.localPath then
		local ok, src = pcall(readfile, emote.localPath)
		if not ok or not src or src == "" then
			playingEmote = nil
			ctx.notify("Emotes", "Could not read emote file", 4)
			rebuild()
			return
		end
		local ok2, fn = pcall(loadstring, src)
		if not ok2 or not fn then
			playingEmote = nil
			ctx.notify("Emotes", "Invalid emote file", 4)
			rebuild()
			return
		end
		local ok3, data = pcall(fn)
		if not ok3 or type(data) ~= "table" then
			playingEmote = nil
			ctx.notify("Emotes", "Emote file did not return a table", 4)
			rebuild()
			return
		end
		err = R.play_keyframes(data, emote.title, emoteSpeed)
	elseif emote.online and emote.url then
		err = R.play_animation(emote.url, emoteSpeed)
	else
		err = R.play_animation(EMOTE_BASE_URL .. emote.file, emoteSpeed)
	end
	if err then
		playingEmote = nil
		ctx.notify("Emotes", tostring(err), 4)
		rebuild()
	end
end

local function emoteMatches(emote)
	if emoteFilter == "favorites" and not favoriteEmotes[emote.id] then return false end
	if emoteFilter == "custom" and not emote.userAdded then return false end
	if emoteFilter == "all" and emoteCategoryFilter ~= "all" then
		local cat = classifyEmote(emote.title)
		if cat ~= emoteCategoryFilter then return false end
	end
	local q = string.lower(emoteQuery)
	if q == "" then return true end
	return string.find(string.lower(emote.title .. " " .. (emote.caption or "")), q, 1, true) ~= nil
end

local function renderEmoteRow(emote)
	local row = card(54)
	local isPlaying = playingEmote == emote.id
	local isFav = favoriteEmotes[emote.id] == true

	local play = Instance.new("TextButton")
	play.BackgroundTransparency = 1
	play.Size = UDim2.new(1, -110, 1, 0)
	play.Text = ""
	play.ZIndex = 2
	play.Parent = row

	label(row, {
		Position = UDim2.fromOffset(14, 9),
		Size = UDim2.new(1, -116, 0, 18),
		Font = Enum.Font.GothamBold,
		Text = emote.title,
		TextColor3 = isPlaying and ACCENT or WHITE,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	label(row, {
		Position = UDim2.fromOffset(14, 29),
		Size = UDim2.new(1, -116, 0, 14),
		Text = isPlaying and "Playing" or (emote.caption or ""),
		TextSize = 11,
	})

	local star = Instance.new("TextButton")
	star.AnchorPoint = Vector2.new(1, 0.5)
	star.Position = UDim2.new(1, -86, 0.5, 0)
	star.Size = UDim2.fromOffset(24, 24)
	star.BackgroundTransparency = 1
	star.Font = Enum.Font.GothamBold
	star.Text = isFav and "★" or "☆"
	star.TextColor3 = isFav and ACCENT or SUB
	star.TextSize = 16
	star.ZIndex = 3
	star.Parent = row
	-- Outline Lucide star when not a favorite; Lucide has no filled star, so a favorite keeps ★.
	if not isFav and glyph then glyph(star, "star", 15, SUB) end

	local id = emote.id

	local boundKey = emoteBinds[id]
	local bindBtn = Instance.new("TextButton")
	bindBtn.AnchorPoint = Vector2.new(1, 0.5)
	bindBtn.Position = UDim2.new(1, -44, 0.5, 0)
	bindBtn.Size = UDim2.fromOffset(40, 22)
	bindBtn.BackgroundColor3 = boundKey and ACCENT or Color3.fromRGB(50, 54, 68)
	bindBtn.BackgroundTransparency = 0
	bindBtn.Font = Enum.Font.GothamBold
	bindBtn.Text = boundKey and keyNameShort(boundKey) or "..."
	bindBtn.TextColor3 = boundKey and Color3.new(0, 0, 0) or SUB
	bindBtn.TextSize = 10
	bindBtn.ZIndex = 3
	bindBtn.AutoButtonColor = false
	bindBtn.Parent = row
	corner(bindBtn, 6)
	if capturingBindFor == id then
		bindBtn.Text = "press key"
		bindBtn.BackgroundColor3 = Color3.fromRGB(220, 180, 60)
		bindBtn.TextColor3 = Color3.new(0, 0, 0)
	end

	ctx.bind(bindBtn.Activated, function()
		if capturingBindFor == id then
			emoteBinds[id] = nil
			capturingBindFor = nil
			saveEmoteBinds()
			rebuild()
			return
		end
		capturingBindFor = id
		rebuild()
	end)

	ctx.bind(star.Activated, function()
		if favoriteEmotes[id] then
			favoriteEmotes[id] = nil
		else
			favoriteEmotes[id] = true
		end
		saveEmoteFavs()
		rebuild()
	end)
	ctx.bind(play.Activated, function()
		if stateAssigning then
			stateAnims[stateAssigning] = emote
			stateAssigning = nil
			ctx.notify("Emotes", "Set " .. emote.title .. " as state emote", 2)
			rebuild()
			return
		end
		playEmote(emote)
	end)
	return row
end

local function renderEmotes()
	local search = card(40)
	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(10, 6)
	box.Size = UDim2.new(1, -20, 0, 28)
	box.BackgroundColor3 = PANEL
	box.BorderSizePixel = 0
	box.ClearTextOnFocus = false
	box.Font = Enum.Font.Gotham
	box.PlaceholderText = "Search emotes"
	box.PlaceholderColor3 = Color3.fromRGB(110, 116, 128)
	box.Text = emoteQuery
	box.TextColor3 = WHITE
	box.TextSize = 12
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.Parent = search
	corner(box, 8)
	box.FocusLost:Connect(function()
		emoteQuery = box.Text
		emoteScrollOffset = 0
		rebuild()
	end)

	local tabs = card(36)
	local tabDefs = {
		{ id = "all", text = "All" },
		{ id = "favorites", text = "Favs" },
		{ id = "custom", text = "Custom" },
		{ id = "online", text = "Online" },
	}
	local tabCount = #tabDefs
	for i, tab in ipairs(tabDefs) do
		local selected = emoteFilter == tab.id
		local b = Instance.new("TextButton")
		b.Position = UDim2.new((i - 1) / tabCount, 4, 0, 4)
		b.Size = UDim2.new(1 / tabCount, -8, 1, -8)
		b.BackgroundColor3 = selected and ACCENT or PANEL
		b.AutoButtonColor = true
		b.Font = Enum.Font.GothamBold
		b.Text = tab.text
		b.TextColor3 = selected and WHITE or SUB
		b.TextSize = 12
		b.Parent = tabs
		corner(b, 8)
		local id = tab.id
		ctx.bind(b.Activated, function()
			emoteFilter = id
			emoteCategoryFilter = "all"
			onlineScrollOffset = 0
			emoteScrollOffset = 0
			if id == "online" then loadOnlineIndex() end
			rebuild()
		end)
	end

	if emoteFilter == "all" then
		local subTabs = card(32)
		local subDefs = {
			{ id = "all", text = "All" },
			{ id = "normal", text = "Normal" },
			{ id = "nsfw", text = "NSFW" },
			{ id = "walk", text = "Walk" },
			{ id = "idle", text = "Idle" },
		}
		local subCount = #subDefs
		for i, sub in ipairs(subDefs) do
			local sel = emoteCategoryFilter == sub.id
			local sb = Instance.new("TextButton")
			sb.Position = UDim2.new((i - 1) / subCount, 3, 0, 3)
			sb.Size = UDim2.new(1 / subCount, -6, 1, -6)
			sb.BackgroundColor3 = sel and Color3.fromRGB(80, 90, 120) or PANEL
			sb.AutoButtonColor = true
			sb.Font = Enum.Font.Gotham
			sb.Text = sub.text
			sb.TextColor3 = sel and WHITE or SUB
			sb.TextSize = 11
			sb.Parent = subTabs
			corner(sb, 6)
			local sid = sub.id
			ctx.bind(sb.Activated, function()
				emoteCategoryFilter = sid
				emoteScrollOffset = 0
				rebuild()
			end)
		end
	end

	do
		local stateRow = card(stateAnimsEnabled and 130 or 40)
		local toggleBtn = Instance.new("TextButton")
		toggleBtn.Position = UDim2.fromOffset(14, 6)
		toggleBtn.Size = UDim2.new(0, 28, 0, 28)
		toggleBtn.BackgroundColor3 = stateAnimsEnabled and ACCENT or PANEL
		toggleBtn.Font = Enum.Font.GothamBold
		toggleBtn.Text = stateAnimsEnabled and "ON" or "OFF"
		toggleBtn.TextColor3 = stateAnimsEnabled and Color3.new(0,0,0) or SUB
		toggleBtn.TextSize = 9
		toggleBtn.AutoButtonColor = true
		toggleBtn.Parent = stateRow
		corner(toggleBtn, 6)
		label(stateRow, {
			Position = UDim2.fromOffset(48, 10),
			Size = UDim2.new(1, -56, 0, 20),
			Font = Enum.Font.GothamBold,
			Text = "State Animations",
			TextColor3 = WHITE,
			TextSize = 12,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		ctx.bind(toggleBtn.Activated, function()
			stateAnimsEnabled = not stateAnimsEnabled
			if stateAnimsEnabled then startStateAnims() else stopStateAnims() end
			rebuild()
		end)

		if stateAnimsEnabled then
			local slotDefs = {
				{ key = "idle", text = "Idle" },
				{ key = "walk", text = "Walk" },
				{ key = "jump", text = "Jump" },
			}
			for si, slot in ipairs(slotDefs) do
				local yOff = 36 + (si - 1) * 30
				local assigned = stateAnims[slot.key]
				local isAssigning = stateAssigning == slot.key
				label(stateRow, {
					Position = UDim2.fromOffset(14, yOff + 4),
					Size = UDim2.new(0, 40, 0, 20),
					Font = Enum.Font.GothamBold,
					Text = slot.text .. ":",
					TextColor3 = SUB,
					TextSize = 11,
					TextXAlignment = Enum.TextXAlignment.Left,
				})
				local nameLabel = label(stateRow, {
					Position = UDim2.fromOffset(60, yOff + 4),
					Size = UDim2.new(1, -160, 0, 20),
					Font = Enum.Font.Gotham,
					Text = isAssigning and "Tap an emote..." or (assigned and assigned.title or "None"),
					TextColor3 = isAssigning and Color3.fromRGB(220, 180, 60) or (assigned and WHITE or SUB),
					TextSize = 11,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
				})
				local setBtn = Instance.new("TextButton")
				setBtn.AnchorPoint = Vector2.new(1, 0)
				setBtn.Position = UDim2.new(1, -56, 0, yOff + 2)
				setBtn.Size = UDim2.fromOffset(40, 22)
				setBtn.BackgroundColor3 = isAssigning and Color3.fromRGB(220, 180, 60) or CARD
				setBtn.Font = Enum.Font.GothamBold
				setBtn.Text = isAssigning and "Cancel" or "Set"
				setBtn.TextColor3 = isAssigning and Color3.new(0,0,0) or WHITE
				setBtn.TextSize = 10
				setBtn.AutoButtonColor = true
				setBtn.Parent = stateRow
				corner(setBtn, 6)
				local skey = slot.key
				ctx.bind(setBtn.Activated, function()
					if stateAssigning == skey then
						stateAssigning = nil
					else
						stateAssigning = skey
					end
					rebuild()
				end)
				if assigned then
					local clearBtn = Instance.new("TextButton")
					clearBtn.AnchorPoint = Vector2.new(1, 0)
					clearBtn.Position = UDim2.new(1, -14, 0, yOff + 2)
					clearBtn.Size = UDim2.fromOffset(36, 22)
					clearBtn.BackgroundColor3 = Color3.fromRGB(80, 40, 40)
					clearBtn.Font = Enum.Font.GothamBold
					clearBtn.Text = "X"
					clearBtn.TextColor3 = Color3.fromRGB(255, 80, 80)
					clearBtn.TextSize = 10
					clearBtn.AutoButtonColor = true
					clearBtn.Parent = stateRow
					corner(clearBtn, 6)
					ctx.bind(clearBtn.Activated, function()
						stateAnims[skey] = nil
						rebuild()
					end)
				end
			end
		end
	end

	renderFooter()

	if emoteFilter == "custom" then
		local importRow = card(44)
		local importBtn = Instance.new("TextButton")
		importBtn.BackgroundColor3 = ACCENT
		importBtn.Size = UDim2.new(1, -28, 0, 32)
		importBtn.Position = UDim2.new(0, 14, 0, 6)
		importBtn.Font = Enum.Font.GothamBold
		importBtn.Text = "+ Import Emote"
		importBtn.TextColor3 = WHITE
		importBtn.TextSize = 13
		importBtn.AutoButtonColor = true
		importBtn.Parent = importRow
		corner(importBtn, 8)

		local importing = false

		local function tryImportSource(source, name)
			local fok, fn = pcall(loadstring, source)
			if not fok or not fn then
				ctx.notify("Emotes", "File is not valid Lua", 4)
				return false
			end
			local dok, data = pcall(fn)
			if not dok or type(data) ~= "table" then
				ctx.notify("Emotes", "File did not return a keyframe table", 4)
				return false
			end
			local entry = addUserEmote(name, source)
			if entry then
				ctx.notify("Emotes", "Added: " .. entry.title, 3)
				rebuild()
				return true
			end
			ctx.notify("Emotes", "Failed to save emote", 4)
			return false
		end

		ctx.bind(importBtn.Activated, function()
			if importing then return end
			importing = true
			importBtn.Text = "Paste URL or file path..."

			local inputBox = Instance.new("TextBox")
			inputBox.PlaceholderText = "Paste a URL to a .lua emote file"
			inputBox.Text = ""
			inputBox.Size = UDim2.new(1, -28, 0, 32)
			inputBox.Position = UDim2.new(0, 14, 0, 6)
			inputBox.BackgroundColor3 = Color3.fromRGB(35, 35, 45)
			inputBox.Font = Enum.Font.Gotham
			inputBox.TextColor3 = WHITE
			inputBox.TextSize = 12
			inputBox.ClearTextOnFocus = false
			inputBox.Parent = importRow
			corner(inputBox, 8)
			local pad = Instance.new("UIPadding")
			pad.PaddingLeft = UDim.new(0, 8)
			pad.PaddingRight = UDim.new(0, 8)
			pad.Parent = inputBox
			importBtn.Visible = false

			inputBox.FocusLost:Connect(function(enterPressed)
				local input = inputBox.Text
				inputBox:Destroy()
				importBtn.Visible = true
				importing = false

				if not enterPressed or input == "" then
					importBtn.Text = "+ Import Emote"
					return
				end

				importBtn.Text = "Loading..."
				local source, name

				if string.match(input, "^https?://") then
					local ok, src = pcall(function() return game:HttpGet(input) end)
					if ok and src and src ~= "" then
						source = src
						name = string.match(input, "/([^/]+)%.lua") or string.match(input, "/([^/]+)$") or "imported"
					else
						ctx.notify("Emotes", "Failed to download from URL", 4)
						importBtn.Text = "+ Import Emote"
						return
					end
				else
					local ok, src = pcall(readfile, input)
					if ok and src and src ~= "" then
						source = src
						name = string.match(input, "([^/\\]+)%.lua") or string.match(input, "([^/\\]+)$") or "imported"
					else
						ctx.notify("Emotes", "Could not read file: " .. input, 4)
						importBtn.Text = "+ Import Emote"
						return
					end
				end

				tryImportSource(source, name)
				importBtn.Text = "+ Import Emote"
			end)

			inputBox:CaptureFocus()
		end)

		local scanBtn = Instance.new("TextButton")
		scanBtn.BackgroundColor3 = PANEL
		scanBtn.Size = UDim2.new(1, -28, 0, 28)
		scanBtn.Position = UDim2.new(0, 14, 0, 6)
		scanBtn.Font = Enum.Font.Gotham
		scanBtn.Text = "Scan CHILLZ/emotes folder"
		scanBtn.TextColor3 = SUB
		scanBtn.TextSize = 11
		scanBtn.AutoButtonColor = true
		scanBtn.Parent = card(40)
		corner(scanBtn, 8)

		ctx.bind(scanBtn.Activated, function()
			ensureEmoteFolder()
			local ok, files = pcall(function()
				if type(listfiles) == "function" then return listfiles(USER_EMOTE_FOLDER) end
				return nil
			end)
			if not ok or not files then
				ctx.notify("Emotes", "Could not scan folder", 4)
				return
			end
			local added = 0
			for _, path in ipairs(files) do
				if string.match(path, "%.lua$") and not string.match(path, "index%.json") then
					local alreadyLoaded = false
					for _, e in ipairs(EMOTES) do
						if e.localPath == path then alreadyLoaded = true; break end
					end
					if not alreadyLoaded then
						local rok, src = pcall(readfile, path)
						if rok and src and src ~= "" then
							local name = string.match(path, "([^/\\]+)%.lua") or "imported"
							if tryImportSource(src, name) then added += 1 end
						end
					end
				end
			end
			if added == 0 then
				ctx.notify("Emotes", "No new emotes found in CHILLZ/emotes", 3)
			else
				ctx.notify("Emotes", "Added " .. added .. " emote(s)", 3)
			end
			rebuild()
		end)
	end

	if emoteFilter == "online" then
		if onlineLoading then
			label(body, { Size = UDim2.new(1, 0, 0, 20), Text = "Loading online emotes...", TextSize = 12 })
			return
		end
		if not onlineLoaded then
			loadOnlineIndex()
			label(body, { Size = UDim2.new(1, 0, 0, 20), Text = "Loading online emotes...", TextSize = 12 })
			return
		end

		local catDefs = {
			{ id = "all", text = "All" },
			{ id = "Sharp", text = "Sharp" },
			{ id = "Poodle", text = "Poodle" },
			{ id = "general", text = "General" },
		}
		local catBar = card(32)
		for i, cd in ipairs(catDefs) do
			local sel = onlineCategoryFilter == cd.id
			local cb = Instance.new("TextButton")
			cb.Position = UDim2.new((i - 1) / #catDefs, 3, 0, 3)
			cb.Size = UDim2.new(1 / #catDefs, -6, 1, -6)
			cb.BackgroundColor3 = sel and ACCENT or PANEL
			cb.AutoButtonColor = true
			cb.Font = Enum.Font.GothamBold
			cb.Text = cd.text
			cb.TextColor3 = sel and WHITE or SUB
			cb.TextSize = 11
			cb.Parent = catBar
			corner(cb, 6)
			local cid = cd.id
			ctx.bind(cb.Activated, function()
				onlineCategoryFilter = cid
				onlineScrollOffset = 0
				rebuild()
			end)
		end

		local q = string.lower(emoteQuery)
		local filtered = {}
		for _, oe in ipairs(onlineEmotes) do
			local catMatch = onlineCategoryFilter == "all"
				or (onlineCategoryFilter == "general" and oe.category == "")
				or (oe.category == onlineCategoryFilter)
			if catMatch then
				if q == "" or string.find(oe.nameLower, q, 1, true) then
					filtered[#filtered + 1] = oe
				end
			end
		end

		local total = #filtered
		if total == 0 then
			label(body, { Size = UDim2.new(1, 0, 0, 20), Text = "No online emotes match.", TextSize = 12 })
			return
		end

		local startIdx = onlineScrollOffset + 1
		local endIdx = math.min(onlineScrollOffset + ONLINE_PAGE_SIZE, total)

		local countRow = card(24)
		label(countRow, {
			Position = UDim2.fromOffset(14, 4),
			Size = UDim2.new(1, -28, 0, 16),
			Text = total .. " emotes — showing " .. startIdx .. "-" .. endIdx,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
		})

		for i = startIdx, endIdx do
			local oe = filtered[i]
			local onlineId = "online_" .. string.gsub(string.lower(oe.name), "[^%w]", "_")
			local isPlaying = playingEmote == onlineId
			local isFav = favoriteEmotes[onlineId] == true

			local row = card(48)

			local playBtn = Instance.new("TextButton")
			playBtn.BackgroundTransparency = 1
			playBtn.Size = UDim2.new(1, -110, 1, 0)
			playBtn.Text = ""
			playBtn.ZIndex = 2
			playBtn.Parent = row

			local catTag = ""
			if oe.category ~= "" then catTag = "[" .. oe.category .. "] " end

			label(row, {
				Position = UDim2.fromOffset(14, 8),
				Size = UDim2.new(1, -116, 0, 16),
				Font = Enum.Font.GothamBold,
				Text = oe.name,
				TextColor3 = isPlaying and ACCENT or WHITE,
				TextSize = 12,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			label(row, {
				Position = UDim2.fromOffset(14, 26),
				Size = UDim2.new(1, -116, 0, 14),
				Text = isPlaying and "Playing" or (catTag ~= "" and catTag or "Online emote"),
				TextSize = 10,
			})

			local star = Instance.new("TextButton")
			star.AnchorPoint = Vector2.new(1, 0.5)
			star.Position = UDim2.new(1, -86, 0.5, 0)
			star.Size = UDim2.fromOffset(24, 24)
			star.BackgroundTransparency = 1
			star.Font = Enum.Font.GothamBold
			star.Text = isFav and "★" or "☆"
			star.TextColor3 = isFav and ACCENT or SUB
			star.TextSize = 16
			star.ZIndex = 3
			star.Parent = row
			if not isFav and glyph then glyph(star, "star", 15, SUB) end

			local capturedId = onlineId
			local capturedUrl = oe.url
			local capturedName = oe.name

			local oBoundKey = emoteBinds[onlineId]
			local oBindBtn = Instance.new("TextButton")
			oBindBtn.AnchorPoint = Vector2.new(1, 0.5)
			oBindBtn.Position = UDim2.new(1, -44, 0.5, 0)
			oBindBtn.Size = UDim2.fromOffset(40, 22)
			oBindBtn.BackgroundColor3 = oBoundKey and ACCENT or Color3.fromRGB(50, 54, 68)
			oBindBtn.Font = Enum.Font.GothamBold
			oBindBtn.Text = oBoundKey and keyNameShort(oBoundKey) or "..."
			oBindBtn.TextColor3 = oBoundKey and Color3.new(0, 0, 0) or SUB
			oBindBtn.TextSize = 10
			oBindBtn.ZIndex = 3
			oBindBtn.AutoButtonColor = false
			oBindBtn.Parent = row
			corner(oBindBtn, 6)
			if capturingBindFor == onlineId then
				oBindBtn.Text = "press key"
				oBindBtn.BackgroundColor3 = Color3.fromRGB(220, 180, 60)
				oBindBtn.TextColor3 = Color3.new(0, 0, 0)
			end
			ctx.bind(oBindBtn.Activated, function()
				if capturingBindFor == capturedId then
					emoteBinds[capturedId] = nil
					capturingBindFor = nil
					saveEmoteBinds()
					rebuild()
					return
				end
				capturingBindFor = capturedId
				rebuild()
			end)

			ctx.bind(star.Activated, function()
				if favoriteEmotes[capturedId] then
					favoriteEmotes[capturedId] = nil
				else
					favoriteEmotes[capturedId] = true
				end
				saveEmoteFavs()
				rebuild()
			end)

			local capturedCat = oe.category ~= "" and oe.category or "Online emote"
			ctx.bind(playBtn.Activated, function()
				local R = ctx.reanim
				if not R then
					ctx.notify("Emotes", "Reanimate not loaded", 3)
					return
				end
				if playingEmote == capturedId then
					stopEmote()
					onlinePlayingName = nil
					onlinePlayingCategory = nil
					rebuild()
					return
				end
				playingEmote = capturedId
				onlinePlayingName = capturedName
				onlinePlayingCategory = capturedCat
				rebuild()
				ctx.notify("Emotes", "Loading: " .. capturedName, 2)
				local err = R.play_animation(capturedUrl, emoteSpeed)
				if err then
					playingEmote = nil
					onlinePlayingName = nil
					onlinePlayingCategory = nil
					ctx.notify("Emotes", tostring(err), 4)
					rebuild()
				end
			end)
		end

		if total > ONLINE_PAGE_SIZE then
			local navRow = card(40)
			local hasPrev = onlineScrollOffset > 0
			local hasNext = endIdx < total

			if hasPrev then
				local prevBtn = Instance.new("TextButton")
				prevBtn.Position = UDim2.new(0, 14, 0, 6)
				prevBtn.Size = UDim2.new(0.5, -20, 0, 28)
				prevBtn.BackgroundColor3 = CARD
				prevBtn.Font = Enum.Font.GothamBold
				prevBtn.Text = "< Prev"
				prevBtn.TextColor3 = WHITE
				prevBtn.TextSize = 12
				prevBtn.AutoButtonColor = true
				prevBtn.Parent = navRow
				corner(prevBtn, 8)
				ctx.bind(prevBtn.Activated, function()
					onlineScrollOffset = math.max(0, onlineScrollOffset - ONLINE_PAGE_SIZE)
					rebuild()
				end)
			end

			if hasNext then
				local nextBtn = Instance.new("TextButton")
				nextBtn.Position = UDim2.new(0.5, 6, 0, 6)
				nextBtn.Size = UDim2.new(0.5, -20, 0, 28)
				nextBtn.BackgroundColor3 = ACCENT
				nextBtn.Font = Enum.Font.GothamBold
				nextBtn.Text = "Next >"
				nextBtn.TextColor3 = WHITE
				nextBtn.TextSize = 12
				nextBtn.AutoButtonColor = true
				nextBtn.Parent = navRow
				corner(nextBtn, 8)
				ctx.bind(nextBtn.Activated, function()
					onlineScrollOffset = onlineScrollOffset + ONLINE_PAGE_SIZE
					rebuild()
				end)
			end
		end
		return
	end

	if #EMOTES == 0 then
		label(body, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = "No emotes added yet." })
		return
	end
	local filtered = {}
	for _, emote in ipairs(EMOTES) do
		if emoteMatches(emote) then filtered[#filtered + 1] = emote end
	end
	local total = #filtered
	if total == 0 then
		local msg = "No emotes match that."
		if emoteFilter == "favorites" then
			msg = "No favorites yet. Tap the star on an emote."
		elseif emoteFilter == "custom" then
			msg = "No custom emotes yet."
		end
		label(body, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = msg })
		return
	end
	if emoteScrollOffset >= total then emoteScrollOffset = 0 end
	local startIdx = emoteScrollOffset + 1
	local endIdx = math.min(emoteScrollOffset + EMOTE_PAGE_SIZE, total)

	if total > EMOTE_PAGE_SIZE then
		label(body, {
			Size = UDim2.new(1, 0, 0, 16),
			Text = startIdx .. "-" .. endIdx .. " of " .. total,
			TextSize = 11,
			TextColor3 = SUB,
		})
	end

	for i = startIdx, endIdx do
		local emote = filtered[i]
		local row = renderEmoteRow(emote)

		if emote.userAdded and row then
			local del = Instance.new("TextButton")
			del.BackgroundTransparency = 1
			del.Size = UDim2.fromOffset(24, 24)
			del.Position = UDim2.new(1, -38, 0.5, -12)
			del.Font = Enum.Font.GothamBold
			del.Text = "X"
			del.TextColor3 = Color3.fromRGB(255, 80, 80)
			del.TextSize = 14
			del.ZIndex = 3
			del.Parent = row
			ctx.bind(del.Activated, function()
				if playingEmote == emote.id then stopEmote() end
				removeUserEmote(emote.id)
				rebuild()
			end)
		end
	end

	if total > EMOTE_PAGE_SIZE then
		local navRow = card(40)
		local hasPrev = emoteScrollOffset > 0
		local hasNext = endIdx < total

		if hasPrev then
			local prevBtn = Instance.new("TextButton")
			prevBtn.Position = UDim2.new(0, 14, 0, 6)
			prevBtn.Size = UDim2.new(0.5, -20, 0, 28)
			prevBtn.BackgroundColor3 = CARD
			prevBtn.Font = Enum.Font.GothamBold
			prevBtn.Text = "< Prev"
			prevBtn.TextColor3 = WHITE
			prevBtn.TextSize = 12
			prevBtn.AutoButtonColor = true
			prevBtn.Parent = navRow
			corner(prevBtn, 8)
			ctx.bind(prevBtn.Activated, function()
				emoteScrollOffset = math.max(0, emoteScrollOffset - EMOTE_PAGE_SIZE)
				rebuild()
			end)
		end

		if hasNext then
			local nextBtn = Instance.new("TextButton")
			nextBtn.Position = UDim2.new(0.5, 6, 0, 6)
			nextBtn.Size = UDim2.new(0.5, -20, 0, 28)
			nextBtn.BackgroundColor3 = CARD
			nextBtn.Font = Enum.Font.GothamBold
			nextBtn.Text = "Next >"
			nextBtn.TextColor3 = WHITE
			nextBtn.TextSize = 12
			nextBtn.AutoButtonColor = true
			nextBtn.Parent = navRow
			corner(nextBtn, 8)
			ctx.bind(nextBtn.Activated, function()
				emoteScrollOffset = emoteScrollOffset + EMOTE_PAGE_SIZE
				rebuild()
			end)
		end
	end
end

rebuild = function()
	applyTheme()
	for _, ch in ipairs(body:GetChildren()) do
		if not ch:IsA("UIListLayout") and not ch:IsA("UIPadding") then
			ch:Destroy()
		end
	end
	order = 0
	local group = groupInfo(selectedGroup)
	titleText.Text = group.id == "power" and "Reanimate" or ("Reanimate  " .. group.title)
	for id, btn in pairs(railButtons) do
		btn.BackgroundColor3 = id == selectedGroup and ACCENT or CARD
	end
	local showFooter = group.emotes == true
	footer.Visible = showFooter
	body.Size = UDim2.new(1, -RAIL_W, 1, -(TITLE_H + (showFooter and FOOTER_H or 0)))
	if group.live then
		renderLive()
	end
	if group.emotes then
		renderEmotes()
		return
	end
	local page = ctx.reanimDef
	if not page or type(page.items) ~= "function" then
		header("Reanimate")
		label(body, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = "The reanimate controls didn't load." })
		return
	end
	local ok, items = pcall(page.items)
	if not ok then
		header("Error")
		label(body, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = tostring(items) })
		return
	end
	if group.search then
		renderSearch(items)
		return
	end
	if group.live then
		renderPoles()
		renderAttach(items)
		return
	end
	local buckets = bucketItems(items)
	for _, sec in ipairs(group.sections) do
		for _, def in ipairs(buckets[sec] or {}) do
			renderItem(def)
		end
	end
end

-- Builds the icon rail buttons with tweened switching
local railIcons = {}
for i, g in ipairs(GROUPS) do
	local b = Instance.new("TextButton")
	b.LayoutOrder = i
	b.Size = UDim2.fromOffset(34, 34)
	b.BackgroundColor3 = g.id == selectedGroup and ACCENT or CARD
	b.AutoButtonColor = false
	b.Font = Enum.Font.GothamBold
	b.Text = g.tag
	b.TextColor3 = g.id == selectedGroup and WHITE or SUB
	b.TextSize = 17
	b.Parent = rail
	corner(b, 12)
	-- Lucide icon in place of the text symbol; the symbol stays if the icon can't load.
	local railIcon = glyph and g.icon and glyph(b, g.icon, 17, g.id == selectedGroup and WHITE or SUB)
	railIcons[g.id] = railIcon

	local stroke = Instance.new("UIStroke")
	stroke.Color = g.id == selectedGroup and ACCENT or OFF
	stroke.Thickness = 1
	stroke.Transparency = g.id == selectedGroup and 0.3 or 0.7
	stroke.Parent = b

	railButtons[g.id] = b
	b.MouseEnter:Connect(function()
		if g.id ~= selectedGroup then
			TweenService:Create(b, TweenInfo.new(0.15, Enum.EasingStyle.Quart), { BackgroundColor3 = Color3.fromRGB(55, 55, 65) }):Play()
		end
	end)
	b.MouseLeave:Connect(function()
		if g.id ~= selectedGroup then
			TweenService:Create(b, TweenInfo.new(0.15, Enum.EasingStyle.Quart), { BackgroundColor3 = CARD }):Play()
		end
	end)
	b.MouseButton1Click:Connect(function()
		releaseReach()
		for id, btn in pairs(railButtons) do
			local active = id == g.id
			TweenService:Create(btn, TweenInfo.new(0.2, Enum.EasingStyle.Quart), {
				BackgroundColor3 = active and ACCENT or CARD,
			}):Play()
			btn.TextColor3 = active and WHITE or SUB
			if railIcons[id] then railIcons[id].setColor(active and WHITE or SUB, true) end
		end
		selectedGroup = g.id
		rebuild()
	end)
end

local M = {}

-- Minimized state: the window slides off the right edge and a small accent tab stays on that
-- edge. Tapping the tab brings the window back. The reanimate itself keeps running meanwhile.
local WIN_SHOWN = UDim2.fromScale(0.96, 0.5)
local WIN_HIDDEN = UDim2.new(1, 40, 0.5, 0)
local TAB_SHOWN = UDim2.new(1, 14, 0, 64) -- 14 px of the pill are past the edge; near the top, clear of the main navbar
local TAB_HIDDEN = UDim2.new(1, 170, 0, 64)
local tabTween = nil

local tabHandle = ctx.miniTabs.create({ label = "Reanimate", iconName = "figure", accent = ACCENT })
sideTab = tabHandle.button

-- Stops anything that depends on the window being on screen (Live follow, reach, touch).
local function resetInput()
	live = false
	pointerActive = false
	touching = false
	pointer = nil
	releaseReach()
end

local function startAnim(dur)
	isAnimating = true
	task.delay(dur + 0.02, function() isAnimating = false end)
end

local function minimize()
	if isAnimating or minimized or not gui.Enabled then return end
	minimized = true
	windowGeneration += 1
	local generation = windowGeneration
	if windowTween then windowTween:Cancel() end
	startAnim(0.2)
	windowTween = TweenService:Create(win, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
		BackgroundTransparency = 1,
		Position = WIN_HIDDEN,
	})
	windowTween:Play()
	tabHandle.show()
	task.delay(0.21, function()
		if generation == windowGeneration and minimized then
			win.Visible = false
		end
	end)
end

local function restore()
	if isAnimating or not minimized then return end
	minimized = false
	windowGeneration += 1
	win.Visible = true
	tabHandle.hide()
	if windowTween then windowTween:Cancel() end
	startAnim(0.22)
	local targetAlpha = math.clamp((ctx.cfg.panelTransparency or 0) / 100, 0, 0.9)
	windowTween = TweenService:Create(win, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		BackgroundTransparency = targetAlpha,
		Position = WIN_SHOWN,
	})
	windowTween:Play()
end

tabHandle.onRestore = restore

function M.open()
	if isAnimating then return end
	if minimized then
		restore()
		return
	end
	windowGeneration += 1
	local generation = windowGeneration
	gui.Enabled = true
	rebuild()
	win.Visible = true
	win.BackgroundTransparency = 1
	win.Position = UDim2.new(0.96, 18, 0.5, 0)
	if windowTween then windowTween:Cancel() end
	startAnim(0.18)
	local openAlpha = math.clamp((ctx.cfg.panelTransparency or 0) / 100, 0, 0.9)
	windowTween = TweenService:Create(win, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		BackgroundTransparency = openAlpha,
		Position = WIN_SHOWN,
	})
	windowTween:Play()
end

function M.minimize()
	minimize()
end

function M.close()
	if isAnimating then return end
	windowGeneration += 1
	local generation = windowGeneration
	minimized = false
	tabHandle.hide()
	resetInput()
	if windowTween then windowTween:Cancel() end
	startAnim(0.14)
	windowTween = TweenService:Create(win, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		BackgroundTransparency = 1,
		Position = UDim2.new(0.96, 18, 0.5, 0),
	})
	windowTween:Play()
	task.delay(0.15, function()
		if generation == windowGeneration then
			gui.Enabled = false
		end
	end)
end

function M.isOpen()
	return gui.Enabled and not minimized
end

ctx.bind(closeBtn.MouseButton1Click, function()
	M.close()
end)
ctx.bind(minBtn.MouseButton1Click, minimize)

applyTheme()
if ctx.config and ctx.config.onThemeChanged then
	ctx.config.onThemeChanged(function()
		applyTheme()
		if gui.Enabled and not minimized then
			rebuild()
		end
	end)
end
if ctx.config and ctx.config.onTransparencyChanged then
	ctx.config.onTransparencyChanged(function()
		applyTheme()
	end)
end
loadUserEmotes()
loadManifestEmotes()
ctx.reanimPanel = M
return M


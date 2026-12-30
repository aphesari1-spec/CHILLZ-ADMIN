local env = ...
local ctx = env

local Players = ctx.services.Players
local RunService = ctx.services.RunService
local LP = ctx.LP
local UI = ctx.ui
local C = ctx.C
local SC = ctx.musicSC

local tween = UI.tween
local SMOOTH = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local QUICK = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local function text(parent, props)
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 13
	for k, v in pairs(props) do lbl[k] = v end
	lbl.Parent = parent
	return lbl
end

local function fmt(s)
	s = math.floor(s or 0)
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local sound = Instance.new("Sound")
sound.Name = "ChillzMusicPlayer"
sound.Volume = 0.5
sound.Looped = false
sound.Parent = game:GetService("SoundService")

local state = {
	tracks = {},
	index = 0,
	playing = false,
	shuffle = false,
	loopMode = "none",
	volume = 0.5,
	searchResults = {},
	searchQuery = "",
	searching = false,
	downloading = false,
	downloadProgress = "",
	downloadStart = 0,
	downloadFrac = 0,
	currentTab = "library",
}

local function currentTrack()
	return state.tracks[state.index]
end

local function playCurrent()
	local track = currentTrack()
	if not track then return end
	state.playing = true
	state.downloading = true
	state.downloadProgress = "Resolving..."
	state.downloadStart = tick()
	state.downloadFrac = 0
	task.spawn(function()
		local asset, err = SC.download(track, function(i, total)
			state.downloadFrac = total > 0 and (i / total) or 0
			state.downloadProgress = string.format("Downloading %d/%d", i, total)
		end)
		state.downloading = false
		state.downloadFrac = 0
		if not asset then
			ctx.notify("Music", "Failed: " .. tostring(err), 3)
			state.playing = false
			return
		end
		track.asset = asset
		sound.SoundId = asset
		sound.Volume = state.volume
		sound:Play()
		task.spawn(function()
			local art = SC.saveArt(track)
			if art and state.tracks[state.index] == track then
				track.art = art
			end
		end)
	end)
end

local function stopPlaying()
	sound:Stop()
	sound.SoundId = ""
	state.playing = false
end

local function playIndex(idx)
	if idx < 1 or idx > #state.tracks then return end
	state.index = idx
	playCurrent()
end

local function playNext()
	if #state.tracks == 0 then return end
	if state.shuffle then
		local ni = math.random(1, #state.tracks)
		if #state.tracks > 1 then
			while ni == state.index do ni = math.random(1, #state.tracks) end
		end
		playIndex(ni)
	else
		local n = state.index + 1
		if n > #state.tracks then
			if state.loopMode == "all" then n = 1 else stopPlaying() return end
		end
		playIndex(n)
	end
end

local function playPrev()
	if #state.tracks == 0 then return end
	if sound.TimePosition > 3 then sound.TimePosition = 0 return end
	local p = state.index - 1
	if p < 1 then p = #state.tracks end
	playIndex(p)
end

local function togglePlay()
	if state.downloading then return end
	if not currentTrack() then return end
	if state.playing then
		if sound.Playing then sound:Pause() end
		state.playing = false
	else
		if sound.SoundId ~= "" then
			sound:Resume()
			state.playing = true
		else
			playCurrent()
		end
	end
end

local function addToQueue(track)
	table.insert(state.tracks, track)
	ctx.notify("Music", "Added: " .. track.title, 2)
	if #state.tracks == 1 then playIndex(1) end
end

local function removeFromQueue(idx)
	if idx < 1 or idx > #state.tracks then return end
	local wasPlaying = idx == state.index and state.playing
	table.remove(state.tracks, idx)
	if state.index > #state.tracks then state.index = #state.tracks end
	if wasPlaying and #state.tracks > 0 then playCurrent() end
end

local function doSearch(query)
	if not query or query == "" or state.searching then return end
	state.searchQuery = query
	state.searching = true
	state.searchResults = {}
	task.spawn(function()
		local results, err = SC.search(query)
		state.searching = false
		if results then
			state.searchResults = results
		else
			state.searchResults = {}
			ctx.notify("Music", err or "Search failed", 3)
		end
	end)
end

sound.Ended:Connect(function()
	if state.playing then
		if state.loopMode == "one" then
			sound.TimePosition = 0
			sound:Play()
		else
			playNext()
		end
	end
end)

----------------------------------------------------------------------
-- Persistent UI Frame
----------------------------------------------------------------------
local root = Instance.new("Frame")
root.Name = "MusicPlayerFrame"
root.Size = UDim2.new(1, 0, 0, 0)
root.BackgroundTransparency = 1
root:SetAttribute("Persistent", true)

local conns = {}
local function conn(signal, fn)
	conns[#conns + 1] = signal:Connect(fn)
end

local function makeCard(parent, props)
	local f = Instance.new("CanvasGroup")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = C.panel
	for k, v in pairs(props or {}) do f[k] = v end
	UI.corner(f, 12)
	local s = Instance.new("UIStroke")
	s.Thickness = 1
	s.Transparency = 0.35
	s.Color = C.border
	s.Parent = f
	f.Parent = parent
	return f
end

local function makeBtn(parent, props)
	local b = Instance.new("TextButton")
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.AutoButtonColor = false
	for k, v in pairs(props or {}) do b[k] = v end
	b.Parent = parent
	return b
end

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = root

-- ===== NOW PLAYING CARD =====
local npCard = makeCard(root, {
	Size = UDim2.new(1, 0, 0, 160),
	LayoutOrder = 1,
})

local npTitle = text(npCard, {
	Position = UDim2.new(0, 14, 0, 12),
	Size = UDim2.new(1, -28, 0, 18),
	Text = "No song playing",
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = C.text,
	TextTruncate = Enum.TextTruncate.AtEnd,
})

local npArtist = text(npCard, {
	Position = UDim2.new(0, 14, 0, 32),
	Size = UDim2.new(1, -28, 0, 16),
	Text = "",
	TextSize = 12,
	TextColor3 = C.subtext,
	TextTruncate = Enum.TextTruncate.AtEnd,
})

-- Download progress bar
local dlBarBg = Instance.new("Frame")
dlBarBg.Position = UDim2.new(0, 14, 0, 54)
dlBarBg.Size = UDim2.new(1, -28, 0, 4)
dlBarBg.BackgroundColor3 = C.border
dlBarBg.BorderSizePixel = 0
dlBarBg.Visible = false
dlBarBg.Parent = npCard
UI.corner(dlBarBg, 2)

local dlBarFill = Instance.new("Frame")
dlBarFill.Size = UDim2.new(0, 0, 1, 0)
dlBarFill.BackgroundColor3 = C.accent
dlBarFill.BorderSizePixel = 0
dlBarFill.Parent = dlBarBg
UI.corner(dlBarFill, 2)

local dlLabel = text(npCard, {
	Position = UDim2.new(0, 14, 0, 60),
	Size = UDim2.new(1, -28, 0, 14),
	Text = "",
	TextSize = 11,
	TextColor3 = C.subtext,
	Visible = false,
})
dlLabel.Parent = npCard

-- Seek bar
local seekBg = Instance.new("Frame")
seekBg.Position = UDim2.new(0, 14, 0, 58)
seekBg.Size = UDim2.new(1, -28, 0, 6)
seekBg.BackgroundColor3 = C.border
seekBg.BorderSizePixel = 0
seekBg.Parent = npCard
UI.corner(seekBg, 3)

local seekFill = Instance.new("Frame")
seekFill.Size = UDim2.new(0, 0, 1, 0)
seekFill.BackgroundColor3 = C.accent
seekFill.BorderSizePixel = 0
seekFill.Parent = seekBg
UI.corner(seekFill, 3)

local seekBtn = Instance.new("TextButton")
seekBtn.Size = UDim2.fromScale(1, 1)
seekBtn.BackgroundTransparency = 1
seekBtn.Text = ""
seekBtn.ZIndex = 5
seekBtn.Parent = seekBg

local seekDragging = false
conn(seekBtn.MouseButton1Down, function()
	seekDragging = true
end)
conn(seekBtn.InputEnded, function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if seekDragging and sound.TimeLength > 0 then
			local abs = seekBg.AbsolutePosition
			local w = seekBg.AbsoluteSize.X
			local x = input.Position.X - abs.X
			sound.TimePosition = math.clamp(x / w, 0, 1) * sound.TimeLength
		end
		seekDragging = false
	end
end)

local timeLabel = text(npCard, {
	Position = UDim2.new(0, 14, 0, 68),
	Size = UDim2.new(1, -28, 0, 14),
	Text = "0:00 / 0:00",
	TextSize = 11,
	TextColor3 = C.subtext,
})

-- Control buttons
local ctrlY = 90
local ctrlNames = { "⏮", "▶", "⏭", "⏹" }
local ctrlBtns = {}
for i, label in ipairs(ctrlNames) do
	local b = makeBtn(npCard, {
		Position = UDim2.new(0, 14 + (i - 1) * 56, 0, ctrlY),
		Size = UDim2.fromOffset(48, 36),
		Text = label,
		TextSize = 18,
		TextColor3 = C.text,
		BackgroundColor3 = C.border,
		BackgroundTransparency = 0,
	})
	UI.corner(b, 10)
	ctrlBtns[i] = b
end

conn(ctrlBtns[1].Activated, function() playPrev() end)
conn(ctrlBtns[2].Activated, function() togglePlay() end)
conn(ctrlBtns[3].Activated, function() playNext() end)
conn(ctrlBtns[4].Activated, function() stopPlaying() end)

-- Shuffle + Loop buttons
local shuffleBtn = makeBtn(npCard, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -68, 0, ctrlY),
	Size = UDim2.fromOffset(48, 36),
	Text = "🔀",
	TextSize = 14,
	TextColor3 = C.subtext,
	BackgroundColor3 = C.border,
	BackgroundTransparency = 0,
})
UI.corner(shuffleBtn, 10)

local loopBtn = makeBtn(npCard, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, ctrlY),
	Size = UDim2.fromOffset(48, 36),
	Text = "🔁",
	TextSize = 14,
	TextColor3 = C.subtext,
	BackgroundColor3 = C.border,
	BackgroundTransparency = 0,
})
UI.corner(loopBtn, 10)

conn(shuffleBtn.Activated, function()
	state.shuffle = not state.shuffle
end)
conn(loopBtn.Activated, function()
	if state.loopMode == "none" then state.loopMode = "all"
	elseif state.loopMode == "all" then state.loopMode = "one"
	else state.loopMode = "none" end
end)

-- Volume row
local volCard = makeCard(root, {
	Size = UDim2.new(1, 0, 0, 44),
	LayoutOrder = 2,
})

local volLabel = text(volCard, {
	Position = UDim2.new(0, 14, 0, 0),
	Size = UDim2.new(0, 60, 1, 0),
	Text = "Vol 50%",
	TextSize = 12,
	TextColor3 = C.subtext,
})

local volBg = Instance.new("Frame")
volBg.Position = UDim2.new(0, 80, 0.5, -3)
volBg.Size = UDim2.new(1, -94, 0, 6)
volBg.BackgroundColor3 = C.border
volBg.BorderSizePixel = 0
volBg.Parent = volCard
UI.corner(volBg, 3)

local volFill = Instance.new("Frame")
volFill.Size = UDim2.new(0.5, 0, 1, 0)
volFill.BackgroundColor3 = C.accent
volFill.BorderSizePixel = 0
volFill.Parent = volBg
UI.corner(volFill, 3)

local volBtn = Instance.new("TextButton")
volBtn.Size = UDim2.fromScale(1, 1)
volBtn.BackgroundTransparency = 1
volBtn.Text = ""
volBtn.ZIndex = 5
volBtn.Parent = volBg

local volDragging = false
local function setVolFromX(x)
	local abs = volBg.AbsolutePosition
	local w = volBg.AbsoluteSize.X
	local frac = math.clamp((x - abs.X) / w, 0, 1)
	state.volume = math.floor(frac * 20) / 20
	sound.Volume = state.volume
end
conn(volBtn.MouseButton1Down, function() volDragging = true end)
conn(volBtn.InputChanged, function(input)
	if volDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		setVolFromX(input.Position.X)
	end
end)
conn(volBtn.InputEnded, function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if volDragging then setVolFromX(input.Position.X) end
		volDragging = false
	end
end)

-- ===== TAB BAR =====
local tabCard = makeCard(root, {
	Size = UDim2.new(1, 0, 0, 38),
	LayoutOrder = 3,
})

local TABS = { "library", "up next", "search" }
local tabBtns = {}
local tabIndicator = Instance.new("Frame")
tabIndicator.Size = UDim2.new(1 / #TABS, -6, 1, -6)
tabIndicator.Position = UDim2.new(0, 3, 0, 3)
tabIndicator.BackgroundColor3 = C.border
tabIndicator.BorderSizePixel = 0
tabIndicator.Parent = tabCard
UI.corner(tabIndicator, 9)

for i, tab in ipairs(TABS) do
	local b = makeBtn(tabCard, {
		Position = UDim2.new((i - 1) / #TABS, 0, 0, 0),
		Size = UDim2.new(1 / #TABS, 0, 1, 0),
		Text = tab:sub(1, 1):upper() .. tab:sub(2),
		TextSize = 13,
		TextColor3 = i == 1 and C.text or C.subtext,
		ZIndex = 3,
	})
	tabBtns[i] = b
	conn(b.Activated, function()
		state.currentTab = tab
		tween(tabIndicator, SMOOTH, { Position = UDim2.new((i - 1) / #TABS, 3, 0, 3) })
		for j, ob in ipairs(tabBtns) do
			tween(ob, QUICK, { TextColor3 = j == i and C.text or C.subtext })
		end
	end)
end

-- ===== CONTENT AREA (scrolling) =====
local contentFrame = Instance.new("Frame")
contentFrame.Size = UDim2.new(1, 0, 0, 300)
contentFrame.BackgroundTransparency = 1
contentFrame.LayoutOrder = 4
contentFrame.Parent = root

local contentScroll = Instance.new("ScrollingFrame")
contentScroll.Size = UDim2.fromScale(1, 1)
contentScroll.BackgroundTransparency = 1
contentScroll.BorderSizePixel = 0
contentScroll.ScrollBarThickness = 2
contentScroll.ScrollBarImageTransparency = 0.5
contentScroll.ScrollBarImageColor3 = C.accent
contentScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
contentScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
contentScroll.ScrollingDirection = Enum.ScrollingDirection.Y
contentScroll.Parent = contentFrame

local contentLayout = Instance.new("UIListLayout")
contentLayout.Padding = UDim.new(0, 4)
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Parent = contentScroll

-- Search input (only visible in search tab)
local searchRow = makeCard(contentScroll, {
	Size = UDim2.new(1, 0, 0, 44),
	LayoutOrder = 0,
	Visible = false,
})

local searchBox = Instance.new("TextBox")
searchBox.Position = UDim2.new(0, 12, 0, 6)
searchBox.Size = UDim2.new(1, -84, 0, 32)
searchBox.PlaceholderText = "Search SoundCloud..."
searchBox.Text = ""
searchBox.ClearTextOnFocus = false
searchBox.Font = Enum.Font.GothamMedium
searchBox.TextSize = 13
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.BackgroundColor3 = C.border
searchBox.TextColor3 = C.text
searchBox.PlaceholderColor3 = C.subtext
searchBox.BorderSizePixel = 0
searchBox.Parent = searchRow
UI.corner(searchBox, 8)
local sbPad = Instance.new("UIPadding")
sbPad.PaddingLeft = UDim.new(0, 10)
sbPad.Parent = searchBox

local searchGo = makeBtn(searchRow, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -10, 0, 6),
	Size = UDim2.fromOffset(60, 32),
	Text = "Search",
	TextSize = 13,
	TextColor3 = Color3.new(1, 1, 1),
	BackgroundColor3 = C.accent,
	BackgroundTransparency = 0,
})
UI.corner(searchGo, 8)

conn(searchGo.Activated, function()
	doSearch(searchBox.Text)
end)
conn(searchBox.FocusLost, function(enterPressed)
	if enterPressed then doSearch(searchBox.Text) end
end)

-- Track row pool
local ROW_HEIGHT = 44
local MAX_VISIBLE = 30
local rowPool = {}

local function clearContent()
	for _, row in ipairs(rowPool) do
		row.frame.Visible = false
		row.frame.Parent = nil
	end
end

local function getRow(idx)
	if not rowPool[idx] then
		local f = Instance.new("CanvasGroup")
		f.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
		f.BackgroundColor3 = C.panel
		f.BorderSizePixel = 0
		f.GroupTransparency = 0
		UI.corner(f, 10)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 0.5
		stroke.Transparency = 0.5
		stroke.Color = C.border
		stroke.Parent = f

		local title = text(f, {
			Position = UDim2.new(0, 12, 0, 4),
			Size = UDim2.new(1, -70, 0, 18),
			Text = "",
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = C.text,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local sub = text(f, {
			Position = UDim2.new(0, 12, 0, 23),
			Size = UDim2.new(1, -70, 0, 16),
			Text = "",
			TextSize = 11,
			TextColor3 = C.subtext,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromScale(1, 1)
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.ZIndex = 5
		btn.Parent = f
		local actionBtn = makeBtn(f, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(28, 28),
			Text = "+",
			TextSize = 18,
			TextColor3 = C.accent,
			ZIndex = 6,
		})
		rowPool[idx] = {
			frame = f,
			title = title,
			sub = sub,
			btn = btn,
			actionBtn = actionBtn,
			tapConn = nil,
			actionConn = nil,
		}
	end
	return rowPool[idx]
end

local lastTab = ""
local lastContentHash = ""

local function renderContent()
	local tab = state.currentTab
	local tabChanged = tab ~= lastTab
	lastTab = tab

	searchRow.Visible = tab == "search"
	searchRow.Parent = tab == "search" and contentScroll or nil

	if tab == "search" and state.searching then
		local hash = "search:loading"
		if hash == lastContentHash and not tabChanged then return end
		lastContentHash = hash
		clearContent()
		local row = getRow(1)
		row.title.Text = "Searching..."
		row.sub.Text = state.searchQuery
		row.actionBtn.Visible = false
		row.frame.LayoutOrder = 1
		row.frame.Visible = true
		row.frame.Parent = contentScroll
		return
	end

	local items = {}
	if tab == "library" then
		for i, tr in ipairs(state.tracks) do
			items[#items + 1] = { track = tr, idx = i, isPlaying = i == state.index and state.playing, mode = "play" }
		end
	elseif tab == "up next" then
		local start = state.index + 1
		for i = start, math.min(#state.tracks, start + MAX_VISIBLE - 1) do
			items[#items + 1] = { track = state.tracks[i], idx = i, isPlaying = false, mode = "play" }
		end
	elseif tab == "search" then
		for i, tr in ipairs(state.searchResults) do
			if i > MAX_VISIBLE then break end
			items[#items + 1] = { track = tr, idx = i, isPlaying = false, mode = "add" }
		end
	end

	local hash = tab .. ":" .. #items .. ":" .. state.index .. ":" .. tostring(state.playing)
	if hash == lastContentHash and not tabChanged then return end
	lastContentHash = hash
	clearContent()

	if #items == 0 then
		local row = getRow(1)
		if tab == "library" then
			row.title.Text = "No songs yet"
			row.sub.Text = "Use the Search tab to find music"
		elseif tab == "up next" then
			row.title.Text = "Nothing up next"
			row.sub.Text = state.index >= #state.tracks and "End of queue" or ""
		else
			row.title.Text = #state.searchResults == 0 and "No results" or "Search above"
			row.sub.Text = state.searchQuery ~= "" and state.searchQuery or ""
		end
		row.actionBtn.Visible = false
		row.frame.LayoutOrder = 1
		row.frame.Visible = true
		row.frame.Parent = contentScroll
		return
	end

	for i, item in ipairs(items) do
		local row = getRow(i)
		local prefix = item.isPlaying and "▶ " or ""
		row.title.Text = prefix .. (item.track.title or "Unknown")
		local dur = item.track.duration and item.track.duration > 0 and (" · " .. fmt(item.track.duration)) or ""
		row.sub.Text = (item.track.artist or "") .. dur
		row.actionBtn.Visible = item.mode == "add"
		row.actionBtn.Text = "+"
		row.frame.BackgroundColor3 = item.isPlaying and C.border or C.panel
		row.frame.LayoutOrder = i
		row.frame.Visible = true
		row.frame.Parent = contentScroll

		if row.tapConn then row.tapConn:Disconnect() end
		if row.actionConn then row.actionConn:Disconnect() end

		if item.mode == "play" then
			local idx = item.idx
			row.tapConn = row.btn.Activated:Connect(function()
				playIndex(idx)
			end)
		elseif item.mode == "add" then
			local tr = item.track
			row.tapConn = row.btn.Activated:Connect(function()
				addToQueue(tr)
			end)
			row.actionConn = row.actionBtn.Activated:Connect(function()
				addToQueue(tr)
			end)
		end
	end
end

----------------------------------------------------------------------
-- Heartbeat update (no UI.refresh needed)
----------------------------------------------------------------------
local updateConn
updateConn = RunService.Heartbeat:Connect(function()
	if not root.Parent then return end

	local track = currentTrack()
	local dur = sound.TimeLength
	local pos = sound.TimePosition
	local progress = dur > 0 and math.clamp(pos / dur, 0, 1) or 0

	-- Now playing
	npTitle.Text = track and track.title or "No song playing"
	npArtist.Text = track and track.artist or ""

	-- Download bar
	if state.downloading then
		dlBarBg.Visible = true
		dlLabel.Visible = true
		seekBg.Visible = false
		timeLabel.Visible = false
		dlBarFill.Size = UDim2.new(math.clamp(state.downloadFrac, 0, 1), 0, 1, 0)
		local elapsed = tick() - state.downloadStart
		local eta = ""
		if state.downloadFrac > 0.05 and elapsed > 1 then
			local remaining = (elapsed / state.downloadFrac) * (1 - state.downloadFrac)
			eta = " · ~" .. fmt(remaining) .. " left"
		end
		dlLabel.Text = state.downloadProgress .. eta
	else
		dlBarBg.Visible = false
		dlLabel.Visible = false
		seekBg.Visible = true
		timeLabel.Visible = true
	end

	-- Seek bar
	if not seekDragging then
		seekFill.Size = UDim2.new(progress, 0, 1, 0)
	end
	timeLabel.Text = fmt(pos) .. " / " .. fmt(dur)

	-- Play button icon
	ctrlBtns[2].Text = state.playing and "⏸" or "▶"

	-- Shuffle / loop colors
	shuffleBtn.TextColor3 = state.shuffle and C.accent or C.subtext
	local loopLabel = state.loopMode == "one" and "🔂" or "🔁"
	loopBtn.Text = loopLabel
	loopBtn.TextColor3 = state.loopMode ~= "none" and C.accent or C.subtext

	-- Volume
	volFill.Size = UDim2.new(state.volume, 0, 1, 0)
	volLabel.Text = "Vol " .. math.floor(state.volume * 100) .. "%"

	-- Content (rate-limited)
	renderContent()

	-- Auto-size root
	local h = layout.AbsoluteContentSize.Y
	if math.abs(root.Size.Y.Offset - h) > 2 then
		root.Size = UDim2.new(1, 0, 0, h)
	end
end)

ctx.onCleanup(function()
	if updateConn then updateConn:Disconnect() end
	for _, c in ipairs(conns) do c:Disconnect() end
	sound:Stop()
	sound:Destroy()
	root:Destroy()
end)

ctx.music = {
	state = state,
	sound = sound,
	fmt = fmt,
	frame = root,
	currentTrack = currentTrack,
	playCurrent = playCurrent,
	stopPlaying = stopPlaying,
	playIndex = playIndex,
	playNext = playNext,
	playPrev = playPrev,
	togglePlay = togglePlay,
	addToQueue = addToQueue,
	removeFromQueue = removeFromQueue,
	doSearch = doSearch,
}

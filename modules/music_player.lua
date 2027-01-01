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

local function saveLibrary()
	pcall(function() SC.saveManifest(state.tracks) end)
end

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
		saveLibrary()
		print("[ChillzMusic] Asset URI: " .. tostring(asset))
		sound:Stop()
		if sound.SoundId == asset then
			sound.SoundId = ""
		end
		sound.SoundId = asset
		sound.Volume = state.volume
		print("[ChillzMusic] SoundId set, IsLoaded=" .. tostring(sound.IsLoaded))
		if not sound.IsLoaded then
			print("[ChillzMusic] Waiting for Loaded event...")
			local loadOk = false
			local loadConn
			loadConn = sound.Loaded:Connect(function()
				loadOk = true
				if loadConn then loadConn:Disconnect() end
			end)
			local t0 = tick()
			while not loadOk and (tick() - t0) < 15 do
				task.wait(0.1)
			end
			if loadConn then pcall(function() loadConn:Disconnect() end) end
			print("[ChillzMusic] Loaded wait done: loadOk=" .. tostring(loadOk) .. " elapsed=" .. string.format("%.1f", tick() - t0) .. "s")
		end
		print("[ChillzMusic] IsLoaded=" .. tostring(sound.IsLoaded) .. " TimeLength=" .. tostring(sound.TimeLength))
		if state.tracks[state.index] ~= track then return end
		if (sound.TimeLength or 0) <= 0 then
			task.wait(0.5)
			print("[ChillzMusic] After 0.5s wait: TimeLength=" .. tostring(sound.TimeLength))
		end
		if (sound.TimeLength or 0) <= 0 then
			task.wait(1)
			print("[ChillzMusic] After 1.5s total wait: TimeLength=" .. tostring(sound.TimeLength))
		end
		if (sound.TimeLength or 0) <= 0 then
			print("[ChillzMusic] FAILED: TimeLength still 0, audio not playable")
			ctx.notify("Music", "Audio format not supported by Roblox", 3)
			state.playing = false
			return
		end
		sound.TimePosition = 0
		sound:Play()
		print("[ChillzMusic] Playing! TimeLength=" .. string.format("%.1f", sound.TimeLength) .. "s")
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
	saveLibrary()
	if #state.tracks == 1 then playIndex(1) end
end

local function removeFromQueue(idx)
	if idx < 1 or idx > #state.tracks then return end
	local wasPlaying = idx == state.index and state.playing
	table.remove(state.tracks, idx)
	if state.index > #state.tracks then state.index = #state.tracks end
	saveLibrary()
	if wasPlaying and #state.tracks > 0 then playCurrent() end
end

local function deleteFromLibrary(idx)
	if idx < 1 or idx > #state.tracks then return end
	local track = state.tracks[idx]
	local wasPlaying = idx == state.index and state.playing
	if wasPlaying then stopPlaying() end
	SC.deleteSong(track)
	table.remove(state.tracks, idx)
	if state.index > idx then
		state.index = state.index - 1
	elseif state.index > #state.tracks then
		state.index = #state.tracks
	end
	saveLibrary()
	ctx.notify("Music", "Deleted: " .. (track.title or "Unknown"), 2)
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

-- Load saved library
task.spawn(function()
	local saved = SC.loadManifest()
	if #saved > 0 then
		for _, entry in ipairs(saved) do
			state.tracks[#state.tracks + 1] = entry
		end
	end
end)

----------------------------------------------------------------------
-- UI HELPERS
----------------------------------------------------------------------
local conns = {}
local function conn(signal, fn)
	conns[#conns + 1] = signal:Connect(fn)
end

local function lbl(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Font = Enum.Font.GothamMedium
	l.TextSize = 13
	l.TextColor3 = C.text
	for k, v in pairs(props) do l[k] = v end
	l.Parent = parent
	return l
end

local function btn(parent, props)
	local b = Instance.new("TextButton")
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.AutoButtonColor = false
	b.TextColor3 = C.text
	for k, v in pairs(props) do b[k] = v end
	b.Parent = parent
	return b
end

-- Lucide icon on a button or label in place of its text symbol (ui.lua's glyph). Leaves the text
-- when the icon set is not available.
local function glyph(target, name, size, color)
	return UI.glyph and UI.glyph(target, name, size, color) or nil
end

local function card(parent, props)
	local f = Instance.new("CanvasGroup")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = C.panel
	for k, v in pairs(props or {}) do f[k] = v end
	UI.corner(f, 14)
	local s = Instance.new("UIStroke")
	s.Thickness = 1
	s.Transparency = 0.4
	s.Color = C.border
	s.Parent = f
	f.Parent = parent
	return f
end

local function sliderBar(parent, pos, size, thumbSize)
	local bg = Instance.new("Frame")
	bg.Position = pos
	bg.Size = size
	bg.BackgroundColor3 = C.border
	bg.BorderSizePixel = 0
	bg.Parent = parent
	UI.corner(bg, 4)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = C.accent
	fill.BorderSizePixel = 0
	fill.Parent = bg
	UI.corner(fill, 4)
	local thumb = Instance.new("Frame")
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.Position = UDim2.new(0, 0, 0.5, 0)
	thumb.Size = UDim2.fromOffset(thumbSize or 14, thumbSize or 14)
	thumb.BackgroundColor3 = Color3.new(1, 1, 1)
	thumb.BorderSizePixel = 0
	thumb.ZIndex = 3
	thumb.Parent = bg
	UI.corner(thumb, (thumbSize or 14) / 2)
	local hitArea = Instance.new("TextButton")
	hitArea.Position = UDim2.new(0, 0, 0.5, -14)
	hitArea.Size = UDim2.new(1, 0, 0, 28)
	hitArea.BackgroundTransparency = 1
	hitArea.Text = ""
	hitArea.ZIndex = 4
	hitArea.Parent = bg
	return bg, fill, thumb, hitArea
end

----------------------------------------------------------------------
-- ROOT FRAME
----------------------------------------------------------------------
local root = Instance.new("Frame")
root.Name = "MusicPlayerFrame"
root.Size = UDim2.new(1, 0, 0, 0)
root.BackgroundTransparency = 1
root:SetAttribute("Persistent", true)

local rootLayout = Instance.new("UIListLayout")
rootLayout.Padding = UDim.new(0, 5)
rootLayout.SortOrder = Enum.SortOrder.LayoutOrder
rootLayout.Parent = root

----------------------------------------------------------------------
-- NOW PLAYING CARD
----------------------------------------------------------------------
-- Compact: the panel is as narrow as ~200px on phones, so nothing here may assume more width.
local npCard = card(root, { Size = UDim2.new(1, 0, 0, 134), LayoutOrder = 1 })

-- Album art placeholder
local artFrame = Instance.new("Frame")
artFrame.Position = UDim2.new(0, 10, 0, 10)
artFrame.Size = UDim2.fromOffset(44, 44)
artFrame.BackgroundColor3 = C.border
artFrame.BorderSizePixel = 0
artFrame.Parent = npCard
UI.corner(artFrame, 8)

local artIcon = lbl(artFrame, {
	Size = UDim2.fromScale(1, 1),
	Text = "♪",
	TextSize = 20,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = C.subtext,
	Font = Enum.Font.GothamBold,
})
glyph(artIcon, "music", 20, C.subtext)

local artImage = Instance.new("ImageLabel")
artImage.Size = UDim2.fromScale(1, 1)
artImage.BackgroundTransparency = 1
artImage.Image = ""
artImage.ScaleType = Enum.ScaleType.Crop
artImage.Visible = false
artImage.Parent = artFrame
UI.corner(artImage, 8)

-- Title + artist next to art
local npTitle = lbl(npCard, {
	Position = UDim2.new(0, 64, 0, 12),
	Size = UDim2.new(1, -74, 0, 18),
	Text = "No song playing",
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextTruncate = Enum.TextTruncate.AtEnd,
})

local npArtist = lbl(npCard, {
	Position = UDim2.new(0, 64, 0, 30),
	Size = UDim2.new(1, -74, 0, 14),
	Text = "",
	TextSize = 11,
	TextColor3 = C.subtext,
	TextTruncate = Enum.TextTruncate.AtEnd,
})

local npStatus = lbl(npCard, {
	Position = UDim2.new(0, 64, 0, 44),
	Size = UDim2.new(1, -74, 0, 12),
	Text = "",
	TextSize = 10,
	TextTruncate = Enum.TextTruncate.AtEnd,
	TextColor3 = C.accent,
	Visible = false,
})

-- Download progress bar (below art area)
local dlBg = Instance.new("Frame")
dlBg.Position = UDim2.new(0, 10, 0, 64)
dlBg.Size = UDim2.new(1, -20, 0, 4)
dlBg.BackgroundColor3 = C.border
dlBg.BorderSizePixel = 0
dlBg.Visible = false
dlBg.Parent = npCard
UI.corner(dlBg, 2)

local dlFill = Instance.new("Frame")
dlFill.Size = UDim2.new(0, 0, 1, 0)
dlFill.BackgroundColor3 = C.accent
dlFill.BorderSizePixel = 0
dlFill.Parent = dlBg
UI.corner(dlFill, 2)

-- Seek bar
local seekBg, seekFill, seekThumb, seekHit = sliderBar(
	npCard,
	UDim2.new(0, 10, 0, 64),
	UDim2.new(1, -20, 0, 4),
	10
)

local seekDragging = false
conn(seekHit.MouseButton1Down, function() seekDragging = true end)
conn(seekHit.InputChanged, function(input)
	if seekDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		if sound.TimeLength > 0 then
			local frac = math.clamp((input.Position.X - seekBg.AbsolutePosition.X) / seekBg.AbsoluteSize.X, 0, 1)
			sound.TimePosition = frac * sound.TimeLength
		end
	end
end)
conn(seekHit.InputEnded, function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if seekDragging and sound.TimeLength > 0 then
			local frac = math.clamp((input.Position.X - seekBg.AbsolutePosition.X) / seekBg.AbsoluteSize.X, 0, 1)
			sound.TimePosition = frac * sound.TimeLength
		end
		seekDragging = false
	end
end)

-- Time labels
local timePos = lbl(npCard, {
	Position = UDim2.new(0, 10, 0, 72),
	Size = UDim2.new(0, 50, 0, 12),
	Text = "0:00",
	TextSize = 9,
	TextColor3 = C.subtext,
})
local timeDur = lbl(npCard, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -10, 0, 72),
	Size = UDim2.new(0, 50, 0, 12),
	Text = "0:00",
	TextSize = 9,
	TextColor3 = C.subtext,
	TextXAlignment = Enum.TextXAlignment.Right,
})

-- Control buttons row: shuffle, previous, play, next, repeat, spread evenly across the card so
-- it fits any panel width (the old fixed 250px row overflowed narrow phone panels).
local ctrlRow = Instance.new("Frame")
ctrlRow.Position = UDim2.new(0, 10, 0, 90)
ctrlRow.Size = UDim2.new(1, -20, 0, 36)
ctrlRow.BackgroundTransparency = 1
ctrlRow.Parent = npCard
local ctrlLayout = Instance.new("UIListLayout")
ctrlLayout.FillDirection = Enum.FillDirection.Horizontal
ctrlLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
ctrlLayout.VerticalAlignment = Enum.VerticalAlignment.Center
ctrlLayout.SortOrder = Enum.SortOrder.LayoutOrder
ctrlLayout.Padding = UDim.new(0, 6)
pcall(function() ctrlLayout.HorizontalFlex = Enum.UIFlexAlignment.SpaceEvenly end)
ctrlLayout.Parent = ctrlRow

local function ctrlButton(order, size, color, bg)
	local b = btn(ctrlRow, {
		Size = UDim2.fromOffset(size, size),
		LayoutOrder = order,
		Text = "",
		TextSize = 13,
		TextColor3 = color,
		BackgroundColor3 = bg,
		BackgroundTransparency = 0,
	})
	UI.corner(b, size / 2)
	return b
end

local btnShuffle = ctrlButton(1, 30, C.subtext, C.border)
btnShuffle.Text = "⇄"
local shuffleIcon = glyph(btnShuffle, "shuffle", 14, C.subtext)

local btnPrev = ctrlButton(2, 30, C.subtext, C.border)
btnPrev.Text = "⏮"
glyph(btnPrev, "skip-back", 15, C.subtext)

local btnPlay = ctrlButton(3, 36, Color3.new(1, 1, 1), C.accent)
btnPlay.Text = "▶"
btnPlay.TextSize = 16
local playIcon = glyph(btnPlay, "play", 17, Color3.new(1, 1, 1))

local btnNext = ctrlButton(4, 30, C.subtext, C.border)
btnNext.Text = "⏭"
glyph(btnNext, "skip-forward", 15, C.subtext)

local btnLoop = ctrlButton(5, 30, C.subtext, C.border)
btnLoop.Text = "↻"
local loopIcon = glyph(btnLoop, "repeat", 14, C.subtext)

conn(btnPrev.Activated, function() playPrev() end)
conn(btnPlay.Activated, function() togglePlay() end)
conn(btnNext.Activated, function() playNext() end)
conn(btnShuffle.Activated, function() state.shuffle = not state.shuffle end)
conn(btnLoop.Activated, function()
	if state.loopMode == "none" then state.loopMode = "all"
	elseif state.loopMode == "all" then state.loopMode = "one"
	else state.loopMode = "none" end
end)

----------------------------------------------------------------------
-- VOLUME CARD
----------------------------------------------------------------------
local volCard = card(root, { Size = UDim2.new(1, 0, 0, 32), LayoutOrder = 2 })

local volIcon = lbl(volCard, {
	Position = UDim2.new(0, 8, 0, 0),
	Size = UDim2.new(0, 22, 1, 0),
	Text = "🔊",
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextColor3 = C.subtext,
})
local volGlyph = glyph(volIcon, "volume-2", 14, C.subtext)

local volBg, volFill, volThumb, volHit = sliderBar(
	volCard,
	UDim2.new(0, 36, 0.5, -2),
	UDim2.new(1, -82, 0, 4),
	10
)

local volPct = lbl(volCard, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -10, 0, 0),
	Size = UDim2.new(0, 34, 1, 0),
	Text = "50%",
	TextSize = 11,
	TextColor3 = C.subtext,
	TextXAlignment = Enum.TextXAlignment.Right,
})

local volDragging = false
local function setVolFromX(x)
	local frac = math.clamp((x - volBg.AbsolutePosition.X) / volBg.AbsoluteSize.X, 0, 1)
	state.volume = math.floor(frac * 20) / 20
	sound.Volume = state.volume
end
conn(volHit.MouseButton1Down, function() volDragging = true end)
conn(volHit.InputChanged, function(input)
	if volDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		setVolFromX(input.Position.X)
	end
end)
conn(volHit.InputEnded, function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if volDragging then setVolFromX(input.Position.X) end
		volDragging = false
	end
end)

----------------------------------------------------------------------
-- TAB BAR
----------------------------------------------------------------------
local tabCard = card(root, { Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 3 })

local TABS = { "library", "up next", "search" }
local tabBtns = {}

local tabInd = Instance.new("Frame")
tabInd.Size = UDim2.new(1 / #TABS, -6, 1, -6)
tabInd.Position = UDim2.new(0, 3, 0, 3)
tabInd.BackgroundColor3 = C.accent
tabInd.BackgroundTransparency = 0.85
tabInd.BorderSizePixel = 0
tabInd.Parent = tabCard
UI.corner(tabInd, 9)

for i, tab in ipairs(TABS) do
	local b = btn(tabCard, {
		Position = UDim2.new((i - 1) / #TABS, 0, 0, 0),
		Size = UDim2.new(1 / #TABS, 0, 1, 0),
		Text = tab:sub(1, 1):upper() .. tab:sub(2),
		TextSize = 11,
		TextColor3 = i == 1 and C.text or C.subtext,
		Font = Enum.Font.GothamBold,
		ZIndex = 3,
	})
	tabBtns[i] = b
	conn(b.Activated, function()
		state.currentTab = tab
		tween(tabInd, SMOOTH, { Position = UDim2.new((i - 1) / #TABS, 3, 0, 3) })
		for j, ob in ipairs(tabBtns) do
			tween(ob, QUICK, { TextColor3 = j == i and C.text or C.subtext })
		end
	end)
end

----------------------------------------------------------------------
-- CONTENT AREA
----------------------------------------------------------------------
local contentFrame = Instance.new("Frame")
-- Height follows the rows (see the update loop), capped at CONTENT_MAX_H; past that it scrolls.
local CONTENT_MAX_H = 230
contentFrame.Size = UDim2.new(1, 0, 0, 0)
contentFrame.BackgroundTransparency = 1
contentFrame.LayoutOrder = 4
contentFrame.Parent = root

local contentScroll = Instance.new("ScrollingFrame")
contentScroll.Size = UDim2.fromScale(1, 1)
contentScroll.BackgroundTransparency = 1
contentScroll.BorderSizePixel = 0
contentScroll.ScrollBarThickness = 2
contentScroll.ScrollBarImageTransparency = 0.4
contentScroll.ScrollBarImageColor3 = C.accent
contentScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
contentScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
contentScroll.ScrollingDirection = Enum.ScrollingDirection.Y
contentScroll.Parent = contentFrame

local contentLayout = Instance.new("UIListLayout")
contentLayout.Padding = UDim.new(0, 4)
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Parent = contentScroll

-- Search bar (search tab only)
local searchRow = card(nil, {
	Size = UDim2.new(1, 0, 0, 38),
	LayoutOrder = 0,
})

local searchBox = Instance.new("TextBox")
searchBox.Position = UDim2.new(0, 6, 0, 5)
searchBox.Size = UDim2.new(1, -56, 0, 28)
searchBox.PlaceholderText = "Search SoundCloud..."
searchBox.Text = ""
searchBox.ClearTextOnFocus = false
searchBox.Font = Enum.Font.GothamMedium
searchBox.TextSize = 12
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.BackgroundColor3 = C.border
searchBox.TextColor3 = C.text
searchBox.PlaceholderColor3 = C.subtext
searchBox.BorderSizePixel = 0
searchBox.Parent = searchRow
UI.corner(searchBox, 8)
local sbPad = Instance.new("UIPadding")
sbPad.PaddingLeft = UDim.new(0, 8)
sbPad.Parent = searchBox

local searchGo = btn(searchRow, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -6, 0, 5),
	Size = UDim2.fromOffset(40, 28),
	Text = "Go",
	TextSize = 12,
	TextColor3 = Color3.new(1, 1, 1),
	BackgroundColor3 = C.accent,
	BackgroundTransparency = 0,
})
UI.corner(searchGo, 8)
glyph(searchGo, "search", 15, Color3.new(1, 1, 1))

conn(searchGo.Activated, function() doSearch(searchBox.Text) end)
conn(searchBox.FocusLost, function(ep) if ep then doSearch(searchBox.Text) end end)

-- Track row pool
local ROW_H = 42
local MAX_ROWS = 30
local rowPool = {}

local function clearContent()
	for _, r in ipairs(rowPool) do
		r.frame.Visible = false
		r.frame.Parent = nil
	end
end

local function getRow(idx)
	if not rowPool[idx] then
		local f = Instance.new("CanvasGroup")
		f.Size = UDim2.new(1, 0, 0, ROW_H)
		f.BackgroundColor3 = C.panel
		f.BorderSizePixel = 0
		f.GroupTransparency = 0
		UI.corner(f, 10)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 0.5
		stroke.Transparency = 0.5
		stroke.Color = C.border
		stroke.Parent = f

		local dot = Instance.new("Frame")
		dot.Position = UDim2.new(0, 10, 0.5, -3)
		dot.Size = UDim2.fromOffset(6, 6)
		dot.BackgroundColor3 = C.accent
		dot.BorderSizePixel = 0
		dot.Visible = false
		dot.Parent = f
		UI.corner(dot, 3)

		local title = lbl(f, {
			Position = UDim2.new(0, 10, 0, 6),
			Size = UDim2.new(1, -46, 0, 16),
			Text = "",
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local sub = lbl(f, {
			Position = UDim2.new(0, 10, 0, 22),
			Size = UDim2.new(1, -46, 0, 14),
			Text = "",
			TextSize = 10,
			TextColor3 = C.subtext,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local delBtn = btn(f, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(24, 24),
			Text = "X",
			TextSize = 12,
			TextColor3 = Color3.fromRGB(255, 100, 100),
			BackgroundColor3 = C.border,
			BackgroundTransparency = 0,
			ZIndex = 7,
			Visible = false,
		})
		UI.corner(delBtn, 12)
		glyph(delBtn, "x", 12, Color3.fromRGB(255, 100, 100))
		local actionBtn = btn(f, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(26, 26),
			Text = "+",
			TextSize = 16,
			TextColor3 = C.accent,
			BackgroundColor3 = C.border,
			BackgroundTransparency = 0,
			ZIndex = 6,
		})
		UI.corner(actionBtn, 13)
		glyph(actionBtn, "plus", 15, C.accent)
		local mainBtn = Instance.new("TextButton")
		mainBtn.Size = UDim2.fromScale(1, 1)
		mainBtn.BackgroundTransparency = 1
		mainBtn.Text = ""
		mainBtn.ZIndex = 5
		mainBtn.Parent = f
		rowPool[idx] = {
			frame = f, dot = dot, title = title, sub = sub,
			actionBtn = actionBtn, delBtn = delBtn, mainBtn = mainBtn,
			tapConn = nil, actConn = nil, delConn = nil,
		}
	end
	return rowPool[idx]
end

local lastTab = ""
local lastHash = ""

local function renderContent()
	local tab = state.currentTab
	local changed = tab ~= lastTab
	lastTab = tab

	if tab == "search" then
		searchRow.Parent = contentScroll
		searchRow.Visible = true
	else
		searchRow.Visible = false
		searchRow.Parent = nil
	end

	if tab == "search" and state.searching then
		local h = "s:loading"
		if h == lastHash and not changed then return end
		lastHash = h
		clearContent()
		local r = getRow(1)
		r.title.Text = "Searching..."
		r.sub.Text = state.searchQuery
		r.dot.Visible = false
		r.actionBtn.Visible = false
		r.frame.LayoutOrder = 1
		r.frame.Visible = true
		r.frame.Parent = contentScroll
		return
	end

	local items = {}
	if tab == "library" then
		for i, tr in ipairs(state.tracks) do
			items[#items + 1] = { track = tr, idx = i, playing = i == state.index and state.playing, mode = "play" }
		end
	elseif tab == "up next" then
		for i = state.index + 1, math.min(#state.tracks, state.index + MAX_ROWS) do
			items[#items + 1] = { track = state.tracks[i], idx = i, playing = false, mode = "play" }
		end
	elseif tab == "search" then
		for i, tr in ipairs(state.searchResults) do
			if i > MAX_ROWS then break end
			items[#items + 1] = { track = tr, idx = i, playing = false, mode = "add" }
		end
	end

	local h = tab .. ":" .. #items .. ":" .. state.index .. ":" .. tostring(state.playing)
	if h == lastHash and not changed then return end
	lastHash = h
	clearContent()

	if #items == 0 then
		local r = getRow(1)
		if tab == "library" then
			r.title.Text = "No songs yet"
			r.sub.Text = "Search to find music"
		elseif tab == "up next" then
			r.title.Text = "Nothing up next"
			r.sub.Text = ""
		else
			r.title.Text = #state.searchResults == 0 and (state.searchQuery ~= "" and "No results" or "Search above") or ""
			r.sub.Text = ""
		end
		r.dot.Visible = false
		r.actionBtn.Visible = false
		r.delBtn.Visible = false
		r.frame.LayoutOrder = 1
		r.frame.Visible = true
		r.frame.Parent = contentScroll
		return
	end

	for i, item in ipairs(items) do
		local r = getRow(i)
		r.title.Text = item.track.title or "Unknown"
		local dur = item.track.duration and item.track.duration > 0 and (" · " .. fmt(item.track.duration)) or ""
		r.sub.Text = (item.track.artist or "") .. dur
		r.dot.Visible = item.playing
		r.title.Position = item.playing and UDim2.new(0, 22, 0, 6) or UDim2.new(0, 10, 0, 6)
		r.sub.Position = item.playing and UDim2.new(0, 22, 0, 22) or UDim2.new(0, 10, 0, 22)
		r.title.TextColor3 = item.playing and C.accent or C.text
		local showDel = item.mode == "play" and tab == "library"
		local showAdd = item.mode == "add"
		r.actionBtn.Visible = showAdd
		r.delBtn.Visible = showDel
		if showDel then
			r.delBtn.Position = UDim2.new(1, -8, 0.5, 0)
			r.title.Size = UDim2.new(1, -44, 0, 16)
			r.sub.Size = UDim2.new(1, -44, 0, 14)
		elseif showAdd then
			r.title.Size = UDim2.new(1, -46, 0, 16)
			r.sub.Size = UDim2.new(1, -46, 0, 14)
		else
			r.title.Size = UDim2.new(1, -20, 0, 16)
			r.sub.Size = UDim2.new(1, -20, 0, 14)
		end
		r.frame.BackgroundColor3 = item.playing and Color3.new(
			C.panel.R * 0.8 + C.accent.R * 0.2,
			C.panel.G * 0.8 + C.accent.G * 0.2,
			C.panel.B * 0.8 + C.accent.B * 0.2
		) or C.panel
		r.frame.LayoutOrder = i
		r.frame.Visible = true
		r.frame.Parent = contentScroll

		if r.tapConn then r.tapConn:Disconnect() end
		if r.actConn then r.actConn:Disconnect() end
		if r.delConn then r.delConn:Disconnect() end

		if item.mode == "play" then
			local idx = item.idx
			r.tapConn = r.mainBtn.Activated:Connect(function() playIndex(idx) end)
			r.delConn = r.delBtn.Activated:Connect(function()
				deleteFromLibrary(idx)
				lastHash = ""
			end)
		else
			local tr = item.track
			r.tapConn = r.mainBtn.Activated:Connect(function() addToQueue(tr) end)
			r.actConn = r.actionBtn.Activated:Connect(function() addToQueue(tr) end)
		end
	end
end

----------------------------------------------------------------------
-- HEARTBEAT UPDATE
----------------------------------------------------------------------
local updateConn
updateConn = RunService.Heartbeat:Connect(function()
	if not root.Parent then return end

	local track = currentTrack()
	local dur = sound.TimeLength
	local pos = sound.TimePosition
	local frac = dur > 0 and math.clamp(pos / dur, 0, 1) or 0

	npTitle.Text = track and track.title or "No song playing"
	npArtist.Text = track and track.artist or ""

	-- Album art
	if track and track.art and track.art ~= "" then
		if artImage.Image ~= track.art then
			artImage.Image = track.art
			artImage.Visible = true
			artIcon.Visible = false
		end
	else
		artImage.Visible = false
		artIcon.Visible = true
	end

	-- Download state
	if state.downloading then
		dlBg.Visible = true
		npStatus.Visible = true
		seekBg.Visible = false
		timePos.Visible = false
		timeDur.Visible = false
		dlFill.Size = UDim2.new(math.clamp(state.downloadFrac, 0, 1), 0, 1, 0)
		local elapsed = tick() - state.downloadStart
		local eta = ""
		if state.downloadFrac > 0.05 and elapsed > 1 then
			local rem = (elapsed / state.downloadFrac) * (1 - state.downloadFrac)
			eta = " · ~" .. fmt(rem) .. " left"
		end
		npStatus.Text = state.downloadProgress .. eta
	else
		dlBg.Visible = false
		npStatus.Visible = false
		seekBg.Visible = true
		timePos.Visible = true
		timeDur.Visible = true
	end

	-- Seek
	if not seekDragging then
		seekFill.Size = UDim2.new(frac, 0, 1, 0)
		seekThumb.Position = UDim2.new(frac, 0, 0.5, 0)
	end
	timePos.Text = fmt(pos)
	timeDur.Text = fmt(dur)

	-- Play button
	if playIcon then
		playIcon.setName(state.playing and "pause" or "play")
	else
		btnPlay.Text = state.playing and "⏸" or "▶"
	end

	-- Shuffle / loop
	btnShuffle.TextColor3 = state.shuffle and C.accent or C.subtext
	if shuffleIcon then
		shuffleIcon.setColor(state.shuffle and C.accent or C.subtext)
	end
	btnShuffle.BackgroundColor3 = state.shuffle and Color3.new(
		C.border.R * 0.6 + C.accent.R * 0.4,
		C.border.G * 0.6 + C.accent.G * 0.4,
		C.border.B * 0.6 + C.accent.B * 0.4
	) or C.border
	if loopIcon then
		loopIcon.setName(state.loopMode == "one" and "repeat-1" or "repeat")
		loopIcon.setColor(state.loopMode ~= "none" and C.accent or C.subtext)
	else
		btnLoop.Text = state.loopMode == "one" and "1↻" or "↻"
	end
	btnLoop.TextColor3 = state.loopMode ~= "none" and C.accent or C.subtext
	btnLoop.BackgroundColor3 = state.loopMode ~= "none" and Color3.new(
		C.border.R * 0.6 + C.accent.R * 0.4,
		C.border.G * 0.6 + C.accent.G * 0.4,
		C.border.B * 0.6 + C.accent.B * 0.4
	) or C.border

	-- Volume
	volFill.Size = UDim2.new(state.volume, 0, 1, 0)
	volThumb.Position = UDim2.new(state.volume, 0, 0.5, 0)
	volPct.Text = math.floor(state.volume * 100) .. "%"
	if volGlyph then
		volGlyph.setName(state.volume <= 0 and "volume-x" or "volume-2")
	end

	-- Content
	renderContent()
	-- AbsoluteContentSize is in screen pixels after the panel's UI scale, while Size offsets are
	-- set before it: divide by the scale, or anything other than 100% sizes these wrong (too short
	-- below 100%, which cut off the bottom of the page so it could not be scrolled to).
	local scale = UI.getScale and UI.getScale() or 1
	local contentH = math.min(contentLayout.AbsoluteContentSize.Y / scale, CONTENT_MAX_H)
	if math.abs(contentFrame.Size.Y.Offset - contentH) > 1 then
		contentFrame.Size = UDim2.new(1, 0, 0, contentH)
	end

	-- Auto-size
	local h = rootLayout.AbsoluteContentSize.Y / scale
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
	deleteFromLibrary = deleteFromLibrary,
	doSearch = doSearch,
}

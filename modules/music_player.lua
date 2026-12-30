local env = ...
local ctx = env

local Players = ctx.services.Players
local TweenService = ctx.services.TweenService
local RunService = ctx.services.RunService
local UIS = ctx.services.UserInputService
local LP = ctx.LP
local SC = ctx.musicSC
local C = ctx.C

local BG     = C.bg
local PANEL  = C.panel
local WHITE  = C.text
local SUB    = C.subtext
local ACCENT = C.accent
local BORDER = C.border
local CARD   = Color3.fromRGB(34, 34, 40)

local gui = Instance.new("ScreenGui")
gui.Name = "ChillzMusic"
gui.DisplayOrder = 55
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = LP:WaitForChild("PlayerGui")

ctx.onCleanup(function()
	gui:Destroy()
end)

local function corner(inst, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = inst
	return c
end

local function label(parent, props)
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	for k, v in pairs(props) do
		lbl[k] = v
	end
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
local charRoot = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
sound.Parent = charRoot or game:GetService("SoundService")

local state = {
	tracks = {},
	index = 0,
	playing = false,
	shuffle = false,
	volume = 0.5,
	searchResults = {},
	searchQuery = "",
	searching = false,
	downloading = false,
	downloadProgress = "",
	artCache = {},
	currentArt = nil,
	queue = {},
	dirty = true,
}

local function updateSoundParent()
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and sound.Parent ~= root then
		sound.Parent = root
	end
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
	state.dirty = true
	task.spawn(function()
		local asset, err = SC.download(track, function(i, total)
			state.downloadProgress = string.format("Downloading %d/%d", i, total)
			state.dirty = true
		end)
		state.downloading = false
		if not asset then
			ctx.notify("Music", "Failed: " .. tostring(err), 3)
			state.playing = false
			state.dirty = true
			return
		end
		track.asset = asset
		updateSoundParent()
		sound.SoundId = asset
		sound.Volume = state.volume
		sound:Play()
		state.dirty = true
		task.spawn(function()
			local art = SC.saveArt(track)
			if art then
				state.artCache[track.id] = art
				state.currentArt = art
				state.dirty = true
			end
		end)
	end)
end

local function stopPlaying()
	sound:Stop()
	sound.SoundId = ""
	state.playing = false
	state.dirty = true
end

local function playIndex(idx)
	if idx < 1 or idx > #state.tracks then return end
	state.index = idx
	playCurrent()
end

local function playNext()
	if #state.tracks == 0 then return end
	if state.shuffle then
		local nextIdx = math.random(1, #state.tracks)
		if #state.tracks > 1 then
			while nextIdx == state.index do
				nextIdx = math.random(1, #state.tracks)
			end
		end
		playIndex(nextIdx)
	else
		local next = state.index + 1
		if next > #state.tracks then next = 1 end
		playIndex(next)
	end
end

local function playPrev()
	if #state.tracks == 0 then return end
	if sound.TimePosition > 3 then
		sound.TimePosition = 0
		return
	end
	local prev = state.index - 1
	if prev < 1 then prev = #state.tracks end
	playIndex(prev)
end

local function togglePlay()
	if state.downloading then return end
	if not currentTrack() then return end
	if state.playing then
		if sound.Playing then
			sound:Pause()
		end
		state.playing = false
	else
		if sound.SoundId ~= "" then
			sound:Resume()
			state.playing = true
		else
			playCurrent()
		end
	end
	state.dirty = true
end

local function addToQueue(track)
	table.insert(state.tracks, track)
	ctx.notify("Music", "Added: " .. track.title, 2)
	if #state.tracks == 1 then
		playIndex(1)
	end
	state.dirty = true
end

sound.Ended:Connect(function()
	if state.playing then
		playNext()
	end
end)

local win = Instance.new("Frame")
win.Name = "MusicPanel"
win.AnchorPoint = Vector2.new(0.5, 1)
win.Position = UDim2.new(0.5, 0, 1, -20)
win.Size = UDim2.fromOffset(380, 500)
win.BackgroundColor3 = BG
win.BorderSizePixel = 0
win.ClipsDescendants = true
win.Visible = false
win.Parent = gui
corner(win, 16)

local winStroke = Instance.new("UIStroke")
winStroke.Color = BORDER
winStroke.Thickness = 1
winStroke.Parent = win

local winConstraint = Instance.new("UISizeConstraint")
winConstraint.MinSize = Vector2.new(300, 400)
winConstraint.MaxSize = Vector2.new(500, 700)
winConstraint.Parent = win

local minimized = false
local miniBar = Instance.new("Frame")
miniBar.Name = "MiniPlayer"
miniBar.AnchorPoint = Vector2.new(0.5, 1)
miniBar.Position = UDim2.new(0.5, 0, 1, -10)
miniBar.Size = UDim2.fromOffset(340, 60)
miniBar.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
miniBar.BorderSizePixel = 0
miniBar.Visible = false
miniBar.Parent = gui
corner(miniBar, 14)
local miniStroke = Instance.new("UIStroke")
miniStroke.Color = BORDER
miniStroke.Thickness = 1
miniStroke.Parent = miniBar

local scrollContent = nil
local renderDirty = false

local function rebuild()
	renderDirty = true
end

local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 44)
header.BackgroundTransparency = 1
header.Parent = win

local titleLbl = label(header, {
	Position = UDim2.fromOffset(16, 10),
	Size = UDim2.new(1, -80, 0, 24),
	Font = Enum.Font.GothamBold,
	Text = "Music",
	TextColor3 = WHITE,
	TextSize = 16,
	TextXAlignment = Enum.TextXAlignment.Left,
})

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -8, 0, 8)
closeBtn.Size = UDim2.fromOffset(28, 28)
closeBtn.BackgroundColor3 = CARD
closeBtn.Font = Enum.Font.GothamBold
closeBtn.Text = "—"
closeBtn.TextColor3 = SUB
closeBtn.TextSize = 14
closeBtn.AutoButtonColor = true
closeBtn.Parent = header
corner(closeBtn, 8)

closeBtn.Activated:Connect(function()
	win.Visible = false
	if state.playing or currentTrack() then
		miniBar.Visible = true
		minimized = true
	end
end)

local searchRow = Instance.new("Frame")
searchRow.Name = "SearchRow"
searchRow.Position = UDim2.fromOffset(12, 48)
searchRow.Size = UDim2.new(1, -24, 0, 34)
searchRow.BackgroundColor3 = CARD
searchRow.BorderSizePixel = 0
searchRow.Parent = win
corner(searchRow, 10)

local searchBox = Instance.new("TextBox")
searchBox.Position = UDim2.fromOffset(12, 0)
searchBox.Size = UDim2.new(1, -50, 1, 0)
searchBox.BackgroundTransparency = 1
searchBox.Font = Enum.Font.Gotham
searchBox.Text = ""
searchBox.PlaceholderText = "Search SoundCloud..."
searchBox.PlaceholderColor3 = SUB
searchBox.TextColor3 = WHITE
searchBox.TextSize = 13
searchBox.ClearTextOnFocus = false
searchBox.TextXAlignment = Enum.TextXAlignment.Left
searchBox.Parent = searchRow

local searchBtn = Instance.new("TextButton")
searchBtn.AnchorPoint = Vector2.new(1, 0.5)
searchBtn.Position = UDim2.new(1, -6, 0.5, 0)
searchBtn.Size = UDim2.fromOffset(28, 24)
searchBtn.BackgroundColor3 = ACCENT
searchBtn.Font = Enum.Font.GothamBold
searchBtn.Text = "Go"
searchBtn.TextColor3 = Color3.new(0, 0, 0)
searchBtn.TextSize = 11
searchBtn.AutoButtonColor = true
searchBtn.Parent = searchRow
corner(searchBtn, 6)

local function doSearch()
	local q = searchBox.Text:match("^%s*(.-)%s*$") or ""
	if q == "" or state.searching then return end
	state.searchQuery = q
	state.searching = true
	state.dirty = true
	task.spawn(function()
		local results, err = SC.search(q)
		state.searching = false
		if results then
			state.searchResults = results
		else
			state.searchResults = {}
			ctx.notify("Music", err or "Search failed", 3)
		end
		state.dirty = true
	end)
end

searchBtn.Activated:Connect(doSearch)
searchBox.FocusLost:Connect(function(entered)
	if entered then doSearch() end
end)

local contentArea = Instance.new("ScrollingFrame")
contentArea.Name = "Content"
contentArea.Position = UDim2.fromOffset(0, 88)
contentArea.Size = UDim2.new(1, 0, 1, -88 - 90)
contentArea.BackgroundTransparency = 1
contentArea.BorderSizePixel = 0
contentArea.ScrollBarThickness = 3
contentArea.ScrollBarImageColor3 = SUB
contentArea.CanvasSize = UDim2.fromOffset(0, 0)
contentArea.AutomaticCanvasSize = Enum.AutomaticSize.Y
contentArea.Parent = win

local contentLayout = Instance.new("UIListLayout")
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Padding = UDim.new(0, 4)
contentLayout.Parent = contentArea

local contentPad = Instance.new("UIPadding")
contentPad.PaddingLeft = UDim.new(0, 12)
contentPad.PaddingRight = UDim.new(0, 12)
contentPad.PaddingTop = UDim.new(0, 4)
contentPad.Parent = contentArea

local function clearContent()
	for _, child in ipairs(contentArea:GetChildren()) do
		if child:IsA("Frame") or child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
end

local function makeTrackRow(track, order, isSearch)
	local row = Instance.new("TextButton")
	row.Name = "Track_" .. order
	row.Size = UDim2.new(1, 0, 0, 52)
	row.BackgroundColor3 = CARD
	row.AutoButtonColor = true
	row.Text = ""
	row.LayoutOrder = order
	row.Parent = contentArea
	corner(row, 10)

	local artHolder = Instance.new("Frame")
	artHolder.Position = UDim2.fromOffset(8, 8)
	artHolder.Size = UDim2.fromOffset(36, 36)
	artHolder.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
	artHolder.BorderSizePixel = 0
	artHolder.Parent = row
	corner(artHolder, 8)

	local artIcon = label(artHolder, {
		Size = UDim2.fromScale(1, 1),
		Font = Enum.Font.GothamBold,
		Text = "♪",
		TextColor3 = SUB,
		TextSize = 16,
	})

	local art = state.artCache[track.id]
	if art then
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.ScaleType = Enum.ScaleType.Crop
		img.Image = art
		img.Parent = artHolder
		corner(img, 8)
		artIcon.Visible = false
	end

	label(row, {
		Position = UDim2.fromOffset(52, 7),
		Size = UDim2.new(1, -100, 0, 18),
		Font = Enum.Font.GothamBold,
		Text = track.title,
		TextColor3 = WHITE,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	local subText = track.artist or ""
	if track.duration and track.duration > 0 then
		subText = subText .. (subText ~= "" and " · " or "") .. fmt(track.duration)
	end
	label(row, {
		Position = UDim2.fromOffset(52, 26),
		Size = UDim2.new(1, -100, 0, 16),
		Font = Enum.Font.Gotham,
		Text = subText,
		TextColor3 = SUB,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})

	if isSearch then
		local addBtn = Instance.new("TextButton")
		addBtn.AnchorPoint = Vector2.new(1, 0.5)
		addBtn.Position = UDim2.new(1, -8, 0.5, 0)
		addBtn.Size = UDim2.fromOffset(32, 28)
		addBtn.BackgroundColor3 = ACCENT
		addBtn.Font = Enum.Font.GothamBold
		addBtn.Text = "+"
		addBtn.TextColor3 = Color3.new(0, 0, 0)
		addBtn.TextSize = 16
		addBtn.AutoButtonColor = true
		addBtn.Parent = row
		corner(addBtn, 8)
		addBtn.Activated:Connect(function()
			addToQueue(track)
			addBtn.Text = "✓"
			addBtn.BackgroundColor3 = Color3.fromRGB(50, 180, 80)
		end)
	else
		local isActive = state.index == order and state.playing
		if isActive then
			row.BackgroundColor3 = Color3.fromRGB(40, 50, 70)
		end
	end

	if not isSearch then
		row.Activated:Connect(function()
			playIndex(order)
		end)
	else
		row.Activated:Connect(function()
			addToQueue(track)
		end)
	end

	return row
end

local function renderContent()
	clearContent()

	if state.searching then
		label(contentArea, {
			Size = UDim2.new(1, 0, 0, 40),
			Font = Enum.Font.Gotham,
			Text = "Searching SoundCloud...",
			TextColor3 = SUB,
			TextSize = 12,
			LayoutOrder = 1,
		})
		return
	end

	if #state.searchResults > 0 then
		local hdr = label(contentArea, {
			Size = UDim2.new(1, 0, 0, 24),
			Font = Enum.Font.GothamBold,
			Text = "Search Results",
			TextColor3 = SUB,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 0,
		})
		for i, track in ipairs(state.searchResults) do
			makeTrackRow(track, i, true)
		end
		local sep = Instance.new("Frame")
		sep.Size = UDim2.new(1, 0, 0, 1)
		sep.BackgroundColor3 = BORDER
		sep.BorderSizePixel = 0
		sep.LayoutOrder = #state.searchResults + 1
		sep.Parent = contentArea
	end

	if #state.tracks > 0 then
		local qHdr = label(contentArea, {
			Size = UDim2.new(1, 0, 0, 24),
			Font = Enum.Font.GothamBold,
			Text = "Queue (" .. #state.tracks .. ")",
			TextColor3 = SUB,
			TextSize = 11,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 1000,
		})
		for i, track in ipairs(state.tracks) do
			local row = makeTrackRow(track, i, false)
			row.LayoutOrder = 1000 + i
		end
	elseif #state.searchResults == 0 then
		label(contentArea, {
			Size = UDim2.new(1, 0, 0, 60),
			Font = Enum.Font.Gotham,
			Text = "Search SoundCloud above to find songs",
			TextColor3 = SUB,
			TextSize = 12,
			LayoutOrder = 1,
		})
	end
end

local nowPlaying = Instance.new("Frame")
nowPlaying.Name = "NowPlaying"
nowPlaying.AnchorPoint = Vector2.new(0, 1)
nowPlaying.Position = UDim2.new(0, 0, 1, 0)
nowPlaying.Size = UDim2.new(1, 0, 0, 86)
nowPlaying.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
nowPlaying.BorderSizePixel = 0
nowPlaying.Parent = win

local npArt = Instance.new("ImageLabel")
npArt.Position = UDim2.fromOffset(12, 10)
npArt.Size = UDim2.fromOffset(44, 44)
npArt.BackgroundColor3 = CARD
npArt.BorderSizePixel = 0
npArt.ScaleType = Enum.ScaleType.Crop
npArt.Parent = nowPlaying
corner(npArt, 10)

local npIcon = label(npArt, {
	Size = UDim2.fromScale(1, 1),
	Font = Enum.Font.GothamBold,
	Text = "♪",
	TextColor3 = SUB,
	TextSize = 20,
})

local npTitle = label(nowPlaying, {
	Position = UDim2.fromOffset(66, 10),
	Size = UDim2.new(1, -180, 0, 18),
	Font = Enum.Font.GothamBold,
	Text = "Not playing",
	TextColor3 = WHITE,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
})

local npArtist = label(nowPlaying, {
	Position = UDim2.fromOffset(66, 30),
	Size = UDim2.new(1, -180, 0, 14),
	Font = Enum.Font.Gotham,
	Text = "",
	TextColor3 = SUB,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
})

local progressBg = Instance.new("Frame")
progressBg.Position = UDim2.fromOffset(66, 50)
progressBg.Size = UDim2.new(1, -78, 0, 4)
progressBg.BackgroundColor3 = CARD
progressBg.BorderSizePixel = 0
progressBg.Parent = nowPlaying
corner(progressBg, 2)

local progressFill = Instance.new("Frame")
progressFill.Size = UDim2.fromScale(0, 1)
progressFill.BackgroundColor3 = ACCENT
progressFill.BorderSizePixel = 0
progressFill.Parent = progressBg
corner(progressFill, 2)

local npTimeL = label(nowPlaying, {
	Position = UDim2.fromOffset(66, 56),
	Size = UDim2.fromOffset(40, 14),
	Font = Enum.Font.Gotham,
	Text = "0:00",
	TextColor3 = SUB,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Left,
})

local npTimeR = label(nowPlaying, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 56),
	Size = UDim2.fromOffset(40, 14),
	Font = Enum.Font.Gotham,
	Text = "0:00",
	TextColor3 = SUB,
	TextSize = 10,
	TextXAlignment = Enum.TextXAlignment.Right,
})

local function makeControlBtn(parent, text, posX, posY, size, onClick)
	local btn = Instance.new("TextButton")
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.Position = UDim2.new(1, posX, 0, posY)
	btn.Size = UDim2.fromOffset(size, size)
	btn.BackgroundColor3 = CARD
	btn.Font = Enum.Font.GothamBold
	btn.Text = text
	btn.TextColor3 = WHITE
	btn.TextSize = size * 0.5
	btn.AutoButtonColor = true
	btn.Parent = parent
	corner(btn, size / 2)
	btn.Activated:Connect(onClick)
	return btn
end

local prevBtn = makeControlBtn(nowPlaying, "⏮", -80, 32, 32, playPrev)
local playBtn = makeControlBtn(nowPlaying, "▶", -44, 32, 38, togglePlay)
local nextBtn = makeControlBtn(nowPlaying, "⏭", -8, 32, 32, playNext)

local volRow = Instance.new("Frame")
volRow.AnchorPoint = Vector2.new(0, 1)
volRow.Position = UDim2.new(0, 66, 1, -6)
volRow.Size = UDim2.new(1, -78, 0, 14)
volRow.BackgroundTransparency = 1
volRow.Parent = nowPlaying

local volLabel = label(volRow, {
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.fromOffset(14, 14),
	Font = Enum.Font.Gotham,
	Text = "🔊",
	TextColor3 = SUB,
	TextSize = 10,
})

local volBg = Instance.new("Frame")
volBg.Position = UDim2.fromOffset(18, 5)
volBg.Size = UDim2.new(0, 80, 0, 4)
volBg.BackgroundColor3 = CARD
volBg.BorderSizePixel = 0
volBg.Parent = volRow
corner(volBg, 2)

local volFill = Instance.new("Frame")
volFill.Size = UDim2.fromScale(state.volume, 1)
volFill.BackgroundColor3 = ACCENT
volFill.BorderSizePixel = 0
volFill.Parent = volBg
corner(volFill, 2)

local volBtn = Instance.new("TextButton")
volBtn.Position = UDim2.fromOffset(18, 0)
volBtn.Size = UDim2.new(0, 80, 0, 14)
volBtn.BackgroundTransparency = 1
volBtn.Text = ""
volBtn.Parent = volRow

volBtn.Activated:Connect(function()
	local mx = UIS:GetMouseLocation().X
	local abs = volBg.AbsolutePosition.X
	local w = volBg.AbsoluteSize.X
	if w > 0 then
		state.volume = math.clamp((mx - abs) / w, 0, 1)
		sound.Volume = state.volume
		volFill.Size = UDim2.fromScale(state.volume, 1)
	end
end)

local shuffleBtn = Instance.new("TextButton")
shuffleBtn.AnchorPoint = Vector2.new(1, 0)
shuffleBtn.Position = UDim2.new(1, -8, 0, 56)
shuffleBtn.Size = UDim2.fromOffset(20, 20)
shuffleBtn.BackgroundTransparency = 1
shuffleBtn.Font = Enum.Font.Gotham
shuffleBtn.Text = "🔀"
shuffleBtn.TextColor3 = state.shuffle and ACCENT or SUB
shuffleBtn.TextSize = 12
shuffleBtn.Parent = nowPlaying
shuffleBtn.Activated:Connect(function()
	state.shuffle = not state.shuffle
	shuffleBtn.TextColor3 = state.shuffle and ACCENT or SUB
end)

local miniTitle = label(miniBar, {
	Position = UDim2.fromOffset(14, 8),
	Size = UDim2.new(1, -130, 0, 18),
	Font = Enum.Font.GothamBold,
	Text = "Not playing",
	TextColor3 = WHITE,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
})

local miniArtist = label(miniBar, {
	Position = UDim2.fromOffset(14, 28),
	Size = UDim2.new(1, -130, 0, 14),
	Font = Enum.Font.Gotham,
	Text = "",
	TextColor3 = SUB,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
})

local miniProgress = Instance.new("Frame")
miniProgress.AnchorPoint = Vector2.new(0, 1)
miniProgress.Position = UDim2.new(0, 0, 1, 0)
miniProgress.Size = UDim2.new(1, 0, 0, 3)
miniProgress.BackgroundColor3 = CARD
miniProgress.BorderSizePixel = 0
miniProgress.ClipsDescendants = true
miniProgress.Parent = miniBar
corner(miniProgress, 1)

local miniProgressFill = Instance.new("Frame")
miniProgressFill.Size = UDim2.fromScale(0, 1)
miniProgressFill.BackgroundColor3 = ACCENT
miniProgressFill.BorderSizePixel = 0
miniProgressFill.Parent = miniProgress

local miniPrev = makeControlBtn(miniBar, "⏮", -72, 30, 28, playPrev)
local miniPlay = makeControlBtn(miniBar, "▶", -40, 30, 34, togglePlay)
local miniNext = makeControlBtn(miniBar, "⏭", -8, 30, 28, playNext)

local miniExpand = Instance.new("TextButton")
miniExpand.Size = UDim2.new(1, -120, 1, 0)
miniExpand.Position = UDim2.fromOffset(0, 0)
miniExpand.BackgroundTransparency = 1
miniExpand.Text = ""
miniExpand.Parent = miniBar
miniExpand.Activated:Connect(function()
	win.Visible = true
	miniBar.Visible = false
	minimized = false
end)

local lastRender = 0
local function updateUI()
	local track = currentTrack()
	local playIcon = state.playing and "⏸" or "▶"
	playBtn.Text = playIcon
	miniPlay.Text = playIcon

	if track then
		local displayTitle = track.title
		if state.downloading then
			displayTitle = displayTitle .. " (" .. state.downloadProgress .. ")"
		end
		npTitle.Text = displayTitle
		npArtist.Text = track.artist or ""
		miniTitle.Text = track.title
		miniArtist.Text = track.artist or ""
		npIcon.Visible = not state.currentArt
		if state.currentArt then
			npArt.Image = state.currentArt
		else
			npArt.Image = ""
		end
	else
		npTitle.Text = "Not playing"
		npArtist.Text = ""
		npArt.Image = ""
		npIcon.Visible = true
		miniTitle.Text = "Not playing"
		miniArtist.Text = ""
	end

	local dur = sound.TimeLength
	local pos = sound.TimePosition
	if dur > 0 then
		progressFill.Size = UDim2.fromScale(math.clamp(pos / dur, 0, 1), 1)
		miniProgressFill.Size = UDim2.fromScale(math.clamp(pos / dur, 0, 1), 1)
		npTimeL.Text = fmt(pos)
		npTimeR.Text = fmt(dur)
	else
		progressFill.Size = UDim2.fromScale(0, 1)
		miniProgressFill.Size = UDim2.fromScale(0, 1)
		npTimeL.Text = "0:00"
		npTimeR.Text = "0:00"
	end
end

ctx.bind(RunService.Heartbeat, function()
	local now = tick()
	if now - lastRender > 0.25 then
		lastRender = now
		updateUI()
	end
	if renderDirty or state.dirty then
		renderDirty = false
		state.dirty = false
		renderContent()
	end
end)

local musicAPI = {
	open = function()
		win.Visible = true
		miniBar.Visible = false
		minimized = false
	end,
	close = function()
		win.Visible = false
		miniBar.Visible = false
		minimized = false
	end,
	toggle = function()
		if win.Visible then
			win.Visible = false
			if state.playing or currentTrack() then
				miniBar.Visible = true
				minimized = true
			end
		else
			win.Visible = true
			miniBar.Visible = false
			minimized = false
		end
	end,
	isOpen = function() return win.Visible end,
	addTrack = addToQueue,
	playNext = playNext,
	playPrev = playPrev,
	togglePlay = togglePlay,
	stop = stopPlaying,
	state = state,
	sound = sound,
}

ctx.music = musicAPI

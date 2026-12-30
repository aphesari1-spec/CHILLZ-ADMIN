local env = ...
local ctx = env

local Players = ctx.services.Players
local RunService = ctx.services.RunService
local HttpService = ctx.services.HttpService
local LP = ctx.LP
local SC = ctx.musicSC

local sound = Instance.new("Sound")
sound.Name = "ChillzMusicPlayer"
sound.Volume = 0.5
sound.Looped = false
sound.Parent = game:GetService("SoundService")

local function reparentSound()
	local char = LP and LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then sound.Parent = root end
end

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
	artCache = {},
	currentArt = nil,
	musicTab = "library",
}

local function currentTrack()
	return state.tracks[state.index]
end

local function fmt(s)
	s = math.floor(s or 0)
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function playCurrent()
	local track = currentTrack()
	if not track then return end
	state.playing = true
	state.downloading = true
	state.downloadProgress = "Resolving..."
	task.spawn(function()
		local asset, err = SC.download(track, function(i, total)
			state.downloadProgress = string.format("Downloading %d/%d", i, total)
		end)
		state.downloading = false
		if not asset then
			ctx.notify("Music", "Failed: " .. tostring(err), 3)
			state.playing = false
			return
		end
		track.asset = asset
		reparentSound()
		sound.SoundId = asset
		sound.Volume = state.volume
		sound:Play()
		task.spawn(function()
			local art = SC.saveArt(track)
			if art then
				state.artCache[track.id] = art
				state.currentArt = art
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

ctx.onCleanup(function()
	sound:Stop()
	sound:Destroy()
end)

ctx.music = {
	state = state,
	sound = sound,
	fmt = fmt,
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

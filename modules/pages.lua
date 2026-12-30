-- Pages module: declares every navbar page and its searchable options.
local ctx = ...
assert(type(ctx) == "table", "modules/pages.lua expected context table")

local UI = ctx.ui
local Players = ctx.services.Players
local LP = ctx.LP
local cfg = ctx.cfg

local TOGGLE_SETTERS = { fly = "setFly", noclip = "setNoclip", infjump = "setInfJump" }

-- The chat-command prefix (Settings -> Chat commands). Strip spaces, keep it short, default to "!".
local function applyPrefix(txt)
	txt = (tostring(txt or ""):gsub("%s+", ""))
	if txt == "" then txt = "!" end
	if #txt > 5 then txt = string.sub(txt, 1, 5) end
	cfg.prefix = txt
	ctx.config.autosave()
	ctx.notify("Prefix", "Commands now start with " .. txt, 2)
end

local function toggleOf(name, desc, key, extra)
	return {
		type = "toggle",
		name = name,
		desc = desc,
		keywords = extra,
		get = function()
			return ctx.S[key]
		end,
		set = function(v)
			local setterName = TOGGLE_SETTERS[key]
			if setterName and ctx.features[setterName] then
				ctx.features[setterName](v)
			else
				ctx.S[key] = v
			end
		end,
	}
end

local function sliderOf(name, desc, opts)
	opts.type = "slider"
	opts.name = name
	opts.desc = desc
	return opts
end

local function themeNames()
	local names = {}
	for name in pairs(ctx.config.THEMES) do
		names[#names + 1] = name
	end
	table.sort(names)
	return names
end

UI.registerPage({
	id = "home",
	group = 1,
	icon = "home",
	title = "Commands",
	subtitle = "Script features",
	items = function()
		return {
			{ type = "section", name = "Commands" },
			toggleOf("Fly", "Move with the stick or WASD; up and down buttons for height", "fly", "flight"),
			toggleOf("Noclip", "Walk through walls", "noclip", "collide clip"),
			toggleOf("Infinite jump", "Jump again in mid-air", "infjump", "jump"),
			{
				type = "button",
				name = "Reanimate",
				desc = "Open the reanimate window",
				keywords = "reanim puppet ragdoll fly stretch live",
				run = function() ctx.reanimPanel.open() end,
			},
			{
				type = "toggle",
				name = "Click teleport",
				desc = "PC: click to teleport. Mobile: equip the Click TP tool, then tap",
				keywords = "tap mouse tool click teleport",
				get = function() return ctx.S.clicktp end,
				set = function(v) ctx.features.setClickTp(v) end,
			},
			{
				type = "button",
				name = "Rejoin",
				desc = "Reconnect to this server",
				keywords = "server reconnect rejoin",
				run = function() ctx.features.rejoin() end,
			},
			{ type = "section", name = "Visuals" },
			{
				type = "button",
				name = "ESP / Chams",
				desc = "Open the ESP settings panel",
				keywords = "esp chams wallhack names health distance highlight glow xray tracers hitbox",
				run = function() ctx.espPanel.open() end,
			},
			{ type = "section", name = "Safety" },
			{
				type = "toggle",
				name = "Anti-Void",
				desc = "Teleports you back to solid ground if you fall into the void",
				keywords = "antivoid void fall save",
				get = function() return ctx.features.antivoidOn() end,
				set = function(v) ctx.features.setAntivoid(v) end,
			},
			{
				type = "toggle",
				name = "Anti-Slide",
				desc = "Stops you sliding when you let go at speed or while reanimated",
				keywords = "antislide slide momentum speed drift stop",
				get = function() return ctx.S.antislide end,
				set = function(v) ctx.features.setAntislide(v) end,
			},
			{
				type = "toggle",
				name = "Anti-Sit",
				desc = "Stops you being seated in chairs and seats",
				keywords = "antisit sit seat chair stand",
				get = function() return ctx.S.antisit end,
				set = function(v) ctx.features.setAntisit(v) end,
			},
			{
				type = "toggle",
				name = "Anti-Ragdoll",
				desc = "Keeps you upright; blocks ragdoll and trip states",
				keywords = "antiragdoll ragdoll trip fall limp stand",
				get = function() return ctx.S.antiragdoll end,
				set = function(v) ctx.features.setAntiragdoll(v) end,
			},
		}
	end,
})

UI.registerPage({
	id = "player",
	group = 2,
	icon = "person",
	title = "Player",
	subtitle = "Movement and physics",
	items = function()
		return {
			{ type = "section", name = "Movement" },
			sliderOf("Walk speed", "Default is 16", {
				min = 0, max = 200, step = 1,
				get = function() return ctx.F.ws end,
				set = function(v) ctx.F.ws = v cfg.ws = v ctx.config.autosave() end,
			}),
			sliderOf("Jump power", "Default is 50", {
				min = 0, max = 300, step = 1,
				get = function() return ctx.F.jp end,
				set = function(v) ctx.F.jp = v cfg.jp = v ctx.config.autosave() end,
			}),
			sliderOf("Fly speed", "Used while Fly is on", {
				min = 10, max = 300, step = 5,
				get = function() return ctx.F.flySpeed end,
				set = function(v) ctx.F.flySpeed = v cfg.flySpeed = v ctx.config.autosave() end,
			}),
			{
				type = "button",
				name = "Reset speed and jump",
				desc = "Back to walk speed 16 and jump power 50",
				keywords = "reset default walk jump speed",
				run = function()
					ctx.features.resetMovement()
					UI.refresh()
				end,
			},
		}
	end,
})


-- Players tab: "All players" lists everyone in this server. "Friends" lists your friends, with
-- the ones in this server at the top so you can TP or View them without searching for a name.
local playersTab = "All players"

-- Same TP / View row as the All players list
local hiddenPlayers = {}
local hushedPlayers = {}

local function playerRow(plr)
	return {
		type = "player_card",
		player = plr,
		name = plr.DisplayName,
		username = "@" .. plr.Name,
		userId = plr.UserId,
		keywords = "player teleport view spectate friend hide hush mute",
		quickActions = {
			{
				icon = "eye",
				tooltip = "Hide",
				active = function() return hiddenPlayers[plr.UserId] end,
				run = function()
					if hiddenPlayers[plr.UserId] then
						pcall(ctx.features.unhidePlayer, plr)
						hiddenPlayers[plr.UserId] = nil
					else
						pcall(ctx.features.hidePlayer, plr)
						hiddenPlayers[plr.UserId] = true
					end
				end,
			},
			{
				icon = "sound",
				tooltip = "Mute",
				active = function() return hushedPlayers[plr.UserId] end,
				run = function()
					if hushedPlayers[plr.UserId] then
						pcall(ctx.features.unhushPlayer, plr)
						hushedPlayers[plr.UserId] = nil
					else
						pcall(ctx.features.hushPlayer, plr)
						hushedPlayers[plr.UserId] = true
					end
				end,
			},
			{
				icon = "waypoint",
				tooltip = "TP",
				run = function() ctx.features.gotoPlayer(plr) end,
			},
			{
				icon = "star",
				tooltip = "Emotes",
				expandsMenu = true,
				categories = {
					{
						name = "Couple",
						items = {
							{ id = "kiss", label = "Kiss", icon = "\xF0\x9F\x92\x8B" },
							{ id = "hug", label = "Hug", icon = "\xF0\x9F\xAB\x82" },
							{ id = "back_hug", label = "Back Hug", icon = "\xF0\x9F\xA4\x97" },
							{ id = "quick_kiss", label = "Quick Kiss", icon = "\xF0\x9F\x92\x9E" },
							{ id = "quick_hug", label = "Quick Hug", icon = "\xF0\x9F\xAB\xB6" },
							{ id = "buddy_left", label = "Buddy Left", icon = "\xE2\x86\x90" },
							{ id = "buddy_right", label = "Buddy Right", icon = "\xE2\x86\x92" },
						},
					},
					{
						name = "Carry",
						items = {
							{ id = "piggyback", label = "Piggyback", icon = "\xF0\x9F\x90\xB7" },
							{ id = "piggyback2", label = "Piggyback 2", icon = "\xF0\x9F\x90\xBD" },
							{ id = "backpack", label = "Backpack", icon = "\xF0\x9F\x8E\x92" },
							{ id = "carry", label = "Carry", icon = "\xF0\x9F\x92\xAA" },
							{ id = "carry_high", label = "Carry High", icon = "\xE2\xAC\x86" },
							{ id = "shoulder_sit", label = "Shoulder Sit", icon = "\xF0\x9F\xAA\x91" },
						},
					},
					{
						name = "Troll",
						items = {
							{ id = "sit_on_head", label = "Sit On Head", icon = "\xF0\x9F\xA7\xA2" },
							{ id = "headstand", label = "Headstand", icon = "\xF0\x9F\xA4\xB8" },
							{ id = "orbit", label = "Orbit", icon = "\xF0\x9F\x94\x84" },
							{ id = "spin", label = "Spin", icon = "\xF0\x9F\x8C\x80" },
							{ id = "upside_down", label = "Upside Down", icon = "\xF0\x9F\x99\x83" },
							{ id = "cross", label = "Cross", icon = "\xE2\x9C\x9D" },
							{ id = "ghost", label = "Ghost", icon = "\xF0\x9F\x91\xBB" },
							{ id = "block_view", label = "Block View", icon = "\xF0\x9F\x9A\xAB" },
							{ id = "block_jump", label = "Block Jump", icon = "\xE2\x9B\x94" },
							{ id = "headbutt", label = "Headbutt", icon = "\xF0\x9F\xA4\x95" },
							{ id = "slap", label = "Slap", icon = "\xF0\x9F\x91\x8B" },
							{ id = "jumpscare", label = "Jumpscare", icon = "\xF0\x9F\x92\x80" },
						},
					},
					{
						name = "NSFW",
						items = {
							{ id = "licking", label = "Licking", icon = "\xF0\x9F\x91\x85" },
							{ id = "sucking", label = "Sucking", icon = "\xF0\x9F\x92\xA6" },
							{ id = "suck_it", label = "Suck It", icon = "\xF0\x9F\x8D\xAD" },
							{ id = "facefuck", label = "Facefuck", icon = "\xF0\x9F\x98\xB5" },
							{ id = "backshots", label = "Backshots", icon = "\xF0\x9F\x94\xA5" },
							{ id = "backshots2", label = "Backshots 2", icon = "\xF0\x9F\x92\xAB" },
							{ id = "doggy", label = "Doggy", icon = "\xF0\x9F\x90\xB6" },
							{ id = "lay", label = "Lay", icon = "\xF0\x9F\x9B\x8C" },
							{ id = "spread", label = "Spread", icon = "\xE2\x9A\xA1" },
							{ id = "thrust", label = "Thrust", icon = "\xF0\x9F\x92\xA5" },
						},
					},
				},
			},
			{
				icon = "camera",
				tooltip = "View",
				active = function() return ctx.features.isViewing(plr) end,
				run = function()
					if ctx.features.isViewing(plr) then
						ctx.features.viewPlayer(nil)
					else
						ctx.features.viewPlayer(plr)
					end
				end,
			},
		},
		actions = {
			{
				icon = "★",
				label = function()
					local ok, friends = pcall(ctx.features.isFriendsWith, plr)
					return (ok and friends) and "Unfriend" or "Friend"
				end,
				run = function()
					local ok, friends = pcall(ctx.features.isFriendsWith, plr)
					if ok and friends then
						pcall(ctx.features.unfriendPlayer, plr)
					else
						pcall(ctx.features.friendPlayer, plr)
					end
				end,
			},
		},
	}
end

-- Friends tab: only your friends who are in this server, as the same rows as All players.
-- Matched against the live player list, so someone who leaves drops off on the next refresh.
-- Friends tab: your friends who are in this server, as the same rows as All players.
-- Uses LocalPlayer:IsFriendsWith, so it needs no web request and follows the player list live.
local function friendsTabItems()
	local here = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LP then
			local ok, isFriend = pcall(function()
				return LP:IsFriendsWith(plr.UserId)
			end)
			if ok and isFriend then
				here[#here + 1] = plr
			end
		end
	end
	table.sort(here, function(x, y)
		return x.DisplayName:lower() < y.DisplayName:lower()
	end)

	local items = {}
	for _, plr in ipairs(here) do
		items[#items + 1] = playerRow(plr)
	end
	if #here == 0 then
		items[#items + 1] = { type = "label", text = "No friends in this server." }
	end
	return items
end

local function playerItemsBase()
	local items = { { type = "section", name = "In server" } }
	local others = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LP then
			others[#others + 1] = plr
		end
	end
	-- Optional extra entries (e.g. test bots from the test place): { Name, DisplayName, Character }
	for _, extra in ipairs(ctx.extraPlayers or {}) do
		others[#others + 1] = extra
	end
	table.sort(others, function(a, b)
		return a.DisplayName:lower() < b.DisplayName:lower()
	end)
	for _, plr in ipairs(others) do
		items[#items + 1] = playerRow(plr)
	end
	if #others == 0 then
		items[#items + 1] = { type = "label", text = "No other players here." }
	end
	return items
end

local function playersPageItems()
	local items = {
		{
			type = "segmented",
			options = { "All players", "Friends" },
			get = function()
				return playersTab
			end,
			set = function(v)
				playersTab = v
				UI.refresh()
			end,
		},
	}
	local body = playersTab == "Friends" and friendsTabItems() or playerItemsBase()
	for _, it in ipairs(body) do
		items[#items + 1] = it
	end
	return items
end

UI.registerPage({
	id = "players",
	group = 2,
	icon = "players",
	title = "Players",
	subtitle = "Teleport and spectate",
	items = playersPageItems,
})

UI.registerPage({
	id = "world",
	group = 3,
	icon = "globe",
	title = "World",
	subtitle = "Camera and gravity",
	items = function()
		return {
			sliderOf("Field of view", "Default is 70", {
				min = 30, max = 120, step = 1,
				format = function(v) return v .. "°" end,
				get = function() return ctx.F.fov end,
				set = function(v) ctx.features.setFov(v) end,
			}),
			sliderOf("Gravity", "Default is 196.2", {
				min = 0, max = 400, step = 2,
				get = function() return math.floor(ctx.F.grav + 0.5) end,
				set = function(v) ctx.features.setGravity(v) end,
			}),
			{ type = "button", name = "Reset gravity", desc = "Back to 196.2", keywords = "world", run = function() ctx.features.setGravity(196.2) end },
			{ type = "section", name = "Baseplate" },
			{
				type = "toggle",
				name = "Infinite baseplate",
				desc = "Endless floor that follows you",
				keywords = "baseplate floor platform",
				get = function() return ctx.infbaseplate.get() end,
				set = function(v) ctx.infbaseplate.set(v) end,
			},
			{
				type = "choice",
				name = "Style",
				desc = "Normal, glass or invisible",
				keywords = "baseplate material glass invisible texture",
				options = ctx.infbaseplate.styleNames(),
				get = function() return ctx.infbaseplate.getStyle() end,
				set = function(v) ctx.infbaseplate.setStyle(v) end,
			},
		}
	end,
})

-- Server browser: sortable list of public servers (data comes from features.fetchServers)
local serverState = { sort = "Ping", servers = nil, loading = false }

local function loadServers(force)
	if serverState.loading or (serverState.servers and not force) then
		return
	end
	serverState.loading = true
	serverState.servers = nil
	task.spawn(function()
		local list = ctx.features.fetchServers(100)
		serverState.servers = list
		serverState.loading = false
		if UI.currentPage() == "server" and not UI.isSearching() then
			UI.refresh()
		end
	end)
end

local function pingColor(ping)
	if not ping then
		return nil
	end
	if ping <= 60 then
		return Color3.fromRGB(74, 222, 128)
	elseif ping <= 120 then
		return Color3.fromRGB(250, 204, 21)
	end
	return Color3.fromRGB(248, 113, 113)
end

local function serverItems()
	loadServers(false)
	local items = {
		{
			type = "segmented",
			options = { "Ping", "Most", "Fewest" },
			get = function() return serverState.sort end,
			set = function(v)
				serverState.sort = v
				task.delay(0.2, UI.refresh)
			end,
		},
	}
	-- Refresh sits right under the sort tabs, so it never needs a scroll
	local servers = serverState.servers
	local count, totalPlayers = 0, 0
	for _, srv in ipairs(servers or {}) do
		count += 1
		totalPlayers += srv.playing or 0
	end
	items[#items + 1] = {
		type = "footer",
		text = servers and string.format("%d servers · %d players · tap to refresh", count, totalPlayers) or "Loading servers… tap to refresh",
		run = function()
			loadServers(true)
			UI.refresh()
		end,
	}
	if not servers then
		items[#items + 1] = { type = "label", text = "Loading servers…" }
		return items
	end

	local sorted = table.clone(servers)
	local mode = serverState.sort
	table.sort(sorted, function(a, b)
		if mode == "Most" then
			return (a.playing or 0) > (b.playing or 0)
		elseif mode == "Fewest" then
			return (a.playing or 0) < (b.playing or 0)
		end
		return (a.ping or math.huge) < (b.ping or math.huge)
	end)

	for i, s in ipairs(sorted) do
		if i > 40 then
			break
		end
		local here = s.id == game.JobId
		local ping = s.ping and math.floor(s.ping + 0.5)
		items[#items + 1] = {
			type = "server",
			name = string.format("%d / %d players", s.playing or 0, s.maxPlayers or 0),
			meta = (ping and (ping .. "ms") or "—") .. "  ·  " .. string.sub(tostring(s.id), 1, 8),
			dotColor = pingColor(ping),
			here = here,
			run = function()
				if here then
					ctx.notify("Server", "You are already in this server.", 2)
				else
					ctx.features.joinServer(s.id)
				end
			end,
		}
	end
	if #sorted == 0 then
		items[#items + 1] = { type = "label", text = "No servers found." }
	end
	return items
end

UI.registerPage({
	id = "server",
	group = 3,
	icon = "server",
	title = "Server Browser",
	subtitle = "Public servers",
	items = serverItems,
})

local musicTab = "library"
local musicSearchText = ""

UI.registerPage({
	id = "music",
	group = 4,
	icon = "music",
	title = "Music",
	subtitle = function()
		local M = ctx.music
		if not M then return "Loading..." end
		local st = M.state
		local t = M.currentTrack()
		if t and st.playing then
			return (st.downloading and st.downloadProgress or t.title)
		end
		return #st.tracks .. " songs in queue"
	end,
	items = function()
		local M = ctx.music
		if not M then return {{ type = "label", text = "Music module not loaded." }} end
		local SC = ctx.musicSC
		local st = M.state
		local items = {}
		local snd = M.sound

		local t = M.currentTrack()
		local title = t and t.title or "No song playing"
		local artist = t and t.artist or ""
		local dur = snd.TimeLength
		local pos = snd.TimePosition
		local progress = dur > 0 and math.clamp(pos / dur, 0, 1) or 0
		local timeStr = M.fmt(pos) .. " / " .. M.fmt(dur)
		if st.downloading then title = title .. " (" .. st.downloadProgress .. ")" end

		items[#items + 1] = { type = "section", name = "Now Playing" }
		items[#items + 1] = { type = "label", text = title }
		if artist ~= "" then items[#items + 1] = { type = "label", text = artist } end
		items[#items + 1] = {
			type = "slider",
			name = timeStr,
			min = 0, max = 100, step = 1,
			get = function() return math.floor(progress * 100) end,
			set = function(v)
				if dur > 0 then snd.TimePosition = (v / 100) * dur end
			end,
		}
		items[#items + 1] = {
			type = "actions",
			name = "",
			actions = {
				{
					label = "⏮",
					run = function() M.playPrev() task.delay(0.3, function() if UI.currentPage() == "music" then UI.refresh() end end) end,
				},
				{
					label = st.playing and "⏸" or "▶",
					active = function() return st.playing end,
					run = function() M.togglePlay() task.delay(0.3, function() if UI.currentPage() == "music" then UI.refresh() end end) end,
				},
				{
					label = "⏭",
					run = function() M.playNext() task.delay(0.3, function() if UI.currentPage() == "music" then UI.refresh() end end) end,
				},
				{
					label = "⏹",
					run = function() M.stopPlaying() task.delay(0.3, function() if UI.currentPage() == "music" then UI.refresh() end end) end,
				},
			},
		}

		items[#items + 1] = {
			type = "slider",
			name = "Volume",
			min = 0, max = 100, step = 5,
			get = function() return math.floor(st.volume * 100) end,
			set = function(v) st.volume = v / 100; snd.Volume = st.volume end,
		}

		items[#items + 1] = {
			type = "segmented",
			name = "",
			options = { "library", "up next", "search" },
			get = function() return musicTab end,
			set = function(v) musicTab = v; UI.refresh() end,
		}

		local function toggleShuffle()
			st.shuffle = not st.shuffle
			UI.refresh()
		end
		local function cycleLoop()
			if st.loopMode == "none" then st.loopMode = "all"
			elseif st.loopMode == "all" then st.loopMode = "one"
			else st.loopMode = "none" end
			UI.refresh()
		end

		if musicTab == "library" then
			items[#items + 1] = { type = "section", name = "Library (" .. #st.tracks .. ")" }
			items[#items + 1] = {
				type = "toggle",
				name = "Shuffle",
				get = function() return st.shuffle end,
				set = function() toggleShuffle() end,
			}
			items[#items + 1] = {
				type = "button",
				name = "Loop: " .. (st.loopMode == "none" and "Off" or st.loopMode == "all" and "All" or "One"),
				callback = cycleLoop,
			}
			if #st.tracks == 0 then
				items[#items + 1] = { type = "label", text = "No songs yet. Use the Search tab to find songs on SoundCloud." }
			end
			for i, tr in ipairs(st.tracks) do
				local isPlaying = i == st.index and st.playing
				items[#items + 1] = {
					type = "button",
					name = (isPlaying and "▶ " or "") .. tr.title .. (tr.artist ~= "" and (" - " .. tr.artist) or ""),
					callback = function()
						M.playIndex(i)
						task.delay(0.5, function() if UI.currentPage() == "music" then UI.refresh() end end)
					end,
				}
			end

		elseif musicTab == "up next" then
			items[#items + 1] = { type = "section", name = "Up Next" }
			if st.index >= #st.tracks then
				items[#items + 1] = { type = "label", text = "Nothing up next." }
			else
				local startIdx = st.index + 1
				local endIdx = math.min(#st.tracks, st.index + 20)
				for i = startIdx, endIdx do
					local tr = st.tracks[i]
					items[#items + 1] = {
						type = "button",
						name = tr.title .. (tr.artist ~= "" and (" - " .. tr.artist) or ""),
						callback = function()
							M.playIndex(i)
							task.delay(0.5, function() if UI.currentPage() == "music" then UI.refresh() end end)
						end,
					}
				end
				if endIdx < #st.tracks then
					items[#items + 1] = { type = "label", text = "... and " .. (#st.tracks - endIdx) .. " more" }
				end
			end

		elseif musicTab == "search" then
			items[#items + 1] = { type = "section", name = "Search SoundCloud" }
			items[#items + 1] = {
				type = "input",
				name = "Search",
				placeholder = "Song or artist name...",
				buttonText = "Go",
				get = function() return musicSearchText end,
				set = function(v)
					musicSearchText = v
					if v and v ~= "" then
						M.doSearch(v)
						task.delay(2, function() if UI.currentPage() == "music" then UI.refresh() end end)
						task.delay(5, function() if UI.currentPage() == "music" then UI.refresh() end end)
					end
				end,
			}
			if st.searching then
				items[#items + 1] = { type = "label", text = "Searching..." }
			elseif #st.searchResults > 0 then
				items[#items + 1] = { type = "section", name = "Results (" .. #st.searchResults .. ")" }
				for _, tr in ipairs(st.searchResults) do
					local dur = tr.duration > 0 and (" [" .. M.fmt(tr.duration) .. "]") or ""
					items[#items + 1] = {
						type = "button",
						name = tr.title .. (tr.artist ~= "" and (" - " .. tr.artist) or "") .. dur,
						callback = function()
							M.addToQueue(tr)
							UI.refresh()
						end,
					}
				end
			elseif musicSearchText ~= "" then
				items[#items + 1] = { type = "label", text = "No results found." }
			else
				items[#items + 1] = { type = "label", text = "Type a song or artist name and tap Go." }
			end
		end

		return items
	end,
})

UI.registerPage({
	id = "voice",
	group = 4,
	icon = "mic",
	title = "Voice",
	subtitle = "VC bypass and mic controls",
	items = function()
		local st = ctx.vcb.state
		return {
			{ type = "section", name = "Version" },
			{
				type = "segmented",
				options = { "Bypass V1", "Bypass V2" },
				get = function()
					return st.version == 2 and "Bypass V2" or "Bypass V1"
				end,
				set = function(choice)
					ctx.vcb.setVersion(choice == "Bypass V2" and 2 or 1)
				end,
			},
			{
				type = "label",
				text = st.version == 2
					and "V2: CustomVoiceController + mute sync"
					or "V1: Not supported on Xeno or Solara",
			},
			{ type = "section", name = "Controls" },
			{
				type = "button",
				name = st.status == "Idle" and "Execute Bypass" or st.status,
				desc = "Unmute your mic, talk for 5s, then execute",
				keywords = "microphone vcb bypass",
				run = function()
					ctx.vcb.execute()
				end,
			},
			{
				type = "toggle",
				name = "Mute mic",
				desc = "Toggle voice publish pause",
				keywords = "microphone vcb mute",
				get = function() return st.muted end,
				set = function(v)
					if st.muted ~= v then
						ctx.vcb.toggleMute()
					end
				end,
			},
		}
	end,
})

-- Reanimate: clones your character, leaving your real body as a posable puppet you drive
-- around normally while it ragdolls/flies/stretches, mimics a friend, or plays a recording.
local function otherPlayers()
	local list = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LP then
			list[#list + 1] = plr
		end
	end
	table.sort(list, function(a, b) return a.DisplayName:lower() < b.DisplayName:lower() end)
	return list
end

local function playerChoiceNames(includeNone)
	local names = {}
	if includeNone then names[#names + 1] = "None" end
	for _, plr in ipairs(otherPlayers()) do
		names[#names + 1] = plr.DisplayName
	end
	return names
end

local function findOtherPlayer(displayName)
	for _, plr in ipairs(otherPlayers()) do
		if plr.DisplayName == displayName then return plr end
	end
	return nil
end

-- Loads a previously-saved recording's keyframe table from disk (K.save only returns metadata).
local function loadRecordingData(rec)
	if not (type(readfile) == "function" and type(isfile) == "function" and isfile(rec.path)) then
		return nil
	end
	local ok, src = pcall(readfile, rec.path)
	if not ok or type(src) ~= "string" then return nil end
	local fn, err = loadstring(src)
	if not fn then return nil end
	local ok2, data = pcall(fn)
	if not ok2 or type(data) ~= "table" then return nil end
	return data
end

local reanimPageState = {
	animUrl = "",
	animPaused = false,
	animSpeed = 1,
	flySpeed = 40,
	legLength = 2.5,
	spiderHeight = 0.4,
	spiderSpan = 1,
	pairLead = 0.35,
	recording = { session = nil, targetName = "Me", clipName = "" },
}

ctx.reanimDef = {
	id = "reanim",
	group = 4,
	icon = "figure",
	title = "Reanimate",
	subtitle = "Puppet, fly, stretch, mimic and record",
	items = function()
		local R = ctx.reanim
		local K = ctx.reanimKeyframes
		local S = reanimPageState

		local function redraw()
			task.defer(function()
				if UI.currentPage() == "reanim" and not UI.isSearching() then UI.refresh() end
			end)
		end

		local function flyGroup(groupName, label, desc, parts)
			return {
				type = "toggle",
				name = label,
				desc = desc,
				keywords = "reanim fly " .. groupName,
				get = function()
					local active = _G._chillzReanimFlyParts
					return active ~= nil and active[groupName] == true
				end,
				set = function(v)
					local active = _G._chillzReanimFlyParts or {}
					active[groupName] = v or nil
					_G._chillzReanimFlyParts = active
					local any = next(active) ~= nil
					R.trick_fly(any, active, S.flySpeed)
					redraw()
				end,
			}
		end

		local function attachRow(limb, label) return {
			type = "choice",
			name = label .. " attach",
			desc = "Tether this limb to a nearby player's torso",
			keywords = "reanim attach tether " .. limb,
			options = playerChoiceNames(true),
			get = function()
				local plr = R.trick_attached(limb)
				return plr and plr.DisplayName or "None"
			end,
			set = function(choice)
				local plr = choice ~= "None" and findOtherPlayer(choice) or nil
				local ok, err = R.trick_attach(limb, plr)
				if not ok and err then ctx.notify("Reanimate", tostring(err), 3) end
				redraw()
			end,
		} end

		local recState = S.recording

		local items = {
			{ type = "section", name = "Reanimate" },
			{
				type = "toggle",
				name = "Reanimate",
				desc = "Puppet your real body while you drive a clone",
				keywords = "reanim ragdoll puppet",
				get = function() return R.is_reanimated() end,
				set = function(v)
					local err = R.reanimate(v)
					if type(err) == "string" then
						ctx.notify("Reanimate", err, 3)
					end
					redraw()
				end,
			},
			{
				type = "toggle",
				name = "Noclip",
				desc = "Walk your puppet through walls while reanimated",
				keywords = "reanim noclip collide",
				get = function() return R.get_noclip() end,
				set = function(v) R.set_noclip(v) end,
			},
			{
				type = "choice",
				name = "Blend style",
				desc = "Smooths transitions into animations and mimicked poses",
				keywords = "reanim blend smooth",
				options = { "None", "smooth", "snappy", "floaty" },
				get = function() return R.get_blend() or "None" end,
				set = function(v) R.set_blend(v ~= "None" and v or nil) end,
			},
			{ type = "button", name = "Clear all tricks", desc = "Turn off every trick below", keywords = "reanim reset", run = function() R.trick_clear() redraw() end },

			{ type = "section", name = "Animation" },
			{
				type = "input",
				name = "Play animation from URL",
				desc = R.is_animation_playing() and "Playing — tap Play again to stop" or "Pastebin/raw link to a keyframe script",
				keywords = "reanim animation url play",
				placeholder = "https://...",
				buttonText = R.is_animation_playing() and "Stop" or "Play",
				get = function() return S.animUrl end,
				set = function(v) S.animUrl = v end,
				buttonRun = function(url)
					S.animUrl = url
					if R.is_animation_playing() then
						R.stop_animation()
					elseif url ~= "" then
						local err = R.play_animation(url, S.animSpeed)
						if err then ctx.notify("Reanimate", tostring(err), 3) end
					end
					redraw()
				end,
			},
			{
				type = "toggle",
				name = "Pause animation",
				desc = "Hold the current frame",
				keywords = "reanim animation pause",
				get = function() return S.animPaused end,
				set = function(v)
					S.animPaused = v
					R.set_animation_paused(v)
				end,
			},
			sliderOf("Animation speed", "Playback rate", {
				min = 0.1, max = 3, step = 0.1, keywords = "reanim animation speed",
				format = function(v) return ("%.1fx"):format(v) end,
				get = function() return S.animSpeed end,
				set = function(v)
					S.animSpeed = v
					R.set_animation_speed(v)
				end,
			}),

			{ type = "section", name = "Fly" },
			flyGroup("head", "Fly (head)", "Lead with your head, free-floating", {}),
			flyGroup("torso", "Fly (torso)", "Carry your whole upper body", {}),
			sliderOf("Fly speed", "Studs per second", {
				min = 5, max = 150, step = 5, keywords = "reanim fly speed",
				get = function() return S.flySpeed end,
				set = function(v)
					S.flySpeed = v
					R.trick_fly_speed(v)
				end,
			}),

			{ type = "section", name = "Arm poles" },
			{
				type = "toggle",
				name = "Arm poles",
				desc = "Stretch both arms into long poles",
				keywords = "reanim pole arm stretch",
				get = function() return R.are_arms_poles() end,
				set = function(v) R.set_arm_poles(v, 40) end,
			},

			{ type = "section", name = "Body tricks" },
			{
				type = "toggle",
				name = "Head follows camera",
				desc = "Head turns to face where you look",
				keywords = "reanim head look",
				get = function() return _G._chillzReanimHeadOn == true end,
				set = function(v)
					_G._chillzReanimHeadOn = v
					R.trick_head(v, "camera", false)
				end,
			},
			{
				type = "toggle",
				name = "Torso follows camera",
				desc = "Lean and turn your torso with the camera",
				keywords = "reanim torso lean",
				get = function() return _G._chillzReanimTorsoOn == true end,
				set = function(v)
					_G._chillzReanimTorsoOn = v
					R.trick_torso(v, 1, false)
				end,
			},
			{
				type = "toggle",
				name = "Stretch legs",
				desc = "Grow your legs taller",
				keywords = "reanim legs stretch stilts",
				get = function() return _G._chillzReanimLegsOn == true end,
				set = function(v)
					_G._chillzReanimLegsOn = v
					local ok, err = R.trick_legs(v, false, S.legLength)
					if not ok and err then ctx.notify("Reanimate", tostring(err), 3) end
					redraw()
				end,
			},
			sliderOf("Leg length", "Stretch multiplier", {
				min = 1.2, max = 8, step = 0.1, keywords = "reanim legs",
				format = function(v) return ("%.1fx"):format(v) end,
				get = function() return S.legLength end,
				set = function(v)
					S.legLength = v
					R.trick_legs(_G._chillzReanimLegsOn == true, false, v)
				end,
			}),
			{
				type = "toggle",
				name = "Spider legs",
				desc = "Walk on four stretched, ground-seeking legs",
				keywords = "reanim spider legs",
				get = function() return _G._chillzReanimSpiderOn == true end,
				set = function(v)
					_G._chillzReanimSpiderOn = v
					local ok, err = R.trick_spider(v, S.spiderHeight, S.spiderSpan)
					if not ok and err then ctx.notify("Reanimate", tostring(err), 3) end
					redraw()
				end,
			},
			sliderOf("Spider span", "How far the legs plant", {
				min = 1, max = 25, step = 0.5, keywords = "reanim spider",
				get = function() return S.spiderSpan end,
				set = function(v)
					S.spiderSpan = v
					R.trick_spider(_G._chillzReanimSpiderOn == true, S.spiderHeight, v)
				end,
			}),

			{ type = "section", name = "Attach a limb to a player" },
			attachRow("leftArm", "Left arm"),
			attachRow("rightArm", "Right arm"),
			attachRow("leftLeg", "Left leg"),
			attachRow("rightLeg", "Right leg"),

			{ type = "section", name = "Mimic" },
			{
				type = "choice",
				name = "Mimic a player",
				desc = "Copies their live pose onto your puppet",
				keywords = "reanim mimic copy",
				options = playerChoiceNames(true),
				get = function()
					local plr = R.mimic_active() and R.mimic_target()
					return plr and plr.DisplayName or "None"
				end,
				set = function(choice)
					if choice == "None" then
						R.mimic_stop()
					else
						local plr = findOtherPlayer(choice)
						local ok, err = R.mimic_start(plr)
						if not ok and err then ctx.notify("Reanimate", tostring(err), 3) end
					end
					redraw()
				end,
			},

			{ type = "section", name = "Pair with a friend" },
			{ type = "label", text = "Both of you run Reanimate. One hosts, the other taps Follow." },
			{
				type = "toggle",
				name = "Host for a friend",
				desc = "Let a nearby friend's Reanimate lead your puppet",
				keywords = "reanim pair host",
				get = function() return R.pair_hosting() end,
				set = function(v) R.pair_host(v, S.pairLead) end,
			},
			sliderOf("Pair lead time", "How far ahead the host leads", {
				min = 0.05, max = 2, step = 0.05, keywords = "reanim pair",
				format = function(v) return ("%.2fs"):format(v) end,
				get = function() return S.pairLead end,
				set = function(v)
					S.pairLead = v
					if R.pair_hosting() then R.pair_host(true, v) end
				end,
			}),
			{ type = "button", name = "Follow", desc = "Latch onto a friend who is hosting", keywords = "reanim pair follow", run = function() R.pair_follow() end },

			{ type = "section", name = "Recordings" },
			{
				type = "choice",
				search = true,
				name = "Record",
				desc = recState.session and "Recording… tap Stop when done" or "Pick who to record, then Start",
				keywords = "reanim record keyframe clip",
				options = playerChoiceNames(false),
				get = function() return recState.targetName end,
				set = function(choice) recState.targetName = choice end,
			},
			{
				type = "button",
				name = recState.session and "Stop recording" or "Start recording",
				desc = recState.session and "Captures up to 60 seconds" or ("Target: " .. recState.targetName),
				keywords = "reanim record",
				run = function()
					if recState.session then
						recState.session.stop()
						local built, err = recState.session.build()
						recState.session = nil
						if built then
							recState.pending = built
							recState.clipName = recState.targetName .. " clip"
						else
							ctx.notify("Reanimate", tostring(err or "Recording failed."), 3)
						end
					else
						local plr = recState.targetName == "Me" and LP or findOtherPlayer(recState.targetName)
						local session, err = K.start(plr)
						if session then
							recState.session = session
							recState.pending = nil
						else
							ctx.notify("Reanimate", tostring(err or "Could not start recording."), 3)
						end
					end
					redraw()
				end,
			},
		}

		if recState.pending then
			local kfs = recState.pending
			items[#items + 1] = {
				type = "input",
				name = "Save recording as",
				desc = ("%.1fs captured"):format(kfs[#kfs].Time),
				keywords = "reanim record save",
				placeholder = "Clip name",
				buttonText = "Save",
				get = function() return recState.clipName end,
				set = function(v) recState.clipName = v end,
				buttonRun = function(name)
					local rec, err = K.save(name, kfs, { player = recState.targetName, rig = "R15" })
					if rec then
						recState.pending = nil
						ctx.notify("Reanimate", "Saved \"" .. rec.name .. "\".", 2)
					else
						ctx.notify("Reanimate", tostring(err or "Could not save."), 3)
					end
					redraw()
				end,
			}
			items[#items + 1] = { type = "button", name = "Discard", desc = "Throw away this recording", keywords = "reanim record", run = function() recState.pending = nil redraw() end }
		end

		local saved = K.list()
		if #saved > 0 then
			items[#items + 1] = { type = "section", name = "Saved clips" }
			for _, rec in ipairs(saved) do
				items[#items + 1] = {
					type = "actions",
					name = rec.name,
					desc = (rec.duration and ("%.1fs"):format(rec.duration) or "") .. " · " .. tostring(rec.player or ""),
					keywords = "reanim record clip",
					actions = {
						{
							text = function() return (R.is_animation_playing() and select(2, R.is_animation_playing()) == ("local:" .. rec.name)) and "Stop" or "Play" end,
							active = function() return select(2, R.is_animation_playing()) == ("local:" .. rec.name) end,
							run = function()
								if select(2, R.is_animation_playing()) == ("local:" .. rec.name) then
									R.stop_animation()
								else
									local data = loadRecordingData(rec)
									if data then
										local err = R.play_keyframes(data, rec.name, S.animSpeed)
										if err then ctx.notify("Reanimate", tostring(err), 3) end
									else
										ctx.notify("Reanimate", "Could not load that clip.", 3)
									end
								end
								redraw()
							end,
						},
						{
							text = "Del",
							run = function()
								K.remove(rec)
								redraw()
							end,
						},
					},
				}
			end
		end

		return items
	end,
}

local settingsOpen = nil

UI.registerPage({
	id = "settings",
	group = 5,
	icon = "sliders",
	title = "Settings",
	subtitle = "Theme and config",
	items = function()
		local list = {}

		local function openCard(name)
			return function()
				settingsOpen = name
				UI.refresh()
			end
		end

		local function goBack()
			settingsOpen = nil
			UI.refresh()
		end

		if settingsOpen == nil then
			list[#list + 1] = {
				type = "settings_grid",
				cards = {
					{
						icon = "\xF0\x9F\x8E\xA8",
						name = "Themes",
						subtitle = function() return cfg.theme or "Default" end,
						run = openCard("themes"),
					},
					{
						icon = "\xF0\x9F\x96\xA5",
						name = "Interface",
						subtitle = function()
							return "Scale " .. math.floor((cfg.uiScale or 1) * 100 + 0.5) .. "%"
						end,
						run = openCard("interface"),
					},
					{
						icon = "\xF0\x9F\x94\x94",
						name = "Notifications",
						subtitle = function()
							return cfg.notifications ~= false and "On" or "Off"
						end,
						run = openCard("notifications"),
					},
					{
						icon = "\xF0\x9F\x8E\xAF",
						name = "Click Teleport",
						subtitle = function()
							return ctx.cfg.clickKey or "Plain click"
						end,
						run = openCard("clicktp"),
					},
					{
						icon = "\xF0\x9F\x8F\xB7",
						name = "Nametags",
						subtitle = function()
							return ctx.nametags.get() and "On" or "Off"
						end,
						run = openCard("nametags"),
					},
					{
						icon = "\xF0\x9F\x92\xAC",
						name = "Commands",
						subtitle = function()
							return "Prefix: " .. (cfg.prefix or "!")
						end,
						run = openCard("commands"),
					},
					{
						icon = "\xF0\x9F\x92\xBE",
						name = "Config",
						subtitle = "Save & reload",
						run = openCard("config"),
					},
					{
						icon = "\xE2\x9B\x94",
						name = "Unload",
						subtitle = "Remove script",
						run = function() ctx.destroy() end,
					},
				},
			}
			return list
		end

		local titles = {
			themes = "Themes",
			interface = "Interface",
			notifications = "Notifications",
			clicktp = "Click Teleport",
			nametags = "Nametags",
			commands = "Chat Commands",
			config = "Config",
		}

		list[#list + 1] = {
			type = "settings_back",
			name = titles[settingsOpen] or "Settings",
			run = goBack,
		}

		if settingsOpen == "themes" then
			list[#list + 1] = {
				type = "choice",
				name = "Theme",
				desc = "Accent and surface colors",
				keywords = "color appearance",
				options = themeNames(),
				get = function() return cfg.theme end,
				set = function(v) ctx.config.applyTheme(v) end,
			}
		elseif settingsOpen == "interface" then
			list[#list + 1] = sliderOf("UI scale", "Make everything bigger or smaller", {
				min = 0.6, max = 1.6, step = 0.05, deferred = true,
				format = function(v) return math.floor(v * 100 + 0.5) .. "%" end,
				get = function() return cfg.uiScale or 1 end,
				set = function(v) cfg.uiScale = v UI.layout() ctx.config.autosave() end,
			})
			list[#list + 1] = sliderOf("Panel width", "Share of the available width", {
				min = 0.5, max = 1, step = 0.05, deferred = true,
				format = function(v) return math.floor(v * 100 + 0.5) .. "%" end,
				get = function() return cfg.panelW or 1 end,
				set = function(v) cfg.panelW = v UI.layout() ctx.config.autosave() end,
			})
			list[#list + 1] = sliderOf("Panel height", "Share of the screen height", {
				min = 0.5, max = 1, step = 0.05, deferred = true,
				format = function(v) return math.floor(v * 100 + 0.5) .. "%" end,
				get = function() return cfg.panelH or 1 end,
				set = function(v) cfg.panelH = v UI.layout() ctx.config.autosave() end,
			})
			list[#list + 1] = sliderOf("Panel transparency", "Make the floating panels see-through", {
				min = 0, max = 90, step = 5,
				keywords = "transparent opacity glass see through",
				format = function(v) return math.floor(v) .. "%" end,
				get = function() return cfg.panelTransparency or 0 end,
				set = function(v)
					cfg.panelTransparency = v
					ctx.config.autosave()
					if ctx.config.fireTransparency then
						ctx.config.fireTransparency()
					end
				end,
			})
			list[#list + 1] = {
				type = "button",
				name = "Reset layout",
				desc = "Scale, panel size and transparency back to default",
				keywords = "appearance size",
				run = function()
					cfg.uiScale, cfg.panelW, cfg.panelH, cfg.panelTransparency = nil, nil, nil, nil
					UI.layout()
					UI.refresh()
					ctx.config.autosave()
				end,
			}
		elseif settingsOpen == "notifications" then
			list[#list + 1] = {
				type = "toggle",
				name = "Show notifications",
				desc = "Toast popups for actions and status updates",
				keywords = "notifications toasts alerts popups",
				get = function() return cfg.notifications ~= false end,
				set = function(v)
					cfg.notifications = v
					ctx.config.autosave()
				end,
			}
		elseif settingsOpen == "clicktp" then
			list[#list + 1] = {
				type = "button",
				name = "Click TP key",
				desc = "Current: " .. (ctx.cfg.clickKey or "none, plain click") .. " · PC only · tap to change",
				keywords = "click teleport key bind keyboard modifier",
				run = function()
					ctx.features.captureClickKey(function()
						UI.refresh()
					end)
				end,
			}
		elseif settingsOpen == "nametags" then
			list[#list + 1] = {
				type = "toggle",
				name = "Nametags",
				desc = "Show a pill over players also running this script",
				keywords = "nametag pill tag teleport",
				get = function() return ctx.nametags.get() end,
				set = function(v) ctx.nametags.set(v) end,
			}
			list[#list + 1] = sliderOf("Nametag size", "Pill size, as a percentage", {
				min = 50, max = 200, step = 5, keywords = "nametag pill size",
				format = function(v) return math.floor(v) .. "%" end,
				get = function() return ctx.nametags.getSize() end,
				set = function(v) ctx.nametags.setSize(v) end,
			})
		elseif settingsOpen == "commands" then
			list[#list + 1] = {
				type = "input",
				name = "Command prefix",
				desc = "The symbol before a chat command. Default is !",
				keywords = "prefix command chat symbol trigger",
				placeholder = "!",
				buttonText = "Set",
				get = function() return cfg.prefix or "!" end,
				set = function(txt) applyPrefix(txt) end,
				buttonRun = function(txt) applyPrefix(txt) UI.refresh() end,
			}
		elseif settingsOpen == "config" then
			list[#list + 1] = { type = "label", text = "Settings save automatically a moment after you change them." }
			list[#list + 1] = {
				type = "button",
				name = "Save config",
				desc = "Force an immediate save",
				run = function()
					local ok = ctx.config.save()
					ctx.notify("Config", ok and "Saved." or "writefile unavailable.", 2)
				end,
			}
			list[#list + 1] = {
				type = "button",
				name = "Reload config",
				desc = "Read settings from disk",
				run = function()
					ctx.config.load()
					ctx.notify("Config", "Reloaded.", 2)
				end,
			}
		end

		return list
	end,
})

-- Keep the player list live while it is on screen
local function refreshPlayers()
	if UI.currentPage() == "players" and not UI.isSearching() and not UI.hasExpandedCards() then
		UI.refresh()
	end
end
ctx.bind(Players.PlayerAdded, refreshPlayers)
ctx.bind(Players.PlayerRemoving, function()
	task.defer(refreshPlayers)
end)

local Pages = {}
ctx.pages = Pages
return Pages


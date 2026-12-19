-- Pages module: declares every navbar page and its searchable options.
local ctx = ...
assert(type(ctx) == "table", "modules/pages.lua expected context table")

local UI = ctx.ui
local Players = ctx.services.Players
local LP = ctx.LP
local cfg = ctx.cfg

local TOGGLE_SETTERS = { fly = "setFly", noclip = "setNoclip", infjump = "setInfJump" }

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

local function playerItems()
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
		items[#items + 1] = {
			type = "actions",
			name = plr.DisplayName,
			desc = "@" .. plr.Name,
			keywords = "player teleport view spectate",
			actions = {
				{ text = "TP", run = function() ctx.features.gotoPlayer(plr) end },
				{
					-- Flips to "Stop" while this player is being viewed
					text = function()
						return ctx.features.isViewing(plr) and "Stop" or "View"
					end,
					active = function()
						return ctx.features.isViewing(plr)
					end,
					run = function()
						if ctx.features.isViewing(plr) then
							ctx.features.viewPlayer(nil)
						else
							ctx.features.viewPlayer(plr)
						end
					end,
				},
			},
		}
	end
	if #others == 0 then
		items[#items + 1] = { type = "label", text = "No other players here." }
	end
	return items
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
	title = "Home",
	subtitle = "Quick actions",
	items = function()
		return {
			{ type = "section", name = "Toggles" },
			toggleOf("Fly", "Fly where the camera looks", "fly", "flight"),
			toggleOf("Noclip", "Walk through walls", "noclip", "collide clip"),
			toggleOf("Infinite jump", "Jump again in mid-air", "infjump", "jump"),
			{ type = "section", name = "Actions" },
			{ type = "button", name = "Server hop", desc = "Join a different public server", keywords = "server", run = function() ctx.features.hop() end },
			{ type = "button", name = "Rejoin", desc = "Reconnect to this server", keywords = "server reconnect", run = function() ctx.features.rejoin() end },
			{
				type = "button",
				name = "Copy job ID",
				desc = "Copy this server's id",
				keywords = "jobid clipboard server",
				run = function()
					if setclipboard then
						setclipboard(game.JobId)
						ctx.notify("Server", "Job ID copied.", 2)
					else
						ctx.notify("Server", "setclipboard unavailable.", 2)
					end
				end,
			},
			{
				type = "button",
				name = "Save config",
				desc = "Write settings to disk",
				keywords = "settings",
				run = function()
					local ok = ctx.config.save()
					ctx.notify("Config", ok and "Saved." or "writefile unavailable.", 2)
				end,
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
			{ type = "section", name = "Abilities" },
			toggleOf("Fly", "Fly where the camera looks", "fly", "flight"),
			toggleOf("Noclip", "Walk through walls", "noclip", "collide clip"),
			toggleOf("Infinite jump", "Jump again in mid-air", "infjump", "jump"),
			{
				type = "toggle",
				name = "Click teleport",
				desc = "Adds a Click TP tool: equip it, then tap",
				keywords = "tap mouse tool",
				get = function() return ctx.S.clicktp end,
				set = function(v) ctx.features.setClickTp(v) end,
			},
		}
	end,
})

UI.registerPage({
	id = "players",
	group = 2,
	icon = "players",
	title = "Players",
	subtitle = "Teleport and spectate",
	items = playerItems,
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
	local servers = serverState.servers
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
	items[#items + 1] = {
		type = "footer",
		text = #sorted .. " servers  ·  tap to refresh",
		run = function()
			loadServers(true)
			UI.refresh()
		end,
	}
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

UI.registerPage({
	id = "reanim",
	group = 4,
	icon = "figure",
	title = "Reanimate",
	subtitle = "Reanimation and limb control",
	items = function()
		local R = ctx.reanim
		local RE, LM, st = R.RE, R.LM, R.state

		local function api()
			local A = rawget(_G, "_reanimAPI")
			if not A and type(rawget(_G, "loadReanimAPI")) == "function" then
				pcall(_G.loadReanimAPI, nil)
				A = rawget(_G, "_reanimAPI")
			end
			return type(A) == "table" and A or nil
		end
		local function call(name, ...)
			local A = api()
			if A and type(A[name]) == "function" then
				local args = { ... }
				pcall(function() A[name](unpack(args)) end)
				return true
			end
			return false
		end
		-- Reanim state changes can flip other rows (e.g. Stretch turns Limb mode on), so redraw after.
		local function redraw()
			task.defer(function()
				if UI.currentPage() == "reanim" and not UI.isSearching() then UI.refresh() end
			end)
		end
		local function tog(name, desc, get, set)
			return {
				type = "toggle",
				name = name,
				desc = desc,
				keywords = "reanim limb animation",
				get = get,
				set = function(v) set(v) redraw() end,
			}
		end
		local function lmOpt(name, desc, key)
			return tog(name, desc, function() return LM[key] end, function(v) st.setLimbOpt(key, v) end)
		end
		local function limbSel(name, key)
			return tog(name, "Include in stretch and pole", function() return LM.limbs[key] end, function(v) st.setLimb(key, v) end)
		end

		local function setReanimate(on)
			if on then
				if not api() then
					ctx.notify("Reanimate", "Reanimate API not loaded yet", 2.5)
					return
				end
				local now = os.clock()
				local wait = 3 - (now - (st.reanimLastUsed or 0))
				if wait > 0 then
					ctx.notify("Reanimate", ("Wait %.1fs"):format(wait), 2)
					return
				end
				st.reanimLastUsed = now
				st.reanimActive = true
				RE.active = true
				local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
				if hum and hum.RigType == Enum.HumanoidRigType.R6 then
					ctx.notify("Reanimate", "Switch to R15 for best results", 2.5)
				end
				call("reanimate", true)
				call("set_animation_speed", st.reanimSpeed or 1)
				ctx.notify("Reanimate", "Reanimated", 2)
			else
				st.reanimLastUsed = os.clock()
				R.stopAll()
				ctx.notify("Reanimate", "Stopped", 2)
			end
		end

		return {
			{ type = "section", name = "Reanimation" },
			{
				type = "label",
				text = ("Status: %s%s"):format(
					st.reanimActive and "Active" or "Idle",
					type(rawget(_G, "_reanimAPI")) == "table" and "" or "  (reanimate API not loaded)"
				),
			},
			tog("Reanimate", "Start or stop reanimation", function() return st.reanimActive == true end, setReanimate),
			sliderOf("Animation speed", "Playback speed of the current animation", {
				min = 0.1, max = 3, step = 0.1, keywords = "reanim animation",
				format = function(v) return ("%.1fx"):format(v) end,
				get = function() return st.reanimSpeed or 1 end,
				set = function(v)
					st.reanimSpeed = v
					call("set_animation_speed", v)
				end,
			}),
			tog("Pause", "Freeze the current animation", function() return st.reanimPaused == true end, function(v)
				st.reanimPaused = v
				call("set_animation_paused", v)
			end),
			tog("Rewind", "Play the current animation backwards", function() return st.reanimDir == -1 end, function(v)
				st.reanimDir = v and -1 or 1
				call("set_animation_dir", st.reanimDir)
			end),

			{ type = "section", name = "Limb mode" },
			tog("Limb mode", "Master switch for limb control", function() return LM.on end, function(v) st.setLimbMode(v) end),
			limbSel("Right arm", "ra"),
			limbSel("Left arm", "la"),
			limbSel("Right leg", "rl"),
			limbSel("Left leg", "ll"),
			tog("Stretch to aim", "Limbs reach toward your aim (key X)", function() return LM.stretch end, function(v) st.setStretch(v) end),
			tog("Point without stretching", "Aim limbs at natural length", function() return LM.point end, function(v) st.setPoint(v) end),
			tog("Pole", "Stack the selected limbs into a pole", function() return LM.pole end, function(v) st.setPole(v) end),
			{ type = "button", name = "Place pole in front of me", desc = "Move the pole base here", keywords = "reanim limb", run = function() st.placePoleHere() end },
			{ type = "button", name = "Reset pole", desc = "Turn pole off and clear its base", keywords = "reanim limb", run = function() st.clearPole() UI.refresh() end },
			tog("Head follows aim", "Head turns toward your aim", function() return LM.headLook end, function(v) st.setHeadLook(v) end),
			tog("Fly with head", "Move the head freely (E/Q up and down)", function() return LM.headFly end, function(v) st.setHeadFly(v) end),

			{ type = "section", name = "Aim" },
			lmOpt("Follow finger", "Aim tracks your touch (mobile)", "follow"),
			lmOpt("Click / tap to aim", "Aim locks where you click or tap", "clickAim"),
			lmOpt("Infinite range", "No reach limit", "infinite"),
			lmOpt("Ignore thumbstick area", "Joystick and jump touches don't aim", "ignoreCtrl"),
			lmOpt("Accept UI-blocked touches", "Touches on buttons can aim too", "acceptBlocked"),
			sliderOf("Max reach", "Stretch distance in studs", {
				min = 10, max = 150, step = 1, keywords = "reanim limb",
				get = function() return LM.reach end,
				set = function(v) LM.reach = v st.stretchReach = v end,
			}),
			sliderOf("Pole height", "Pole length in studs", {
				min = 4, max = 40, step = 1, keywords = "reanim limb",
				get = function() return LM.poleH end,
				set = function(v) LM.poleH = v st.poleHeight = v end,
			}),
			sliderOf("Head fly speed", "Studs per second", {
				min = 5, max = 120, step = 1, keywords = "reanim limb",
				get = function() return LM.flySpeed end,
				set = function(v) LM.flySpeed = v end,
			}),

			{ type = "section", name = "Reset" },
			{
				type = "button",
				name = "Stop all",
				desc = "Turn everything off",
				keywords = "reanim",
				run = function()
					R.stopAll()
					if LM.on then st.setLimbMode(false) end
					UI.refresh()
				end,
			},
			{ type = "label", text = "Limbs: " .. table.concat(R.LIMBS, ", ") },
		}
	end,
})

UI.registerPage({
	id = "settings",
	group = 5,
	icon = "sliders",
	title = "Settings",
	subtitle = "Theme and config",
	items = function()
		return {
			{ type = "section", name = "Appearance" },
			{
				type = "choice",
				name = "Theme",
				desc = "Accent and surface colors",
				keywords = "color appearance",
				options = themeNames(),
				get = function() return cfg.theme end,
				set = function(v) ctx.config.applyTheme(v) end,
			},
			sliderOf("UI scale", "Make everything bigger or smaller", {
				min = 0.6, max = 1.6, step = 0.05, deferred = true,
				format = function(v) return math.floor(v * 100 + 0.5) .. "%" end,
				get = function() return cfg.uiScale or 1 end,
				set = function(v) cfg.uiScale = v UI.layout() ctx.config.autosave() end,
			}),
			sliderOf("Panel width", "Share of the available width", {
				min = 0.5, max = 1, step = 0.05, deferred = true,
				format = function(v) return math.floor(v * 100 + 0.5) .. "%" end,
				get = function() return cfg.panelW or 1 end,
				set = function(v) cfg.panelW = v UI.layout() ctx.config.autosave() end,
			}),
			sliderOf("Panel height", "Share of the screen height", {
				min = 0.5, max = 1, step = 0.05, deferred = true,
				format = function(v) return math.floor(v * 100 + 0.5) .. "%" end,
				get = function() return cfg.panelH or 1 end,
				set = function(v) cfg.panelH = v UI.layout() ctx.config.autosave() end,
			}),
			{
				type = "button",
				name = "Reset layout",
				desc = "Scale and panel size back to default",
				keywords = "appearance size",
				run = function()
					cfg.uiScale, cfg.panelW, cfg.panelH = nil, nil, nil
					UI.layout()
					UI.refresh()
					ctx.config.autosave()
				end,
			},
			{ type = "section", name = "Config" },
			{ type = "label", text = "Settings save automatically a moment after you change them." },
			{
				type = "button",
				name = "Save config",
				desc = "Force an immediate save",
				run = function()
					local ok = ctx.config.save()
					ctx.notify("Config", ok and "Saved." or "writefile unavailable.", 2)
				end,
			},
			{
				type = "button",
				name = "Reload config",
				desc = "Read settings from disk",
				run = function()
					ctx.config.load()
					ctx.notify("Config", "Reloaded.", 2)
				end,
			},
			{
				type = "button",
				name = "Unload",
				desc = "Remove the UI and stop all features",
				keywords = "destroy close exit",
				glyph = "×",
				run = function()
					ctx.destroy()
				end,
			},
		}
	end,
})

-- Keep the player list live while it is on screen
local function refreshPlayers()
	if UI.currentPage() == "players" and not UI.isSearching() then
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

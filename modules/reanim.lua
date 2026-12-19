-- Reanim module: isolates limb state, joint sync, playback/recording hooks, and mobile-friendly UI.
local ctx = ...
assert(type(ctx) == "table", "modules/reanim.lua expected context table")

local RunService = ctx.services and ctx.services.RunService or game:GetService("RunService")
local UserInputService = ctx.services and ctx.services.UserInputService or game:GetService("UserInputService")
local Players = ctx.services and ctx.services.Players or game:GetService("Players")
local HttpService = ctx.services and ctx.services.HttpService or game:GetService("HttpService")
local GuiService = ctx.services and ctx.services.GuiService or game:GetService("GuiService")
local TweenService = ctx.services and ctx.services.TweenService or game:GetService("TweenService")

local IS_MOBILE = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local LIMBS = {
	"Head",
	"Torso",
	"Left Arm",
	"Right Arm",
	"Left Leg",
	"Right Leg",
}

local RE = {
	active = false,
	recording = false,
	playing = false,
}

-- Shared state container for UI, playback, recording, live control, and tricks.
local _RS = {
	reanimActive = false,
	reanimLastUsed = 0,
	reanimGeneration = 0,
	reanimSpeed = 1.0,
	reanimDir = 1,
	reanimPaused = false,
	reanimHold = false,
	manualOverride = false,
	activeTab = "global",
	activeState = nil,
	activeSubState = nil,
	globalItems = {},
	customItems = {},
	favsItems = {},
	favKeybinds = {},
	stateAnims = { idle = nil, walk = nil, jump = nil },
	speedBinds = {},
	recentRecordings = {},
	recordActive = false,
	liveActive = false,
	liveDriving = false,
	liveIsR6 = false,
	liveGroup = "rarm",
	liveSeg = 1,
	liveMode = "reach",
	liveSens = 1.0,
	liveMirror = false,
	livePose = {},
	liveCur = {},
	headTrack = false,
	headMode = "camera",
	headFree = false,
	torsoOn = false,
	torsoStrength = 1,
	torsoFree = false,
	flyOn = false,
	flyParts = { head = true },
	flySpeed = 40,
	noclipOn = true,
	legsOn = false,
	legsWobble = false,
	legsLength = 2.5,
	spiderOn = false,
	spiderHeight = 0.4,
	spiderSpan = 1,
	attach = {},
	poleLimbs = { rightArm = true },
	poleHeight = 16,
	poleActive = false,
	polePicking = false,
	poleBases = {},
	stretchOn = false,
	stretchReach = 60,
	pointOn = false,
	pointHeld = {},
	syncOn = false,
	syncTarget = nil,
	syncGen = -1,
	syncDelay = 0,
	pairHost = false,
}

-- Input helpers that seamlessly unify Mouse and Touch.
local function isPointerDown(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local function getPointerPosition(input)
	if input and input.UserInputType == Enum.UserInputType.Touch then
		local inset = GuiService:GetGuiInset()
		return Vector2.new(input.Position.X + inset.X, input.Position.Y + inset.Y)
	end
	return UserInputService:GetMouseLocation()
end

local function connectTap(guiButton, callback)
	return guiButton.Activated:Connect(function()
		callback()
	end)
end

-- Sync rig joints each Heartbeat when active.
local function syncJoints()
	if not RE.active then
		return
	end
	-- Keep RE flags mirrored with UI/runtime state.
	RE.recording = _RS.recordActive == true
	RE.playing = (_RS.reanimCurrentName ~= nil) or (_RS.syncOn == true)

	if _RS.syncTricks then
		pcall(_RS.syncTricks)
	end
end

local function reStep()
	if not RE.active then
		return
	end
	syncJoints()
end

local function stopAll()
	RE.active = false
	RE.recording = false
	RE.playing = false

	_RS.reanimActive = false
	_RS.syncOn = false
	_RS.syncPaired, _RS.syncPairLate = false, false
	_RS.reanimGeneration = (_RS.reanimGeneration or 0) + 1

	if _RS.liveActive and _RS.stopLive then
		pcall(_RS.stopLive, true)
	end
	if _RS.recordActive and _RS.toggleRecording then
		pcall(_RS.toggleRecording)
	end
	if _RS.pairHost and _RS.setPairHost then
		pcall(_RS.setPairHost, false)
	end
	if _RS.clearPole then
		pcall(_RS.clearPole)
	end
	if _RS.setStretch then
		pcall(_RS.setStretch, false)
	end
	if _RS.setPoint then
		pcall(_RS.setPoint, false)
	end
	if _RS.stopStateLoop then
		pcall(_RS.stopStateLoop)
	end
	if _RS.stopSpeedHold then
		pcall(_RS.stopSpeedHold)
	end
	if _RS.reanimLocalConn then
		pcall(function() _RS.reanimLocalConn:Disconnect() end)
		_RS.reanimLocalConn = nil
	end
	if _RS.reanimLocalAncConn then
		pcall(function() _RS.reanimLocalAncConn:Disconnect() end)
		_RS.reanimLocalAncConn = nil
	end
	if _G._reanimAPI then
		pcall(function() _G._reanimAPI.stop_animation() end)
		pcall(function() _G._reanimAPI.reanimate(false) end)
	end
	_RS.flyOn = false
	_RS.attach = {}
	_RS.legsOn, _RS.legsWobble = false, false
	_RS.spiderOn = false
	_RS.manualOverride = false
	_RS.reanimCurrentName = nil
end

-- Helper to build the full UI and wire logic when an environment table is supplied.
local function mount(env)
	assert(type(env) == "table", "Reanim.mount(env) expected environment table")

	local C = env.C
	local _cs = env._cs
	local _nvAny = env._nvAny
	local _nvL = env._nvL
	local _nvMakeSliderSwitch = env._nvMakeSliderSwitch
	local _nv_accentColorSequence = env._nv_accentColorSequence
	local _safeLoadstring = env._safeLoadstring
	local createInstance = env.createInstance
	local font = env.font
	local makeFloatingPanel = env.makeFloatingPanel
	local makePanelTitleBar = env.makePanelTitleBar
	local sfx = env.sfx
	local tween = env.tween

	local function getViewportPanelSize()
		local cam = workspace.CurrentCamera
		local vp = cam and cam.ViewportSize or Vector2.new(800, 600)
		local w = math.min(360, math.max(290, math.floor(vp.X - 24)))
		local h = math.min(460, math.max(360, math.floor(vp.Y - 40)))
		return w, h
	end

	local function _setup()
		local panelW, panelH = getViewportPanelSize()
		_G._reanimPanel = makeFloatingPanel(panelW, panelH, 0.5, 0.4)
		_G._reanimPanel.Name = "ReanimPanel"
		_G._reanimPanel:SetAttribute("UtilityTitleHeight", 44)

		-- Keep panel responsive when device rotates or viewport resizes.
		local cam = workspace.CurrentCamera
		if cam then
			ctx.bind(cam:GetPropertyChangedSignal("ViewportSize"), function()
				if not _G._reanimPanel or not _G._reanimPanel.Parent then return end
				local nw, nh = getViewportPanelSize()
				_G._reanimPanel.Size = UDim2.fromOffset(nw, nh)
			end)
		end

		local reanimBar = makePanelTitleBar(_G._reanimPanel, "Reanimation", function()
			_G._reanimPanel.Visible = false
		end)
		_RS.reanimBar = reanimBar

		local STATUS_Y = 54
		local statusChip = createInstance("Frame", {
			Parent = _G._reanimPanel,
			Name = "Status",
			Size = UDim2.new(1, -164, 0, 34),
			Position = UDim2.new(0, 16, 0, STATUS_Y),
			BackgroundColor3 = C.CARD,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Active = false,
			ZIndex = 152,
		})
		createInstance("UICorner", { Parent = statusChip, CornerRadius = UDim.new(0, 10) })

		_RS.reanimStatusDot = createInstance("Frame", {
			Parent = statusChip,
			Size = UDim2.new(0, 6, 0, 6),
			Position = UDim2.new(0, 10, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundColor3 = C.DIV,
			BorderSizePixel = 0,
			Active = false,
			ZIndex = 153,
		})
		createInstance("UICorner", { Parent = _RS.reanimStatusDot, CornerRadius = UDim.new(1, 0) })

		_RS.reanimStatusLbl = createInstance("TextLabel", {
			Parent = statusChip,
			Size = UDim2.new(1, -26, 1, 0),
			Position = UDim2.new(0, 22, 0, 0),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamSemibold,
			TextSize = 13,
			TextColor3 = C.SUB,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			Text = "Idle",
			Active = false,
			ZIndex = 153,
		})

		_RS.reanimToggleBtn = createInstance("TextButton", {
			Parent = _G._reanimPanel,
			Name = "Reanimate",
			Size = UDim2.new(0, 120, 0, 34),
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -16, 0, STATUS_Y),
			BackgroundColor3 = C.CARD,
			BackgroundTransparency = 0.6,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = C.TEXT,
			Text = "Reanimate",
			AutoButtonColor = false,
			Active = true,
			ZIndex = 200,
		})
		pcall(function() _RS.reanimToggleBtn.Interactable = true end)
		createInstance("UICorner", { Parent = _RS.reanimToggleBtn, CornerRadius = UDim.new(0, 10) })

		_RS.toggleReanim = function()
			if not _G._reanimAPI then
				if _G.loadReanimAPI then pcall(_G.loadReanimAPI, nil) end
				if not _G._reanimAPI then
					_nvL.notify("Reanim", "API not loaded yet")
					return
				end
			end
			local now = tick()
			local remaining = 3 - (now - (_RS.reanimLastUsed or 0))
			if remaining > 0 then
				_nvL.notify("Reanim", string.format("Wait %.1fs", remaining))
				return
			end
			_RS.reanimLastUsed = now
			_RS.reanimActive = not _RS.reanimActive
			RE.active = _RS.reanimActive

			if _RS.reanimActive then
				local char = _nvL.lp and _nvL.lp.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if hum and hum.RigType == Enum.HumanoidRigType.R6 then
					_nvL.notify("Reanim", "Switch to R15 for best results")
				end
				pcall(function() _G._reanimAPI.reanimate(true) end)
				if _RS.applyTrickPrefs then _RS.applyTrickPrefs() end
				_RS.reanimToggleBtn.Text = "Stop Reanim"
				_RS.reanimStatusLbl.Text = "Status: Active"
				if _RS.reanimStatusDot then
					tween(_RS.reanimStatusDot, TweenInfo.new(0.2), { BackgroundColor3 = Color3.fromRGB(80, 210, 100) })
				end
				_nvL.notify("Reanim", "Reanimated")
				_RS.manualOverride = false
				if _RS.startStateLoop then _RS.startStateLoop() end
			else
				stopAll()
				_RS.reanimToggleBtn.Text = "Reanimate"
				_RS.reanimStatusLbl.Text = "Status: Idle"
				if _RS.reanimStatusDot then
					tween(_RS.reanimStatusDot, TweenInfo.new(0.2), { BackgroundColor3 = C.DIV })
				end
				if _RS.reanimItems then
					for _, it in _RS.reanimItems do
						if it.nameLbl then it.nameLbl.TextColor3 = C.TEXT end
					end
				end
				_nvL.notify("Reanim", "Stopped")
			end
		end
		connectTap(_RS.reanimToggleBtn, function() _RS.toggleReanim() end)

		-- Touch-friendly tab bar.
		local TAB_Y = 98
		local TAB_H = IS_MOBILE and 38 or 34
		local tabBar = createInstance("Frame", {
			Parent = _G._reanimPanel,
			Name = "Categories",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 16, 0, TAB_Y),
			Size = UDim2.new(1, -32, 0, TAB_H),
			ZIndex = 152,
		})

		local TAB_NAMES = { "Global", "Custom", "Favs", "States", "Play", "Record", "Live" }
		local TAB_KEYS = { "global", "custom", "favs", "states", "play", "record", "live" }
		_RS.tabBtns = {}
		local tabW = 1 / #TAB_NAMES

		for i, label in TAB_NAMES do
			local btn = createInstance("TextButton", {
				Parent = tabBar,
				Name = label,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Position = UDim2.new(tabW * (i - 1), 0, 0, 0),
				Size = UDim2.new(tabW, 0, 1, 0),
				Font = Enum.Font.GothamBold,
				TextSize = IS_MOBILE and 11 or 12,
				TextColor3 = C.TEXT,
				Text = label,
				AutoButtonColor = false,
				ZIndex = 155,
			})
			_RS.tabBtns[i] = btn
			local key = TAB_KEYS[i]
			connectTap(btn, function()
				if key == "custom" and _nvL.reloadCustom then _nvL.reloadCustom() end
				if _RS.setTab then _RS.setTab(key) end
			end)
		end

		-- Search bar
		local SEARCH_Y = TAB_Y + TAB_H + 8
		local searchCard = createInstance("Frame", {
			Parent = _G._reanimPanel,
			Name = "Search",
			BackgroundColor3 = C.CARD,
			BackgroundTransparency = 0.24,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 16, 0, SEARCH_Y),
			Size = UDim2.new(1, -32, 0, 38),
			ZIndex = 152,
		})
		createInstance("UICorner", { Parent = searchCard, CornerRadius = UDim.new(0, 10) })
		_RS.reanimSearchCard = searchCard
		_RS.reanimSearchBox = createInstance("TextBox", {
			Parent = searchCard,
			BackgroundTransparency = 1,
			Position = UDim2.new(0, 12, 0, 0),
			Size = UDim2.new(1, -24, 1, 0),
			Font = Enum.Font.GothamSemibold,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = C.TEXT,
			PlaceholderColor3 = C.DIM,
			PlaceholderText = "Search animations...",
			Text = "",
			ClearTextOnFocus = false,
			ZIndex = 153,
		})

		-- Scroll container
		local SCROLL_Y = SEARCH_Y + 38 + 10
		local scrollBox = createInstance("Frame", {
			Parent = _G._reanimPanel,
			Name = "Library",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 16, 0, SCROLL_Y),
			Size = UDim2.new(1, -32, 1, -(SCROLL_Y + 64)),
			ZIndex = 152,
			ClipsDescendants = true,
		})
		_RS.reanimScrollBox = scrollBox
		_RS.reanimScroll = createInstance("ScrollingFrame", {
			Parent = scrollBox,
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			ScrollBarThickness = IS_MOBILE and 3 or 0,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(0, 0, 0, 0),
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ZIndex = 153,
		})

		-- Play Pane (touch + mouse switches)
		local playPane = createInstance("Frame", {
			Parent = _G._reanimPanel,
			BackgroundColor3 = C.CARD,
			BackgroundTransparency = 0.6,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 16, 0, SEARCH_Y),
			Size = UDim2.new(1, -32, 1, -(SEARCH_Y + 64)),
			Visible = false,
			ZIndex = 152,
		})
		createInstance("UICorner", { Parent = playPane, CornerRadius = UDim.new(0, 10) })
		_RS.playPane = playPane

		local function makePlaySwitch(order, label, syncName, onToggle)
			local row = createInstance("Frame", {
				Parent = playPane,
				BackgroundTransparency = 1,
				Position = UDim2.new(0, 0, (order - 1) / 2, 0),
				Size = UDim2.new(1, 0, 0.5, 0),
				ZIndex = 154,
			})
			local lbl = createInstance("TextLabel", {
				Parent = row,
				BackgroundTransparency = 1,
				Position = UDim2.new(0, 16, 0, 0),
				Size = UDim2.new(0.65, -16, 1, 0),
				Font = Enum.Font.GothamSemibold,
				TextSize = 13,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = C.TEXT,
				Text = label,
				ZIndex = 155,
			})
			local setSwitch = _nvMakeSliderSwitch(row, false, 155)
			local hit = createInstance("TextButton", {
				Parent = row,
				Size = UDim2.new(1, 0, 1, 0),
				BackgroundTransparency = 1,
				Text = "",
				AutoButtonColor = false,
				ZIndex = 157,
			})
			_RS[syncName] = function(on)
				setSwitch(on, true)
				lbl.TextColor3 = on and C.ACCENT or C.TEXT
			end
			connectTap(hit, onToggle)
		end

		makePlaySwitch(1, "Pause", "syncPauseSwitch", function()
			if _RS.togglePause then _RS.togglePause() end
		end)
		makePlaySwitch(2, "Rewind", "syncRewindSwitch", function()
			if _RS.toggleRewind then _RS.toggleRewind() end
		end)

		-- Live Pane with mobile-friendly Hold-to-Drive button
		local livePane = createInstance("Frame", {
			Parent = _G._reanimPanel,
			BackgroundColor3 = C.CARD,
			BackgroundTransparency = 0.6,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 16, 0, SEARCH_Y),
			Size = UDim2.new(1, -32, 1, -(SEARCH_Y + 64)),
			Visible = false,
			ZIndex = 152,
		})
		createInstance("UICorner", { Parent = livePane, CornerRadius = UDim.new(0, 10) })
		_RS.livePane = livePane

		local liveToggleBtn = createInstance("TextButton", {
			Parent = livePane,
			Position = UDim2.new(0, 12, 0, 12),
			Size = UDim2.new(1, -24, 0, 36),
			BackgroundColor3 = C.CARD,
			BackgroundTransparency = 0.4,
			Font = Enum.Font.GothamBold,
			TextSize = 13,
			TextColor3 = C.TEXT,
			Text = "Toggle Live Control",
			AutoButtonColor = false,
			ZIndex = 155,
		})
		createInstance("UICorner", { Parent = liveToggleBtn, CornerRadius = UDim.new(0, 8) })
		connectTap(liveToggleBtn, function()
			if _RS.toggleLive then _RS.toggleLive() end
		end)

		local driveBtn = createInstance("TextButton", {
			Parent = livePane,
			Position = UDim2.new(0, 12, 0, 56),
			Size = UDim2.new(1, -24, 0, 38),
			BackgroundColor3 = C.CARD,
			BackgroundTransparency = 0.4,
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			TextColor3 = C.SUB,
			Text = IS_MOBILE and "Hold Here to Aim Limb" or "Hold LAlt (or Here) to Aim Limb",
			AutoButtonColor = false,
			ZIndex = 155,
		})
		createInstance("UICorner", { Parent = driveBtn, CornerRadius = UDim.new(0, 8) })
		driveBtn.InputBegan:Connect(function(input)
			if isPointerDown(input) and _RS.liveActive and _RS.setLiveDriving then
				_RS.setLiveDriving(true)
				driveBtn.TextColor3 = C.ACCENT
			end
		end)
		driveBtn.InputEnded:Connect(function(input)
			if isPointerDown(input) and _RS.setLiveDriving then
				_RS.setLiveDriving(false)
				driveBtn.TextColor3 = C.SUB
			end
		end)

		-- Speed Slider Dock
		local speedPanel = createInstance("Frame", {
			Parent = _G._reanimPanel,
			Name = "ReanimSpeedPanel",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 60),
			ZIndex = 160,
		})
		_RS.speedSlider = _G._nv_utilitySlider(speedPanel, "Speed", 10, 1, 30, function(v)
			_RS.reanimSpeed = v * 0.1
			if _G._reanimAPI then
				pcall(function() _G._reanimAPI.set_animation_speed(_RS.reanimSpeed) end)
			end
		end, function(v)
			return string.format("%.1fx", v * 0.1)
		end)
		_G._reanimSpeedPanel = speedPanel

		if _RS.reanimBar and _cs and _cs.makePanelDraggable then
			_cs.makePanelDraggable(_G._reanimPanel, _RS.reanimBar)
		end
		if _G._nv_reanimationLayout then
			pcall(_G._nv_reanimationLayout, _RS, _G._reanimPanel)
		end
	end

	local function _logic()
		_RS.setTab = function(tab)
			_RS.activeTab = tab
			local isPlay = tab == "play"
			local isLive = tab == "live"
			local isList = not isPlay and not isLive
			_RS.reanimSearchCard.Visible = isList
			_RS.reanimScrollBox.Visible = isList
			_RS.playPane.Visible = isPlay
			_RS.livePane.Visible = isLive
		end

		_RS.setPause = function(on)
			_RS.reanimPaused = on == true
			if _G._reanimAPI and _G._reanimAPI.set_animation_paused then
				pcall(_G._reanimAPI.set_animation_paused, _RS.reanimPaused)
			end
			if _RS.syncPauseSwitch then _RS.syncPauseSwitch(_RS.reanimPaused) end
		end
		_RS.togglePause = function() _RS.setPause(not _RS.reanimPaused) end

		_RS.setRewind = function(on)
			_RS.reanimDir = on and -1 or 1
			if _G._reanimAPI and _G._reanimAPI.set_animation_dir then
				pcall(_G._reanimAPI.set_animation_dir, _RS.reanimDir)
			end
			if _RS.syncRewindSwitch then _RS.syncRewindSwitch(on) end
		end
		_RS.toggleRewind = function() _RS.setRewind(_RS.reanimDir ~= -1) end

		-- Mobile + Desktop Pole placement helper
		_RS.setPolePicking = function(on)
			_RS.polePicking = on == true
			if _RS.polePickConn then _RS.polePickConn:Disconnect(); _RS.polePickConn = nil end
			if _RS.polePickEnd then _RS.polePickEnd:Disconnect(); _RS.polePickEnd = nil end
			if not on then return end

			local touches = {}
			_RS.polePickConn = UserInputService.InputBegan:Connect(function(input, gp)
				if gp then return end
				if input.UserInputType == Enum.UserInputType.MouseButton1 then
					if _RS.placePoleAt then _RS.placePoleAt(getPointerPosition(input)) end
				elseif input.UserInputType == Enum.UserInputType.Touch then
					touches[input] = { pos = getPointerPosition(input), at = os.clock() }
				end
			end)
			_RS.polePickEnd = UserInputService.InputEnded:Connect(function(input)
				local start = touches[input]
				if not start then return end
				touches[input] = nil
				local pos = getPointerPosition(input)
				if (pos - start.pos).Magnitude <= 14 and (os.clock() - start.at) <= 0.4 then
					if _RS.placePoleAt then _RS.placePoleAt(pos) end
				end
			end)
		end

		if _G._reanimAPI and _G._reanimAPI.on_deactivate then
			_G._reanimAPI.on_deactivate(stopAll)
		end
		_RS.setTab("global")
	end

	local okSetup, errSetup = pcall(_setup)
	if not okSetup then
		warn("Novoline: reanim _setup failed:", errSetup)
		if _G._reanimPanel then pcall(function() _G._reanimPanel:Destroy() end) end
		_G._reanimPanel = nil
		_G._reanimSpeedPanel = nil
		return
	end
	local okLogic, errLogic = pcall(_logic)
	if not okLogic then
		warn("Novoline: reanim _logic failed:", errLogic)
	end
	pcall(function() _nvL.applyThemeTo(_G._reanimPanel) end)
	pcall(function() if _G._reanimSpeedPanel then _nvL.applyThemeTo(_G._reanimSpeedPanel) end end)
end

ctx.bind(RunService.Heartbeat, reStep)

local Reanim = {
	LIMBS = LIMBS,
	RE = RE,
	state = _RS,
	syncJoints = syncJoints,
	stopAll = stopAll,
	mount = mount,
}

ctx.reanim = Reanim
ctx.onCleanup(stopAll)
return Reanim

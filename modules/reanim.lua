-- Reanim module: isolates limb state, joint sync, playback/recording hooks, and mobile-friendly UI.
-- Limb mode (stretch / pole / head) lives here too: connected limbs, infinite range, finger aim, debug hooks.
local ctx = ...
assert(type(ctx) == "table", "modules/reanim.lua expected context table")

local RunService = ctx.services and ctx.services.RunService or game:GetService("RunService")
local UserInputService = ctx.services and ctx.services.UserInputService or game:GetService("UserInputService")
local Players = ctx.services and ctx.services.Players or game:GetService("Players")
local HttpService = ctx.services and ctx.services.HttpService or game:GetService("HttpService")
local GuiService = ctx.services and ctx.services.GuiService or game:GetService("GuiService")
local TweenService = ctx.services and ctx.services.TweenService or game:GetService("TweenService")
local Workspace = ctx.services and ctx.services.Workspace or game:GetService("Workspace")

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
	limbUI = {},
}

-- Input helpers that seamlessly unify Mouse and Touch.
local function isPointerDown(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

-- Returns VIEWPORT coordinates (touch position + gui inset), so always use ViewportPointToRay with it.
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

---------------------------------------------------------------- debug helpers
-- ctx.log(level, tag, msg) is used when the host provides it, otherwise warn(). Every error logs once.
local errSeen = {}
local function dlog(tag, msg)
	local key = tag .. "|" .. tostring(msg)
	if errSeen[key] then return end
	errSeen[key] = true
	if ctx.log then pcall(ctx.log, "E", tag, msg) else warn("[reanim] " .. tag .. ": " .. tostring(msg)) end
end
local function safe(tag, fn, ...)
	local ok, err = xpcall(fn, function(e) return debug.traceback(tostring(e), 2) end, ...)
	if not ok then dlog(tag, err) end
	return ok
end

---------------------------------------------------------------- limb mode
-- Works on the real character's Motor6Ds, independent of _G._reanimAPI.
-- Chains are laid end to end with scaled part lengths so limbs stay connected. Part Size is client-side:
-- other players see natural-size parts on the same line. Roblox caps one part at 2048 studs per axis.
local LP = Players.LocalPlayer
local function getCam() return Workspace.CurrentCamera end
local function hum()
	local c = LP.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function rootPart()
	local c = LP.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function rayParams()
	local p = RaycastParams.new()
	p.FilterDescendantsInstances = { LP.Character }
	p.FilterType = Enum.RaycastFilterType.Exclude
	return p
end

local LM = {
	on = false,
	limbs = { ra = true, la = false, rl = false, ll = false },
	stretch = false, point = false, pole = false,
	clickAim = false, follow = false, infinite = false,
	ignoreCtrl = true, acceptBlocked = false,
	reach = 60, poleH = 16, poleBase = nil,
	headLook = false, headFly = false, headPos = nil, flySpeed = 30,
	aim = nil, target = nil, finger = nil, touchSeen = 0, lastTouch = nil,
	neckSet = false, prevNeck = nil, prevWalk = nil,
}
local LIMB_KEYS = { "ra", "la", "rl", "ll" }
local LIMB_PARTS = {
	ra = { r6 = { "Right Arm" }, r15 = { "RightUpperArm", "RightLowerArm", "RightHand" } },
	la = { r6 = { "Left Arm" }, r15 = { "LeftUpperArm", "LeftLowerArm", "LeftHand" } },
	rl = { r6 = { "Right Leg" }, r15 = { "RightUpperLeg", "RightLowerLeg", "RightFoot" } },
	ll = { r6 = { "Left Leg" }, r15 = { "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" } },
}
local held, motorCache, origSize = {}, {}, {}
local uiTouches = {}

local function mirror()
	_RS.stretchOn, _RS.pointOn, _RS.poleActive = LM.stretch, LM.point, LM.pole
	_RS.stretchReach, _RS.poleHeight = LM.reach, LM.poleH
end
local function syncLimbUI()
	local u = _RS.limbUI
	local map = {
		master = LM.on, stretch = LM.stretch, point = LM.point, pole = LM.pole,
		headLook = LM.headLook, headFly = LM.headFly, clickAim = LM.clickAim, follow = LM.follow,
		infinite = LM.infinite, ignoreCtrl = LM.ignoreCtrl, acceptBlocked = LM.acceptBlocked,
		ra = LM.limbs.ra, la = LM.limbs.la, rl = LM.limbs.rl, ll = LM.limbs.ll,
		polePick = _RS.polePicking == true,
	}
	for k, v in pairs(map) do
		if u[k] then u[k](v) end
	end
end
function _RS.say(msg)
	if _RS._notify then pcall(_RS._notify, "Limbs", msg)
	elseif ctx.notify then pcall(ctx.notify, msg) end
end

local function restoreSize(p)
	local o = origSize[p]
	if o and p.Parent then p.Size = o end
	origSize[p] = nil
end
local function motorFor(part)
	if motorCache[part] and motorCache[part].Parent then return motorCache[part] end
	local char = LP.Character
	if not char then return nil end
	for _, m in ipairs(char:GetDescendants()) do
		if m:IsA("Motor6D") and m.Part1 == part then motorCache[part] = m; return m end
	end
end
local function limbParts(key)
	local char = LP.Character
	if not char then return {} end
	local h = hum()
	local names = (h and h.RigType == Enum.HumanoidRigType.R15) and LIMB_PARTS[key].r15 or LIMB_PARTS[key].r6
	local out = {}
	for _, n in ipairs(names) do
		local p = char:FindFirstChild(n)
		if p and p:IsA("BasePart") then out[#out + 1] = p end
	end
	return out
end

local function headRestore()
	local c, h = getCam(), hum()
	if h and c and c.CameraSubject and c.CameraSubject:IsA("BasePart") then c.CameraSubject = h end
	if h and LM.prevWalk then h.WalkSpeed = LM.prevWalk end
	LM.prevWalk = nil
	LM.headPos = nil
end

-- engage / release Motor6Ds so exactly the wanted parts are free, restore sizes on release
local function limbSync()
	local need = {}
	local char = LP.Character
	local head = char and char:FindFirstChild("Head")
	if LM.on and char then
		if LM.stretch or LM.pole then
			for _, k in ipairs(LIMB_KEYS) do
				if LM.limbs[k] then for _, p in ipairs(limbParts(k)) do need[p] = true end end
			end
		end
		if (LM.headLook or LM.headFly) and head then need[head] = true end
	end
	for m in pairs(held) do
		if not (m.Parent and need[m.Part1]) then
			if m.Parent then m.Enabled = true end
			if m.Part1 then restoreSize(m.Part1) end
			held[m] = nil
		end
	end
	for p in pairs(need) do
		local m = motorFor(p)
		if m and not held[m] then m.Enabled = false; held[m] = true end
	end
	local h = hum()
	local wantHead = (head and need[head]) and true or false
	if h and wantHead ~= LM.neckSet then
		LM.neckSet = wantHead
		if wantHead then LM.prevNeck = h.RequiresNeck; h.RequiresNeck = false
		elseif LM.prevNeck ~= nil then h.RequiresNeck = LM.prevNeck; LM.prevNeck = nil end
	end
end

local function setPart(p, cf)
	p.CFrame = cf
	p.AssemblyLinearVelocity = Vector3.zero
	p.AssemblyAngularVelocity = Vector3.zero
	p.CanCollide = false
end

-- viewport point -> world point. A sky miss still gives a far point so limbs reach into the sky.
local function worldAt(x, y)
	local c = getCam()
	local ray = c:ViewportPointToRay(x, y)
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * (LM.infinite and 5000 or 500), rayParams())
	return hit and hit.Position or (ray.Origin + ray.Direction * (LM.infinite and 1000 or 80))
end
local function fingerNow()
	local f = LM.finger
	if not f then return nil end
	local st = f.UserInputState
	if st == Enum.UserInputState.End or st == Enum.UserInputState.Cancel then
		LM.finger = nil
		return nil
	end
	return getPointerPosition(f)
end
local function aimPoint()
	if (LM.clickAim or LM.follow) and LM.aim then return LM.aim end
	local c = getCam()
	local pos = IS_MOBILE and (c.ViewportSize / 2) or UserInputService:GetMouseLocation()
	return worldAt(pos.X, pos.Y)
end

local MAX_SIZE = 2048
local function chain(parts, origin, d, len)
	local n = #parts
	if n == 0 then return end
	local nat, tot = {}, 0
	for i, p in ipairs(parts) do
		origSize[p] = origSize[p] or p.Size
		nat[i] = origSize[p].Y
		tot = tot + nat[i]
	end
	local up = math.abs(d.Y) > 0.99 and Vector3.new(0, 0, 1) or Vector3.new(0, 1, 0)
	-- part local +Y points along d
	local rot = CFrame.lookAt(Vector3.zero, d, up) * CFrame.Angles(-math.pi / 2, 0, 0)
	local at = 0
	for i, p in ipairs(parts) do
		local o = origSize[p]
		local seg = math.clamp(len * nat[i] / tot, 0.05, MAX_SIZE)
		local sz = Vector3.new(o.X, seg, o.Z)
		if p.Size ~= sz then p.Size = sz end
		setPart(p, CFrame.new(origin + d * (at + seg / 2)) * rot)
		at = at + seg
	end
end
local function placeStretch(parts, target)
	if #parts == 0 then return end
	local m = motorFor(parts[1])
	local origin = (m and m.Part0) and (m.Part0.CFrame * m.C0).Position or parts[1].Position
	local to = target - origin
	local dist = to.Magnitude
	if dist < 0.5 then return end
	local nat = 0
	for _, p in ipairs(parts) do nat = nat + (origSize[p] or p.Size).Y end
	local len = LM.infinite and dist or math.min(dist, LM.reach)
	if LM.point then len = nat end
	chain(parts, origin, to.Unit, len)
end

local function limbPlace()
	local root = rootPart()
	if not (LM.on and root) then return end
	if LM.pole then
		local list = {}
		for _, k in ipairs(LIMB_KEYS) do
			if LM.limbs[k] then for _, p in ipairs(limbParts(k)) do list[#list + 1] = p end end
		end
		local base = LM.poleBase or (root.Position + root.CFrame.LookVector * 5 - Vector3.new(0, 2.5, 0))
		chain(list, base, Vector3.new(0, 1, 0), LM.poleH)
	elseif LM.stretch then
		local target = LM.target or aimPoint()
		for _, k in ipairs(LIMB_KEYS) do
			if LM.limbs[k] then placeStretch(limbParts(k), target) end
		end
	end
end

local lastStatus = 0
local function limbStep(dt)
	if not LM.on then return end
	local char, root, h = LP.Character, rootPart(), hum()
	if not (char and root and h) then return end
	if LM.follow then
		local f = fingerNow()
		if f then LM.aim = worldAt(f.X, f.Y) end
	end
	if LM.stretch or LM.headLook then LM.target = aimPoint() end
	limbPlace()
	local head = char:FindFirstChild("Head")
	if head and (LM.headLook or LM.headFly) then
		local c = getCam()
		if LM.headFly then
			LM.headPos = LM.headPos or head.Position
			if not LM.prevWalk then LM.prevWalk = h.WalkSpeed end
			local look = c.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			local md = h.MoveDirection
			local f = flat.Magnitude > 0.01 and md:Dot(flat.Unit) or 0
			local vert = 0
			if UserInputService:IsKeyDown(Enum.KeyCode.E) or UserInputService:IsKeyDown(Enum.KeyCode.Space) then vert = vert + 1 end
			if UserInputService:IsKeyDown(Enum.KeyCode.Q) or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then vert = vert - 1 end
			LM.headPos = LM.headPos + (md * LM.flySpeed + Vector3.new(0, (look.Y * f + vert) * LM.flySpeed, 0)) * dt
			h.WalkSpeed = 0
			local at = LM.headLook and LM.target or (LM.headPos + look)
			if (at - LM.headPos).Magnitude < 0.1 then at = LM.headPos + look end
			setPart(head, CFrame.lookAt(LM.headPos, at))
			if c.CameraSubject ~= head then c.CameraSubject = head end
		else
			local m = motorFor(head)
			if m and m.Part0 then
				local rest = m.Part0.CFrame * m.C0 * m.C1:Inverse()
				local at = LM.target or (rest.Position + rest.LookVector)
				if (at - rest.Position).Magnitude < 0.1 then at = rest.Position + rest.LookVector end
				setPart(head, CFrame.lookAt(rest.Position, at))
			end
		end
	end
end

-- status line on the Limbs tab (finger / touch verdicts) so mobile aim problems can be read, not guessed
local function limbStatusStep()
	local lbl, pane = _RS.limbStatusLbl, _RS.limbsPane
	if not (lbl and pane and pane.Visible) then return end
	local t = os.clock()
	if t - lastStatus < 0.3 then return end
	lastStatus = t
	local f = fingerNow()
	local rp = rootPart()
	local d = (LM.aim and rp) and math.floor((LM.aim - rp.Position).Magnitude) or nil
	lbl.Text = ("finger %s | touches %d\nlast %s\naim %s | held %d"):format(
		f and ("%d,%d"):format(math.floor(f.X), math.floor(f.Y)) or "none",
		LM.touchSeen, LM.lastTouch or "-", d and (d .. " studs") or "nil",
		(function() local n = 0; for _ in pairs(held) do n = n + 1 end; return n end)())
end

---------------------------------------------------------------- limb mode API (also what stopAll calls)
function _RS.setLimbMode(on)
	on = on and true or false
	LM.on = on
	if not on then
		LM.stretch, LM.pole, LM.headLook, LM.headFly = false, false, false, false
		headRestore()
		if _RS.setPolePicking then _RS.setPolePicking(false) end
	end
	mirror(); limbSync(); syncLimbUI()
	_RS.say("Limb mode " .. (on and "on" or "off"))
end
function _RS.setStretch(on)
	on = on and true or false
	if on then LM.on = true; LM.pole = false end
	LM.stretch = on
	mirror(); limbSync(); syncLimbUI()
end
function _RS.setPoint(on)
	LM.point = on and true or false
	mirror(); syncLimbUI()
end
function _RS.setPole(on)
	on = on and true or false
	if on then LM.on = true; LM.stretch = false end
	LM.pole = on
	mirror(); limbSync(); syncLimbUI()
end
function _RS.clearPole()
	LM.pole = false
	LM.poleBase = nil
	_RS.poleBases = {}
	mirror(); limbSync(); syncLimbUI()
end
function _RS.setHeadLook(on)
	on = on and true or false
	if on then LM.on = true end
	LM.headLook = on
	if not on and not LM.headFly then headRestore() end
	limbSync(); syncLimbUI()
end
function _RS.setHeadFly(on)
	on = on and true or false
	if on then LM.on = true end
	LM.headFly = on
	if not on then headRestore() end
	limbSync(); syncLimbUI()
end
function _RS.setLimb(key, on)
	LM.limbs[key] = on and true or false
	limbSync(); syncLimbUI()
end
function _RS.setLimbOpt(key, on)
	LM[key] = on and true or false
	if (key == "clickAim" or key == "follow") and not LM.clickAim and not LM.follow then LM.aim = nil end
	syncLimbUI()
end
function _RS.placePoleAt(pos)
	local w = worldAt(pos.X, pos.Y)
	LM.poleBase = w
	_RS.poleBases[1] = w
	if _RS.polePicking and _RS.setPolePicking then _RS.setPolePicking(false) end
	syncLimbUI()
	_RS.say("Pole placed")
end
function _RS.placePoleHere()
	local r = rootPart()
	if not r then return end
	LM.poleBase = r.Position + r.CFrame.LookVector * 5 - Vector3.new(0, 2.5, 0)
	_RS.poleBases[1] = LM.poleBase
	_RS.say("Pole placed")
end

-- which touches count as "aim" touches
local function touchVerdict(i, gp)
	if uiTouches[i] then return "ui" end
	if ctx.isUiTouch and ctx.isUiTouch(i) then return "ui" end
	if gp and not LM.acceptBlocked then return "blocked" end
	if LM.ignoreCtrl then
		local vp = getCam().ViewportSize
		local pos = getPointerPosition(i)
		if pos.X < vp.X * 0.4 and pos.Y > vp.Y * 0.3 then return "stick" end
		if gp and pos.X > vp.X * 0.7 and pos.Y > vp.Y * 0.5 then return "jump" end
	end
	return "ok"
end

ctx.bind(RunService.Heartbeat, function(dt)
	safe("limbStep", limbStep, dt)
	safe("limbStatus", limbStatusStep)
end)
-- re-apply before physics too, so the state that replicates is not a gravity tick off the chain
ctx.bind(RunService.Stepped, function() safe("limbPlace", limbPlace) end)
ctx.bind(UserInputService.InputBegan, function(i, gp)
	safe("limbInput", function()
		local t = i.UserInputType
		if t == Enum.UserInputType.Touch then
			LM.touchSeen = LM.touchSeen + 1
			task.defer(function()
				local v = touchVerdict(i, gp)
				local pos = getPointerPosition(i)
				LM.lastTouch = ("gp=%s %s %d,%d"):format(tostring(gp), v, math.floor(pos.X), math.floor(pos.Y))
				if v == "ok" then
					LM.finger = i
					if LM.on and LM.clickAim then LM.aim = worldAt(pos.X, pos.Y) end
				end
			end)
			return
		end
		if gp then return end
		if i.KeyCode == Enum.KeyCode.X and LM.on then _RS.setStretch(not LM.stretch) end
		if t == Enum.UserInputType.MouseButton1 and LM.on and LM.clickAim then
			local p = getPointerPosition(i)
			LM.aim = worldAt(p.X, p.Y)
		end
	end)
end)
ctx.bind(UserInputService.InputEnded, function(i)
	uiTouches[i] = nil
	if i == LM.finger then LM.finger = nil end
end)
ctx.bind(LP.CharacterAdded, function()
	held, motorCache, origSize = {}, {}, {}
	LM.neckSet, LM.prevNeck, LM.prevWalk, LM.headPos = false, nil, nil, nil
	LM.on, LM.stretch, LM.pole, LM.headLook, LM.headFly = false, false, false, false, false
	LM.aim, LM.target, LM.finger = nil, nil, nil
	mirror(); syncLimbUI()
end)

local function limbShutdown()
	LM.on, LM.stretch, LM.pole, LM.headLook, LM.headFly = false, false, false, false, false
	pcall(headRestore)
	pcall(limbSync)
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

	_RS._notify = _nvL and _nvL.notify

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

		-- touches that start on the panel must never count as aim touches
		ctx.bind(_G._reanimPanel.InputBegan, function(i)
			if i.UserInputType == Enum.UserInputType.Touch then uiTouches[i] = true end
		end)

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

		-- Touch-friendly tab bar. Horizontal scroll: 8 tabs do not fit a phone-width panel.
		local TAB_Y = 98
		local TAB_H = IS_MOBILE and 38 or 34
		local TAB_NAMES = { "Global", "Custom", "Favs", "States", "Play", "Record", "Live", "Limbs" }
		local TAB_KEYS = { "global", "custom", "favs", "states", "play", "record", "live", "limbs" }
		local TAB_W = 56
		local tabBar = createInstance("ScrollingFrame", {
			Parent = _G._reanimPanel,
			Name = "Categories",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 16, 0, TAB_Y),
			Size = UDim2.new(1, -32, 0, TAB_H),
			CanvasSize = UDim2.new(0, #TAB_NAMES * TAB_W, 0, 0),
			ScrollBarThickness = 0,
			ScrollingDirection = Enum.ScrollingDirection.X,
			ElasticBehavior = Enum.ElasticBehavior.Never,
			ZIndex = 152,
		})
		_RS.tabBtns = {}

		for i, label in TAB_NAMES do
			local btn = createInstance("TextButton", {
				Parent = tabBar,
				Name = label,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Position = UDim2.new(0, TAB_W * (i - 1), 0, 0),
				Size = UDim2.new(0, TAB_W, 1, 0),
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
		_RS.paintTabs = function(tab)
			for i, key in ipairs(TAB_KEYS) do
				if _RS.tabBtns[i] then _RS.tabBtns[i].TextColor3 = (key == tab) and C.ACCENT or C.TEXT end
			end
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

		-- Limbs pane: stretch / pole / head, aim options, live status line
		local limbsPane = createInstance("ScrollingFrame", {
			Parent = _G._reanimPanel,
			Name = "Limbs",
			BackgroundColor3 = C.CARD,
			BackgroundTransparency = 0.6,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 16, 0, SEARCH_Y),
			Size = UDim2.new(1, -32, 1, -(SEARCH_Y + 64)),
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 3,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Visible = false,
			ZIndex = 152,
		})
		createInstance("UICorner", { Parent = limbsPane, CornerRadius = UDim.new(0, 10) })
		createInstance("UIListLayout", {
			Parent = limbsPane,
			Padding = UDim.new(0, 2),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
		})
		createInstance("UIPadding", { Parent = limbsPane, PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 10) })
		_RS.limbsPane = limbsPane

		local order = 0
		local function nextOrder() order = order + 1; return order end

		local function limbHeader(text)
			createInstance("TextLabel", {
				Parent = limbsPane,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -24, 0, 18),
				Font = Enum.Font.GothamBold,
				TextSize = 10,
				TextColor3 = C.DIM,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = text,
				LayoutOrder = nextOrder(),
				ZIndex = 154,
			})
		end
		local function limbSwitch(key, text, get, set)
			local row = createInstance("Frame", {
				Parent = limbsPane,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 36),
				LayoutOrder = nextOrder(),
				ZIndex = 154,
			})
			local lbl = createInstance("TextLabel", {
				Parent = row,
				BackgroundTransparency = 1,
				Position = UDim2.new(0, 14, 0, 0),
				Size = UDim2.new(1, -70, 1, 0),
				Font = Enum.Font.GothamSemibold,
				TextSize = 12,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextColor3 = C.TEXT,
				Text = text,
				ZIndex = 155,
			})
			local setSwitch = _nvMakeSliderSwitch(row, get(), 155)
			local hit = createInstance("TextButton", {
				Parent = row,
				Size = UDim2.new(1, 0, 1, 0),
				BackgroundTransparency = 1,
				Text = "",
				AutoButtonColor = false,
				ZIndex = 157,
			})
			local function paint(on)
				setSwitch(on, true)
				lbl.TextColor3 = on and C.ACCENT or C.TEXT
			end
			paint(get())
			_RS.limbUI[key] = paint
			connectTap(hit, function() safe("limbs:" .. key, set, not get()) end)
		end
		local function limbButton(text, fn)
			local b = createInstance("TextButton", {
				Parent = limbsPane,
				Size = UDim2.new(1, -24, 0, 32),
				BackgroundColor3 = C.CARD,
				BackgroundTransparency = 0.4,
				Font = Enum.Font.GothamBold,
				TextSize = 12,
				TextColor3 = C.TEXT,
				Text = text,
				AutoButtonColor = false,
				LayoutOrder = nextOrder(),
				ZIndex = 155,
			})
			createInstance("UICorner", { Parent = b, CornerRadius = UDim.new(0, 8) })
			connectTap(b, function() safe("limbs:" .. text, fn) end)
		end
		local function limbSlider(title, default, min, max, onChanged, fmt)
			local w = createInstance("Frame", {
				Parent = limbsPane,
				Size = UDim2.new(1, 0, 0, 60),
				BackgroundTransparency = 1,
				LayoutOrder = nextOrder(),
				ZIndex = 154,
			})
			if _G._nv_utilitySlider then
				_G._nv_utilitySlider(w, title, default, min, max, function(v) safe("limbs:" .. title, onChanged, v) end, fmt)
			end
		end

		_RS.limbStatusLbl = createInstance("TextLabel", {
			Parent = limbsPane,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -24, 0, 44),
			Font = Enum.Font.Code,
			TextSize = 10,
			TextColor3 = C.SUB,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextWrapped = true,
			Text = "finger none",
			LayoutOrder = nextOrder(),
			ZIndex = 154,
		})

		limbSwitch("master", "Limb mode", function() return LM.on end, function(v) _RS.setLimbMode(v) end)
		limbHeader("LIMBS")
		limbSwitch("ra", "Right arm", function() return LM.limbs.ra end, function(v) _RS.setLimb("ra", v) end)
		limbSwitch("la", "Left arm", function() return LM.limbs.la end, function(v) _RS.setLimb("la", v) end)
		limbSwitch("rl", "Right leg", function() return LM.limbs.rl end, function(v) _RS.setLimb("rl", v) end)
		limbSwitch("ll", "Left leg", function() return LM.limbs.ll end, function(v) _RS.setLimb("ll", v) end)
		limbHeader("MODES")
		limbSwitch("stretch", "Stretch to aim  (key X)", function() return LM.stretch end, function(v) _RS.setStretch(v) end)
		limbSwitch("point", "Point without stretching", function() return LM.point end, function(v) _RS.setPoint(v) end)
		limbSwitch("pole", "Pole", function() return LM.pole end, function(v) _RS.setPole(v) end)
		limbSwitch("polePick", "Tap the world to place pole", function() return _RS.polePicking == true end, function(v)
			if _RS.setPolePicking then _RS.setPolePicking(v) end
			syncLimbUI()
		end)
		limbButton("Place pole in front of me", function() _RS.placePoleHere() end)
		limbSwitch("headLook", "Head follows aim", function() return LM.headLook end, function(v) _RS.setHeadLook(v) end)
		limbSwitch("headFly", "Fly with head", function() return LM.headFly end, function(v) _RS.setHeadFly(v) end)
		limbHeader("AIM")
		limbSwitch("follow", "Follows finger  (mobile)", function() return LM.follow end, function(v) _RS.setLimbOpt("follow", v) end)
		limbSwitch("clickAim", "Click / tap to aim", function() return LM.clickAim end, function(v) _RS.setLimbOpt("clickAim", v) end)
		limbSwitch("infinite", "Infinite range", function() return LM.infinite end, function(v) _RS.setLimbOpt("infinite", v) end)
		limbSwitch("ignoreCtrl", "Ignore thumbstick / jump area", function() return LM.ignoreCtrl end, function(v) _RS.setLimbOpt("ignoreCtrl", v) end)
		limbSwitch("acceptBlocked", "Accept UI-blocked touches", function() return LM.acceptBlocked end, function(v) _RS.setLimbOpt("acceptBlocked", v) end)
		limbSlider("Max reach", LM.reach, 10, 150, function(v) LM.reach = v; mirror() end, function(v) return tostring(v) end)
		limbSlider("Pole height", LM.poleH, 4, 40, function(v) LM.poleH = v; mirror() end, function(v) return tostring(v) end)
		limbSlider("Head fly speed", LM.flySpeed, 5, 120, function(v) LM.flySpeed = v end, function(v) return tostring(v) end)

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
			local isLimbs = tab == "limbs"
			local isList = not isPlay and not isLive and not isLimbs
			_RS.reanimSearchCard.Visible = isList
			_RS.reanimScrollBox.Visible = isList
			_RS.playPane.Visible = isPlay
			_RS.livePane.Visible = isLive
			if _RS.limbsPane then _RS.limbsPane.Visible = isLimbs end
			if _RS.paintTabs then _RS.paintTabs(tab) end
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
			syncLimbUI()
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
		dlog("reanim._setup", errSetup)
		if _G._reanimPanel then pcall(function() _G._reanimPanel:Destroy() end) end
		_G._reanimPanel = nil
		_G._reanimSpeedPanel = nil
		return
	end
	local okLogic, errLogic = pcall(_logic)
	if not okLogic then
		warn("Novoline: reanim _logic failed:", errLogic)
		dlog("reanim._logic", errLogic)
	end
	pcall(function() _nvL.applyThemeTo(_G._reanimPanel) end)
	pcall(function() if _G._reanimSpeedPanel then _nvL.applyThemeTo(_G._reanimSpeedPanel) end end)
end

ctx.bind(RunService.Heartbeat, reStep)

local Reanim = {
	LIMBS = LIMBS,
	RE = RE,
	LM = LM,
	state = _RS,
	syncJoints = syncJoints,
	stopAll = stopAll,
	mount = mount,
}

ctx.reanim = Reanim
ctx.onCleanup(function()
	stopAll()
	limbShutdown()
end)
return Reanim

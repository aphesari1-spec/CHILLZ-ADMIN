-- Reanim module: joint sync, R15 recording/playback and limb mode for the CHILLZ "Reanimate" page.
-- The page (modules/pages.lua) only reads and writes RE.active / RE.recording / RE.playing, calls
-- stopAll() and shows LIMBS. RE is a live proxy: writing a flag runs the matching setter, so the
-- existing toggles drive everything without any UI change.
local ctx = ...
assert(type(ctx) == "table", "modules/reanim.lua expected context table")

local services = ctx.services or {}
local RunService = services.RunService or game:GetService("RunService")
local UserInputService = services.UserInputService or game:GetService("UserInputService")
local Players = services.Players or game:GetService("Players")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local LP = ctx.LP or Players.LocalPlayer
local IS_MOBILE = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

-- Shown on the page as "Limbs: ...". R15 parts grouped by limb.
local LIMBS = {
	"Head",
	"Torso",
	"Left Arm",
	"Right Arm",
	"Left Leg",
	"Right Leg",
}

local MAX_RECORD_SECONDS = 120

---------------------------------------------------------------- helpers
local errSeen = {}
local function dlog(tag, msg)
	local key = tag .. "|" .. tostring(msg)
	if errSeen[key] then return end
	errSeen[key] = true
	warn("[reanim] " .. tag .. ": " .. tostring(msg))
end
local function safe(tag, fn, ...)
	local ok, err = xpcall(fn, function(e) return debug.traceback(tostring(e), 2) end, ...)
	if not ok then dlog(tag, err) end
	return ok
end
local function notify(msg)
	if ctx.notify then pcall(ctx.notify, "Reanimate", msg, 2.5) end
end
local function hum()
	local c = LP.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function rootPart()
	local c = LP.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function isR15()
	local h = hum()
	return h ~= nil and h.RigType == Enum.HumanoidRigType.R15
end

-- Redraw the Reanimate page when state changed on its own (refused toggle, auto stop, respawn).
local function refreshPage()
	task.defer(function()
		local UI = ctx.ui
		if UI and UI.currentPage and UI.currentPage() == "reanim"
			and not (UI.isSearching and UI.isSearching()) and UI.refresh then
			pcall(UI.refresh)
		end
	end)
end

---------------------------------------------------------------- state
local st = {
	active = false,
	recording = false,
	playing = false,
	speed = 1,
}

local joints = {}       -- [Part1.Name] = Motor6D on the local character
local rec = nil         -- in-progress capture { start, frames }
local clip = nil        -- last saved recording { frames = { { t, j = { [name] = CFrame } } }, duration }
local pb = { t = 0, i = 1 }

local function collectJoints()
	joints = {}
	local char = LP.Character
	if not char then return joints end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("Motor6D") and d.Part0 and d.Part1 and d.Part1.Parent == char then
			joints[d.Part1.Name] = d
		end
	end
	return joints
end

local function resetTransforms()
	for _, m in pairs(joints) do
		if m.Parent then pcall(function() m.Transform = CFrame.identity end) end
	end
end

local function api(fnName, ...)
	local A = rawget(_G, "_reanimAPI")
	if type(A) == "table" and type(A[fnName]) == "function" then
		local args = { ... }
		pcall(function() A[fnName](unpack(args)) end)
	end
end

---------------------------------------------------------------- setters
local setActive, setRecording, setPlaying

function setRecording(on)
	if on then
		if st.recording then return true end
		if not LP.Character then notify("No character") return false end
		if not isR15() then notify("Recording needs an R15 character") return false end
		if st.playing then setPlaying(false) end
		if not st.active then setActive(true) end
		collectJoints()
		rec = { start = os.clock(), frames = {} }
		st.recording = true
		notify("Recording... turn it off to save")
		return true
	end
	if not st.recording then return true end
	st.recording = false
	local frames = rec and rec.frames or {}
	rec = nil
	if #frames >= 2 then
		clip = { frames = frames, duration = frames[#frames].t }
		notify(("Saved %.1fs (%d frames)"):format(clip.duration, #frames))
	else
		notify("Recording too short, nothing saved")
	end
	return true
end

function setPlaying(on)
	if on then
		if st.playing then return true end
		if st.recording then setRecording(false) end
		if not clip then notify("Record something first") return false end
		if not LP.Character then notify("No character") return false end
		if not st.active then setActive(true) end
		collectJoints()
		pb.t, pb.i = 0, 1
		st.playing = true
		return true
	end
	if not st.playing then return true end
	st.playing = false
	resetTransforms()
	return true
end

function setActive(on)
	if on == st.active then return true end
	if on then
		st.active = true
		collectJoints()
		if hum() and not isR15() then notify("Switch to R15 for best results") end
		api("reanimate", true)
		return true
	end
	setRecording(false)
	setPlaying(false)
	st.active = false
	api("stop_animation")
	api("reanimate", false)
	resetTransforms()
	return true
end

---------------------------------------------------------------- per-frame joint sync
-- Stepped runs after the Animator, so reading Transform captures the animated pose and
-- writing it overrides the animation for that frame.
local function capture()
	local t = os.clock() - rec.start
	if t > MAX_RECORD_SECONDS then
		setRecording(false)
		refreshPage()
		return
	end
	local f = {}
	for name, m in pairs(joints) do
		if m.Parent then f[name] = m.Transform end
	end
	rec.frames[#rec.frames + 1] = { t = t, j = f }
end

local function play(dt)
	local frames = clip and clip.frames
	if not frames or #frames < 2 or clip.duration <= 0 then return end
	pb.t = pb.t + dt * st.speed
	if pb.t >= clip.duration then
		pb.t = pb.t % clip.duration
		pb.i = 1
	end
	while frames[pb.i + 1] and frames[pb.i + 1].t <= pb.t do
		pb.i = pb.i + 1
	end
	local a, b = frames[pb.i], frames[pb.i + 1]
	local alpha = 0
	if b and b.t > a.t then alpha = math.clamp((pb.t - a.t) / (b.t - a.t), 0, 1) end
	for name, m in pairs(joints) do
		local ca = a.j[name]
		if ca and m.Parent then
			local cb = b and b.j[name]
			m.Transform = cb and ca:Lerp(cb, alpha) or ca
		end
	end
end

local function syncJoints(dt)
	if not st.active then return end
	if st.recording and rec then
		capture()
	elseif st.playing then
		play(dt or 1 / 60)
	end
end

ctx.bind(RunService.Stepped, function(_, dt)
	safe("syncJoints", syncJoints, dt)
end)

---------------------------------------------------------------- RE proxy (what the page toggles)
local SETTERS = {
	active = function(v) return setActive(v) end,
	recording = function(v) return setRecording(v) end,
	playing = function(v) return setPlaying(v) end,
}

local RE = setmetatable({}, {
	__index = function(_, k)
		return st[k]
	end,
	__newindex = function(_, k, v)
		local setter = SETTERS[k]
		if not setter then
			st[k] = v
			return
		end
		local want = v and true or false
		local before = { active = st.active, recording = st.recording, playing = st.playing }
		safe("RE." .. tostring(k), setter, want)
		-- The pressed toggle already animated to `want`; redraw only if the result differs or a
		-- neighbouring flag flipped as a side effect (e.g. Recording turns Active on).
		local changed = st[k] ~= want
		for name in pairs(SETTERS) do
			if name ~= k and before[name] ~= st[name] then changed = true end
		end
		if changed then refreshPage() end
	end,
})

---------------------------------------------------------------- limb mode (API only, no UI)
-- Stretch / pole / head control on the real character's Motor6Ds. Kept from the previous
-- module so other code can call it through ctx.reanim.limbs.
local LM = {
	on = false,
	limbs = { ra = true, la = false, rl = false, ll = false },
	stretch = false, point = false, pole = false,
	clickAim = false, follow = false, infinite = false,
	ignoreCtrl = true, acceptBlocked = false,
	reach = 60, poleH = 16, poleBase = nil,
	headLook = false, headFly = false, headPos = nil, flySpeed = 30,
	aim = nil, target = nil, finger = nil,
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

local function getCam() return Workspace.CurrentCamera end
local function rayParams()
	local p = RaycastParams.new()
	p.FilterDescendantsInstances = { LP.Character }
	p.FilterType = Enum.RaycastFilterType.Exclude
	return p
end
local function getPointerPosition(input)
	if input and input.UserInputType == Enum.UserInputType.Touch then
		local inset = GuiService:GetGuiInset()
		return Vector2.new(input.Position.X + inset.X, input.Position.Y + inset.Y)
	end
	return UserInputService:GetMouseLocation()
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
		if m:IsA("Motor6D") and m.Part1 == part then motorCache[part] = m return m end
	end
end
local function limbParts(key)
	local char = LP.Character
	if not char then return {} end
	local names = isR15() and LIMB_PARTS[key].r15 or LIMB_PARTS[key].r6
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

-- Disable exactly the Motor6Ds whose parts limb mode drives; re-enable and restore sizes otherwise.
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
		if m and not held[m] then m.Enabled = false held[m] = true end
	end
	local h = hum()
	local wantHead = (head and need[head]) and true or false
	if h and wantHead ~= LM.neckSet then
		LM.neckSet = wantHead
		if wantHead then LM.prevNeck = h.RequiresNeck h.RequiresNeck = false
		elseif LM.prevNeck ~= nil then h.RequiresNeck = LM.prevNeck LM.prevNeck = nil end
	end
end

local function setPart(p, cf)
	p.CFrame = cf
	p.AssemblyLinearVelocity = Vector3.zero
	p.AssemblyAngularVelocity = Vector3.zero
	p.CanCollide = false
end
local function worldAt(x, y)
	local ray = getCam():ViewportPointToRay(x, y)
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * (LM.infinite and 5000 or 500), rayParams())
	return hit and hit.Position or (ray.Origin + ray.Direction * (LM.infinite and 1000 or 80))
end
local function fingerNow()
	local f = LM.finger
	if not f then return nil end
	local s = f.UserInputState
	if s == Enum.UserInputState.End or s == Enum.UserInputState.Cancel then LM.finger = nil return nil end
	return getPointerPosition(f)
end
local function aimPoint()
	if (LM.clickAim or LM.follow) and LM.aim then return LM.aim end
	local pos = IS_MOBILE and (getCam().ViewportSize / 2) or UserInputService:GetMouseLocation()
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

local Limbs = {}
function Limbs.setLimbMode(on)
	LM.on = on and true or false
	if not LM.on then
		LM.stretch, LM.pole, LM.headLook, LM.headFly = false, false, false, false
		headRestore()
	end
	limbSync()
end
function Limbs.setStretch(on)
	on = on and true or false
	if on then LM.on = true LM.pole = false end
	LM.stretch = on
	limbSync()
end
function Limbs.setPoint(on) LM.point = on and true or false end
function Limbs.setPole(on)
	on = on and true or false
	if on then LM.on = true LM.stretch = false end
	LM.pole = on
	limbSync()
end
function Limbs.clearPole()
	LM.pole, LM.poleBase = false, nil
	limbSync()
end
function Limbs.setHeadLook(on)
	on = on and true or false
	if on then LM.on = true end
	LM.headLook = on
	if not on and not LM.headFly then headRestore() end
	limbSync()
end
function Limbs.setHeadFly(on)
	on = on and true or false
	if on then LM.on = true end
	LM.headFly = on
	if not on then headRestore() end
	limbSync()
end
function Limbs.setLimb(key, on)
	if LM.limbs[key] == nil then return end
	LM.limbs[key] = on and true or false
	limbSync()
end
function Limbs.setOption(key, on)
	LM[key] = on and true or false
	if not LM.clickAim and not LM.follow then LM.aim = nil end
end
function Limbs.setReach(v) LM.reach = math.clamp(tonumber(v) or LM.reach, 10, 150) end
function Limbs.setPoleHeight(v) LM.poleH = math.clamp(tonumber(v) or LM.poleH, 4, 40) end
function Limbs.setFlySpeed(v) LM.flySpeed = math.clamp(tonumber(v) or LM.flySpeed, 5, 120) end
function Limbs.placePoleHere()
	local r = rootPart()
	if r then LM.poleBase = r.Position + r.CFrame.LookVector * 5 - Vector3.new(0, 2.5, 0) end
end
function Limbs.placePoleAt(screenPos)
	LM.poleBase = worldAt(screenPos.X, screenPos.Y)
end

local function limbShutdown()
	LM.on, LM.stretch, LM.pole, LM.headLook, LM.headFly = false, false, false, false, false
	pcall(headRestore)
	pcall(limbSync)
end

ctx.bind(RunService.Heartbeat, function(dt) safe("limbStep", limbStep, dt) end)
-- re-apply before physics too, so the replicated state is not a gravity tick off the chain
ctx.bind(RunService.Stepped, function() safe("limbPlace", limbPlace) end)
ctx.bind(UserInputService.InputBegan, function(i, gp)
	if not LM.on then return end
	local t = i.UserInputType
	if t == Enum.UserInputType.Touch then
		if gp and not LM.acceptBlocked then return end
		if LM.ignoreCtrl then
			local vp, pos = getCam().ViewportSize, getPointerPosition(i)
			if pos.X < vp.X * 0.4 and pos.Y > vp.Y * 0.3 then return end
		end
		LM.finger = i
		if LM.clickAim then
			local p = getPointerPosition(i)
			LM.aim = worldAt(p.X, p.Y)
		end
		return
	end
	if gp then return end
	if i.KeyCode == Enum.KeyCode.X then Limbs.setStretch(not LM.stretch) end
	if t == Enum.UserInputType.MouseButton1 and LM.clickAim then
		local p = getPointerPosition(i)
		LM.aim = worldAt(p.X, p.Y)
	end
end)
ctx.bind(UserInputService.InputEnded, function(i)
	if i == LM.finger then LM.finger = nil end
end)

---------------------------------------------------------------- respawn / stop / cleanup
ctx.bind(LP.CharacterAdded, function()
	-- old character is gone: drop joint refs, end capture/playback, keep the saved clip
	local changed = st.recording or st.playing
	if st.recording then setRecording(false) end
	st.playing = false
	joints = {}
	held, motorCache, origSize = {}, {}, {}
	LM.neckSet, LM.prevNeck, LM.prevWalk, LM.headPos = false, nil, nil, nil
	LM.on, LM.stretch, LM.pole, LM.headLook, LM.headFly = false, false, false, false, false
	LM.aim, LM.target, LM.finger = nil, nil, nil
	if st.active then
		task.defer(function()
			local c = LP.Character
			if c then c:WaitForChild("Humanoid", 5) end
			collectJoints()
		end)
	end
	if changed then refreshPage() end
end)

local function stopAll()
	safe("stopAll", function()
		setPlaying(false)
		setRecording(false)
		setActive(false)
		limbShutdown()
	end)
end

local Reanim = {
	LIMBS = LIMBS,
	RE = RE,
	LM = LM,
	limbs = Limbs,
	state = st,
	syncJoints = syncJoints,
	stopAll = stopAll,
	setActive = setActive,
	setRecording = setRecording,
	setPlaying = setPlaying,
	hasRecording = function() return clip ~= nil end,
	getRecording = function() return clip end,
	clearRecording = function()
		setPlaying(false)
		clip = nil
		refreshPage()
	end,
	setSpeed = function(v) st.speed = math.clamp(tonumber(v) or 1, 0.1, 3) end,
}

ctx.reanim = Reanim
ctx.onCleanup(stopAll)
return Reanim

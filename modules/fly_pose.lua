-- Superhero flight pose for the main Fly command. The body tips forward and lies out flat, leans
-- into your movement, and the arms open out with a slight flutter. The default animation is turned
-- off while flying and restored when Fly stops.
-- The angles are hand-picked starting values, not measured on any rig. Check the direction of the
-- lean and the arm spread on your character and flip signs or values in POSE if needed.
local ctx = ...
assert(type(ctx) == "table", "modules/fly_pose.lua expected context table")

local RunService = ctx.services.RunService
local LP = ctx.LP

local POSE = {
	bodyPitch = -80, -- degrees: tips the body forward so it lies flat
	armSpread = 22, -- degrees: arms open out to the sides
	armFlutter = 3, -- degrees of arm flutter
	legFlutter = 4, -- degrees of leg flutter
	bankMax = 25, -- degrees of lean into sideways movement
	bankSpeed = 6, -- how quickly the lean follows your movement
	riseTime = 0.35, -- seconds to ease from standing into the flight pose
}

-- Motor6D names: R15 first, then R6.
local JOINTS = {
	root = { "Root", "RootJoint" },
	leftShoulder = { "LeftShoulder", "Left Shoulder" },
	rightShoulder = { "RightShoulder", "Right Shoulder" },
	leftHip = { "LeftHip", "Left Hip" },
	rightHip = { "RightHip", "Right Hip" },
}

local M = {}
local wanted = false -- true while Fly is on, even across respawns
local active = nil -- { char, hum, motors, animate, animateWas, elapsed, bank, conn }

local function findMotors(char)
	local found = {}
	for key, names in pairs(JOINTS) do
		for _, d in char:GetDescendants() do
			if d:IsA("Motor6D") and d.Part1 and table.find(names, d.Name) then
				found[key] = { motor = d, c0 = d.C0 }
				break
			end
		end
	end
	return found
end

local function teardown()
	local a = active
	if not a then
		return
	end
	active = nil
	if a.conn then
		a.conn:Disconnect()
	end
	for _, j in a.motors do
		if j.motor.Parent then
			j.motor.C0 = j.c0
		end
	end
	if a.animate and a.animate.Parent then
		a.animate.Disabled = a.animateWas
	end
end

local function step(a, dt)
	if LP.Character ~= a.char or not a.hum.Parent then
		teardown()
		if wanted and LP.Character then
			M.begin(LP.Character)
		end
		return
	end
	a.elapsed += dt

	-- Lean follows how far your movement goes sideways, measured against the camera's right.
	local lateral = 0
	local cam = workspace.CurrentCamera
	if cam then
		local right = cam.CFrame.RightVector
		local flatRight = Vector3.new(right.X, 0, right.Z)
		if flatRight.Magnitude > 1e-3 then
			lateral = a.hum.MoveDirection:Dot(flatRight.Unit)
		end
	end
	a.bank += (-lateral * POSE.bankMax - a.bank) * (1 - math.exp(-POSE.bankSpeed * dt))

	-- Ease from standing into the flight pose.
	local rise = math.clamp(a.elapsed / POSE.riseTime, 0, 1)
	rise = rise * rise * (3 - 2 * rise)

	local flutter = math.sin(a.elapsed * 4)
	local deltas = {
		root = CFrame.Angles(math.rad(POSE.bodyPitch), 0, math.rad(a.bank)),
		leftShoulder = CFrame.Angles(0, 0, math.rad(POSE.armSpread + POSE.armFlutter * flutter)),
		rightShoulder = CFrame.Angles(0, 0, -math.rad(POSE.armSpread + POSE.armFlutter * flutter)),
		leftHip = CFrame.Angles(math.rad(POSE.legFlutter * flutter), 0, 0),
		rightHip = CFrame.Angles(math.rad(POSE.legFlutter * flutter), 0, 0),
	}
	for key, j in a.motors do
		local delta = deltas[key]
		if delta and j.motor.Parent then
			j.motor.C0 = j.c0:Lerp(j.c0 * delta, rise)
		end
	end
end

function M.begin(char)
	teardown()
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then
		ctx.notify("Flight pose", "No Humanoid on your character, so the pose can't start.", 4)
		return
	end
	local motors = findMotors(char)
	if not motors.root then
		local names = {}
		for _, d in char:GetDescendants() do
			if d:IsA("Motor6D") then
				table.insert(names, d.Name)
			end
		end
		warn("[CHILLZ flight pose] no root joint. Motor6D names found: " .. table.concat(names, ", "))
		ctx.notify("Flight pose", "No root joint (Root / RootJoint) on your character, so the pose can't start.", 5)
		return
	end
	local animate = char:FindFirstChild("Animate")
	local a = {
		char = char,
		hum = hum,
		motors = motors,
		animate = animate,
		animateWas = animate and animate.Disabled or false,
		elapsed = 0,
		bank = 0,
	}
	if animate then
		animate.Disabled = true
	end
	local animator = hum:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do
			track:Stop(0.15)
		end
	end
	local failed = false
	a.conn = RunService.RenderStepped:Connect(function(dt)
		if failed then
			return
		end
		local ok, err = pcall(step, a, dt)
		if not ok then
			failed = true
			warn("[CHILLZ flight pose] stopped: " .. tostring(err))
			ctx.notify("Flight pose", "The pose stopped because of an error. Check the Output.", 4)
		end
	end)
	active = a
end

function M.start()
	wanted = true
	local char = LP.Character
	if char then
		M.begin(char)
	end
end

function M.stop()
	wanted = false
	teardown()
end

ctx.bind(LP.CharacterAdded, function(char)
	if wanted then
		task.spawn(function()
			char:WaitForChild("Humanoid", 5)
			if wanted and LP.Character == char then
				M.begin(char)
			end
		end)
	end
end)

ctx.onCleanup(M.stop)
ctx.flyPose = M
return M

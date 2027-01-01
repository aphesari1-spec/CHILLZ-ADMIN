-- file: WeldEngine.lua | executor: Potassium / UNC | purpose: zero-lag PhysicsRepRootPart character and ragdoll-limb weld engine
-- # PolyForm Strict License 1.0.0
-- Hyperion WeldEngine (c) 2026 xhy_perion (Hyperion).
-- Licensed under the PolyForm Strict License 1.0.0 (https://polyformproject.org/licenses/strict/1.0.0).
-- You may inspect and run this file when shared directly, not redistribute, sell, or embed it in other projects.

local okGe, GE = pcall(getgenv)
if not okGe or type(GE) ~= "table" then GE = _G end

if type(GE.__HYPERION_WELD_CLEANUP) == "function" then
    pcall(GE.__HYPERION_WELD_CLEANUP)
end

local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local TextChatService   = game:GetService("TextChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer

-- Cache executor functions once so per-frame callbacks avoid global table lookups.
local setHidden = typeof(sethiddenproperty) == "function" and sethiddenproperty or nil
local setSimRadius = typeof(setsimulationradius) == "function" and setsimulationradius or nil

local WeldEngine = {
    current = nil,
    pinned = nil,
    camAnchor = nil,
    limbOverride = nil,
    _anim = nil,
    _view = nil,
    _session = nil,
    _sessConns = {},
    _godConn = nil,
    _doAttach = nil,
}

WeldEngine.config = {
    noLagPin = true,
    povStream = true,
    ghostView = true,
    godMode = true,
    gapHold = 2.0,
    ragdollSettle = 1.2,
    streamInterval = 1.0,
    onNotify = nil,
}

local function notify(title, message, kind)
    local fn = WeldEngine.config.onNotify
    if type(fn) == "function" then
        pcall(fn, title, message, kind)
    end
end

local WELD_FPDH = workspace.FallenPartsDestroyHeight

-- =====================================================================
-- 1. POV streaming around camera / target
-- =====================================================================
-- While a weld pins our root in relative space, the real root sits near (0, 0, 0).
-- Under StreamingEnabled that causes the server to stream out the map and players
-- around the target we are actually looking at. This holds a local anchor part at
-- the camera, claims ReplicationFocus when nothing else owns it, and asks the
-- server to stream around the camera once per second.

local PovStream = { holds = {}, engaged = false, requests = 0 }
do
    local PS = PovStream
    local anchor, savedFocus, bubbleWas, lastReq, requesting, acc = nil, nil, nil, -math.huge, false, 0
    local FAR, BUBBLE_REACH, EVERY = 90, 400, 1

    local function bubbleCfg()
        local ok, c = pcall(function()
            return TextChatService:FindFirstChildOfClass("BubbleChatConfiguration")
        end)
        return ok and c or nil
    end

    local function wanted(cam)
        if WeldEngine.config.povStream == false then return false end
        if next(PS.holds) then return true end
        local c = LocalPlayer.Character
        local root = c and c:FindFirstChild("HumanoidRootPart")
        return root ~= nil and (cam.CFrame.Position - root.Position).Magnitude > FAR
    end

    local function engage()
        PS.engaged = true
        local cfg = bubbleCfg()
        if cfg then
            bubbleWas = cfg.MaxDistance
            if bubbleWas < BUBBLE_REACH then
                pcall(function() cfg.MaxDistance = BUBBLE_REACH end)
            end
        end
        anchor = Instance.new("Part")
        anchor.Name = "HyperionPovAnchor"
        anchor.Anchored = true
        anchor.CanCollide = false
        anchor.CanQuery = false
        anchor.CanTouch = false
        anchor.CastShadow = false
        anchor.Transparency = 1
        anchor.Size = Vector3.one
        anchor.Parent = workspace
        pcall(function() savedFocus = LocalPlayer.ReplicationFocus end)
    end

    local function disengage()
        PS.engaged = false
        if anchor then
            pcall(function()
                if LocalPlayer.ReplicationFocus == anchor then
                    LocalPlayer.ReplicationFocus = savedFocus
                end
            end)
            pcall(function() anchor:Destroy() end)
            anchor = nil
        end
        local cfg = bubbleCfg()
        if cfg and bubbleWas ~= nil then
            pcall(function() cfg.MaxDistance = bubbleWas end)
        end
        bubbleWas, savedFocus = nil, nil
    end

    function PS.hold(key) PS.holds[key] = true end
    function PS.release(key) PS.holds[key] = nil end

    local conn = RunService.Heartbeat:Connect(function(dt)
        acc = acc + dt
        if acc < 0.1 and not (PS.engaged and anchor) then return end
        acc = 0
        local cam = workspace.CurrentCamera
        if not cam then return end
        local want = wanted(cam)
        if want and not PS.engaged then
            engage()
        elseif not want and PS.engaged then
            disengage()
        end
        if not PS.engaged then return end

        local pos = cam.CFrame.Position
        if anchor then
            anchor.CFrame = CFrame.new(pos)
            pcall(function()
                -- Keep whatever focus weldTo set if it already claimed ReplicationFocus.
                if LocalPlayer.ReplicationFocus == nil then
                    LocalPlayer.ReplicationFocus = anchor
                end
            end)
        end
        if not requesting and os.clock() - lastReq >= EVERY then
            requesting, lastReq = true, os.clock()
            PS.requests = PS.requests + 1
            task.spawn(function()
                pcall(function() LocalPlayer:RequestStreamAroundAsync(pos, 1.5) end)
                requesting = false
            end)
        end
    end)

    function PS.destroy()
        if conn then conn:Disconnect(); conn = nil end
        PS.holds = {}
        disengage()
    end
end
WeldEngine.PovStream = PovStream

-- =====================================================================
-- 2. Core zero-lag body weld (PhysicsRepRootPart)
-- =====================================================================
-- When PhysicsRepRootPart is pointed at targetPart, Roblox replicates our root's
-- CFrame relative to targetPart (other clients render us at targetPart.CFrame * root.CFrame).
-- Writing a world CFrame while pinned applies targetPart's transform twice and puts us
-- hundreds of studs away on everyone else's screen, so we keep root.CFrame in relative
-- space and shift the local camera (plus an optional local ghost clone) to match.

local function weldTo(targetPart, getOffset)
    local char = LocalPlayer.Character
    if not char then return nil end

    -- Compatibility with reanimation setups where LocalPlayer.Character is a local puppet
    -- and the real server body lives in workspace[LocalPlayer.Name].
    do
        local rb = _G.__HYPERION_REANIM_ACTIVE == true and workspace:FindFirstChild(LocalPlayer.Name) or nil
        if rb and rb:IsA("Model") and rb ~= char and rb:FindFirstChildOfClass("Humanoid") and rb:FindFirstChild("HumanoidRootPart") then
            char = rb
        end
    end

    local root = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildWhichIsA("Humanoid")
    if not root or not hum then return nil end

    local function puppetNow()
        local c = LocalPlayer.Character
        if _G.__HYPERION_REANIM_ACTIVE == true and c and c ~= char and c.Parent and c:FindFirstChild("HumanoidRootPart") then
            return c
        end
        return nil
    end

    local saved = {}
    for _, v in ipairs(char:GetDescendants()) do
        if v:IsA("BasePart") then
            saved[v] = { CanCollide = v.CanCollide, Massless = v.Massless }
            -- Keep the root massive: a massless HumanoidRootPart stops acting as the
            -- assembly root and other players see us frozen at the last position.
            v.CanCollide = false
            v.Massless = (v ~= root)
        end
    end

    pcall(function()
        hum:SetStateEnabled(Enum.HumanoidStateType.Freefall, false)
        hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
        local st = hum:GetState()
        if st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.FallingDown then
            hum:ChangeState(Enum.HumanoidStateType.Running)
        end
    end)

    if setSimRadius then pcall(setSimRadius, 1e8, 1e8) end

    local origReplicationFocus, hadFocus = nil, false
    pcall(function()
        origReplicationFocus = LocalPlayer.ReplicationFocus
        hadFocus = true
        LocalPlayer.ReplicationFocus = targetPart
    end)

    local lastStream, streaming = 0, false
    local function streamAround(pos)
        if streaming or typeof(pos) ~= "Vector3" then return end
        streaming = true
        task.spawn(function()
            pcall(function() LocalPlayer:RequestStreamAroundAsync(pos, 1.5) end)
            streaming = false
        end)
    end
    streamAround(targetPart.Position)
    PovStream.hold("weld")

    -- If targetPart streams out at range while its character model stays, hold the
    -- relative pin for gapHold seconds before unpinning to wait at the model pivot.
    local tChar, tName = targetPart:FindFirstAncestorOfClass("Model"), targetPart.Name
    local gapHold = WeldEngine.config.gapHold or 2
    local lostAt = nil
    local rel = nil

    -- Ragdoll limb pin state: once InforagConstraint hinges have settled for 1.2s,
    -- pin every limb to targetPart too so ragdolled limbs do not trail behind.
    local limbOff, ragSince, jit, lastGoal = nil, nil, 0.002, nil
    local pins = {}

    local function liveOff(p, off)
        local ov = WeldEngine.limbOverride and WeldEngine.limbOverride(p.Name)
        if ov then return ov end
        local pup = puppetNow()
        local pr = pup and pup:FindFirstChild("HumanoidRootPart")
        local pp = pr and pup:FindFirstChild(p.Name)
        if pp and pp:IsA("BasePart") then return pr.CFrame:ToObjectSpace(pp.CFrame) end
        return off
    end

    local function ragdolled()
        return char:FindFirstChild("InforagConstraint", true) ~= nil
    end

    local function releaseLimbs()
        if not limbOff then return end
        for p, off in pairs(limbOff) do
            if p.Parent then
                -- Write world CFrame before clearing PhysicsRepRootPart so limbs do not
                -- snap to the world origin for a frame.
                pcall(function()
                    if lastGoal then p.CFrame = lastGoal * liveOff(p, off) end
                end)
                if setHidden then pcall(setHidden, p, "PhysicsRepRootPart", nil) end
                pcall(function()
                    p.AssemblyLinearVelocity = Vector3.zero
                    p.AssemblyAngularVelocity = Vector3.zero
                end)
            end
        end
        limbOff = nil
        for k in pairs(pins) do
            if k ~= root then pins[k] = nil end
        end
    end

    local function holdLimbs()
        local settle = WeldEngine.config.ragdollSettle or 1.2
        if not (WeldEngine.config.noLagPin ~= false and setHidden and rel) then
            if limbOff then releaseLimbs() end
            ragSince = nil
            return
        end
        if ragdolled() then
            ragSince = ragSince or os.clock()
        else
            ragSince = nil
        end
        if not (ragSince and os.clock() - ragSince >= settle) then
            if limbOff then releaseLimbs() end
            return
        end
        if not limbOff then
            limbOff = {}
            for _, d in ipairs(char:GetChildren()) do
                if d:IsA("BasePart") and d ~= root then
                    limbOff[d] = root.CFrame:ToObjectSpace(d.CFrame)
                end
            end
        end
        -- Alternating 0.002 stud nudge keeps held limbs awake in the physics replicator.
        jit = -jit
        for p, off in pairs(limbOff) do
            if p.Parent then
                pcall(setHidden, p, "PhysicsRepRootPart", targetPart)
                pcall(function()
                    pins[p] = true
                    p.CFrame = rel * liveOff(p, off) + Vector3.new(0, jit, 0)
                    p.AssemblyLinearVelocity = Vector3.zero
                    p.AssemblyAngularVelocity = Vector3.zero
                end)
            end
        end
    end

    local function hold()
        if not rel or not root.Parent then return end
        local pup = puppetNow()
        if pup then
            pins[root] = true
            WeldEngine.pinned = pins
            pcall(function()
                local pr = pup:FindFirstChild("HumanoidRootPart")
                if pr and targetPart.Parent then
                    pr.CFrame = targetPart.CFrame * rel
                    pr.AssemblyLinearVelocity = Vector3.zero
                    pr.AssemblyAngularVelocity = Vector3.zero
                end
            end)
        end
        pcall(function()
            root.CFrame = rel
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
        -- Physics clears PhysicsRepRootPart each step, so re-assert it before simulation
        -- and before render.
        if setHidden then pcall(setHidden, root, "PhysicsRepRootPart", targetPart) end
        pcall(holdLimbs)
    end

    -- Shift the camera right after Roblox's camera script instead of changing CameraSubject.
    -- Setting CameraSubject to the target broke network ownership in testing (observers saw
    -- our character 5 to 26 studs behind and frozen).
    local camName = "HyperionWeldCam" .. tostring(math.random(1, 1e9))
    local function camShift()
        if not rel or not targetPart.Parent or not root.Parent then return end
        if puppetNow() then return end
        pcall(function()
            local cam = workspace.CurrentCamera
            if not cam or cam.CameraType ~= Enum.CameraType.Custom then return end
            local anchor = WeldEngine.camAnchor and WeldEngine.camAnchor()
            cam.CFrame = cam.CFrame + ((anchor or (targetPart.CFrame * rel).Position) - root.Position)
        end)
    end
    pcall(function() RunService:BindToRenderStep(camName, Enum.RenderPriority.Camera.Value + 1, camShift) end)

    local weld, conn, preConn, renderConn = {}, nil, nil, nil
    local streamEvery = WeldEngine.config.streamInterval or 1.0

    conn = RunService.Heartbeat:Connect(function()
        if not char.Parent then weld:Destroy(); return end
        if not targetPart.Parent then
            if not (tChar and tChar.Parent) then weld:Destroy(); return end
            local again = tChar:FindFirstChild(tName) or tChar:FindFirstChild(tName, true)
            if again and again:IsA("BasePart") then
                targetPart = again
            else
                lostAt = lostAt or os.clock()
                local pv = tChar:GetPivot().Position
                if os.clock() - lostAt < gapHold or pv.Magnitude < 1 then
                    hold()
                else
                    rel = nil
                    if setHidden then pcall(setHidden, root, "PhysicsRepRootPart", root) end
                    pcall(function()
                        root.CFrame = CFrame.new(pv + Vector3.new(0, 3, 0))
                        root.AssemblyLinearVelocity = Vector3.zero
                        root.AssemblyAngularVelocity = Vector3.zero
                    end)
                end
                return
            end
        end
        lostAt = nil
        if os.clock() - lastStream > streamEvery then
            lastStream = os.clock()
            streamAround(targetPart.Position)
        end
        pcall(function()
            local off = getOffset()
            lastGoal = targetPart.CFrame * off
            rel = off
        end)
        hold()
        if setSimRadius then pcall(setSimRadius, 1e6, 1e6) end
    end)

    preConn = RunService.PreSimulation:Connect(hold)
    renderConn = RunService.PreRender:Connect(hold)

    function weld:Destroy()
        if conn then conn:Disconnect(); conn = nil end
        if preConn then preConn:Disconnect(); preConn = nil end
        if renderConn then renderConn:Disconnect(); renderConn = nil end
        pcall(function() RunService:UnbindFromRenderStep(camName) end)
        if WeldEngine.pinned == pins then WeldEngine.pinned = nil end
        PovStream.release("weld")
        pcall(function()
            if hadFocus and LocalPlayer then LocalPlayer.ReplicationFocus = origReplicationFocus end
        end)
        pcall(function()
            if root and root.Parent then
                pcall(releaseLimbs)
                -- Restore world CFrame before clearing PhysicsRepRootPart so we do not flash
                -- at the world origin on release.
                if rel and lastGoal then root.CFrame = lastGoal end
                rel = nil
                if setHidden then pcall(setHidden, root, "PhysicsRepRootPart", root) end
                root.AssemblyLinearVelocity = Vector3.zero
                root.AssemblyAngularVelocity = Vector3.zero
            end
            for part, props in pairs(saved) do
                if part and part.Parent then
                    part.CanCollide = props.CanCollide
                    part.Massless = props.Massless
                end
            end
        end)
        pcall(function()
            if hum and hum.Parent then
                hum:SetStateEnabled(Enum.HumanoidStateType.Freefall, true)
                hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
                hum.PlatformStand = false
                hum:ChangeState(Enum.HumanoidStateType.GettingUp)
            end
        end)
    end

    function weld:WorldPose()
        if rel and targetPart.Parent and not puppetNow() then
            return targetPart.CFrame * rel
        end
        return nil
    end

    return weld
end

-- =====================================================================
-- 3. Local ghost view (client-side only)
-- =====================================================================
-- Since the pinned real root sits near the origin, our own client renders our real body
-- there while everyone else sees us on the target. This builds a local clone at
-- weld:WorldPose() and copies Motor6D transforms each frame, hiding the real body locally.

local function weldView(weld)
    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (weld and root) then return nil end

    local ghost
    pcall(function()
        local arch = char.Archivable
        char.Archivable = true
        ghost = char:Clone()
        char.Archivable = arch
    end)
    if not ghost then return nil end

    ghost.Name = "HyperionWeldView"
    for _, d in ipairs(ghost:GetDescendants()) do
        if d:IsA("BaseScript") or d:IsA("Animator") or d:IsA("Sound") or d:IsA("ForceField")
            or d:IsA("Constraint") or d:IsA("BodyMover") or d:IsA("VectorForce") then
            pcall(function() d:Destroy() end)
        elseif d:IsA("BasePart") then
            d.Anchored = false
            d.CanCollide = false
            d.CanTouch = false
            d.CanQuery = false
            d.Massless = true
        end
    end

    local gRoot = ghost:FindFirstChild("HumanoidRootPart")
    local gHum = ghost:FindFirstChildOfClass("Humanoid")
    if not gRoot then ghost:Destroy(); return nil end
    gRoot.Anchored = true
    gRoot.Transparency = 1
    if gHum then
        pcall(function()
            gHum.EvaluateStateMachine = false
            gHum.RequiresNeck = false
            gHum.BreakJointsOnDeath = false
            gHum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        end)
    end

    -- Walk both trees side by side matching Name + ClassName (first unused) so duplicate
    -- accessory or limb names map cleanly.
    local motors, parts = {}, {}
    local function pair(r, g)
        local used = {}
        for _, rc in ipairs(r:GetChildren()) do
            for _, gc in ipairs(g:GetChildren()) do
                if not used[gc] and gc.Name == rc.Name and gc.ClassName == rc.ClassName then
                    used[gc] = true
                    if rc:IsA("Motor6D") then
                        motors[rc] = gc
                    elseif (rc:IsA("BasePart") or rc:IsA("Decal")) and rc ~= root then
                        parts[rc] = gc
                    end
                    pair(rc, gc)
                    break
                end
            end
        end
    end
    pair(char, ghost)

    local gHead = ghost:FindFirstChild("Head")
    local gParts = {}
    for _, d in ipairs(ghost:GetDescendants()) do
        if d:IsA("BasePart") then gParts[#gParts + 1] = d end
    end
    ghost.Parent = workspace

    local view, shown = {}, false
    local bindName = "HyperionWeldView" .. tostring(math.random(1, 1e9))

    local function show(on)
        if shown == on then return end
        shown = on
        if not on then
            for real, g in pairs(parts) do
                pcall(function()
                    g.LocalTransparencyModifier = 1
                    real.LocalTransparencyModifier = 0
                end)
            end
        end
    end

    local function step()
        local pose = WeldEngine.current == weld and char.Parent and weld:WorldPose()
        if not pose then show(false); return end
        show(true)
        if not view.streaming and os.clock() >= (view.nextStream or 0) then
            view.streaming, view.nextStream = true, os.clock() + 1
            local at = pose.Position
            task.spawn(function()
                pcall(function() LocalPlayer:RequestStreamAroundAsync(at) end)
                view.streaming = false
            end)
        end
        gRoot.CFrame = pose
        for real, g in pairs(motors) do g.Transform = real.Transform end
        local cam = workspace.CurrentCamera
        local firstPerson = cam and gHead and (cam.CFrame.Position - gHead.Position).Magnitude < 1.5
        for real, g in pairs(parts) do
            real.LocalTransparencyModifier = 1
            g.LocalTransparencyModifier = firstPerson and 1 or 0
        end
        -- Humanoid re-enables torso collision every frame, so strip it back off.
        for _, p in ipairs(gParts) do
            if p.CanCollide then p.CanCollide = false end
        end
    end

    pcall(function()
        RunService:BindToRenderStep(bindName, Enum.RenderPriority.Camera.Value + 2, function()
            pcall(step)
        end)
    end)

    function view:Destroy()
        pcall(function() RunService:UnbindFromRenderStep(bindName) end)
        for real in pairs(parts) do
            if real.Parent then pcall(function() real.LocalTransparencyModifier = 0 end) end
        end
        pcall(function() ghost:Destroy() end)
    end

    return view
end

-- =====================================================================
-- 4. Weld cleanup and damage immunity
-- =====================================================================

local function weldCleanNow()
    if WeldEngine._anim then pcall(function() WeldEngine._anim:Stop() end); WeldEngine._anim = nil end
    if WeldEngine._view then pcall(function() WeldEngine._view:Destroy() end); WeldEngine._view = nil end
    if WeldEngine.current then pcall(function() WeldEngine.current:Destroy() end); WeldEngine.current = nil end
    pcall(function() workspace.FallenPartsDestroyHeight = WELD_FPDH end)
end

local function weldApplyGod()
    if WeldEngine.config.godMode == false then return end
    local c = LocalPlayer.Character
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end)
    pcall(function() hum.BreakJointsOnDeath = false end)
    if WeldEngine._godConn then WeldEngine._godConn:Disconnect() end
    WeldEngine._godConn = RunService.Heartbeat:Connect(function()
        if hum and hum.Parent and hum.Health < hum.MaxHealth then
            pcall(function() hum.Health = hum.MaxHealth end)
        end
    end)
end

local function weldClearGod()
    if WeldEngine._godConn then WeldEngine._godConn:Disconnect(); WeldEngine._godConn = nil end
    local c = LocalPlayer.Character
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if hum then pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end) end
end

-- =====================================================================
-- 5. Ragdoll limb engine (server ragdoll + PhysicsRepRootPart pin)
-- =====================================================================
-- Triggers the game's ragdoll remote so the server swaps Motor6Ds for constraints,
-- then drives each limb on Heartbeat + PreSimulation + PreRender with zero velocity.
-- PlatformStand stays off and ragdoll state is read directly from the rig instead of
-- a client flag so respawns cannot desync the toggle.

local RagdollLimbEngine = {}
do
    local E = RagdollLimbEngine
    E.pinLimbs = true
    local active = nil
    local originalFPDH = workspace.FallenPartsDestroyHeight
    local R6_ORDER  = { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }
    local R15_ORDER = {
        "Head", "UpperTorso", "LowerTorso",
        "LeftUpperArm", "LeftLowerArm", "LeftHand",
        "RightUpperArm", "RightLowerArm", "RightHand",
        "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
        "RightUpperLeg", "RightLowerLeg", "RightFoot",
    }
    E.R6_ORDER, E.R15_ORDER = R6_ORDER, R15_ORDER

    local function findRagdoll()
        local eventRag = ReplicatedStorage:FindFirstChild("event_rag")
        if eventRag and eventRag:IsA("RemoteEvent") then
            return {
                ragdoll = function() pcall(function() eventRag:FireServer("Hinge") end) end,
                unragdoll = function() pcall(function() eventRag:FireServer("Hinge") end) end,
                hinge = true,
            }
        end
        local ragdoll = ReplicatedStorage:FindFirstChild("Ragdoll")
        local unrag = ReplicatedStorage:FindFirstChild("Unragdoll")
        if ragdoll and ragdoll:IsA("RemoteEvent") then
            return {
                ragdoll = function() pcall(function() ragdoll:FireServer("Ball") end) end,
                unragdoll = function() pcall(function() if unrag then unrag:FireServer() end end) end,
            }
        end
        return nil
    end
    function E.isAvailable() return findRagdoll() ~= nil end

    local function rigMotors(char)
        local list = {}
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("Motor6D") and not d:FindFirstAncestorOfClass("Accessory") then
                list[#list + 1] = d
            end
        end
        return list
    end

    local function isRagdolled(char)
        if not char then return false end
        for _, d in ipairs(char:GetDescendants()) do
            if (d:IsA("HingeConstraint") or d:IsA("BallSocketConstraint")) and d.Name == "InforagConstraint" then
                return true
            end
        end
        for _, m in ipairs(rigMotors(char)) do
            if m.Name == "Neck" or m.Name == "Waist" then
                return not m.Enabled
            end
        end
        return false
    end
    E.isRagdolled = isRagdolled

    local lastWant, lastAt = nil, -math.huge
    local function setRagdoll(rag, char, want)
        if lastWant ~= nil and os.clock() - lastAt < 2.5 then
            local t0 = os.clock()
            while os.clock() - t0 < 2.5 and isRagdolled(char) ~= lastWant do task.wait(0.05) end
        end
        if isRagdolled(char) == want then return true end
        if want then rag.ragdoll() else rag.unragdoll() end
        lastWant, lastAt = want, os.clock()
        local t0 = os.clock()
        while os.clock() - t0 < 2 and isRagdolled(char) ~= want do task.wait(0.05) end
        return isRagdolled(char) == want
    end

    function E.ragdollTo(char, want)
        local rag = findRagdoll()
        if not rag then return false end
        return setRagdoll(rag, char, want)
    end

    local function collectParts(char)
        local hum = char:FindFirstChildWhichIsA("Humanoid")
        local order = (hum and hum.RigType == Enum.HumanoidRigType.R15) and R15_ORDER or R6_ORDER
        local parts = {}
        for _, name in ipairs(order) do
            local p = char:FindFirstChild(name)
            if p and p:IsA("BasePart") then parts[#parts + 1] = p end
        end
        return parts
    end

    local function soften(st, p)
        if not p then return end
        if st.orig[p] == nil then st.orig[p] = { cc = p.CanCollide, ml = p.Massless } end
        pcall(function() p.CanCollide = false; p.Massless = true; p.Anchored = false end)
    end

    local neckWas = setmetatable({}, { __mode = "k" })
    local function bind(a, char)
        local st = a.st
        st.char = char
        st.hum = char:FindFirstChildWhichIsA("Humanoid")
        st.hrp = char:FindFirstChild("HumanoidRootPart")
        st.motors = rigMotors(char)
        if st.hum then
            if neckWas[st.hum] == nil then neckWas[st.hum] = st.hum.RequiresNeck end
            pcall(function() st.hum.RequiresNeck = false end)
        end
        setRagdoll(a.rag, char, true)
        st.parts = collectParts(char)
        for _, p in ipairs(st.parts) do soften(st, p) end
        soften(st, st.hrp)
    end

    function E.stop()
        local a = active
        active = nil
        WeldEngine.camAnchor = nil
        pcall(function() workspace.FallenPartsDestroyHeight = originalFPDH end)
        if not a then return end
        a.alive = false
        PovStream.release("limbs")
        for _, k in ipairs({ "conn", "preConn", "renderConn", "softenConn" }) do
            if a[k] then pcall(function() a[k]:Disconnect() end) end
        end
        local st = a.st
        if a.pinRoot and a.unpin then pcall(a.unpin) end
        if a.view then pcall(function() a.view:Destroy() end); a.view = nil end
        for p, o in pairs(st.orig) do
            if p.Parent then pcall(function() p.CanCollide = o.cc; p.Massless = o.ml end) end
        end
        local c = LocalPlayer.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        if r then pcall(function() r.Massless = false; r.AssemblyLinearVelocity = Vector3.zero end) end
        if a.rag and c and isRagdolled(c) then
            a.rag.unragdoll()
            lastWant, lastAt = false, os.clock()
        end
        local hum = c and c:FindFirstChildWhichIsA("Humanoid")
        if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end) end
        if hum and neckWas[hum] ~= nil then
            task.spawn(function()
                local t0 = os.clock()
                while os.clock() - t0 < 4 and c and c.Parent and isRagdolled(c) and not active do
                    task.wait(0.1)
                end
                if not active and hum.Parent and c and not isRagdolled(c) then
                    pcall(function() hum.RequiresNeck = neckWas[hum] end)
                    neckWas[hum] = nil
                end
            end)
        end
    end

    function E.isActive() return active ~= nil end

    local function makeView(a)
        local st = a.st
        local char, hrp = st.char, st.hrp
        if not (char and hrp) then return nil end
        local ghost
        pcall(function()
            local arch = char.Archivable
            char.Archivable = true
            ghost = char:Clone()
            char.Archivable = arch
        end)
        if not ghost then return nil end
        ghost.Name = "HyperionLimbView"
        for _, d in ipairs(ghost:GetDescendants()) do
            if d:IsA("BaseScript") or d:IsA("Humanoid") or d:IsA("Animator") or d:IsA("Sound")
                or d:IsA("ForceField") or d:IsA("Motor6D") or d:IsA("Constraint")
                or d:IsA("BodyMover") or d:IsA("VectorForce") then
                pcall(function() d:Destroy() end)
            end
        end
        local gRoot = ghost:FindFirstChild("HumanoidRootPart")
        local pairsRd, limbGhost = {}, {}
        local function pair(r, g)
            local used = {}
            for _, rc in ipairs(r:GetChildren()) do
                for _, gc in ipairs(g:GetChildren()) do
                    if not used[gc] and gc.Name == rc.Name and gc.ClassName == rc.ClassName then
                        used[gc] = true
                        if (rc:IsA("BasePart") or rc:IsA("Decal")) and rc ~= hrp then
                            pairsRd[rc] = gc
                        end
                        pair(rc, gc)
                        break
                    end
                end
            end
        end
        pair(char, ghost)
        for i, p in ipairs(st.parts) do limbGhost[i] = pairsRd[p] end
        for _, d in ipairs(ghost:GetDescendants()) do
            if d:IsA("BasePart") then
                d.CanCollide = false; d.CanTouch = false; d.CanQuery = false; d.Massless = true
                d.Anchored = false
            end
        end
        for _, g in pairs(limbGhost) do g.Anchored = true end
        if gRoot then gRoot.Anchored = true; gRoot.Transparency = 1 end
        ghost.Parent = workspace

        local view, shown = {}, false
        local headGhost = ghost:FindFirstChild("Head")
        local function show(on)
            if shown == on then return end
            shown = on
            if not on then
                for real, g in pairs(pairsRd) do
                    pcall(function() g.LocalTransparencyModifier = 1; real.LocalTransparencyModifier = 0 end)
                end
            end
        end

        local idc = tostring(math.random(1, 1e9))
        local camName, viewName = "HyperionLimbCam" .. idc, "HyperionLimbView" .. idc

        local function shiftOf()
            local pr = a.pinRoot
            if not (a.alive and pr and pr.Parent and a.hrpPinned and hrp.Parent) then return nil end
            local anchor = WeldEngine.camAnchor and WeldEngine.camAnchor()
            return (anchor or (pr.CFrame * hrp.CFrame).Position) - hrp.Position
        end

        pcall(function()
            RunService:BindToRenderStep(camName, Enum.RenderPriority.Camera.Value + 1, function()
                local d = shiftOf()
                if not d then return end
                local cam = workspace.CurrentCamera
                if not cam or cam.CameraType ~= Enum.CameraType.Custom then return end
                cam.CFrame = cam.CFrame + d
            end)
        end)

        pcall(function()
            RunService:BindToRenderStep(viewName, Enum.RenderPriority.Camera.Value + 2, function()
                pcall(function()
                    local pr, rels = a.pinRoot, a.rels
                    if not (a.alive and pr and pr.Parent and rels and a.hrpPinned) then show(false); return end
                    show(true)
                    local rc = pr.CFrame
                    for i, g in pairs(limbGhost) do
                        local rel = rels[i]
                        if rel and g.Parent then g.CFrame = rc * rel end
                    end
                    if gRoot then gRoot.CFrame = rc * hrp.CFrame end
                    local cam = workspace.CurrentCamera
                    local firstPerson = cam and headGhost and (cam.CFrame.Position - headGhost.Position).Magnitude < 1.5
                    for real, g in pairs(pairsRd) do
                        real.LocalTransparencyModifier = 1
                        g.LocalTransparencyModifier = firstPerson and 1 or 0
                    end
                end)
            end)
        end)

        function view:Destroy()
            pcall(function() RunService:UnbindFromRenderStep(camName) end)
            pcall(function() RunService:UnbindFromRenderStep(viewName) end)
            for real in pairs(pairsRd) do
                if real.Parent then pcall(function() real.LocalTransparencyModifier = 0 end) end
            end
            pcall(function() ghost:Destroy() end)
        end
        return view
    end

    local BUILD = { fast = { span = 1.4, travel = 0.5 }, slow = { span = 4.5, travel = 1.1 } }
    E.BUILD = BUILD

    local function makeTransition(a, opts)
        local B = opts and opts.build and BUILD[opts.build]
        if not B or not a.st.parts then return nil end
        local from = {}
        for i, p in ipairs(a.st.parts) do from[i] = (a.worldCFs and a.worldCFs[i]) or p.CFrame end
        local T = os.clock() + 0.2
        return { from = from, parts = a.st.parts, T = T, B = B, N = math.max(#from, 1), done = T + B.span + B.travel }
    end

    local function applyTransition(tr, out, parts)
        if parts ~= tr.parts then return true end
        local now = os.clock()
        if now >= tr.done then return true end
        for i = 1, #parts do
            local to, from = out[i], tr.from[i]
            if to and from then
                local x = (now - (tr.T + ((i - 1) / tr.N) * tr.B.span)) / tr.B.travel
                if x <= 0 then
                    out[i] = from
                elseif x < 1 then
                    local e = x * x * x * (x * (x * 6 - 15) + 10)
                    local d = (to.Position - from.Position).Magnitude
                    out[i] = from:Lerp(to, e) + Vector3.new(0, math.sin(math.pi * e) * math.min(5, d * 0.25), 0)
                end
            end
        end
        return false
    end

    -- solveFn(tRoot, parts, n) -> array of n world CFrames matching the rig order.
    -- opts: build = "fast"|"slow", world = true (disable pinning), rootCF = fn -> CFrame.
    function E.start(targetCharProvider, solveFn, opts)
        E.stop()
        opts = opts or {}
        local rag = findRagdoll()
        if not rag then return nil end
        local char = LocalPlayer.Character
        if not (char and char:FindFirstChildWhichIsA("Humanoid") and char:FindFirstChild("HumanoidRootPart")) then
            return nil
        end
        local a = { alive = true, rag = rag, st = { orig = {} }, provider = targetCharProvider, solveFn = solveFn, opts = opts }
        active = a
        PovStream.hold("limbs")
        bind(a, char)
        if active ~= a then return a end
        a.trans = makeTransition(a, opts)
        pcall(function() workspace.FallenPartsDestroyHeight = -math.huge end)
        a.softenConn = char.DescendantAdded:Connect(function(d)
            task.defer(function()
                if a.alive and d:IsA("BasePart") then soften(a.st, d) end
            end)
        end)

        local cfs, rootCF, rels, pinRoots = nil, nil, nil, nil
        local function unpin()
            local w = a.worldCFs
            for i, p in ipairs(a.st.parts or {}) do
                if p.Parent then
                    if w and w[i] then pcall(function() p.CFrame = w[i] end) end
                    if setHidden then pcall(setHidden, p, "PhysicsRepRootPart", nil) end
                end
            end
            local hrp = a.st.hrp
            if a.hrpPinned and hrp and hrp.Parent then
                if rootCF then pcall(function() hrp.CFrame = rootCF end) end
                if setHidden then pcall(setHidden, hrp, "PhysicsRepRootPart", nil) end
            end
            a.hrpPinned, a.hrpRoot, a.hrpRef = nil, nil, nil
            a.pinRoot, rels, pinRoots, a.rels = nil, nil, nil, nil
        end
        a.unpin = unpin

        local function apply()
            if not a.alive or not cfs then return end
            local parts = a.st.parts
            local pinned = a.pinRoot and rels and pinRoots
            for i = 1, #parts do
                local cf, p = cfs[i], parts[i]
                if cf and p.Parent then
                    local pRoot = pinned and pinRoots[i]
                    if pRoot and pRoot.Parent and rels[i] and setHidden then
                        pcall(setHidden, p, "PhysicsRepRootPart", pRoot)
                        p.CFrame = (a.jit and a.jit ~= 0) and (rels[i] + Vector3.new(0, a.jit, 0)) or rels[i]
                    else
                        p.CFrame = cf
                    end
                    p.AssemblyLinearVelocity = Vector3.zero
                    p.AssemblyAngularVelocity = Vector3.zero
                end
            end
            local hrp = a.st.hrp
            if rootCF and hrp and hrp.Parent then
                if pinned and a.hrpRoot and a.hrpRoot.Parent and a.hrpRef and setHidden then
                    pcall(setHidden, hrp, "PhysicsRepRootPart", a.hrpRoot)
                    hrp.CFrame = a.hrpRef:ToObjectSpace(rootCF)
                    a.hrpPinned = true
                else
                    if a.hrpPinned and setHidden then
                        pcall(setHidden, hrp, "PhysicsRepRootPart", nil)
                        a.hrpPinned = nil
                    end
                    hrp.CFrame = rootCF
                end
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end
        end

        a.conn = RunService.Heartbeat:Connect(function()
            if not a.alive then E.stop(); return end
            local cChar = LocalPlayer.Character
            if not cChar or not cChar.Parent then return end
            local curHrp = cChar:FindFirstChild("HumanoidRootPart")
            if not a.rebinding and (cChar ~= a.st.char or (curHrp and curHrp ~= a.st.hrp)) then
                a.rebinding = true
                cfs, rels, pinRoots, a.pinRoot, a.worldCFs, a.rels = nil, nil, nil, nil, nil, nil
                a.ownSince, a.hingeSince = nil, nil
                if a.view then pcall(function() a.view:Destroy() end); a.view = nil end
                task.spawn(function()
                    if a.alive then bind(a, cChar) end
                    a.rebinding = false
                end)
                return
            end
            if a.rebinding then return end

            -- Watchdog: if a previous unragdoll toggle landed late and removed hinges,
            -- re-fire ragdoll after 1.5s.
            if os.clock() - (a.wdAt or 0) > 0.5 then
                a.wdAt = os.clock()
                local hinged = cChar:FindFirstChild("InforagConstraint", true) ~= nil
                if hinged then a.hingeSince = a.hingeSince or os.clock() else a.hingeSince = nil end
                if hinged then
                    a.sawHinges, a.lostAt = true, nil
                elseif a.sawHinges or a.rag.hinge then
                    a.lostAt = a.lostAt or os.clock()
                    if os.clock() - a.lostAt > 1.5 and os.clock() - lastAt > 2.5 then
                        a.rag.ragdoll()
                        lastWant, lastAt, a.lostAt = true, os.clock(), nil
                    end
                end
            end

            for _, m in ipairs(a.st.motors) do
                if m.Enabled and m.Parent then pcall(function() m.Enabled = false end) end
            end

            local tChar = a.provider()
            if not tChar or not tChar.Parent then return end
            local tRoot = tChar:FindFirstChild("HumanoidRootPart") or tChar:FindFirstChild("Torso") or tChar:FindFirstChild("UpperTorso")
            if not tRoot then return end
            local parts = a.st.parts
            local n = #parts
            if n == 0 then return end

            -- Wait until the server ragdoll settles before setting PhysicsRepRootPart,
            -- otherwise observers that receive the pin while a limb is still jointed ignore it.
            local pinEnabled = E.pinLimbs and (WeldEngine.config.noLagPin ~= false)
            local wantPin = pinEnabled and setHidden ~= nil and tChar ~= cChar and tRoot.Name == "HumanoidRootPart" and not (opts.world or opts.rootCF)
            if wantPin then
                local own = true
                for i = 1, n do
                    local p = parts[i]
                    local r = p.Parent and p.AssemblyRootPart
                    if r and r ~= p and not (r.Parent and r.Parent:IsA("Tool")) then
                        own = false
                        break
                    end
                end
                if own then a.ownSince = a.ownSince or os.clock() else a.ownSince = nil end
                local since = (a.rag and a.rag.hinge) and a.hingeSince or a.ownSince
                local settle = WeldEngine.config.ragdollSettle or 1.2
                wantPin = own and since ~= nil and os.clock() - since >= settle
            end
            if a.pinRoot and not wantPin then unpin() end

            local out = a.solveFn(tRoot, parts, n)
            if not out then return end
            if a.trans then
                local okT, fin = pcall(applyTransition, a.trans, out, parts)
                if not okT or fin then a.trans = nil end
            end
            cfs = out
            a.worldCFs = out
            a.jit = (a.jit == 0.002) and -0.002 or 0.002
            if wantPin then
                local r, roots = {}, {}
                local rc = tRoot.CFrame
                for i = 1, n do
                    if out[i] then roots[i], r[i] = tRoot, rc:ToObjectSpace(out[i]) end
                end
                rels, pinRoots, a.pinRoot, a.rels = r, roots, tRoot, r
                a.hrpRoot, a.hrpRef = tRoot, rc
                if not a.view and WeldEngine.config.ghostView ~= false then
                    a.view = makeView(a)
                end
            end
            if opts.rootCF then
                rootCF = opts.rootCF()
            else
                local sum, k = Vector3.zero, 0
                for i = 1, n do
                    if out[i] then sum = sum + out[i].Position; k = k + 1 end
                end
                rootCF = (k > 0) and CFrame.new(sum / k) or nil
            end
            apply()
        end)

        a.preConn = RunService.PreSimulation:Connect(apply)
        a.renderConn = RunService.PreRender:Connect(apply)
        return a
    end
end
WeldEngine.RagdollEngine = RagdollLimbEngine

-- =====================================================================
-- 6. Formation patterns and rig rest pose
-- =====================================================================

WeldEngine.Patterns = { orbit = {}, spiral = {} }
do
    local P = WeldEngine.Patterns
    local PI2, PI = math.pi * 2, math.pi
    local sin, cos, abs, sqrt = math.sin, math.cos, math.abs, math.sqrt
    local GOLD = PI * (3 - sqrt(5))
    local function ease(x) return x * x * (3 - 2 * x) end
    local function climb(t, span) return (sin(t) * 0.5 + 0.5) * span - span * 0.5 end
    local O, S = P.orbit, P.spiral

    P.orbit_names = {
        [0] = "Halo", "Aurora", "Double Helix", "Atom", "Galaxy", "Vortex Cone", "Lemniscate",
        "Sphere Shell", "Layered Rings", "Rose", "Wave Ring", "Saturn", "Infinity 3D",
        "Electron Cloud", "Ferris Wheel", "Cascade", "Tornado", "Heart Pulse", "Comet",
        "Mobius", "Bloom",
    }
    P.spiral_names = {
        "Ascend", "Cone Vortex", "DNA Ladder", "Logarithmic", "Funnel Tornado",
        "Golden Phyllotaxis", "Spring", "Whirlpool", "Wavy Ribbon", "Droplet", "Twister",
        "Wide Helix", "Corkscrew", "Fountain", "Counter Layers", "Spire", "Coil",
        "Bloom Up", "Wave Column", "Nautilus",
    }

    O[0] = function(t, i, c, R) local a = t * 0.6 + (i - 1) / c * PI2; return Vector3.new(cos(a) * R, 0, sin(a) * R) end
    O[1] = function(t, i, c, R) local f = (i - 1) / c; local a = t * 0.6 + f * PI2; return Vector3.new(cos(a) * R, sin(t * 1.4 + f * PI2 * 2) * 2.6, sin(a) * R) end
    O[2] = function(t, i, c, R) local strand = (i % 2 == 0) and 0 or PI; local a = t * 0.7 + (i - 1) / c * PI2; return Vector3.new(cos(a) * R, sin(a * 2 + strand) * (R * 0.45), sin(a) * R) end
    O[3] = function(t, i, c, R)
        local plane = (i - 1) % 3
        local gi = math.floor((i - 1) / 3); local gt = math.max(math.ceil(c / 3), 1)
        local a = t * 0.8 + gi / gt * PI2
        local x, y = cos(a) * R, sin(a) * R
        if plane == 0 then return Vector3.new(x, y, 0)
        elseif plane == 1 then return Vector3.new(x, y * 0.5, y * 0.866)
        else return Vector3.new(x, -y * 0.5, y * 0.866) end
    end
    O[4] = function(t, i, c, R)
        local arms = math.max(2, math.min(4, math.ceil(c / 4)))
        local arm = (i - 1) % arms; local k = math.floor((i - 1) / arms)
        local steps = math.max(math.ceil(c / arms), 1)
        local frac = k / steps
        local dist = (0.3 + frac) * R
        local a = arm / arms * PI2 + frac * 2.2 + t * 0.45
        return Vector3.new(cos(a) * dist, sin(t * 0.8 + i) * 1.2, sin(a) * dist)
    end
    O[5] = function(t, i, c, R) local f = (i - 1) / c; local y = f * 18 - 9; local coneR = 2.5 + ease(f) * R; local a = t * 0.9 + f * PI2; return Vector3.new(cos(a) * coneR, y, sin(a) * coneR) end
    O[6] = function(t, i, c, R) local a = t * 0.55 + (i - 1) / c * PI2; local d = 1 + sin(a) * sin(a); return Vector3.new(R * cos(a) / d, sin(a * 2) * 2.2, R * sin(a) * cos(a) / d) end
    O[7] = function(t, i, c, R)
        R = R * 0.9
        local y = 1 - (i - 0.5) / c * 2
        local rad = sqrt(math.max(0, 1 - y * y))
        local a = GOLD * i + t * 0.6
        return Vector3.new(cos(a) * rad * R, y * R, sin(a) * rad * R)
    end
    O[8] = function(t, i, c, R)
        local rings = math.max(2, math.min(4, math.ceil(c / 4)))
        local ring = (i - 1) % rings; local k = math.floor((i - 1) / rings)
        local per = math.max(math.ceil(c / rings), 1)
        local a = t * 0.7 + k / per * PI2
        local y = (ring / (rings - 1 < 1 and 1 or rings - 1) - 0.5) * 12
        return Vector3.new(cos(a) * R, y, sin(a) * R)
    end
    O[9] = function(t, i, c, R) local a = t * 0.5 + (i - 1) / c * PI2; local rr = R * abs(cos(2.5 * a)); return Vector3.new(cos(a) * rr, sin(a * 3) * 2, sin(a) * rr) end
    O[10] = function(t, i, c, R) local f = (i - 1) / c; local a = t * 0.6 + f * PI2; return Vector3.new(cos(a) * R, sin(f * PI2 * 3 - t * 1.6) * 3.2, sin(a) * R) end
    O[11] = function(t, i, c, R)
        local a = t * 0.6 + (i - 1) / c * PI2
        local tilt = sin(t * 0.5) * 0.4
        local x, z = cos(a) * R, sin(a) * R
        return Vector3.new(x, z * sin(tilt) + sin(a * 3) * 0.8, z * cos(tilt))
    end
    O[12] = function(t, i, c, R) local a = t * 0.5 + (i - 1) / c * PI2; return Vector3.new(sin(a) * R, sin(a * 2) * (R * 0.4), cos(a) * R * cos(a * 0.5)) end
    O[13] = function(t, i, c, R)
        R = R * 0.9
        local y = 1 - (i - 0.5) / c * 2; local rad = sqrt(math.max(0, 1 - y * y))
        local a = GOLD * i + t * 0.9 + sin(t * 0.4 + i) * 0.3
        return Vector3.new(cos(a) * rad * R, y * R + sin(t + i) * 0.6, sin(a) * rad * R)
    end
    O[14] = function(t, i, c, R) local a = t * 0.6 + (i - 1) / c * PI2; return Vector3.new(0, sin(a) * R, cos(a) * R) end
    O[15] = function(t, i, c, R)
        local f = (i - 1) / c; local a = t * 0.7 + f * PI2
        local y = f * 14 - 7 + sin(a * 2) * 1.5
        local br = R + sin(t * 1.2 + f * PI2) * 2
        return Vector3.new(cos(a) * br, y, sin(a) * br)
    end
    O[16] = function(t, i, c, R) local f = (i - 1) / c; local y = f * 24 - 12; local fr = R * (0.25 + ease(f) * 0.85); local a = t * 1.6 + f * PI2 * 2; return Vector3.new(cos(a) * fr, y, sin(a) * fr) end
    O[17] = function(t, i, c, R) local a = t * 0.6 + (i - 1) / c * PI2; local beat = 1 + abs(sin(t * 2.5)) * 0.35; return Vector3.new(cos(a) * R * beat, sin(t * 1.5 + i) * 1.6, sin(a) * R * beat) end
    O[18] = function(t, i, c, R) local a = t * 0.6 + (i - 1) / c * PI2; return Vector3.new(cos(a) * R * 1.5, sin(a * 2) * 1.8, sin(a) * R * 0.55) end
    O[19] = function(t, i, c, R)
        local a = t * 0.6 + (i - 1) / c * PI2; local tw = a * 0.5 + t * 0.2
        local flat = sin(a) * R
        return Vector3.new(cos(a) * R, flat * sin(tw), flat * cos(tw))
    end
    O[20] = function(t, i, c, R) local a = t * 0.5 + (i - 1) / c * PI2; local petal = R * (0.55 + 0.45 * abs(sin(3 * a + t))); return Vector3.new(cos(a) * petal, sin(a * 2) * 1.5, sin(a) * petal) end

    S[1] = function(t, i, c, R) local a = t * 0.9 + (i - 1) / c * PI2; return Vector3.new(cos(a) * R, climb(t * 0.6 + (i - 1) / c * PI2, 22), sin(a) * R) end
    S[2] = function(t, i, c, R)
        local f = (i - 1) / c
        local y = climb(t * 0.5 + f * PI2, 24)
        local rr = 2.5 + ((y + 12) / 24) * R
        local a = t * 1.1 + f * PI2
        return Vector3.new(cos(a) * rr, y, sin(a) * rr)
    end
    S[3] = function(t, i, c, R) local strand = (i % 2 == 0) and 0 or PI; local a = t * 0.9 + (i - 1) / c * PI2 + strand; return Vector3.new(cos(a) * R, climb(t * 0.6 + (i - 1) / c * PI2, 20), sin(a) * R) end
    S[4] = function(t, i, c, R) local f = (i - 1) / c; local a = t * 0.7 + f * PI2 * 1.5; local dist = (0.25 + f) * R; return Vector3.new(cos(a) * dist, climb(t * 0.4 + f * PI2, 10), sin(a) * dist) end
    S[5] = function(t, i, c, R) local f = (i - 1) / c; local y = climb(t * 0.5 + f * PI2, 26); local fr = R * (0.2 + ((y + 13) / 26) * 0.9); local a = t * 1.7 + f * PI2 * 2; return Vector3.new(cos(a) * fr, y, sin(a) * fr) end
    S[6] = function(t, i, c, R) local a = GOLD * i + t * 0.8; local dist = sqrt(i / c) * R; return Vector3.new(cos(a) * dist, climb(t * 0.5 + i * 0.2, 18), sin(a) * dist) end
    S[7] = function(t, i, c, R) local f = (i - 1) / c; local a = t * 1.0 + f * PI2; return Vector3.new(cos(a) * R, abs(sin(t * 1.3 + f * PI2)) * 16 - 8, sin(a) * R) end
    S[8] = function(t, i, c, R)
        local f = (i - 1) / c
        local ph = (t * 0.25 + f) % 1
        local rr = R * (1 - ease(ph))
        local a = t * 1.3 + f * PI2
        return Vector3.new(cos(a) * rr, 6 - ph * 14, sin(a) * rr)
    end
    S[9] = function(t, i, c, R) local f = (i - 1) / c; local a = t * 0.9 + f * PI2; local rr = R + sin(t * 1.5 + f * PI2 * 2) * 3; return Vector3.new(cos(a) * rr, climb(t * 0.6 + f * PI2, 20), sin(a) * rr) end
    S[10] = function(t, i, c, R) local f = (i - 1) / c; local ph = (t * 0.3 + f) % 1; local rr = ease(ph) * R; local a = GOLD * i; return Vector3.new(cos(a) * rr, -6 + ph * 16, sin(a) * rr) end
    S[11] = function(t, i, c, R)
        local f = (i - 1) / c; local y = climb(t * 0.55 + f * PI2, 24)
        local fr = R * (0.3 + ((y + 12) / 24) * 0.8) + sin(t * 2 + f * PI2) * 1.5
        local a = t * 1.5 + f * PI2 * 2
        return Vector3.new(cos(a) * fr, y, sin(a) * fr)
    end
    S[12] = function(t, i, c, R) R = R * 1.4; local a = t * 0.5 + (i - 1) / c * PI2; return Vector3.new(cos(a) * R, climb(t * 0.35 + (i - 1) / c * PI2, 16), sin(a) * R) end
    S[13] = function(t, i, c, R) R = R * 0.7; local a = t * 2.2 + (i - 1) / c * PI2; return Vector3.new(cos(a) * R, climb(t * 0.9 + (i - 1) / c * PI2, 26), sin(a) * R) end
    S[14] = function(t, i, c, R) local f = (i - 1) / c; local ph = (t * 0.3 + f) % 1; local rr = ease(ph) * R; local y = sin(ph * PI) * 16; local a = f * PI2; return Vector3.new(cos(a) * rr, y, sin(a) * rr) end
    S[15] = function(t, i, c, R)
        local layer = (i - 1) % 3; local k = math.floor((i - 1) / 3)
        local dir = (layer % 2 == 0) and 1 or -1
        local a = dir * t * 0.9 + k * 0.6
        local y = (layer - 1) * 6 + climb(t * 0.4, 6)
        return Vector3.new(cos(a) * R, y, sin(a) * R)
    end
    S[16] = function(t, i, c, R) local f = (i - 1) / c; local a = t * 1.3 + f * PI2; local rr = math.max(R * 0.5, 2); return Vector3.new(cos(a) * rr, climb(t * 0.5 + f * PI2, 30), sin(a) * rr) end
    S[17] = function(t, i, c, R) local f = (i - 1) / c; local a = t * 1.4 + f * PI2 * 2; return Vector3.new(cos(a) * R, climb(t * 0.5 + f * PI2, 22), sin(a) * R) end
    S[18] = function(t, i, c, R)
        local f = (i - 1) / c; local ph = (t * 0.25 + f) % 1
        local rr = ease(ph) * R
        local a = t * 1.0 + f * PI2 + ph * PI2
        return Vector3.new(cos(a) * rr, -8 + ph * 20, sin(a) * rr)
    end
    S[19] = function(t, i, c, R)
        local f = (i - 1) / c
        local y = f * 22 - 11
        local rr = R * (0.6 + 0.4 * abs(sin(f * PI2 * 2 - t * 1.6)))
        local a = t * 0.9 + f * PI2
        return Vector3.new(cos(a) * rr, y, sin(a) * rr)
    end
    S[20] = function(t, i, c, R) local f = (i - 1) / c; local a = t * 0.8 + f * PI2 * 2; local dist = (0.2 + f * f) * R * 1.3; return Vector3.new(cos(a) * dist, climb(t * 0.45 + f * PI2, 18), sin(a) * dist) end

    local SH = {}
    P.shape = SH
    P.shape_names = { heart = "Heart", star = "Star", wings = "Wings", infinity = "Infinity", ring3 = "Gyroscope" }
    P.shape_order = { "heart", "star", "wings", "infinity", "ring3" }

    SH.heart = function(t, i, c, R)
        local a = (i - 1) / c * PI2 + t * 0.15
        local x = 16 * sin(a) ^ 3
        local y = 13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a)
        local beat = 1 + 0.09 * math.max(0, sin(t * 4))
        return Vector3.new(x / 16 * R * beat, y / 16 * R * beat, 0)
    end
    SH.star = function(t, i, c, R)
        local f = ((i - 1) / c + t * 0.04) % 1
        local seg = f * 5
        local k = math.floor(seg); local u = seg - k
        local function pt(n) local a = (n * 2 % 5) / 5 * PI2 + PI / 2; return Vector3.new(cos(a) * R, sin(a) * R, 0) end
        return pt(k):Lerp(pt(k + 1), u)
    end
    SH.wings = function(t, i, c, R)
        local half = math.max(1, math.floor(c / 2))
        local side = (i % 2 == 0) and 1 or -1
        local k = math.floor((i - 1) / 2)
        local f = k / math.max(half - 1, 1)
        local flap = sin(t * 3) * 0.55 + 0.35
        local reach = (0.35 + f) * R
        local ang = flap * (0.4 + f * 0.6)
        return Vector3.new(side * cos(ang) * reach, sin(ang) * reach * 0.9 + f * R * 0.15, 1.2 + f * 0.6)
    end
    SH.infinity = function(t, i, c, R)
        local a = (i - 1) / c * PI2 + t * 0.5
        local d = 1 + sin(a) * sin(a)
        return Vector3.new(R * 1.4 * cos(a) / d, R * 0.8 * sin(a) * cos(a) / d, 0)
    end
    SH.ring3 = function(t, i, c, R)
        local ring = (i - 1) % 3; local k = math.floor((i - 1) / 3)
        local per = math.max(math.ceil(c / 3), 1)
        local a = k / per * PI2 + t * (0.8 + ring * 0.25)
        local v = Vector3.new(cos(a) * R, sin(a) * R, 0)
        if ring == 1 then v = Vector3.new(v.X, v.Z, v.Y) elseif ring == 2 then v = Vector3.new(0, v.Y, v.X) end
        return CFrame.Angles(t * 0.35, t * 0.5, 0) * v
    end

    P.trace = { ["shape:heart"] = 6, ["shape:star"] = 6, ["shape:infinity"] = 3 }

    function P.resolve(key)
        local kind, n = tostring(key or ""):match("^(%a+):(%w+)$")
        if kind == "orbit" then return O[tonumber(n)] end
        if kind == "spiral" then return S[tonumber(n)] end
        if kind == "shape" then return SH[n] end
        return nil
    end

    function P.label(key)
        local kind, n = tostring(key or ""):match("^(%a+):(%w+)$")
        if kind == "orbit" then return P.orbit_names[tonumber(n)] end
        if kind == "spiral" then return P.spiral_names[tonumber(n)] end
        if kind == "shape" then return P.shape_names[n] end
        return key
    end
end

-- Walk Motor6D C0/C1 trees so we know the standing pose relative to HumanoidRootPart
-- even when the body is already ragdolled.
function WeldEngine.restPose(char)
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    local cfs, motors = { [hrp] = CFrame.new() }, {}
    for _, d in ipairs(char:GetDescendants()) do
        if d:IsA("Motor6D") and d.Part0 and d.Part1 and not d:FindFirstAncestorOfClass("Accessory") then
            motors[#motors + 1] = d
        end
    end
    local grew = true
    while grew do
        grew = false
        for _, m in ipairs(motors) do
            if cfs[m.Part0] and not cfs[m.Part1] then
                cfs[m.Part1] = cfs[m.Part0] * m.C0 * m.C1:Inverse()
                grew = true
            end
        end
    end
    local byName = {}
    for part, rel in pairs(cfs) do byName[part.Name] = rel end
    return byName
end

WeldEngine.PATTERN_ANIMS = {
    { key = "none",   label = "None" },
    { key = "sit",    label = "Sit",     r15 = 178130996, r6 = 178130996 },
    { key = "float",  label = "Float",   r15 = 282574440, r6 = 282574440 },
    { key = "dance",  label = "Dance",   r15 = 507771019, r6 = 182435998 },
    { key = "dance2", label = "Dance 2", r15 = 507776043, r6 = 182436842 },
    { key = "dance3", label = "Dance 3", r15 = 507777268, r6 = 182436935 },
    { key = "wave",   label = "Wave",    r15 = 507770239, r6 = 128777973 },
    { key = "cheer",  label = "Cheer",   r15 = 507770677, r6 = 129423030 },
    { key = "laugh",  label = "Laugh",   r15 = 507770818, r6 = 129423131 },
}

function WeldEngine.playPatternAnim(key)
    if WeldEngine._anim then pcall(function() WeldEngine._anim:Stop() end); WeldEngine._anim = nil end
    local want
    for _, an in ipairs(WeldEngine.PATTERN_ANIMS) do
        if an.key == key then want = an end
    end
    if not (want and want.r15) then return false end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildWhichIsA("Humanoid")
    local animator = char and char:FindFirstChildWhichIsA("Animator", true)
    if not (hum and animator) then return false end
    local id = (hum.RigType == Enum.HumanoidRigType.R15) and want.r15 or want.r6
    local ok = pcall(function()
        local a = Instance.new("Animation")
        a.AnimationId = "rbxassetid://" .. tostring(id)
        local tr = animator:LoadAnimation(a)
        tr.Looped = true
        tr:Play()
        WeldEngine._anim = tr
    end)
    return ok and WeldEngine._anim ~= nil
end

-- =====================================================================
-- 7. Offset helpers (Static / Orbit / Cursor / Pattern)
-- =====================================================================

local function resolveTorso(tchar)
    if not tchar then return nil end
    local thum = tchar:FindFirstChildOfClass("Humanoid")
    return (thum and thum.RigType == Enum.HumanoidRigType.R15 and tchar:FindFirstChild("UpperTorso"))
        or tchar:FindFirstChild("Torso")
        or tchar:FindFirstChild("HumanoidRootPart")
end

local function resolveTargetPart(target)
    if typeof(target) == "Instance" then
        if target:IsA("BasePart") then return target end
        if target:IsA("Player") then return resolveTorso(target.Character) end
        if target:IsA("Model") then return resolveTorso(target) end
    elseif type(target) == "function" then
        return target()
    end
    return nil
end

function WeldEngine.staticOffset(opts)
    opts = opts or {}
    local d = opts.distance or 3
    local h = opts.height or 0
    local l = opts.lateral or 0
    local dir = opts.direction or "Behind"
    local face = opts.faceTarget ~= false
    local move = opts.move or Vector3.zero
    local userRot = opts.rot or CFrame.new()

    local ox, oy, oz = 0, h, 0
    if     dir == "Behind" then oz = d;  ox = l
    elseif dir == "Front"  then oz = -d; ox = l
    elseif dir == "Left"   then ox = -d; oz = l
    elseif dir == "Right"  then ox = d;  oz = l
    elseif dir == "Above"  then oy = h + d; ox = l
    elseif dir == "Below"  then oy = h - d; ox = l
    else ox = l; oz = d end

    local rot = CFrame.new()
    if face then
        if     dir == "Behind" then rot = CFrame.Angles(0, 0, 0)
        elseif dir == "Front"  then rot = CFrame.Angles(0, math.rad(180), 0)
        elseif dir == "Left"   then rot = CFrame.Angles(0, math.rad(-90), 0)
        elseif dir == "Right"  then rot = CFrame.Angles(0, math.rad(90), 0)
        elseif dir == "Above"  then rot = CFrame.Angles(math.rad(90), 0, 0)
        elseif dir == "Below"  then rot = CFrame.Angles(math.rad(-90), 0, 0) end
    else
        if     dir == "Behind" then rot = CFrame.Angles(0, math.rad(180), 0)
        elseif dir == "Front"  then rot = CFrame.Angles(0, 0, 0)
        elseif dir == "Left"   then rot = CFrame.Angles(0, math.rad(90), 0)
        elseif dir == "Right"  then rot = CFrame.Angles(0, math.rad(-90), 0)
        elseif dir == "Above"  then rot = CFrame.Angles(math.rad(-90), 0, 0)
        elseif dir == "Below"  then rot = CFrame.Angles(math.rad(90), 0, 0) end
    end

    return CFrame.new(move) * CFrame.new(ox, oy, oz) * rot * userRot
end

function WeldEngine.orbitOffset(target, opts)
    opts = opts or {}
    local dist = opts.distance or 4
    local height = opts.height or 0
    local speed = opts.speed or 2
    local faceTarget = opts.faceTarget ~= false
    local rot = opts.rot or CFrame.new()
    local t0 = os.clock()

    return function()
        local part = resolveTargetPart(target)
        if not (part and part.Parent) then return CFrame.new() end
        local ang = ((os.clock() - t0) * speed) % (math.pi * 2)
        local c = part.Position
        local pos = c + Vector3.new(math.cos(ang) * dist, height, math.sin(ang) * dist)
        local centre = Vector3.new(c.X, pos.Y, c.Z)
        local goal
        if (pos - centre).Magnitude > 1e-3 then
            goal = CFrame.lookAt(pos, faceTarget and centre or (pos + (pos - centre)))
        else
            goal = CFrame.new(pos)
        end
        return part.CFrame:ToObjectSpace(goal * rot)
    end
end

function WeldEngine.cursorOffset(target, opts)
    opts = opts or {}
    local off = opts.offset or Vector3.new(0, 3, 0)
    local rot = opts.rot or CFrame.new()
    local faceCam = opts.faceCam ~= false
    local range = opts.range or 2000

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude

    local lockCam = opts.lockCamera ~= false
    local anchorFn = function()
        local part = resolveTargetPart(target)
        return (part and part.Parent) and part.Position or nil
    end

    return function()
        if lockCam and WeldEngine.camAnchor ~= anchorFn then
            WeldEngine.camAnchor = anchorFn
        end
        local part = resolveTargetPart(target)
        local cam = workspace.CurrentCamera
        if not (part and part.Parent and cam) then return CFrame.new() end
        local m = UserInputService:GetMouseLocation()
        local ray = cam:ViewportPointToRay(m.X, m.Y)
        params.FilterDescendantsInstances = {
            LocalPlayer.Character,
            workspace:FindFirstChild("HyperionWeldView"),
            workspace:FindFirstChild("HyperionWeldProxy"),
        }
        local hit = workspace:Raycast(ray.Origin, ray.Direction * range, params)
        local pos = hit and hit.Position or (ray.Origin + ray.Direction * 60)
        local look = cam.CFrame.LookVector
        local yaw = CFrame.new()
        if faceCam and (look.X ~= 0 or look.Z ~= 0) then
            yaw = CFrame.lookAt(Vector3.zero, Vector3.new(look.X, 0, look.Z))
        end
        local goal = CFrame.new(pos + off) * yaw * rot
        return part.CFrame:ToObjectSpace(goal)
    end
end

function WeldEngine.patternOffset(target, opts)
    opts = opts or {}
    local patKey = opts.pattern or "orbit:1"
    local curve = WeldEngine.Patterns.resolve(patKey)
    local radius = opts.radius or 6
    local spin = opts.spin or 1
    local height = opts.height or 1
    local lift = opts.lift or 1.5
    local face = opts.face or "center"
    local rot = opts.rot or CFrame.new()
    local traceMult = WeldEngine.Patterns.trace[patKey] or 1

    return function()
        local part = resolveTargetPart(target)
        if not (part and part.Parent and curve) then return CFrame.new() end
        local rc = part.CFrame
        local function at(T)
            local o = curve(T, 1, 1, radius)
            return rc * CFrame.new(o.X, o.Y * height + lift, o.Z)
        end
        local T = os.clock() * spin * traceMult
        local here = at(T)
        local goal
        if face == "center" then
            local centre = (rc * CFrame.new(0, lift, 0)).Position
            goal = (here.Position - centre).Magnitude > 1e-3 and CFrame.lookAt(here.Position, centre) or here
        elseif face == "path" then
            local ahead = at(T + 0.05)
            goal = (ahead.Position - here.Position).Magnitude > 1e-4 and CFrame.lookAt(here.Position, ahead.Position) or here
        else
            goal = here
        end
        return rc:ToObjectSpace(goal * rot)
    end
end

-- =====================================================================
-- 8. Session attachment, presets, and public API
-- =====================================================================

WeldEngine.PRESETS = {
    { name = "Head Sit", off = CFrame.new(0, 3, 0), anim = 178130996 },
    { name = "Backpack", off = CFrame.new(0, 0, 1.05) * CFrame.Angles(0, math.rad(180), 0), anim = 178130996 },
    { name = "Carpet",   off = CFrame.new(0, -1, 0), anim = 282574440 },
}

function WeldEngine.detach()
    weldCleanNow()
    WeldEngine._session = nil
    WeldEngine._doAttach = nil
    WeldEngine.camAnchor = nil
    for _, c in ipairs(WeldEngine._sessConns) do pcall(function() c:Disconnect() end) end
    WeldEngine._sessConns = {}
    weldClearGod()
end

function WeldEngine.attachPart(targetPart, offset, animId)
    if not targetPart or not targetPart.Parent then return false end
    weldCleanNow()
    -- NaN disables FallingPartsDestroyHeight checks while riding below map bounds.
    pcall(function() workspace.FallenPartsDestroyHeight = 0 / 0 end)
    local getOff
    if typeof(offset) == "function" then
        getOff = offset
    else
        local off = offset or CFrame.new(0, 0, 1.3)
        getOff = function() return off end
    end
    WeldEngine.current = weldTo(targetPart, getOff)
    if WeldEngine.config.ghostView ~= false and WeldEngine.current then
        WeldEngine._view = weldView(WeldEngine.current)
    else
        WeldEngine._view = nil
    end
    if animId and animId ~= 0 then
        pcall(function()
            local c = LocalPlayer.Character
            local animator = c and c:FindFirstChildWhichIsA("Animator", true)
            if animator then
                local a = Instance.new("Animation")
                a.AnimationId = "rbxassetid://" .. tostring(animId)
                local tr = animator:LoadAnimation(a)
                tr.Looped = true
                tr:Play()
                WeldEngine._anim = tr
            end
        end)
    end
    return WeldEngine.current ~= nil
end

function WeldEngine.attachSession(player, resolve, getOffset, animId, afterAttach)
    WeldEngine.detach()
    if not player then return end
    WeldEngine._session = { player = player, resolve = resolve, off = getOffset, anim = animId, after = afterAttach }

    local doAttach
    local function approach(s)
        if s.approaching then return end
        s.approaching = true
        task.spawn(function()
            local t0 = os.clock()
            while WeldEngine._session == s and os.clock() - t0 < 15 do
                local c = s.player.Character
                if c and s.resolve(c) then
                    s.approaching = false
                    doAttach()
                    return
                end
                local pv = c and c:GetPivot().Position
                local mine = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                if pv and pv.Magnitude >= 1 then
                    if mine then
                        pcall(function()
                            mine.CFrame = CFrame.new(pv + Vector3.new(0, 3, 0))
                            mine.AssemblyLinearVelocity = Vector3.zero
                        end)
                    end
                    if not s.streamReq then
                        s.streamReq = true
                        task.spawn(function()
                            pcall(function() LocalPlayer:RequestStreamAroundAsync(pv) end)
                            s.streamReq = false
                        end)
                    end
                end
                task.wait(0.25)
            end
            s.approaching = false
            if WeldEngine._session == s and not WeldEngine.current then
                notify("Weld", "Target never loaded in, try again closer.", "error")
            end
        end)
    end

    function doAttach()
        local s = WeldEngine._session
        if not s then return end
        local char = s.player and s.player.Character
        local part = char and s.resolve(char)
        if part then
            WeldEngine.attachPart(part, s.off, s.anim)
            weldApplyGod()
            if s.after then pcall(s.after) end
        elseif char then
            approach(s)
        end
    end

    WeldEngine._doAttach = doAttach
    doAttach()

    table.insert(WeldEngine._sessConns, player.CharacterAdded:Connect(function()
        if not WeldEngine._session then return end
        local ch = player.Character
        if ch then pcall(function() ch:WaitForChild("HumanoidRootPart", 10) end) end
        task.wait(0.3)
        if WeldEngine._session then doAttach() end
    end))
    table.insert(WeldEngine._sessConns, LocalPlayer.CharacterAdded:Connect(function()
        if not WeldEngine._session then return end
        local ch = LocalPlayer.Character
        if ch then pcall(function() ch:WaitForChild("HumanoidRootPart", 10) end) end
        task.wait(0.3)
        if WeldEngine._session then doAttach() end
    end))
end

function WeldEngine.attachTo(targetPlayer, offset, animId)
    if not targetPlayer or not targetPlayer.Character then
        notify("Weld", "No target character.", "error")
        return false
    end
    local getOff
    if typeof(offset) == "function" then
        getOff = offset
    else
        local off = offset or CFrame.new(0, 0, 1.3)
        getOff = function() return off end
    end
    WeldEngine.attachSession(targetPlayer, resolveTorso, getOff, animId)
    if WeldEngine.current then
        notify("Weld", "Welded to " .. targetPlayer.Name, "ok")
    else
        notify("Weld", "Target is far away, moving to it...", "ok")
    end
    return true
end

function WeldEngine.attachPreset(targetPlayer, presetName)
    local want = tostring(presetName or ""):lower():gsub("%s+", "")
    for _, p in ipairs(WeldEngine.PRESETS) do
        if p.name:lower():gsub("%s+", "") == want then
            return WeldEngine.attachTo(targetPlayer, p.off, p.anim)
        end
    end
    notify("Weld", "Unknown preset: " .. tostring(presetName), "error")
    return false
end

function WeldEngine.attachLimbs(targetPlayer, opts)
    opts = opts or {}
    if not targetPlayer then
        notify("Weld", "Pick a target player first.", "error")
        return nil
    end
    if not RagdollLimbEngine.isAvailable() then
        notify("Weld", "This game's ragdoll remote is not supported here.", "error")
        return nil
    end
    WeldEngine.detach()

    local pattern = opts.pattern or "Body"
    local radius = opts.radius or 4
    local spin = opts.spin or 1
    local height = opts.height or 1
    local lift = opts.lift or 1.5
    local face = opts.face or "upright"
    local restByName = WeldEngine.restPose(LocalPlayer.Character)
    local customOff = opts.offset

    return RagdollLimbEngine.start(
        function() return targetPlayer and targetPlayer.Character end,
        function(tRoot, parts, n)
            local res = {}
            if pattern == "Body" then
                local off = typeof(customOff) == "function" and customOff() or (customOff or CFrame.new(0, 0, 3))
                local goal = tRoot.CFrame * off
                for i = 1, n do
                    local rel = restByName and restByName[parts[i].Name]
                    res[i] = rel and (goal * rel) or goal
                end
                return res
            end

            local curve = WeldEngine.Patterns.resolve(pattern)
            if curve then
                local T, rc = os.clock() * spin, tRoot.CFrame
                local center = (rc * CFrame.new(0, lift, 0)).Position
                for i = 1, n do
                    local o = curve(T, i, n, radius)
                    local cf = rc * CFrame.new(o.X, o.Y * height + lift, o.Z)
                    if face == "center" then
                        cf = CFrame.lookAt(cf.Position, center)
                    elseif face == "tumble" then
                        cf = cf * CFrame.Angles(T * 1.3 + i, T * 0.9 + i * 0.7, T * 0.5)
                    elseif face == "path" then
                        local o2 = curve(T + 0.05, i, n, radius)
                        local ahead = rc * CFrame.new(o2.X, o2.Y * height + lift, o2.Z)
                        if (ahead.Position - cf.Position).Magnitude > 1e-4 then
                            cf = CFrame.lookAt(cf.Position, ahead.Position)
                        end
                    end
                    res[i] = cf
                end
                return res
            end

            local t = os.clock() * spin * 0.6
            for i = 1, n do
                local f = (i - 1) / math.max(n, 1)
                local angle = f * math.pi * 2 + t
                if pattern == "Ring" then
                    res[i] = tRoot.CFrame * CFrame.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
                elseif pattern == "Halo" then
                    res[i] = tRoot.CFrame * CFrame.new(math.cos(angle) * radius, 4.5, math.sin(angle) * radius)
                elseif pattern == "Wall" then
                    res[i] = tRoot.CFrame * CFrame.new((f - 0.5) * radius * 2, 0, -radius)
                else
                    res[i] = tRoot.CFrame * CFrame.new(0, -2 + f * radius * 2, 0) * CFrame.Angles(0, angle, 0)
                end
            end
            return res
        end,
        { build = opts.build, world = opts.world, rootCF = opts.rootCF }
    )
end

function WeldEngine.destroy()
    WeldEngine.detach()
    RagdollLimbEngine.stop()
    PovStream.destroy()
    if GE.__HYPERION_WELD_CLEANUP then
        GE.__HYPERION_WELD_CLEANUP = nil
    end
end

GE.__HYPERION_WELD_CLEANUP = function()
    WeldEngine.destroy()
end

_G.WeldEngine = WeldEngine
return WeldEngine

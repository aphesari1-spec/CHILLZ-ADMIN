-- Reanimate mimic: copies a specific other player's live pose onto your own reanimated puppet.
-- Opt-in and target-picked (never automatic); requires you to already be reanimated. The anchor is
-- the target's rig root -- their HumanoidRootPart when it is upright and rigid, otherwise the root
-- frame reconstructed from the root joint -- so the copy tracks their body the same way the
-- reanimate engine tracks yours.
local env = ...
local API = env.API
local require = env.require
    local K = require("./keyframeRecorder")()
    local players = game:GetService("Players")
    local run = game:GetService("RunService")
    local M = {on = false}

    local function flat(cf)
        local _, _, _, r00, _, r02, _, _, _, r20, _, r22 = cf:GetComponents()
        local s, c = r02 - r20, r00 + r22
        local yaw = s * s + c * c > 0.04 and math.atan2(s, c) or select(2, cf:ToOrientation())
        return CFrame.new(cf.Position) * CFrame.Angles(0, yaw, 0)
    end

    -- Anchor frame + the part it came from. Prefer the rig's own HumanoidRootPart when it is parented
    -- and rigid (or still upright); otherwise rebuild the root frame from the root joint so a loose /
    -- ragdolled target still copies. Returned part (when any) drives the clone root's velocity.
    local function anchor(char, rig)
        local root = rig.root
        if not (root and root.p1 and root.p1.Parent == char) then return nil end
        local hrp = root.p0
        if not (hrp and hrp.Parent == char and K.rigid(root)) then hrp = K.upright(char, rig) end
        if hrp then return flat(hrp.CFrame), hrp end
        return flat(root.p1.CFrame * root.c1 * root.c0:Inverse()), nil
    end

    local canSetHidden = type(sethiddenproperty) == "function"
    -- Resolve the executor's InstanceHandle once: prefer getrenv(), fall back to a plain global.
    -- Guarded so a missing/renamed helper just leaves instHandle nil (ref path is then skipped).
    local instHandle
    if canSetHidden then
        local ok, h = pcall(function()
            return (type(getrenv) == "function" and getrenv() and getrenv().InstanceHandle)
                or rawget(getfenv(), "InstanceHandle")
        end)
        if ok and type(h) == "table" and type(h.new) == "function" then instHandle = h end
    end

    -- Aim our physics root at a part (or clear with nil) without ever hooking sethiddenproperty
    -- globally. Both hidden props are set directly and each call is guarded; on clear the ref is
    -- pointed back at our own root so we are handed back to ourselves cleanly.
    local function setPhysicsRep(myRoot, targetRoot)
        if not (canSetHidden and myRoot) then return end
        pcall(sethiddenproperty, myRoot, "PhysicsRepRootPart", targetRoot)
        if instHandle then
            pcall(sethiddenproperty, myRoot, "PhysicsRepRootRef",
                instHandle.new(targetRoot or myRoot))
        end
    end

    function M.stop(reason)
        if not M.on then return end
        M.on = false
        local c = M.ctx
        M.ctx = nil
        for _, conn in c.conns do pcall(function() conn:Disconnect() end) end
        if c.root and c.root.Parent then
            setPhysicsRep(c.root, nil)
        end
        if API.blend_hold then pcall(API.blend_hold) end
        for motor, c0 in c.origC0 do
            if motor.Parent then pcall(function() motor.C0 = c0 end) end
        end
        if c.acMap then
            for _, jd in c.acMap do
                if type(jd) == "table" and jd.constraint and jd.constraint.Parent then
                    pcall(function() jd.constraint.Transform = CFrame.identity end)
                end
            end
        end
        if c.hum and c.hum.Parent then
            c.hum.PlatformStand, c.hum.AutoRotate = c.saved.platform, c.saved.rotate
        end
        if c.animScript and c.animScript.Parent then c.animScript.Enabled = c.animWas end
        if c.root and c.root.Parent then
            c.root.AssemblyLinearVelocity = Vector3.zero
            c.root.AssemblyAngularVelocity = Vector3.zero
        end
        if M.onStop then pcall(M.onStop, reason) end
    end

    function M.start(plr, forceOffset)
        M.stop()
        local lp = players.LocalPlayer
        if not (API.is_reanimated and API.is_reanimated()) then return false, "Reanimate first" end
        if not (plr and plr.Parent and plr ~= lp) then return false, "Pick a player first" end
        local char = plr.Character
        local okR, rig = pcall(K.rig, char)
        if not (char and okR and rig and #rig.joints > 0) then return false, plr.DisplayName .. " has no body to copy right now" end
        local clone = API.get_clone and API.get_clone(lp)
        local root = clone and clone:FindFirstChild("HumanoidRootPart")
        if not root then return false, "Reanimate first" end
        local base = anchor(char, rig)
        if not base then return false, plr.DisplayName .. " has no body to copy right now" end
        local body = (API.get_anim_body and API.get_anim_body(lp)) or clone
        pcall(API.stop_animation)
        pcall(function()
            local ctrl = body:FindFirstChildOfClass("Humanoid") or body:FindFirstChildOfClass("AnimationController")
            for _, t in ctrl:GetPlayingAnimationTracks() do t:Stop() end
        end)
        local animScript = body:FindFirstChild("Animate")
        local animWas = animScript and animScript.Enabled
        if animScript then animScript.Enabled = false end
        local joints, origC0 = {}, {}
        for _, d in body:GetDescendants() do
            if d:IsA("Motor6D") and d.Part1 then
                joints[d.Part1.Name] = d
                origC0[d] = d.C0
            end
        end
        local acMap
        if next(joints) == nil and API._buildACJointMap then
            local okM, m = pcall(API._buildACJointMap, body)
            if okM then acMap = m end
        end
        local hum = clone:FindFirstChildOfClass("Humanoid")
        local c = {
            conns = {}, origC0 = origC0, acMap = acMap, root = root, hum = hum, animScript = animScript, animWas = animWas,
            saved = {platform = hum and hum.PlatformStand, rotate = hum and hum.AutoRotate},
        }
        if hum then hum.PlatformStand, hum.AutoRotate = true, false end
        local offset
        if forceOffset then
            offset = forceOffset
        else
            offset = base:ToObjectSpace(flat(root.CFrame))
            if offset.Position.Magnitude > 12 then offset = CFrame.new(3, 0, 0) end
        end
        local poses = {}
        local function step()
            if not (API.is_reanimated and API.is_reanimated()) then return "Reanimation stopped" end
            if not plr.Parent then return plr.DisplayName .. " left" end
            if not root.Parent then return "Lost your body" end
            if plr.Character ~= char then
                local nc = plr.Character
                local okN, nr = pcall(K.rig, nc)
                if not (nc and okN and nr and #nr.joints > 0) then return nil end
                char, rig = nc, nr
                table.clear(poses)
                for motor, c0 in origC0 do
                    if motor.Parent then motor.C0 = c0 end
                end
            end
            local ref, thrp = anchor(char, rig)
            if not ref then return nil end
            root.CFrame = ref * offset
            root.AssemblyLinearVelocity = thrp and thrp.AssemblyLinearVelocity or Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
            for _, j in rig.joints do
                local ok, r = pcall(K.pose, j)
                if ok and r then poses[j.name] = r end
            end
            local rr = rig.root
            poses[rr.name] = (ref * rr.c0):Inverse() * (rr.p1.CFrame * rr.c1)
            if not acMap then
                for name, r in poses do
                    local motor = joints[name]
                    if motor and origC0[motor] then motor.C0 = origC0[motor] * r end
                end
            end
            return nil
        end
        c.conns[#c.conns + 1] = run.Heartbeat:Connect(function()
            if not M.on then return end
            local ok, why = pcall(step)
            if not ok then
                M.stop("Mimic stopped")
            elseif why then
                M.stop(why)
            end
        end)
        if canSetHidden then
            local theirRoot = char:FindFirstChild("HumanoidRootPart")
            if theirRoot then setPhysicsRep(root, theirRoot) end
            -- Dedicated pre-physics connection: the rep must be set before the physics step so the
            -- server sees our root mapped to the target that same frame (the pose copy runs on
            -- Heartbeat, after physics, so it stays its own connection).
            c.conns[#c.conns + 1] = run.PreSimulation:Connect(function()
                if not M.on then return end
                local thr = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                if thr and root.Parent then
                    setPhysicsRep(root, thr)
                end
            end)
        end
        if acMap then
            c.conns[#c.conns + 1] = run.PreSimulation:Connect(function()
                if not M.on then return end
                for _, entry in API._AC_HIERARCHY or {} do
                    local jd = acMap[entry.part]
                    if jd and jd.constraint and jd.constraint.Parent then
                        jd.constraint.Transform = poses[entry.part] or CFrame.identity
                    end
                end
            end)
        end
        M.ctx, M.plr, M.on = c, plr, true
        return true
    end

    API.mimic_start = function(plr, forceOffset) return M.start(plr, forceOffset) end
    API.mimic_stop = function(reason) M.stop(reason) end
    API.mimic_active = function() return M.on end
    API.mimic_target = function() return M.on and M.plr or nil end
    API.mimic_on_stop = function(fn) M.onStop = fn end

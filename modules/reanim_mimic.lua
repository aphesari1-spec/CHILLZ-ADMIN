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
    -- Attach replication tuning (used by velocity-match + ping-prediction in step). Exposed through
    -- API.mimic_config(key, value) for runtime tuning; call with no args to read the table.
    --   velMatch  : match the target's velocity so others don't see you trail a moving target
    --   predict   : lead your sent position by target velocity x ping (only when rep isn't carrying it)
    --   forcePredict: apply prediction even when W.rep is set (for games that ignore PhysicsRepRootPart)
    --   *Cap      : safety clamps (studs/s, rad/s, studs)
    -- forcePredict defaults ON: many games accept sethiddenproperty but ignore PhysicsRepRootPart,
    -- so W.rep looks active while doing nothing. When rep genuinely works your own CFrame writes are
    -- superseded and the extra lead is a no-op, so running prediction anyway is safe and fixes the
    -- common "rep set but ignored, still trailing" case. Turn it off if you ever appear AHEAD.
    local MIMIC_CFG = { velMatch = true, predict = true, forcePredict = true, predMult = 1, velCap = 100, angCap = 30, predCap = 30 }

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

    -- Weld/replication system, taken from the KL-rOSAD attach-weld section. Only the replicated
    -- hidden-property path (rep) is live: the local physics WeldConstraint was removed there because
    -- against another player's network-owned root it dragged that root back and caused target lag /
    -- rubber-banding. unweld()/weldPre() and the W.weld fields are kept exactly as in the source for
    -- parity. The source used env.InstanceHandle, where env is that script's executor environment;
    -- in this module env is the module context, so IH points at the handle resolved above instead.
    local W = { weld = nil, rep = nil }
    local function unweld()
        local w, root, prio = W.weld, W.root, W.prio
        W.weld, W.root, W.prio = nil, nil, nil
        if w then pcall(function() w:Destroy() end) end
        if root and prio ~= nil then pcall(function() root.RootPriority = prio end) end
    end
    local function weldClear()
        unweld()
        local r = W.rep
        W.rep = nil
        if r and r.Parent and sethiddenproperty then
            pcall(sethiddenproperty, r, "PhysicsRepRootPart", nil)
            local IH = instHandle
            if IH and IH.new then pcall(function() sethiddenproperty(r, "PhysicsRepRootRef", IH.new(r)) end) end
        end
    end
    local function weldPre() -- before the loop moves your root: a live weld would drag the target, so open it
        if W.weld then W.weld.Enabled = false end
    end
    local function weldPost(r, tr, mode) -- after the loop moved your root onto the target
        if W.weld then unweld() end
        local rep = (mode == "rep" or mode == "both") and sethiddenproperty ~= nil
        if rep then
            pcall(sethiddenproperty, r, "PhysicsRepRootPart", tr)
            local IH = instHandle
            if IH and IH.new then pcall(function() sethiddenproperty(r, "PhysicsRepRootRef", IH.new(tr)) end) end
            W.rep = r
        elseif W.rep then
            weldClear()
        end
    end

    function M.stop(reason)
        if not M.on then return end
        M.on = false
        local c = M.ctx
        M.ctx = nil
        for _, conn in c.conns do pcall(function() conn:Disconnect() end) end
        weldClear()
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
        local lastDbg = 0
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
            local velSrc = thrp or char:FindFirstChild("HumanoidRootPart")
            local tvel = velSrc and velSrc.AssemblyLinearVelocity or Vector3.zero
            local tang = velSrc and velSrc.AssemblyAngularVelocity or Vector3.zero
            local cf = ref * offset
            weldPre()
            root.CFrame = cf
            -- Velocity match: other clients extrapolate your position from your replicated velocity
            -- between network samples, so matching the target's (capped) keeps you from trailing a
            -- moving target on their screens. Zeroing it is the old behaviour.
            if MIMIC_CFG.velMatch then
                local tv = tvel.Magnitude > MIMIC_CFG.velCap and tvel.Unit * MIMIC_CFG.velCap or tvel
                local tw = tang.Magnitude > MIMIC_CFG.angCap and tang.Unit * MIMIC_CFG.angCap or tang
                root.AssemblyLinearVelocity = tv
                root.AssemblyAngularVelocity = tw
            else
                root.AssemblyLinearVelocity = Vector3.zero
                root.AssemblyAngularVelocity = Vector3.zero
            end
            weldPost(root, char:FindFirstChild("HumanoidRootPart"), "rep")
            -- Ping prediction: lead your sent position by target velocity x your ping, so where the
            -- server/others place you lands on the target instead of behind it. Skipped while the rep
            -- path is really carrying it (W.rep set), unless forcePredict is on for games that ignore it.
            if MIMIC_CFG.predict and (MIMIC_CFG.forcePredict or not W.rep) then
                local ping = 0
                pcall(function() ping = lp:GetNetworkPing() end)
                local mult = tonumber(_G._chillzMimicPredMult) or MIMIC_CFG.predMult or 1
                local off = tvel * (ping * mult)
                if off.Magnitude > MIMIC_CFG.predCap then off = off.Unit * MIMIC_CFG.predCap end
                root.CFrame = cf + off
                if getgenv and getgenv().CHILLZ_AS_DEBUG then
                    local now = os.clock()
                    if now - lastDbg > 1 then
                        lastDbg = now
                        print(("[mimic] ping=%.3fs rep=%s mult=%.2f lead=%.2f vel=%.1f")
                            :format(ping, tostring(W.rep ~= nil), mult, off.Magnitude, tvel.Magnitude))
                    end
                end
            end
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
    API.mimic_config = function(k, v)
        if k == nil then return MIMIC_CFG end
        if MIMIC_CFG[k] ~= nil and v ~= nil then MIMIC_CFG[k] = v end
        return MIMIC_CFG
    end

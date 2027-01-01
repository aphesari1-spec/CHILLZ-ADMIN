-- Reanimate tricks: fly/head/torso look, limb stretch (legs/spider), point, and attach-to-player,
-- all applied to the reanimated puppet body. Loaded by modules/reanim_core.lua via its require()
-- shim (see modules/reanim.lua).
local env = ...
local API = env.API
local RS = env.state
local findMotor = env.findMotorByPart1
    local players = game:GetService("Players")
    local run = game:GetService("RunService")
    local uis = game:GetService("UserInputService")
    local GROUPS = {
        head = {r15 = {"Head"}, r6 = {"Head"}},
        torso = {r15 = {"UpperTorso", "LowerTorso"}, r6 = {"Torso"}},
        rightArm = {r15 = {"RightUpperArm", "RightLowerArm", "RightHand"}, r6 = {"Right Arm"}},
        leftArm = {r15 = {"LeftUpperArm", "LeftLowerArm", "LeftHand"}, r6 = {"Left Arm"}},
        rightLeg = {r15 = {"RightUpperLeg", "RightLowerLeg", "RightFoot"}, r6 = {"Right Leg"}},
        leftLeg = {r15 = {"LeftUpperLeg", "LeftLowerLeg", "LeftFoot"}, r6 = {"Left Leg"}},
    }
    local ORDER = {"head", "torso", "rightArm", "leftArm", "rightLeg", "leftLeg"}
    local GRIP = {
        rightArm = Vector3.new(0.8, 0.5, -0.7),
        leftArm  = Vector3.new(-0.8, 0.5, -0.7),
        rightLeg = Vector3.new(0.5, -1.2, -0.7),
        leftLeg  = Vector3.new(-0.5, -1.2, -0.7),
    }
    local function gripCFrame(limb)
        local v = GRIP[limb]
        if not v then return CFrame.identity end
        return CFrame.new(v)
    end
    local T = {
        head = {on = false, mode = "camera", yaw = 0, pitch = 0, free = false, fk = 0},
        torso = {on = false, strength = 1, yaw = 0, pitch = 0, roll = 0, free = false, fk = 0},
        fly = {on = false, parts = {head = true}, speed = 40, vel = Vector3.zero, yaw = 0},
        attach = {},
        point = {},
        legs = {on = false, wobble = false, length = 2.5, s = 1, vel = 0, w = 0, m = 0, phase = 0, applied = nil, retry = 0},
        spider = {on = false, height = 0.4, span = 1, q = 0, vel = 0, applied = nil, retry = 0, feet = {}},
        free = {},
        want = {},
        last = {}, base = {}, live = {},
        joints = {}, body = nil, clock = nil,
    }
    local poseKeys = setmetatable({}, {__mode = "k"})
    local function keyOf(rec)
        if not rec.motor then return rec.j end
        local k = poseKeys[rec.j]
        if not k then
            k = {inst = rec.j}
            poseKeys[rec.j] = k
        end
        return k
    end
    local function instOf(key)
        return typeof(key) == "Instance" and key or key.inst
    end
    RS.trickBase = function(j, prop)
        local key = prop == "Transform" and poseKeys[j] or j
        if T.last[key] ~= nil and j[prop] == T.last[key] then return T.base[key] end
        return nil
    end

    local function ease(cur, goal, rate, dt)
        return cur + (goal - cur) * (1 - math.exp(-rate * dt))
    end
    local function turn(cur, goal, rate, dt)
        local d = (goal - cur + math.pi) % (2 * math.pi) - math.pi
        return cur + d * (1 - math.exp(-rate * dt))
    end
    local function me()
        return players.LocalPlayer
    end
    local function realChar()
        local p = me()
        return p and RS.real_chars[p] or nil
    end
    local function cloneChar()
        local p = me()
        return p and RS.clones[p] or nil
    end
    local function isR6(char)
        return char ~= nil and char:FindFirstChild("UpperTorso") == nil and char:FindFirstChild("Torso") ~= nil
    end
    local function partsOf(char, id)
        local g = GROUPS[id]
        local out = {}
        if not (g and char) then return out end
        for _, n in isR6(char) and g.r6 or g.r15 do
            local p = char:FindFirstChild(n)
            if p and p:IsA("BasePart") then out[#out + 1] = p end
        end
        return out
    end
    local function busy(name)
        local f = _G._chillzReanimLiveBusy
        return type(f) == "function" and f(name) == true
    end

    function T.joint(body, name)
        if T.body ~= body then T.body, T.joints, T.acMap = body, {}, nil end
        local hit = T.joints[name]
        if hit == false then return nil end
        if hit and hit.j.Parent then return hit end
        hit = nil
        local m = findMotor(body, name)
        if m and m.Part0 then
            hit = {j = m, prop = "C0", p0 = m.Part0}
        else
            local map = T.acMap
            if not map and API._buildACJointMap then
                local ok, built = pcall(API._buildACJointMap, body)
                map = ok and built or {}
                T.acMap = map
            end
            local jd = map and map[name]
            if jd and jd.constraint and jd.part0 then
                hit = {j = jd.constraint, prop = "Transform", p0 = jd.part0, att0 = jd.att0CF or CFrame.identity, att1 = jd.att1CF or CFrame.identity}
            end
        end
        T.joints[name] = hit or false
        return hit
    end

    function T.layer(want, rec, fn)
        local key = keyOf(rec)
        local e = want[key]
        if not e then
            e = {prop = rec.prop, fns = {}}
            want[key] = e
        end
        e.fns[#e.fns + 1] = fn
    end
    function T.rotate(want, rec, R, free)
        free = free or 0
        if rec.prop == "C0" then
            local j = rec.j
            T.layer(want, rec, function(b)
                local rot = b.Rotation
                if free > 0 then
                    local rest = RS.animation and RS.animation.original_motor_c0s[j]
                    local t = j.Transform
                    rot = rot:Lerp((rest and rest.Rotation or rot) * CFrame.new(t.Position) * t:Inverse(), free)
                end
                return CFrame.new(b.Position) * R * rot
            end)
        else
            local A = rec.att0.Rotation
            local Q = A:Inverse() * R * A
            T.layer(want, rec, function(b)
                local w = Q * b
                if free > 0 then w = w:Lerp(CFrame.new(b.Position) * Q, free) end
                return w
            end)
        end
    end
    function T.apply(want)
        for key, e in want do
            local j = instOf(key)
            if j.Parent then
                local now = j[e.prop]
                if now ~= T.last[key] then T.base[key] = now end
                local w = T.base[key]
                for _, fn in e.fns do w = fn(w) end
                if w ~= now then j[e.prop] = w end
                T.last[key] = w
                T.live[key] = e.prop
            end
        end
        for key, prop in T.live do
            if not want[key] then
                local j = instOf(key)
                if j.Parent and T.base[key] ~= nil and j[prop] == T.last[key] then
                    pcall(function() j[prop] = T.base[key] end)
                end
                T.live[key], T.last[key], T.base[key] = nil, nil, nil
            end
        end
    end

    function T.mouseDir(from)
        local cam = workspace.CurrentCamera
        if not cam then return nil end
        local m = uis:GetMouseLocation()
        local ray = cam:ViewportPointToRay(m.X, m.Y)
        local rc, cc = realChar(), cloneChar()
        if not T.params or T.paramsFor ~= rc or T.paramsClone ~= cc then
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            local skip = {}
            if rc then skip[#skip + 1] = rc end
            if cc then skip[#skip + 1] = cc end
            params.FilterDescendantsInstances = skip
            T.params, T.paramsFor, T.paramsClone = params, rc, cc
        end
        local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, T.params)
        local point = hit and hit.Position or ray.Origin + ray.Direction * 1000
        local d = point - from
        if d.Magnitude < 0.5 then return nil end
        return d.Unit
    end
    local function aim(rec, dir, maxYaw, minPitch, maxPitch, free)
        local d = rec.p0.CFrame:VectorToObjectSpace(dir)
        local yaw = math.atan2(-d.X, -d.Z)
        if not free and math.abs(yaw) > math.rad(115) then return 0, 0 end
        local pitch = math.asin(math.clamp(d.Y, -1, 1))
        return math.clamp(yaw, -maxYaw, maxYaw), math.clamp(pitch, minPitch, maxPitch)
    end

    function T.headStep(dt, body, want)
        local H = T.head
        local rec = T.joint(body, "Head")
        if not (rec and rec.p0.Parent) then return end
        local gy, gp = 0, 0
        local live = H.on and not busy("Head")
        if live then
            local cam = workspace.CurrentCamera
            local head = body:FindFirstChild("Head")
            local dir
            if H.mode == "mouse" then
                dir = T.mouseDir(head and head.Position or rec.p0.Position)
            else
                dir = cam and cam.CFrame.LookVector
            end
            if dir then
                if H.free then
                    gy, gp = aim(rec, dir, math.pi, math.rad(-85), math.rad(85), true)
                else
                    gy, gp = aim(rec, dir, math.rad(75), math.rad(-50), math.rad(60))
                end
            end
        end
        H.yaw, H.pitch = turn(H.yaw, gy, 12, dt), ease(H.pitch, gp, 12, dt)
        H.yaw = (H.yaw + math.pi) % (2 * math.pi) - math.pi
        H.fk = ease(H.fk, (live and H.free) and 1 or 0, 10, dt)
        if H.fk < 0.002 then H.fk = 0 elseif H.fk > 0.998 then H.fk = 1 end
        if not H.on and H.fk == 0 and math.abs(H.yaw) + math.abs(H.pitch) < 0.002 then
            H.yaw, H.pitch = 0, 0
            return
        end
        T.rotate(want, rec, CFrame.Angles(0, H.yaw, 0) * CFrame.Angles(H.pitch, 0, 0), H.fk)
    end

    function T.torsoStep(dt, body, want)
        local B = T.torso
        local name = isR6(body) and "Torso" or "UpperTorso"
        local rec = T.joint(body, name)
        if not (rec and rec.p0.Parent) then return end
        local gy, gp, gr = 0, 0, 0
        local live = B.on and not busy(name)
        if live then
            local k = B.strength
            local cam = workspace.CurrentCamera
            if cam then
                if B.free then
                    gy, gp = aim(rec, cam.CFrame.LookVector, math.pi, math.rad(-80), math.rad(80), true)
                else
                    local yaw, pitch = aim(rec, cam.CFrame.LookVector, math.rad(60), math.rad(-80), math.rad(80))
                    gy, gp = yaw * k, math.clamp(pitch * 0.4, math.rad(-22), math.rad(22)) * k
                end
            end
            local cc = cloneChar()
            local hrp = cc and cc:FindFirstChild("HumanoidRootPart")
            if hrp then
                local v = rec.p0.CFrame:VectorToObjectSpace(hrp.AssemblyLinearVelocity)
                gp -= math.rad(9) * math.clamp(-v.Z / 16, -1, 1) * k
                gr = -math.rad(7) * math.clamp(v.X / 16, -1, 1) * k
            end
        end
        B.yaw, B.pitch, B.roll = turn(B.yaw, gy, 8, dt), ease(B.pitch, gp, 8, dt), ease(B.roll, gr, 8, dt)
        B.yaw = (B.yaw + math.pi) % (2 * math.pi) - math.pi
        B.fk = ease(B.fk, (live and B.free) and 1 or 0, 8, dt)
        if B.fk < 0.002 then B.fk = 0 elseif B.fk > 0.998 then B.fk = 1 end
        if not B.on and B.fk == 0 and math.abs(B.yaw) + math.abs(B.pitch) + math.abs(B.roll) < 0.002 then
            B.yaw, B.pitch, B.roll = 0, 0, 0
            return
        end
        T.rotate(want, rec, CFrame.Angles(0, B.yaw, 0) * CFrame.Angles(B.pitch, 0, B.roll), B.fk)
    end

    local function jointLike(d)
        return d:IsA("BallSocketConstraint") or d:IsA("HingeConstraint") or d:IsA("UniversalConstraint")
            or d:IsA("RodConstraint") or d:IsA("RopeConstraint") or d:IsA("SpringConstraint")
            or d:IsA("PrismaticConstraint") or d:IsA("CylindricalConstraint")
    end
    local function ownerPart(x)
        if x and x:IsA("Attachment") then x = x.Parent end
        if x and x:IsA("BasePart") then return x end
        return nil
    end
    function T.taken(p)
        if RS.pole.skip[p] or RS.reach.skip[p] or RS.free.skip[p] then return true end
        for _, arm in RS.reach.arms do
            if arm.upper == p or arm.lower == p or arm.hand == p then return true end
        end
        return false
    end
    function T.claim(key, parts, allowRoot)
        local rc = realChar()
        local root = rc and rc:FindFirstChild("HumanoidRootPart")
        if not root then return nil, "No character" end
        local body = root.AssemblyRootPart
        local asm, reps = {}, {}
        for _, p in parts do
            if T.taken(p) then return nil, "Some of those parts are busy with another trick" end
            local ar = p.AssemblyRootPart
            if ar == body and not allowRoot then return nil, "This game keeps that limb attached to you" end
            if ar and not asm[ar] then
                asm[ar] = true
                reps[#reps + 1] = p
            end
        end
        if #reps == 0 then return nil, "Nothing to move" end
        local moved = {}
        for _, d in rc:GetDescendants() do
            if d:IsA("BasePart") and asm[d.AssemblyRootPart] then
                if T.taken(d) then return nil, "Some of those parts are busy with another trick" end
                moved[d] = true
            end
        end
        local g = {key = key, reps = reps, moved = moved, collide = {}, enabled = {}}
        local function grabs(a, b)
            local inA, inB = a ~= nil and moved[a] == true, b ~= nil and moved[b] == true
            return inA ~= inB
        end
        for _, d in rc:GetDescendants() do
            if d:IsA("Constraint") and not d:IsA("NoCollisionConstraint") and not jointLike(d) then
                if grabs(ownerPart(d.Attachment0), ownerPart(d.Attachment1)) then
                    g.enabled[d] = d.Enabled
                    pcall(function() d.Enabled = false end)
                end
            elseif d:IsA("WeldConstraint") then
                if grabs(d.Part0, d.Part1) then
                    g.enabled[d] = d.Enabled
                    pcall(function() d.Enabled = false end)
                end
            end
        end
        for p in moved do
            g.collide[p] = p.CanCollide
            pcall(function() p.CanCollide = false end)
            RS.free.skip[p] = true
        end
        T.free[key] = g
        return g
    end
    function T.release(key)
        local g = T.free[key]
        if not g then return end
        T.free[key] = nil
        local cc = cloneChar()
        for p in g.moved do
            local src = cc and cc:FindFirstChild(p.Name)
            if p.Parent and src and src:IsA("BasePart") then
                pcall(function()
                    p.CFrame = src.CFrame
                    p.AssemblyLinearVelocity = Vector3.zero
                    p.AssemblyAngularVelocity = Vector3.zero
                end)
            end
        end
        for inst, was in g.enabled do
            if inst.Parent then pcall(function() inst.Enabled = was end) end
        end
        for p, was in g.collide do
            if p.Parent then pcall(function() p.CanCollide = was end) end
            RS.free.skip[p] = nil
        end
    end
    function T.freeStep()
        for _, g in T.free do
            if g.target then
                for _, rep in g.reps do
                    if rep.Parent then
                        local ok, cf = pcall(g.target, rep)
                        if ok and cf then
                            rep.CFrame = cf
                            rep.AssemblyLinearVelocity = Vector3.zero
                            rep.AssemblyAngularVelocity = Vector3.zero
                        end
                    end
                end
            end
        end
    end
    function T.place(want, rec, goal)
        if rec.prop == "C0" then
            local m = rec.j
            T.layer(want, rec, function()
                return rec.p0.CFrame:Inverse() * goal * m.C1 * m.Transform:Inverse()
            end)
        else
            T.layer(want, rec, function()
                return rec.att0:Inverse() * rec.p0.CFrame:Inverse() * goal * rec.att1
            end)
        end
    end

    function T.flyStart()
        local F = T.fly
        if F.on then return true end
        if not API.is_reanimated() then return false, "Reanimate first" end
        local rc, cc = realChar(), cloneChar()
        local croot = cc and cc:FindFirstChild("HumanoidRootPart")
        local hum = cc and cc:FindFirstChildOfClass("Humanoid")
        if not (rc and croot and hum) then return false, "No character" end
        local parts = {}
        for _, id in ORDER do
            if F.parts[id] then
                for _, p in partsOf(rc, id) do parts[#parts + 1] = p end
            end
        end
        if #parts == 0 then return false, "Pick at least one part to fly" end
        local _, ry = croot.CFrame:ToOrientation()
        F.home = CFrame.new(croot.Position) * CFrame.Angles(0, ry, 0)
        F.cf, F.yaw, F.vel = F.home, ry, Vector3.zero
        if RS.puppet.active then
            F.puppet = parts
        else
            local g, err = T.claim("fly", parts, true)
            if not g then return false, err end
            g.target = function(rep)
                local src = cc:FindFirstChild(rep.Name)
                if not (src and src:IsA("BasePart") and F.cf) then return nil end
                return F.cf * croot.CFrame:Inverse() * src.CFrame
            end
        end
        F.root, F.hum = croot, hum
        F.anchored = croot.Anchored
        F.jp, F.jh = hum.JumpPower, hum.JumpHeight
        pcall(function() croot.Anchored = true end)
        pcall(function()
            hum.JumpPower = 0
            hum.JumpHeight = 0
        end)
        local subject = (F.parts.head and rc:FindFirstChild("Head")) or (F.parts.torso and (rc:FindFirstChild("UpperTorso") or rc:FindFirstChild("Torso"))) or parts[1]
        local cam = workspace.CurrentCamera
        if cam and subject then
            F.subject, F.oldSubject = subject, cam.CameraSubject
            pcall(function() cam.CameraSubject = subject end)
        end
        F.on = true
        return true, RS.puppet.active and "local" or "shared"
    end
    function T.flyStop()
        local F = T.fly
        if not F.on then return end
        F.on, F.puppet = false, nil
        T.release("fly")
        if F.root and F.root.Parent then pcall(function() F.root.Anchored = F.anchored == true end) end
        if F.hum and F.hum.Parent then
            pcall(function()
                F.hum.JumpPower = F.jp or 50
                F.hum.JumpHeight = F.jh or 7.2
            end)
        end
        local cam = workspace.CurrentCamera
        if cam and F.subject and cam.CameraSubject == F.subject then
            pcall(function() cam.CameraSubject = (F.hum and F.hum.Parent and F.hum) or F.oldSubject end)
        end
        F.root, F.hum, F.subject, F.oldSubject, F.cf, F.home = nil, nil, nil, nil, nil, nil
    end
    function T.moveVector()
        if T.controls == nil then
            T.controls = false
            pcall(function()
                local ps = me():FindFirstChildOfClass("PlayerScripts") or me():FindFirstChild("PlayerScripts")
                local pm = ps and ps:FindFirstChild("PlayerModule")
                local mod = pm and require(pm)
                local c = mod and mod:GetControls()
                if c and type(c.GetMoveVector) == "function" then T.controls = c end
            end)
        end
        if not T.controls then return nil end
        local ok, v = pcall(T.controls.GetMoveVector, T.controls)
        return ok and typeof(v) == "Vector3" and v or nil
    end
    function T.flyDrive(dt)
        local F = T.fly
        local cam = workspace.CurrentCamera
        if not (cam and F.cf) then return end
        local look, right = cam.CFrame.LookVector, cam.CFrame.RightVector
        local flatLook = Vector3.new(look.X, 0, look.Z)
        flatLook = flatLook.Magnitude > 1e-3 and flatLook.Unit or Vector3.new(0, 0, -1)
        local flatRight = Vector3.new(right.X, 0, right.Z)
        flatRight = flatRight.Magnitude > 1e-3 and flatRight.Unit or Vector3.new(1, 0, 0)
        local typing = uis:GetFocusedTextBox() ~= nil
        local hum = F.hum and F.hum.Parent and F.hum or nil
        local md = hum and hum.MoveDirection or Vector3.zero
        if md.Magnitude < 0.01 then
            local mv = T.moveVector()
            if mv and mv.Magnitude > 0.01 then md = flatRight * mv.X + flatLook * -mv.Z end
        end
        if md.Magnitude < 0.01 and not typing then
            local x, z = 0, 0
            if uis:IsKeyDown(Enum.KeyCode.D) or uis:IsKeyDown(Enum.KeyCode.Right) then x += 1 end
            if uis:IsKeyDown(Enum.KeyCode.A) or uis:IsKeyDown(Enum.KeyCode.Left) then x -= 1 end
            if uis:IsKeyDown(Enum.KeyCode.W) or uis:IsKeyDown(Enum.KeyCode.Up) then z += 1 end
            if uis:IsKeyDown(Enum.KeyCode.S) or uis:IsKeyDown(Enum.KeyCode.Down) then z -= 1 end
            md = flatRight * x + flatLook * z
        end
        local fwd, side = md:Dot(flatLook), md:Dot(flatRight)
        local up = 0
        if not typing then
            if uis:IsKeyDown(Enum.KeyCode.Space) or uis:IsKeyDown(Enum.KeyCode.E) then up += 1 end
            if uis:IsKeyDown(Enum.KeyCode.LeftControl) or uis:IsKeyDown(Enum.KeyCode.Q) then up -= 1 end
        end
        if up == 0 and hum and hum.Jump then up = 1 end
        local dir = look * fwd + right * side + Vector3.yAxis * up
        if dir.Magnitude > 1 then dir = dir.Unit end
        F.vel = F.vel:Lerp(dir * F.speed, 1 - math.exp(-6 * dt))
        if F.vel.Magnitude < 0.01 then F.vel = Vector3.zero end
        F.yaw = turn(F.yaw, math.atan2(-flatLook.X, -flatLook.Z), 8, dt)
        F.cf = CFrame.new(F.cf.Position + F.vel * dt) * CFrame.Angles(0, F.yaw, 0)
    end
    function T.flyPuppet(body, want)
        local F = T.fly
        local croot = F.root
        if not (croot and croot.Parent and F.cf) then return end
        local picked = {}
        for _, p in F.puppet do picked[p] = true end
        local D = F.cf * croot.CFrame:Inverse()
        for _, p in F.puppet do
            local rec = p.Parent == body and T.joint(body, p.Name) or nil
            if rec and not picked[rec.p0] then
                if rec.prop == "C0" then
                    T.layer(want, rec, function(b)
                        local P0 = rec.p0.CFrame
                        return P0:Inverse() * D * P0 * b
                    end)
                else
                    T.layer(want, rec, function(b)
                        local P0 = rec.p0.CFrame
                        return rec.att0:Inverse() * P0:Inverse() * D * P0 * rec.att0 * b
                    end)
                end
            end
        end
    end

    -- R6 has one-piece limbs, so each R15 part name maps to the R6 part that holds it.
    local R6_PART = {
        UpperTorso = "Torso", LowerTorso = "Torso",
        LeftUpperArm = "Left Arm", LeftLowerArm = "Left Arm", LeftHand = "Left Arm",
        RightUpperArm = "Right Arm", RightLowerArm = "Right Arm", RightHand = "Right Arm",
        LeftUpperLeg = "Left Leg", LeftLowerLeg = "Left Leg", LeftFoot = "Left Leg",
        RightUpperLeg = "Right Leg", RightLowerLeg = "Right Leg", RightFoot = "Right Leg",
    }
    local TORSO_NAMES = {UpperTorso = true, Torso = true}
    -- The part of their body to hold: the one picked in the window, else their torso.
    function T.grip(plr, partName)
        local ch = plr and plr.Character
        if not ch then return nil end
        local p
        if partName then
            p = ch:FindFirstChild(partName) or (R6_PART[partName] and ch:FindFirstChild(R6_PART[partName]))
        end
        p = (p and p:IsA("BasePart") and p) or ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso") or ch:FindFirstChild("HumanoidRootPart")
        if p and p:IsA("BasePart") then return p end
        return nil
    end
    -- Where on that part the limb goes. With no part picked (the default): the side of their chest
    -- that faces you, with your right limb on your right, so your arms don't cross over each other.
    -- With a part picked (Torso included): the middle of that part.
    local function gripPoint(limb, part, partName)
        if partName or not (part and TORSO_NAMES[part.Name]) then return Vector3.zero end
        local g = GRIP[limb]
        local cc = cloneChar()
        local mine = cc and cc:FindFirstChild("HumanoidRootPart")
        if not (g and mine) then return g end
        local pcf = part.CFrame
        local facing = (mine.Position - pcf.Position):Dot(pcf.LookVector) >= 0 -- you're in front of them
        local sameWay = mine.CFrame.RightVector:Dot(pcf.RightVector) >= 0
        return Vector3.new(sameWay and g.X or -g.X, g.Y, facing and g.Z or -g.Z)
    end
    function T.attachClear(limb)
        local e = T.attach[limb]
        if not e then return end
        T.attach[limb] = nil
        if e.mode == "reach" then
            pcall(API.reach_set, e.key, nil)
        elseif e.mode == "free" then
            T.release(e.key)
        end
    end
    function T.attachSet(limb, plr, partName)
        if not GRIP[limb] then return false, "Pick an arm or a leg" end
        T.attachClear(limb)
        if plr == nil then return true end
        if typeof(plr) ~= "Instance" or not plr:IsA("Player") or not plr.Parent then return false, "That player left" end
        if plr == me() then return false, "Pick someone else" end
        if not API.is_reanimated() then return false, "Reanimate first" end
        local tp = T.grip(plr, partName)
        if not tp then return false, plr.DisplayName .. " has no character right now" end
        local rc = realChar()
        if not rc then return false, "No character" end
        local e = {player = plr, part = tp, key = "attach_" .. limb, limb = limb, partName = partName}
        if not isR6(rc) and API.reach_set then
            local ok, err = API.reach_set(e.key, tp.CFrame:PointToWorldSpace(gripPoint(limb, tp, partName)), tp)
            if ok then
                e.mode = "reach"
                T.attach[limb] = e
                return true
            end
            e.reachErr = err
            if err == "That limb is busy" or err == "That arm is in your pole" then return false, err end
        end
        local parts = partsOf(rc, limb)
        if #parts == 0 then return false, "That limb is missing" end
        for _, p in parts do
            if T.taken(p) then return false, "That limb is busy" end
        end
        e.parts = parts
        if RS.puppet.active then
            e.mode = "puppet"
        else
            local g, err = T.claim(e.key, parts, false)
            if not g then return false, err end
            local first = parts[1]
            g.target = function(rep)
                local t = e.part
                if not (t and t.Parent) then return nil end
                local cc = cloneChar()
                local a, b = cc and cc:FindFirstChild(first.Name), cc and cc:FindFirstChild(rep.Name)
                local rel = (a and b and a:IsA("BasePart") and b:IsA("BasePart")) and a.CFrame:ToObjectSpace(b.CFrame) or CFrame.identity
                return t.CFrame * CFrame.new(gripPoint(limb, t, e.partName)) * rel
            end
            e.mode = "free"
        end
        T.attach[limb] = e
        return true
    end
    function T.attachStep(body, want)
        for limb, e in T.attach do
            local plr = e.player
            if not plr.Parent then
                T.attachClear(limb)
                continue
            end
            local tp = T.grip(plr, e.partName)
            local gp = tp and gripPoint(limb, tp, e.partName)
            if tp ~= e.part or (gp and gp ~= e.gripLocal) then
                e.part, e.gripLocal = tp, gp
                if tp and e.mode == "reach" then
                    pcall(API.reach_set, e.key, tp.CFrame:PointToWorldSpace(gp), tp)
                end
            end
            if e.mode == "reach" and API.reach_active and not API.reach_active(e.key) then
                T.attach[limb] = nil
            elseif e.mode == "puppet" and tp then
                local first = e.parts and e.parts[1]
                local rec = first and first.Parent == body and T.joint(body, first.Name) or nil
                if rec then T.place(want, rec, tp.CFrame * CFrame.new(gripPoint(limb, tp, e.partName))) end
            end
        end
    end

    function T.aim(rec, b, target)
        local att0, att1
        if rec.prop == "C0" then
            att0, att1 = b, rec.j.C1
        else
            att0, att1 = rec.att0, rec.att1
        end
        local pivot = (rec.p0.CFrame * att0).Position
        local d = target - pivot
        if d.Magnitude < 0.05 then return b end
        local dir = d.Unit
        local up = math.abs(dir.Y) > 0.98 and rec.p0.CFrame.LookVector or Vector3.yAxis
        local rot = CFrame.lookAt(Vector3.zero, dir, up) * CFrame.Angles(math.pi / 2, 0, 0)
        local goal = CFrame.new(pivot - rot:VectorToWorldSpace(att1.Position)) * rot
        if rec.prop == "C0" then
            return rec.p0.CFrame:Inverse() * goal * att1 * rec.j.Transform:Inverse()
        end
        return rec.att0:Inverse() * rec.p0.CFrame:Inverse() * goal * rec.att1
    end
    function T.restOf(r)
        if r.prop ~= "C0" then return CFrame.identity end
        return RS.animation.original_motor_c0s[r.j] or r.j.C0
    end
    function T.armJoints(body, side)
        local out = {}
        for _, part in partsOf(body, side == "left" and "leftArm" or "rightArm") do
            local r = T.joint(body, part.Name)
            if r then out[#out + 1] = r end
        end
        return out
    end
    function T.settle(rest)
        for j, r in rest do
            if j.Parent then pcall(function() j[r.prop] = r.cf end) end
        end
    end
    function T.pointStep(dt, body, want)
        for side, p in T.point do
            if p.goal == 1 then
                p.t = math.min(1, p.t + dt / 0.18)
            else
                p.t = math.max(0, p.t - dt / 0.15)
            end
            for _, r in T.armJoints(body, side) do
                if not p.rest[r.j] then p.rest[r.j] = {prop = r.prop, cf = T.restOf(r)} end
            end
            if p.goal == 0 and p.t <= 0 then
                T.settle(p.rest)
                T.point[side] = nil
                continue
            end
            if p.surface then
                if p.surface.Parent then
                    p.target = p.surface.CFrame:PointToWorldSpace(p.grip)
                else
                    p.surface = nil
                end
            end
            local e = 1 - (1 - p.t) ^ 3
            local target = p.target
            local parts = partsOf(body, side == "left" and "leftArm" or "rightArm")
            local rec = parts[1] and T.joint(body, parts[1].Name)
            if rec then
                T.layer(want, rec, function(b)
                    return b:Lerp(T.aim(rec, b, target), e)
                end)
                for i = 2, #parts do
                    local r = T.joint(body, parts[i].Name)
                    if r then
                        T.layer(want, r, function(b)
                            local rest = CFrame.identity
                            if r.prop == "C0" then
                                rest = (RS.animation.original_motor_c0s[r.j] or b) * r.j.Transform:Inverse()
                            end
                            return b:Lerp(rest, e)
                        end)
                    end
                end
            end
        end
    end

    function T.legsRestore()
        local L = T.legs
        local a = L.applied
        L.applied, L.s, L.vel, L.m = nil, 1, 0, 0
        if not a then return end
        for _, it in a.scaled do
            if it.inst.Parent then pcall(function() it.inst[it.prop] = it.orig end) end
        end
        T.settle(a.rest)
    end
    function T.legsScale(a, k)
        for _, it in a.scaled do
            if it.inst.Parent then
                local kk = type(k) == "table" and (k[it.group] or 1) or k
                local e = kk - 1
                local o, v = it.orig, nil
                if it.kind == "size" then
                    v = Vector3.new(o.X, o.Y + e * it.by, o.Z)
                elseif it.kind == "cf" then
                    v = CFrame.new(o.X, o.Y + e * it.by, o.Z) * o.Rotation
                elseif it.kind == "hip" then
                    v = o + e * a.span
                end
                if v ~= nil then pcall(function() it.inst[it.prop] = v end) end
            end
        end
    end
    local function isSkinned(part)
        if not part:IsA("MeshPart") then return false end
        local ok, v = pcall(function() return part.HasSkinnedMesh end)
        if ok and v ~= nil then return v == true end
        if type(gethiddenproperty) == "function" then
            local ok2, v2 = pcall(gethiddenproperty, part, "HasSkinnedMesh")
            if ok2 then return v2 == true end
        end
        return false
    end
    function T.skinnedRig(body)
        for _, d in body:GetChildren() do
            if d:IsA("BasePart") and isSkinned(d) then return true end
        end
        return false
    end
    local function asPose(rec)
        if rec and rec.prop == "C0" then return {j = rec.j, prop = "Transform", p0 = rec.p0, motor = true} end
        return rec
    end
    local function jointFrames(rec)
        if rec.prop == "C0" or rec.motor then
            return RS.animation.original_motor_c0s[rec.j] or rec.j.C0, rec.j.C1
        end
        return rec.j.Attachment0.CFrame, rec.j.Attachment1.CFrame
    end
    function T.stretchCapture(ids, withHeight)
        local body = API.get_anim_body and API.get_anim_body()
        local cc, rc = cloneChar(), realChar()
        local hum = cc and cc:FindFirstChildOfClass("Humanoid")
        if not (body and body.Parent and hum) then return nil, "Reanimate first" end
        local a = {scaled = {}, rest = {}, legs = {}, span = 0, body = body, skin = T.skinnedRig(body)}
        local group
        local function track(inst, prop, kind, by)
            if inst then a.scaled[#a.scaled + 1] = {inst = inst, prop = prop, kind = kind, by = by or 0, group = group, orig = inst[prop]} end
        end
        local function grow(part, d)
            if a.skin then return end
            track(part, "Size", "size", d)
            local twin = rc and rc ~= body and rc:FindFirstChild(part.Name)
            if twin and twin:IsA("BasePart") then track(twin, "Size", "size", d) end
        end
        local function hold(rec)
            if rec then a.rest[rec.j] = {prop = rec.prop, cf = T.restOf(rec)} end
        end
        local function pivot(rec, which)
            local j0, j1 = jointFrames(rec)
            return (which == 0 and j0 or j1).Position
        end
        local function slide(rec, which, by)
            if a.skin then return end
            if rec.prop == "C0" then
                if which == 1 then track(rec.j, "C1", "cf", by) end
                return
            end
            track(rec.j[which == 0 and "Attachment0" or "Attachment1"], "CFrame", "cf", by)
        end
        local function pick(rec)
            if a.skin then return asPose(rec) end
            return rec
        end
        local ok, err = pcall(function()
            for _, id in ids do
                group = id
                local parts = partsOf(body, id)
                local free = #parts > 0
                for _, p in parts do
                    if T.taken(p) then free = false end
                end
                local hip = free and pick(T.joint(body, parts[1].Name))
                if hip then
                    local leg = {id = id, sign = (id == "leftLeg" or id == "leftArm") and 1 or -1, arm = id == "leftArm" or id == "rightArm", hip = hip, parts = parts}
                    leg.base, leg.top = pivot(hip, 0), pivot(hip, 1)
                    hold(hip)
                    local span = 0
                    local knee = parts[2] and pick(T.joint(body, parts[2].Name))
                    local ankle = parts[3] and pick(T.joint(body, parts[3].Name))
                    if knee and ankle then
                        leg.knee, leg.ankle = knee, ankle
                        hold(knee)
                        hold(ankle)
                        leg.bot, leg.mid, leg.low, leg.tip = pivot(knee, 0), pivot(knee, 1), pivot(ankle, 0), pivot(ankle, 1)
                        local dU = leg.top.Y - leg.bot.Y
                        local dL = leg.mid.Y - leg.low.Y
                        leg.dU, leg.dL = dU, dL
                        leg.tipVec = Vector3.new(0, -parts[3].Size.Y * 0.5, 0) - leg.tip
                        leg.tipLen = leg.tipVec.Magnitude
                        grow(parts[1], dU)
                        grow(parts[2], dL)
                        slide(hip, 1, dU / 2)
                        slide(knee, 0, -dU / 2)
                        slide(knee, 1, dL / 2)
                        slide(ankle, 0, -dL / 2)
                        if a.skin then
                            local f0, f1 = jointFrames(ankle)
                            local sole = math.min(parts[3].Size.Y * 0.5, 0.6)
                            leg.claw = (f0 * f1:Inverse() * CFrame.new(0, -sole, 0)).Position - leg.mid
                            leg.kneeBy = -(dU + dL)
                        else
                            if knee.prop == "C0" then leg.kneeBy = -dU / 2 end
                            if ankle.prop == "C0" then leg.ankleBy = -dL / 2 end
                        end
                        span = dU + dL
                    else
                        local d = leg.top.Y + parts[1].Size.Y * 0.5
                        leg.dU = d
                        grow(parts[1], d)
                        slide(hip, 1, d / 2)
                        span = d
                    end
                    if not leg.arm then a.span = math.max(a.span, span) end
                    a.legs[#a.legs + 1] = leg
                end
            end
        end)
        if not ok then return nil, tostring(err) end
        if #a.legs == 0 then return nil, "No limbs to stretch" end
        group = nil
        if withHeight then
            track(hum, "HipHeight", "hip")
            local realHum = rc and rc ~= cc and rc:FindFirstChildOfClass("Humanoid")
            if realHum then track(realHum, "HipHeight", "hip") end
        end
        return a
    end
    function T.legsCapture()
        if T.legs.applied then return true end
        local a, err = T.stretchCapture({"leftLeg", "rightLeg"}, true)
        if not a then return false, err end
        T.legs.applied, T.legs.s, T.legs.vel = a, 1, 0
        return true
    end
    local function shiftLayer(want, rec, by, amount)
        if not (rec and by) then return end
        local shift = CFrame.new(0, amount * by, 0)
        if rec.prop == "C0" then
            T.layer(want, rec, function(b) return shift * b end)
            return
        end
        T.layer(want, rec, function(b)
            local j0 = rec.motor and rec.j.C0 or rec.j.Attachment0.CFrame
            return j0:Inverse() * shift * j0 * b
        end)
    end
    function T.legsStep(dt, body, want)
        local L = T.legs
        local a = L.applied
        if not a then
            if L.on and os.clock() >= L.retry then
                L.retry = os.clock() + 1
                pcall(T.legsCapture)
            end
            return
        end
        local goal = L.on and L.length or 1
        local acc = 36 * (goal - L.s) - 6.6 * L.vel
        L.vel += acc * dt
        L.s += L.vel * dt
        if L.s < 1 then L.s, L.vel = 1, math.max(L.vel, 0) end
        if not L.on and L.s - 1 < 0.002 and math.abs(L.vel) < 0.02 then
            T.legsRestore()
            return
        end
        T.legsScale(a, L.s)
        local cc = cloneChar()
        local root = cc and cc:FindFirstChild("HumanoidRootPart")
        local hum = cc and cc:FindFirstChildOfClass("Humanoid")
        local v = root and root.AssemblyLinearVelocity or Vector3.zero
        local speed = Vector3.new(v.X, 0, v.Z).Magnitude
        local walking = hum ~= nil and hum.MoveDirection.Magnitude > 0.05 and speed > 0.5
        L.w = ease(L.w, L.wobble and 1 or 0, 6, dt)
        L.m = ease(L.m, walking and math.clamp(speed / 12, 0, 1) or 0, 5, dt)
        L.phase = (L.phase + dt * (2 + speed * 0.5) * L.m) % (math.pi * 200)
        local amp = L.w * L.m
        local function wob(rec, x, z)
            if rec then
                local turnBy = CFrame.Angles(x, 0, z)
                T.layer(want, rec, function(b) return b * turnBy end)
            end
        end
        for _, leg in a.legs do
            shiftLayer(want, leg.knee, leg.kneeBy, L.s - 1)
            shiftLayer(want, leg.ankle, leg.ankleBy, L.s - 1)
            local ph = L.phase + (leg.sign > 0 and 0 or math.pi)
            wob(leg.hip, math.sin(ph) * 0.9 * amp, math.sin(ph * 2 + 0.6) * 0.35 * amp * leg.sign)
            wob(leg.knee, math.sin(ph * 1.7 + 1.1) * 0.85 * amp, math.sin(ph * 2.3 + 0.4) * 0.45 * amp)
            wob(leg.ankle, math.sin(ph * 2.1 + 2.2) * 0.6 * amp, math.sin(ph * 1.3) * 0.3 * amp)
        end
    end

    local SPIDER_LEG, SPIDER_ARM = 3, 2.4
    local function jointValue(rec, p0, p1)
        if rec.prop == "C0" then
            return p0:Inverse() * p1 * rec.j.C1 * rec.j.Transform:Inverse()
        end
        local j0, j1
        if rec.motor then
            j0, j1 = rec.j.C0, rec.j.C1
        else
            j0, j1 = rec.j.Attachment0.CFrame, rec.j.Attachment1.CFrame
        end
        return j0:Inverse() * p0:Inverse() * p1 * j1
    end
    local function segment(axis, hinge, topLocal, at, along)
        local lu = -((along and along.Magnitude > 1e-4) and along.Unit or -Vector3.yAxis)
        local lx = Vector3.xAxis - lu * Vector3.xAxis:Dot(lu)
        lx = lx.Magnitude > 1e-4 and lx.Unit or lu:Cross(Vector3.zAxis).Unit
        local wu = -axis
        local wx = hinge - wu * hinge:Dot(wu)
        wx = wx.Magnitude > 1e-4 and wx.Unit or wu:Cross(Vector3.zAxis).Unit
        local rot = CFrame.fromMatrix(Vector3.zero, wx, wu, wx:Cross(wu)) * CFrame.fromMatrix(Vector3.zero, lx, lu, lx:Cross(lu)):Inverse()
        return CFrame.new(at - rot:VectorToWorldSpace(topLocal)) * rot
    end
    local function stretchVec(v, k)
        return Vector3.new(v.X, v.Y * k, v.Z)
    end
    function T.spiderRestore()
        local P = T.spider
        local a = P.applied
        P.applied, P.q, P.vel, P.floor = nil, 0, 0, nil
        table.clear(P.feet)
        if not a then return end
        for _, it in a.scaled do
            if it.inst.Parent then pcall(function() it.inst[it.prop] = it.orig end) end
        end
        T.settle(a.rest)
    end
    function T.spiderCapture()
        local P = T.spider
        if P.applied then return true end
        local a, err = T.stretchCapture({"leftLeg", "rightLeg", "leftArm", "rightArm"}, false)
        if not a then return false, err end
        local body = a.body
        local r6 = isR6(body)
        local hrp = body:FindFirstChild("HumanoidRootPart")
        local root = T.joint(body, r6 and "Torso" or "LowerTorso")
        if not (hrp and root) then return false, "No torso to bend" end
        local function keep(rec)
            if not rec then return nil end
            if a.skin then rec = asPose(rec) end
            a.rest[rec.j] = a.rest[rec.j] or {prop = rec.prop, cf = T.restOf(rec)}
            local c0, c1 = jointFrames(rec)
            return {rec = rec, c0 = c0, c1 = c1}
        end
        local leg6 = r6 and body:FindFirstChild("Left Leg")
        a.hrp, a.stand = hrp, leg6 and leg6:IsA("BasePart") and leg6.Size.Y or 2
        a.lifts = {}
        local cc, rc = cloneChar(), realChar()
        for _, model in {cc, rc ~= cc and rc or nil} do
            local h = model and model:FindFirstChildOfClass("Humanoid")
            if h and h.HipHeight > 0.5 then
                local it = {inst = h, prop = "HipHeight", kind = "lift", orig = h.HipHeight}
                a.scaled[#a.scaled + 1] = it
                a.lifts[#a.lifts + 1] = it
            end
        end
        a.root = keep(root)
        a.chest = not r6 and keep(T.joint(body, "UpperTorso")) or nil
        a.neck = keep(T.joint(body, "Head"))
        P.applied, P.q, P.vel, P.floor = a, 0, 0, nil
        table.clear(P.feet)
        return true
    end
    function T.spiderStep(dt, body, want)
        local P = T.spider
        local a = P.applied
        if not a then
            if P.on and os.clock() >= P.retry then
                P.retry = os.clock() + 1
                pcall(T.spiderCapture)
            end
            return
        end
        P.vel += (36 * ((P.on and 1 or 0) - P.q) - 6.6 * P.vel) * dt
        P.q += P.vel * dt
        if P.q < 0 then P.q, P.vel = 0, math.max(P.vel, 0) end
        if not P.on and P.q < 0.002 and math.abs(P.vel) < 0.02 then
            T.spiderRestore()
            return
        end
        local q = P.q
        local w = math.clamp(q, 0, 1)
        for _, it in a.lifts do
            if it.inst.Parent then pcall(function() it.inst.HipHeight = it.orig * (1 + (P.height * P.span - 1) * w) end) end
        end
        local hrp = a.hrp
        if not hrp.Parent then return end
        local H = hrp.CFrame
        local function link(j, parentCF, extra)
            return parentCF * j.c0 * (extra or CFrame.identity) * j.c1:Inverse()
        end
        local function put(rec, value)
            T.layer(want, rec, function(b) return b:Lerp(value, w) end)
        end
        local rootCF = link(a.root, H, CFrame.Angles(-math.pi / 2, 0, 0))
        put(a.root.rec, jointValue(a.root.rec, H, rootCF))
        local chestCF = rootCF
        if a.chest then
            chestCF = link(a.chest, rootCF)
            put(a.chest.rec, jointValue(a.chest.rec, rootCF, chestCF))
        end
        if a.neck then
            local headCF = link(a.neck, chestCF, CFrame.Angles(math.rad(75), 0, 0))
            put(a.neck.rec, jointValue(a.neck.rec, chestCF, headCF))
        end
        local cc = cloneChar()
        local hum = cc and cc:FindFirstChildOfClass("Humanoid")
        local croot = cc and cc:FindFirstChild("HumanoidRootPart")
        local stand = hum and hum.HipHeight or 0
        if stand <= 0 then stand = a.stand or 2 end
        local rawFloor = H.Position.Y - (stand + hrp.Size.Y * 0.5)
        P.floor = P.floor and (P.floor + (rawFloor - P.floor) * math.min(1, dt * 6)) or rawFloor
        local floorY = P.floor
        local look = H.LookVector
        local flat = Vector3.new(look.X, 0, look.Z)
        flat = flat.Magnitude > 1e-3 and flat.Unit or Vector3.new(0, 0, -1)
        local right = flat:Cross(Vector3.yAxis)
        local v = croot and croot.AssemblyLinearVelocity or Vector3.zero
        v = Vector3.new(v.X, 0, v.Z)
        local params
        local okParams = pcall(function()
            local skip = {}
            for _, plr in players:GetPlayers() do
                if plr.Character then skip[#skip + 1] = plr.Character end
            end
            local rc = realChar()
            if cc then skip[#skip + 1] = cc end
            if rc then skip[#skip + 1] = rc end
            params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = skip
            params.RespectCanCollide = true
        end)
        local function groundAt(pos)
            if okParams and params then
                local ok, hit = pcall(function()
                    return workspace:Raycast(Vector3.new(pos.X, pos.Y + 3, pos.Z), Vector3.new(0, -80, 0), params)
                end)
                if ok and hit then return hit.Position.Y, true end
            end
            return floorY, false
        end
        local stepping = {}
        for _, f in P.feet do
            if f.t then stepping[f.pair] = true end
        end
        local scale, radius = {}, {}
        for _, leg in a.legs do
            local h = math.max(((leg.arm and chestCF or rootCF) * leg.base).Y - floorY, 0)
            local base = leg.arm and SPIDER_ARM or SPIDER_LEG
            local unit, tipLen = leg.dU, 0
            if leg.claw then
                unit = (leg.bot - leg.top).Magnitude + leg.claw.Magnitude
            elseif leg.knee then
                unit, tipLen = leg.dU + leg.dL, leg.tipLen
            end
            local ratio = leg.knee and 0.66 or 0.999
            local r = ((leg.arm and 1.4 or 1.6) * unit + tipLen) * P.span
            local k = math.max(base, leg.knee and (h / (leg.arm and 0.62 or 0.52) - tipLen) / unit or h / (0.95 * unit))
            k = math.max(k, (math.sqrt(r * r + h * h) / ratio - tipLen) / unit)
            scale[leg.id] = 1 + (k - 1) * q
            radius[leg.id] = r
        end
        local tips, dirs = {}, {}
        for _, leg in a.legs do
            local parentCF = leg.arm and chestCF or rootCF
            local r = radius[leg.id]
            local hip = parentCF * leg.base
            local side = leg.sign > 0 and -1 or 1
            local ang = math.rad(leg.arm and 40 or 25)
            local dir = (right * side * math.cos(ang) + flat * (leg.arm and 1 or -1) * math.sin(ang)).Unit
            local spot = Vector3.new(hip.X, 0, hip.Z) + dir * r
            local idealY, idealHit = groundAt(Vector3.new(spot.X, hip.Y, spot.Z))
            local ideal = Vector3.new(spot.X, idealY, spot.Z)
            local f = P.feet[leg.id]
            if not f then
                f = {planted = ideal, held = idealHit, pair = (leg.id == "leftArm" or leg.id == "rightLeg") and 1 or 2}
                P.feet[leg.id] = f
            end
            local drift = (Vector3.new(ideal.X, 0, ideal.Z) - Vector3.new(f.planted.X, 0, f.planted.Z)).Magnitude
            if drift > r * 3 + 4 then f.planted, f.held, f.t = ideal, idealHit, nil end
            if not f.t and drift > math.max(0.6, r * 0.35) and not stepping[3 - f.pair] then
                local ahead = ideal + v * 0.15
                local aheadY, aheadHit = groundAt(Vector3.new(ahead.X, hip.Y, ahead.Z))
                f.from, f.to, f.toHeld, f.t = f.planted, Vector3.new(ahead.X, aheadY, ahead.Z), aheadHit, 0
                f.dur = 0.17 * math.clamp(math.sqrt(r / 3), 1, 3)
                stepping[f.pair] = true
            end
            if not f.held then f.planted = Vector3.new(f.planted.X, floorY, f.planted.Z) end
            local tip = f.planted
            if f.t then
                if not f.toHeld then f.to = Vector3.new(f.to.X, floorY, f.to.Z) end
                f.t = math.min(1, f.t + dt / (f.dur or 0.17))
                local e = f.t * f.t * (3 - 2 * f.t)
                tip = f.from:Lerp(f.to, e) + Vector3.yAxis * (math.sin(math.pi * f.t) * math.min(r * 0.3, 4 + r * 0.12))
                if f.t >= 1 then f.planted, f.held, f.t = f.to, f.toHeld, nil end
            end
            tips[leg.id], dirs[leg.id] = tip, dir
            if not leg.knee then
                local reach = (tip - hip).Magnitude / leg.dU
                scale[leg.id] = 1 + (math.max(1, reach) - 1) * q
            end
        end
        T.legsScale(a, scale)
        for _, leg in a.legs do
            local parentCF = leg.arm and chestCF or rootCF
            local k = scale[leg.id]
            local hip = parentCF * leg.base
            local tip, dir = tips[leg.id], dirs[leg.id]
            if leg.claw then
                local thigh, shin = leg.bot - leg.top, leg.claw
                local out = Vector3.new(tip.X - hip.X, 0, tip.Z - hip.Z)
                out = out.Magnitude > 1e-3 and out.Unit or dir
                local rise = math.rad(leg.arm and 50 or 58)
                local axisU = out * math.cos(rise) + Vector3.yAxis * math.sin(rise)
                local bend = hip + axisU * thigh.Magnitude
                local plant = math.rad(66)
                local top = tip + (Vector3.yAxis * math.sin(plant) - out * math.cos(plant)) * shin.Magnitude
                local axisL = (tip - top).Unit
                local tube = top - bend
                local hinge = axisU:Cross(tube.Magnitude > 1e-3 and tube.Unit or axisL)
                if hinge.Magnitude < 1e-3 then hinge = out:Cross(Vector3.yAxis) end
                hinge = hinge.Unit * (leg.arm and 1 or -1)
                local upperCF = segment(axisU, hinge, leg.top, hip, thigh)
                local lowerCF = segment(axisL, hinge, leg.mid, top, shin)
                put(leg.hip, jointValue(leg.hip, parentCF, upperCF))
                put(leg.knee, jointValue(leg.knee, upperCF, lowerCF))
                put(leg.ankle, CFrame.identity)
            elseif leg.knee then
                local thigh = leg.bot - leg.top
                local aLen, bSeg = stretchVec(thigh, k).Magnitude, stretchVec(leg.low - leg.mid, k).Magnitude
                local bLen = bSeg + leg.tipLen
                local toTip = tip - hip
                local along = toTip.Magnitude > 1e-4 and toTip.Unit or -Vector3.yAxis
                local d = math.clamp(toTip.Magnitude, math.abs(aLen - bLen) + 0.01, aLen + bLen - 0.01)
                local pole = Vector3.yAxis + dir * 0.35
                pole = pole - along * pole:Dot(along)
                pole = pole.Magnitude > 1e-4 and pole.Unit or right
                local cosA = math.clamp((aLen * aLen + d * d - bLen * bLen) / (2 * aLen * d), -1, 1)
                local knee = hip + along * (aLen * cosA) + pole * (aLen * math.sqrt(1 - cosA * cosA))
                local axisU = (knee - hip).Unit
                local axisL = (hip + along * d - knee).Unit
                local hinge = axisU:Cross(axisL)
                if hinge.Magnitude < 1e-3 then hinge = axisU:Cross(pole) end
                hinge = hinge.Unit * (leg.arm and 1 or -1)
                local topU = leg.top + Vector3.new(0, (k - 1) * leg.dU / 2, 0)
                local topL = leg.mid + Vector3.new(0, (k - 1) * leg.dL / 2, 0)
                local upperCF = segment(axisU, hinge, topU, hip, stretchVec(thigh, k))
                local lowerCF = segment(axisL, hinge, topL, knee, stretchVec(leg.low - leg.mid, k))
                local endCF = segment(axisL, hinge, leg.tip, knee + axisL * bSeg, leg.tipVec)
                put(leg.hip, jointValue(leg.hip, parentCF, upperCF))
                put(leg.knee, jointValue(leg.knee, upperCF, lowerCF))
                put(leg.ankle, jointValue(leg.ankle, lowerCF, endCF))
            else
                local topU = leg.top + Vector3.new(0, (a.skin and 0 or 1) * (k - 1) * leg.dU / 2, 0)
                local toTip = tip - hip
                local axis = toTip.Magnitude > 1e-4 and toTip.Unit or -Vector3.yAxis
                put(leg.hip, jointValue(leg.hip, parentCF, segment(axis, flat:Cross(axis), topU, hip)))
            end
        end
    end

    function T.tick()
        local now = os.clock()
        local dt = math.clamp(now - (T.clock or now), 0, 0.1)
        T.clock = now
        if dt <= 0 then dt = 1 / 60 end
        local body = API.get_anim_body and API.get_anim_body()
        local want = {}
        if body and body.Parent then
            T.torsoStep(dt, body, want)
            T.headStep(dt, body, want)
            if T.fly.on then
                T.flyDrive(dt)
                if T.fly.puppet then T.flyPuppet(body, want) end
            end
            T.attachStep(body, want)
            T.legsStep(dt, body, want)
            T.spiderStep(dt, body, want)
            T.pointStep(dt, body, want)
        end
        T.want = want
        T.apply(want)
        T.freeStep()
    end
    function T.render()
        if next(T.want) == nil and next(T.live) == nil then return end
        T.apply(T.want)
    end
    -- Limbs held on another player are placed again right before each frame is drawn, from that
    -- player's latest position, so nothing that runs after the main step can leave them behind.
    function T.attachRender()
        if next(T.attach) == nil then return end
        T.freeStep()
        if RS.reach.step and next(RS.reach.arms) and not RS.puppet.active then RS.reach.step(false) end
    end
    RS.trickStep = function()
        local ok, err = pcall(T.tick)
        if not ok and not T.warned then
            T.warned = true
            warn("CHILLZ reanim: " .. tostring(err))
        end
    end
    run.RenderStepped:Connect(function()
        if RS.flags.reanimated then
            pcall(T.render)
            pcall(T.attachRender)
        end
    end)
    run.Stepped:Connect(function()
        if RS.flags.reanimated then pcall(T.render) end
    end)

    API.trick_head = function(on, mode, free)
        T.head.on = on == true
        if mode == "camera" or mode == "mouse" then T.head.mode = mode end
        if free ~= nil then T.head.free = free == true end
    end
    API.trick_torso = function(on, strength, free)
        T.torso.on = on == true
        if tonumber(strength) then T.torso.strength = math.clamp(tonumber(strength), 0.25, 2) end
        if free ~= nil then T.torso.free = free == true end
    end
    API.trick_fly = function(on, parts, speed)
        if type(parts) == "table" then
            local copy = {}
            for id, v in parts do if GROUPS[id] and v then copy[id] = true end end
            T.fly.parts = copy
        end
        if tonumber(speed) then T.fly.speed = math.clamp(tonumber(speed), 5, 300) end
        if on then return T.flyStart() end
        T.flyStop()
        return true
    end
    API.trick_fly_speed = function(n)
        T.fly.speed = math.clamp(tonumber(n) or 40, 5, 300)
    end
    API.trick_flying = function()
        return T.fly.on
    end
    API.trick_attach = function(limb, plr, partName)
        return T.attachSet(limb, plr, partName)
    end
    API.trick_attached = function(limb)
        local e = T.attach[limb]
        return e and e.player or nil
    end
    API.trick_point = function(side, point, surface)
        if side ~= "left" and side ~= "right" then return false, "Pick an arm" end
        local p = T.point[side]
        if point == nil then
            if p then p.goal = 0 end
            return true
        end
        if typeof(point) ~= "Vector3" then return false, "Nothing to point at" end
        if not API.is_reanimated() then return false, "Reanimate first" end
        p = p or {t = 0, rest = {}}
        p.goal, p.target = 1, point
        if typeof(surface) == "Instance" and surface:IsA("BasePart") and not surface:IsA("Terrain") then
            p.surface, p.grip = surface, surface.CFrame:PointToObjectSpace(point)
        else
            p.surface, p.grip = nil, nil
        end
        T.point[side] = p
        return true
    end
    API.trick_point_rest = function()
        local body = API.get_anim_body and API.get_anim_body()
        if not (body and body.Parent) then return end
        for _, side in {"left", "right"} do
            local p = T.point[side]
            if p then
                p.goal = 0
            else
                local rest = {}
                for _, r in T.armJoints(body, side) do rest[r.j] = {prop = r.prop, cf = T.restOf(r)} end
                T.settle(rest)
            end
        end
    end
    API.trick_legs = function(on, wobble, length)
        local L = T.legs
        L.on = on == true
        L.wobble = L.on and wobble == true
        if tonumber(length) then L.length = math.clamp(tonumber(length), 1.2, 8) end
        if not L.on then return true end
        if not RS.flags.reanimated then
            L.on, L.wobble = false, false
            return false, "Reanimate first"
        end
        if T.spider.applied then T.spiderRestore() end
        T.spider.on = false
        local ok, err = T.legsCapture()
        if not ok then L.on, L.wobble = false, false end
        return ok, err
    end
    API.trick_spider = function(on, height, span)
        local P = T.spider
        P.on = on == true
        if tonumber(height) then P.height = math.clamp(tonumber(height), 0.2, 2) end
        if tonumber(span) then P.span = math.clamp(tonumber(span), 1, 25) end
        if not P.on then return true end
        if not RS.flags.reanimated then
            P.on = false
            return false, "Reanimate first"
        end
        if T.legs.applied then T.legsRestore() end
        T.legs.on, T.legs.wobble = false, false
        local ok, err = T.spiderCapture()
        if not ok then P.on = false end
        return ok, err
    end
    API.trick_clear = function()
        T.flyStop()
        table.clear(T.point)
        T.legsRestore()
        T.legs.on, T.legs.wobble, T.legs.w, T.legs.phase = false, false, 0, 0
        T.spiderRestore()
        T.spider.on = false
        local limbs = {}
        for limb in T.attach do limbs[#limbs + 1] = limb end
        for _, limb in limbs do T.attachClear(limb) end
        local keys = {}
        for key in T.free do keys[#keys + 1] = key end
        for _, key in keys do T.release(key) end
        T.want = {}
        pcall(T.apply, {})
        T.body, T.joints, T.acMap, T.clock = nil, {}, nil, nil
        T.head.yaw, T.head.pitch, T.head.fk = 0, 0, 0
        T.torso.yaw, T.torso.pitch, T.torso.roll, T.torso.fk = 0, 0, 0, 0
    end

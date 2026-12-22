-- Reanimate pair: two people both running Reanimate can sync one's puppet to lead the other's,
-- encoding timing/lead data through velocity components on the HumanoidRootPart so no shared
-- remote is needed. Vendored and adapted to load through CHILLZ-ADMIN's module loader.
return function(env)
local API = env.API
local S = env.stalkie
local require = env.require
    local K = require("./keyframeRecorder")()
    local P = { MARK = 0.4375, WRAP = 32, SCALE = 0.125, LEAD = 0.35, EASE = 0.6, FRESH = 3 }
    local hosting, lead, cur, last, dirty, followAt = false, P.LEAD, 0, nil, false, nil
    local hist, rig, rigFor = {}, nil, nil
    local quiet = setmetatable({}, { __mode = "k" })

    local function clock()
        return workspace:GetServerTimeNow()
    end

    local function packPose(cf)
        local axis, angle = cf:ToAxisAngle()
        if angle ~= angle or axis.X ~= axis.X then axis, angle = Vector3.zero, 0 end
        return cf.Position * P.SCALE, axis * (angle * P.SCALE)
    end

    local function readPose(p, now)
        local lin, ang = p.AssemblyLinearVelocity, p.AssemblyAngularVelocity
        if lin.Magnitude + ang.Magnitude > 1e-6 then
            quiet[p] = nil
        else
            quiet[p] = quiet[p] or now
            if now - quiet[p] > 0.25 then return nil end
        end
        local r = ang / P.SCALE
        local a = r.Magnitude
        local rot = (a > 1e-6 and a == a) and CFrame.fromAxisAngle(r / a, a) or CFrame.identity
        return CFrame.new(lin / P.SCALE) * rot
    end

    local function sample(list, at, key)
        local n = #list
        if n == 0 then return nil end
        if at <= list[1].t then return list[1][key] end
        if at >= list[n].t then return list[n][key] end
        local lo, hi = 1, n
        while hi - lo > 1 do
            local mid = math.floor((lo + hi) / 2)
            if list[mid].t <= at then lo = mid else hi = mid end
        end
        local a, b = list[lo], list[hi]
        local k = b.t > a.t and math.clamp((at - a.t) / (b.t - a.t), 0, 1) or 1
        local out = {}
        for name, c in b[key] do
            local o = a[key][name]
            out[name] = o and o:Lerp(c, k) or c
        end
        return out
    end

    local function solo(char)
        local count = {}
        for _, p in char:GetChildren() do
            if p:IsA("BasePart") then
                local r = p.AssemblyRootPart
                if r then count[r] = (count[r] or 0) + 1 end
            end
        end
        return function(p)
            local r = p and p.AssemblyRootPart
            return r ~= nil and count[r] == 1
        end
    end

    local function livePoses(clone)
        if rigFor ~= clone then rig, rigFor = K.rig(clone), clone end
        if not rig then return nil end
        local out = {}
        for _, j in rig.joints do
            local ok, r = pcall(K.pose, j)
            if ok and r then out[j.name] = r end
        end
        local root = rig.root
        if root.p0 and root.p0.Parent == clone then
            out[root.name] = (root.p0.CFrame * root.c0):Inverse() * (root.p1.CFrame * root.c1)
        end
        return out
    end

    S.pairStep = function(real, clone, skipped)
        local rhrp = real:FindFirstChild("HumanoidRootPart")
        if not hosting then
            if dirty then
                dirty = false
                for _, p in real:GetChildren() do
                    if p:IsA("BasePart") then p.AssemblyAngularVelocity = Vector3.zero end
                end
                if rhrp then rhrp.AssemblyLinearVelocity = Vector3.zero end
            end
            return
        end
        local chrp = clone:FindFirstChild("HumanoidRootPart")
        if not (rhrp and chrp) then return end
        local now = clock()
        local dt = last and math.clamp(now - last, 0, 0.1) or 0
        last = now
        local hum = clone:FindFirstChildOfClass("Humanoid")
        local moving = hum ~= nil and (hum.MoveDirection.Magnitude > 0.05 or hum.FloorMaterial == Enum.Material.Air)
        local following = followAt ~= nil and now - followAt < 0.25
        local alone = solo(real)
        local open = alone(rhrp)
        local hold = open and not moving and not following
        cur += math.clamp((hold and lead or 0) - cur, -dt * P.EASE, dt * P.EASE)
        local base = chrp.CFrame
        local rel, parts = {}, {}
        for _, p in real:GetChildren() do
            if p:IsA("BasePart") and p ~= rhrp and not skipped(p) then
                local cp = clone:FindFirstChild(p.Name)
                if cp and cp:IsA("BasePart") then
                    rel[p.Name] = base:ToObjectSpace(cp.CFrame)
                    parts[#parts + 1] = p
                end
            end
        end
        hist[#hist + 1] = { t = now, rel = rel }
        while #hist > 2 and hist[2].t < now - lead - 1 do table.remove(hist, 1) end
        local shown = sample(hist, now - cur, "rel") or rel
        local live = livePoses(clone) or {}
        for _, p in parts do
            local c = shown[p.Name]
            if c then p.CFrame = base * c end
            local pose = live[p.Name]
            if pose and alone(p) then
                local lin, ang = packPose(pose)
                p.AssemblyLinearVelocity = lin
                p.AssemblyAngularVelocity = ang
            end
        end
        if open then
            rhrp.AssemblyLinearVelocity = Vector3.new(P.MARK, now % P.WRAP, cur)
            rhrp.AssemblyAngularVelocity = Vector3.zero
        end
    end

    API.pair_host = function(on, seconds)
        hosting = on and true or false
        lead = math.clamp(tonumber(seconds) or lead, 0.05, 2)
        cur, last = 0, nil
        table.clear(hist)
        if not hosting then dirty = true end
        return true
    end

    API.pair_hosting = function()
        return hosting
    end

    API.pair_follow = function()
        followAt = clock()
    end

    API.pair_read = function(char, joints, root)
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not (hrp and hrp:IsA("BasePart")) then return nil end
        local v = hrp.AssemblyLinearVelocity
        if not (math.abs(v.X - P.MARK) < 4e-3 and v.Z >= -0.01 and v.Z <= 2.01) then return nil end
        local now = clock()
        local age = (now - v.Y + P.WRAP / 2) % P.WRAP - P.WRAP / 2
        if age < -0.25 or age > P.FRESH then return nil end
        local alone = solo(char)
        if not alone(hrp) then return nil end
        local poses = {}
        for _, j in joints do
            if j.p1 and j.p1.Parent == char and alone(j.p1) then
                poses[j.name] = readPose(j.p1, now)
            end
        end
        if root and root.p1 and root.p1.Parent == char and alone(root.p1) then
            poses[root.name] = readPose(root.p1, now)
        end
        if not next(poses) then return nil end
        return now - age, math.max(v.Z, 0), poses
    end

    API.pair_lead = function(list, now)
        local b, a = list[#list], list[#list - 1]
        if not b then return 0 end
        local slope = a and b.t > a.t and math.clamp((b.lead - a.lead) / (b.t - a.t), -P.EASE, P.EASE) or 0
        return math.clamp(b.lead + slope * (now - b.t), 0, math.max(P.LEAD, b.lead))
    end

    API.pair_sample = function(list, at)
        return sample(list, at, "pose")
    end

    API.pair_clock = clock
end

-- Reanimate blend: smooths transitions between the reanimated rest pose and a newly played or
-- mimicked pose (smooth/snappy/floaty styles). Vendored verbatim, no changes needed.
return function(env)
local API = env.API
local S = env.stalkie
    local B = { mode = nil, source = nil, pre = nil }
    local STYLES = {
        smooth = { time = 0.4, move = true },
        snappy = { time = 0.2, out = true },
        floaty = { time = 0.8, lag = 0.14 },
    }
    B.STYLES = STYLES
    local cur

    function B.sample(kfs, total, t, out)
        local lo, hi = 1, #kfs - 1
        while lo < hi do
            local mid = math.floor((lo + hi + 1) / 2)
            if kfs[mid].Time <= t then lo = mid else hi = mid - 1 end
        end
        local cf = kfs[lo]
        local nf = kfs[lo + 1] or kfs[1]
        local fd = nf.Time - cf.Time
        if fd <= 0 then fd = (total - cf.Time) + nf.Time end
        local seg = t - cf.Time
        if seg < 0 then seg += total end
        local a = fd > 0 and math.clamp(seg / fd, 0, 1) or 0
        for name, p in cf.Data or {} do
            local np = nf.Data and nf.Data[name]
            out[name] = np and p:Lerp(np, a) or p
        end
        return out
    end

    local function near(a, b)
        local d = a:Inverse() * b
        local _, ang = d:ToAxisAngle()
        return d.Position.Magnitude < 0.05 and math.abs(ang) < 0.05
    end

    local function follows(src, from)
        local ok, poses = pcall(B.sample, src.kfs, src.total, src.at(), {})
        if not ok then return nil end
        local skip, miss, hit = {}, 0, 0
        for name, p in poses do
            local f = from[name]
            if f then
                if near(f, p) then
                    hit += 1
                else
                    skip[name] = true
                    miss += 1
                    if miss > 2 then return nil end
                end
            end
        end
        if hit == 0 then return nil end
        return skip
    end

    function B.start(from, carried, src)
        cur = nil
        local style = B.mode and STYLES[B.mode]
        if not (style and from and next(from)) then return end
        local c = { style = style, from = from, out = {}, seen = {}, hold = {}, t = 0, frame = 0 }
        local skip = style.move and src and not carried and follows(src, from)
        if skip then
            local rate = src.rate()
            c.src = { kfs = src.kfs, total = src.total, t = src.at(), rate = rate == rate and rate or 0, skip = skip, pose = {} }
        end
        cur = c
    end

    function B.step(dt)
        local c = cur
        if not c then return false end
        if c.done then
            cur = nil
            return false
        end
        local s = c.style
        c.t = math.min(c.t + math.min(dt, 1 / 20), s.time)
        c.done = c.t >= s.time
        c.frame += 1
        local a = c.t / s.time
        if s.lag then
            c.k = 1 - math.exp(-dt / s.lag)
            c.w = a * a * a
        elseif s.out then
            local b = 1 - a
            c.w = 1 - b * b * b
        else
            c.w = a * a * (3 - 2 * a)
        end
        local src = c.src
        if src and src.total > 0 then
            src.t = (src.t + dt * src.rate) % src.total
            if pcall(B.sample, src.kfs, src.total, src.t, src.pose) then
                for name, p in src.pose do
                    if not src.skip[name] then c.from[name] = p end
                end
            end
        end
        return true
    end

    function B.mix(name, pose)
        local c = cur
        if not c then return pose end
        c.seen[name] = c.frame
        c.hold[name] = pose
        if c.k then
            local o = c.out[name] or c.from[name]
            if not o then return pose end
            o = o:Lerp(pose, c.k)
            c.out[name] = o
            return o:Lerp(pose, c.w)
        end
        local f = c.from[name]
        return f and f:Lerp(pose, c.w) or pose
    end

    function B.rest(write)
        local c = cur
        if not c then return end
        for name in c.from do
            if c.seen[name] ~= c.frame then pcall(write, name, B.mix(name, c.hold[name] or CFrame.identity)) end
        end
    end

    function B.active() return cur ~= nil end
    function B.cancel()
        cur = nil
        B.source = nil
    end

    local function read()
        local anim = S.animation
        local base = S.trickBase
        local from = {}
        if anim.ac_joint_map then
            for part, jd in anim.ac_joint_map do
                local k = type(jd) == "table" and jd.constraint
                if k and k.Parent then from[part] = (base and base(k, "Transform")) or k.Transform end
            end
        else
            for name, motor in anim.joints do
                local orig = anim.original_motor_c0s[motor]
                if orig and motor.Parent then
                    from[name] = orig:Inverse() * ((base and base(motor, "C0")) or motor.C0) * motor.Transform
                end
            end
        end
        return from
    end

    API.blend = B
    API.set_blend = function(mode)
        B.mode = STYLES[mode] and mode or nil
    end
    API.get_blend = function() return B.mode end
    API.blend_hold = function()
        if not B.mode then return end
        local held = { read(), cur ~= nil and not cur.done }
        B.pre = held
        task.defer(function()
            if B.pre == held then B.pre = nil end
        end)
    end
    API.blend_capture = function()
        if not B.mode then return nil, false, nil end
        local held = B.pre
        if held then
            B.pre = nil
            return held[1], held[2], nil
        end
        return read(), cur ~= nil and not cur.done, B.source
    end
end

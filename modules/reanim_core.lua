-- CHILLZ Reanimate Engine
-- Puppets the local player's character by cloning it, swapping Player.Character
-- to the clone, and driving the original via Motor6D C0 or AnimationConstraint
-- Transform.  Sub-modules (tricks, blend, mimic, pair) are loaded at the bottom.
local env = ...
local notify   = env.notify
local loadstr  = env.loadstring
local require  = env.require

local Players = game:GetService("Players")
local WS      = game:GetService("Workspace")
local Rep     = game:GetService("ReplicatedStorage")
local Run     = game:GetService("RunService")
local UIS     = game:GetService("UserInputService")
local HTTP    = game:GetService("HttpService")

-- Shut down any prior engine instance so we don't double-puppet.
do
    local prev = _G._chillzReanimRunning
    if type(prev) == "table" and type(prev.reanimate) == "function" then pcall(prev.reanimate, false) end
    _G._chillzReanimRunning = nil
end

-- R15 AnimationConstraint hierarchy (child → parent).
local JOINT_TREE = {
    {part = "LowerTorso",    parent = "HumanoidRootPart"},
    {part = "UpperTorso",    parent = "LowerTorso"},
    {part = "Head",          parent = "UpperTorso"},
    {part = "LeftUpperArm",  parent = "UpperTorso"},
    {part = "LeftLowerArm",  parent = "LeftUpperArm"},
    {part = "LeftHand",      parent = "LeftLowerArm"},
    {part = "RightUpperArm", parent = "UpperTorso"},
    {part = "RightLowerArm", parent = "RightUpperArm"},
    {part = "RightHand",     parent = "RightLowerArm"},
    {part = "LeftUpperLeg",  parent = "LowerTorso"},
    {part = "LeftLowerLeg",  parent = "LeftUpperLeg"},
    {part = "LeftFoot",      parent = "LeftLowerLeg"},
    {part = "RightUpperLeg", parent = "LowerTorso"},
    {part = "RightLowerLeg", parent = "RightUpperLeg"},
    {part = "RightFoot",     parent = "RightLowerLeg"},
}

local CACHE_DIR = "CHILLZ/anim_cache"

----------------------------------------------------------------
-- Engine state.  Field names are kept compatible with the
-- sub-modules (tricks, blend, mimic, pair) that read them
-- through the env.state reference.
----------------------------------------------------------------
local S = {
    services = {
        players            = Players,
        workspace          = WS,
        replicated         = Rep,
        run_service        = Run,
        user_input_service = UIS,
        http_service       = HTTP,
    },
    flags       = {reanimated = false},
    puppet      = {weld = nil, parts = {}, active = false, animWasEnabled = false},
    noclip      = {on = true, parts = {}, was = {}},
    poles       = {active = false, conn = nil, items = {}, hidden = {}, length = 40},
    pole        = {list = {}, skip = {}, render = nil},
    reach       = {arms = {}, skip = {}, render = nil, last = nil, step = nil},
    free        = {skip = {}},
    -- Emote protection: moves the real root away from the body every frame, so scripts that copy a
    -- pose relative to the root get garbage. holds pauses it (pair actions, turning reanimate off).
    protect     = {on = false, holds = {}, parked = false, seed = 0},
    trickStep   = nil,
    pairStep    = nil,
    clones      = {},
    connections = {hb = nil, died = nil, real_char_child_removed = nil,
                   character_removing = nil, clone_died = nil,
                   clone_char_child_removed = nil, animation_hb = nil},
    real_chars  = {},
    callbacks   = {on_play = nil, on_stop = nil, on_deactivate = nil},
    animation   = {
        cache             = {},
        load_id           = 0,
        state             = {is_playing = false, current_url = nil, speed = 1.0,
                             keyframes = nil, total_duration = 0, elapsed_time = 0},
        original_motor_c0s = {},
        joints            = {},
        ac_joint_map      = nil,
        body              = nil,
    },
}

local API = {}

----------------------------------------------------------------
-- Animation cache helpers
----------------------------------------------------------------
local function hashUrl(url)
    local h = 0
    for i = 1, #url do h = (h * 31 + string.byte(url, i)) % 2147483647 end
    return CACHE_DIR .. "/" .. tostring(h) .. ".lua"
end

local function mkCacheDir()
    pcall(function()
        if typeof(isfolder) == "function" and typeof(makefolder) == "function" then
            if not isfolder("CHILLZ") then makefolder("CHILLZ") end
            if not isfolder(CACHE_DIR) then makefolder(CACHE_DIR) end
        end
    end)
end

local function parseSource(src)
    if type(src) ~= "string" or src == "" then return nil, "empty source" end
    local fn, loadErr = loadstr(src)
    if not fn then return nil, "Bad animation script: " .. tostring(loadErr) end
    local ok, tbl = pcall(fn)
    if not ok then return nil, "Animation script error: " .. tostring(tbl) end
    if typeof(tbl) ~= "table" then return nil, "Animation script returned non-table" end
    return tbl
end

local function fetchAnim(url)
    local cache = S.animation.cache
    if cache[url] then return cache[url] end
    local diskPath = hashUrl(url)
    if typeof(isfile) == "function" and typeof(readfile) == "function" then
        local fileOk, exists = pcall(isfile, diskPath)
        if fileOk and exists then
            local readOk, raw = pcall(readfile, diskPath)
            if readOk and type(raw) == "string" and #raw > 0 then
                local data = parseSource(raw)
                if data then cache[url] = data; return data end
            end
        end
    end
    local dlOk, response = pcall(game.HttpGet, game, url)
    if not dlOk then return nil, "Download failed for animation" end
    local data, err = parseSource(response)
    if not data then return nil, err end
    cache[url] = data
    if typeof(writefile) == "function" and type(response) == "string" then
        mkCacheDir()
        pcall(writefile, diskPath, response)
    end
    return data
end

API.preload_animation = function(url)
    if type(url) ~= "string" or url:sub(1, 4) ~= "http" then return false end
    if S.animation.cache[url] then return true end
    return fetchAnim(url) ~= nil
end

----------------------------------------------------------------
-- AnimationConstraint joint map
----------------------------------------------------------------
local function buildJointMap(model)
    local map = {}
    for _, c in model:GetDescendants() do
        if c:IsA("AnimationConstraint")
        and c.Attachment0 and c.Attachment0.Parent
        and c.Attachment1 and c.Attachment1.Parent then
            map[c.Attachment1.Parent.Name] = {
                constraint = c,
                part0      = c.Attachment0.Parent,
                part1      = c.Attachment1.Parent,
                att0CF     = c.Attachment0.CFrame,
                att1CF     = c.Attachment1.CFrame,
            }
        end
    end
    return map
end

local function toggleConstraints(model, on)
    for _, c in model:GetDescendants() do
        if c:IsA("BallSocketConstraint") or c:IsA("AnimationConstraint") then
            pcall(function() c.Enabled = on end)
        end
    end
end

----------------------------------------------------------------
-- Puppet weld (Motor6D connecting clone HRP → real HRP)
----------------------------------------------------------------
local function linkPuppet(realChar, cloneChar)
    if not (realChar and cloneChar) then return end
    local rHRP = realChar:FindFirstChild("HumanoidRootPart")
    local cHRP = cloneChar:FindFirstChild("HumanoidRootPart")
    if not (rHRP and cHRP) then return end
    local saved = {}
    for _, d in realChar:GetDescendants() do
        if d:IsA("BasePart") then
            saved[d] = {massless = d.Massless, canCollide = d.CanCollide}
            pcall(function() d.Massless = true end)
            if d ~= rHRP then pcall(function() d.CanCollide = false end) end
        end
    end
    local animate = realChar:FindFirstChild("Animate")
    if animate then S.puppet.animWasEnabled = not animate.Disabled; animate.Disabled = true end
    local weld = Instance.new("Motor6D")
    weld.Name   = "PuppetRoot"
    weld.Part0  = cHRP
    weld.Part1  = rHRP
    weld.C0     = CFrame.identity
    weld.C1     = CFrame.identity
    weld.Parent = cHRP
    S.puppet.weld   = weld
    S.puppet.parts  = saved
    S.puppet.active = true
end

local function unlinkPuppet(realChar)
    if S.puppet.weld then pcall(function() S.puppet.weld:Destroy() end) end
    if realChar then
        for d, props in S.puppet.parts do
            if d and d.Parent then
                pcall(function() d.Massless = props.massless end)
                pcall(function() d.CanCollide = props.canCollide end)
            end
        end
        local animate = realChar:FindFirstChild("Animate")
        if animate and S.puppet.animWasEnabled then animate.Disabled = false end
    end
    S.puppet.weld   = nil
    S.puppet.parts  = {}
    S.puppet.active = false
end

----------------------------------------------------------------
-- Carry-weld transfer (Mic Up / carry games)
----------------------------------------------------------------
local function moveCarryWelds(realChar, cloneChar)
    local moved = {}
    local realLookup = {}
    for _, d in realChar:GetDescendants() do
        if d:IsA("BasePart") then realLookup[d] = true end
    end
    if not next(realLookup) then return moved end
    local function equiv(part)
        local c = cloneChar:FindFirstChild(part.Name, true)
        return (c and c:IsA("BasePart")) and c or nil
    end
    local function tryFix(d)
        if not (d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Motor6D")) then return end
        local aInReal = d.Part0 ~= nil and realLookup[d.Part0] == true
        local bInReal = d.Part1 ~= nil and realLookup[d.Part1] == true
        if aInReal == bInReal then return end
        local ok
        if aInReal then
            local ce = equiv(d.Part0)
            if ce then ok = pcall(function() d.Part0 = ce end) end
        else
            local ce = equiv(d.Part1)
            if ce then ok = pcall(function() d.Part1 = ce end) end
        end
        if ok then moved[#moved + 1] = d end
    end
    for _, d in realChar:GetDescendants() do tryFix(d) end
    for _, pl in Players:GetPlayers() do
        local ch = pl.Character
        if ch and ch ~= realChar and ch ~= cloneChar then
            for _, d in ch:GetDescendants() do tryFix(d) end
        end
    end
    return moved
end

----------------------------------------------------------------
-- Noclip
----------------------------------------------------------------
local function ncRestore()
    for part in S.noclip.was do
        if part.Parent then pcall(function() part.CanCollide = true end) end
    end
    table.clear(S.noclip.was)
end

local function ncWatch(model)
    local arr = S.noclip.parts
    for _, d in model:GetDescendants() do
        if d:IsA("BasePart") then arr[#arr + 1] = d end
    end
    return model.DescendantAdded:Connect(function(d)
        if d:IsA("BasePart") then arr[#arr + 1] = d end
    end)
end

local function ncTick()
    local nc = S.noclip
    if not nc.on then return end
    for _, p in nc.parts do
        if p.CanCollide and p.Parent then
            nc.was[p] = true
            pcall(function() p.CanCollide = false end)
        end
    end
end

----------------------------------------------------------------
-- Game ragdoll detection
----------------------------------------------------------------
local function findNested(root, path)
    local cur = root
    for seg in path:gmatch("[^/]+") do
        if not cur then return nil end
        cur = cur:FindFirstChild(seg)
    end
    return cur
end

local function detectRagdoll(enable)
    local pid = game.PlaceId
    if pid == 15546218972 or pid == 6884319169 then
        local ev = Rep:WaitForChild("event_rag", 4)
        if ev then return ev, {"Ball"}, false end
    elseif pid == 5991163185 then
        local ok, ev = pcall(function() return Rep.Remotes.Physics.Ragdoll end)
        if ok and ev then return ev, {}, false end
    elseif pid == 5683833663 then
        local ev = Rep:WaitForChild("LocalRagdollEvent", 4)
        if ev then return ev, {enable}, true end
    elseif pid == 86382196724726 or game.GameId == 10581310106 then
        local folder = Rep:WaitForChild("Remotes", 4)
        local ev = folder and folder:WaitForChild("RagdollToggle", 4)
        if ev then return ev, {enable and "Ball" or false}, false end
        return nil, nil, false
    end
    local paths = {
        "Ragdoll", "RagdollEvent", "event_rag", "Rag", "Ragdolled",
        "Remotes/Ragdoll", "Events/Ragdoll", "Remotes/Physics/Ragdoll",
        "RemoteEvents/Ragdoll", "RemoteEvents/RagdollEvent",
    }
    for _, p in paths do
        local ev = findNested(Rep, p)
        if ev then
            if ev:IsA("BindableEvent") then return ev, {enable}, true end
            if ev:IsA("RemoteEvent") or ev:IsA("RemoteFunction") then return ev, {}, false end
        end
    end
    return nil, nil, false
end

----------------------------------------------------------------
-- Transparency + player + char helpers
----------------------------------------------------------------
local function alphaModel(model, t)
    if not model then return end
    for _, part in model:GetDescendants() do
        if part:IsA("BasePart") then part.Transparency = t end
    end
end

local function lp()
    local p = Players.LocalPlayer
    if not p then return "LocalPlayer missing" end
    return p
end

local function charOf(player)
    if typeof(player) ~= "Instance" or not player:IsA("Player") then
        return ("Expected Player, got %s"):format(typeof(player))
    end
    local ch = player.Character
    if not ch or not ch.Parent then return ("%s has no character"):format(player.Name) end
    return ch
end

----------------------------------------------------------------
-- Clone character
----------------------------------------------------------------
local function cloneChar(model)
    if typeof(model) ~= "Instance" then
        return ("Expected Instance for clone, got %s"):format(typeof(model))
    end
    for _, old in WS:GetChildren() do
        if old ~= model and old.Name == "Reanimation" and old:IsA("Model") then
            pcall(function() old:Destroy() end)
        end
    end
    model.Archivable = true
    local copy = model:Clone()
    model.Archivable = false
    copy.Name   = "Reanimation"
    copy.Parent = WS
    local cas = copy:WaitForChild("Animate", 6)
    if cas then cas.Disabled = true end
    copy.Humanoid.RequiresNeck = false
    copy.Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    local ff = copy:FindFirstChildWhichIsA("ForceField")
    if ff then ff:Destroy() end
    return copy
end

----------------------------------------------------------------
-- Remote helper
----------------------------------------------------------------
local function sendRemote(remote, isLocal, ...)
    if typeof(remote) ~= "Instance" then
        return ("Expected Instance, got %s"):format(typeof(remote))
    end
    if isLocal then
        if not remote:IsA("BindableEvent") then
            return ("Expected BindableEvent, got %s"):format(remote.ClassName)
        end
        remote:Fire(...)
    else
        if remote:IsA("RemoteEvent") then remote:FireServer(...)
        elseif remote:IsA("RemoteFunction") then remote:InvokeServer(...)
        else return ("Unsupported remote: %s"):format(remote.ClassName) end
    end
end

----------------------------------------------------------------
-- Motor6D finder
----------------------------------------------------------------
local function motorFor(char, partName)
    for _, d in char:GetDescendants() do
        if d:IsA("Motor6D") and d.Part1 and d.Part1.Name == partName then return d end
    end
end

----------------------------------------------------------------
-- Simple API getters / setters
----------------------------------------------------------------
-- Emote protection (see S.protect). set_protect turns it on or off; protect_hold(key, true) pauses
-- it and puts the root back right away, until protect_hold(key, false). protect_active says whether
-- the root is parked right now (false in the non-ragdoll mode, where it can't work).
-- Someone welded to you: either their root's PhysicsRepRootPart (the hidden setting a weld uses)
-- points at your body, or their root has stayed locked in the same spot relative to your torso
-- for a second while you moved. Stays "welded" for 2 seconds after the last sign of it.
local PROTECT_BOOST = 8
local weldSeen = setmetatable({}, {__mode = "k"})
local function ownedBy(part, realChar, clone)
    return typeof(part) == "Instance" and (part:IsDescendantOf(realChar) or (clone and part:IsDescendantOf(clone)))
end
local function protectWelded(realChar, clone, torso, now)
    local me = Players.LocalPlayer
    local gh = typeof(gethiddenproperty) == "function" and gethiddenproperty or nil
    local any = false
    for _, p in Players:GetPlayers() do
        local ch = p ~= me and p.Character
        local root = ch and ch:FindFirstChild("HumanoidRootPart")
        local w = weldSeen[p]
        if root and (root.Position - torso.Position).Magnitude < 20 then
            local welded = false
            if gh then
                local ok, rep = pcall(gh, root, "PhysicsRepRootPart")
                if ok and ownedBy(rep, realChar, clone) then welded = true end
            end
            if not welded then
                local rel = torso.CFrame:PointToObjectSpace(root.Position)
                if not w or not w.rel or (rel - w.rel).Magnitude > 0.6 then
                    w = {rel = rel, since = now, from = torso.Position, last = w and w.last}
                    weldSeen[p] = w
                elseif now - w.since >= 1 and (torso.Position - w.from).Magnitude > 1.5 then
                    welded = true
                end
            end
            if welded then
                w = weldSeen[p] or {}
                w.last = now
                weldSeen[p] = w
            end
        end
        w = weldSeen[p]
        if w and w.last and now - w.last < 2 then any = true end
    end
    return any
end
-- Someone mimicking you: their limbs, measured from their own torso, keep matching the pose you're
-- playing for about a second while your pose is changing (so two people idling next to each other
-- doesn't count). Works from any distance, since mimic needs no weld.
local POSE_PARTS = {
    {"LeftUpperArm", "Left Arm"}, {"RightUpperArm", "Right Arm"},
    {"LeftUpperLeg", "Left Leg"}, {"RightUpperLeg", "Right Leg"},
    {"LeftLowerArm"}, {"RightLowerArm"}, {"Head"},
}
local function poseOf(ch)
    local torso = ch and (ch:FindFirstChild("UpperTorso") or ch:FindFirstChild("Torso"))
    if not torso then return nil end
    local pose = {}
    for i, names in POSE_PARTS do
        for _, n in names do
            local part = ch:FindFirstChild(n)
            if part and part:IsA("BasePart") then
                pose[i] = torso.CFrame:ToObjectSpace(part.CFrame).Rotation
                break
            end
        end
    end
    return pose
end
local function poseMatch(a, b)
    local n, good = 0, 0
    for i, ra in a do
        local rb = b[i]
        if rb then
            n += 1
            if ra.LookVector:Dot(rb.LookVector) > 0.93 and ra.UpVector:Dot(rb.UpVector) > 0.93 then good += 1 end
        end
    end
    return n >= 4 and good >= n - 1
end
local mimicSeen = setmetatable({}, {__mode = "k"})
local mimicStart = {}
local function protectMimicked(clone, now)
    local mine = poseOf(clone)
    if not mine then return false end
    if not mimicStart.pose or now - mimicStart.at > 1.5 then
        mimicStart.pose, mimicStart.at = mine, now
    end
    local changing = not poseMatch(mine, mimicStart.pose)
    local me = Players.LocalPlayer
    local any = false
    for _, p in Players:GetPlayers() do
        if p ~= me then
            local m = mimicSeen[p] or {hits = 0}
            mimicSeen[p] = m
            local theirs = poseOf(p.Character)
            if theirs and poseMatch(mine, theirs) then
                if changing then m.hits += 1 end
            else
                m.hits = 0
            end
            if m.hits >= 4 then m.last = now end
            if m.last and now - m.last < 2 then any = true end
        end
    end
    return any
end
API.set_protect = function(on)
    S.protect.on = on and true or false
    S.protect.seed = math.random() * 100
end
API.protect_on = function() return S.protect.on end
-- Universal mode ("permadeath"): for games with no ragdoll trigger. Tells the server your character
-- died without removing it, so the limbs come loose like the ragdoll and other players see your
-- emotes. Only used when the game has no ragdoll trigger; off by default.
local function replicateSignal()
    local rs
    pcall(function() rs = replicatesignal end)
    if typeof(rs) ~= "function" then
        pcall(function()
            local g = getgenv and getgenv()
            if type(g) == "table" and typeof(g.replicatesignal) == "function" then rs = g.replicatesignal end
        end)
    end
    return typeof(rs) == "function" and rs or nil
end
API.set_universal = function(on) S.universal = on and true or false end
API.universal_on = function() return S.universal and true or false end
API.universal_supported = function() return replicateSignal() ~= nil end
API.universal_active = function() return S.perma ~= nil end
API.protect_active = function() return S.protect.parked end
API.protect_hold = function(key, on)
    S.protect.holds[key] = on and true or nil
    if on and S.protect.parked then
        local player = lp()
        local rc = typeof(player) ~= "string" and S.real_chars[player]
        local cc = typeof(player) ~= "string" and S.clones[player]
        local r = rc and rc:FindFirstChild("HumanoidRootPart")
        local c = cc and cc:FindFirstChild("HumanoidRootPart")
        if r and c then
            r.CFrame = c.CFrame
            r.AssemblyLinearVelocity = Vector3.zero
        end
        S.protect.parked = false
    end
end

API.get_clone = function(player)
    player = player or lp()
    if typeof(player) == "string" then return nil end
    return S.clones[player]
end

API.get_real_character = function(player)
    player = player or lp()
    if typeof(player) == "string" then return nil end
    return S.real_chars[player]
end

API.get_anim_body = function(player)
    return S.animation.body or API.get_clone(player)
end

API.get_original_c0s = function()
    return S.animation.original_motor_c0s
end

API.is_reanimated = function()
    return S.flags.reanimated
end

API.set_noclip = function(on)
    S.noclip.on = on == true
    if not S.noclip.on then ncRestore() end
end

API.get_noclip = function()
    return S.noclip.on
end

API.set_animation_speed = function(spd) S.animation.state.speed = tonumber(spd) or 1.0 end
API.set_animation_dir = function(dir)
    S.animation.state.dir = (tonumber(dir) or 1) < 0 and -1 or 1
end
API.set_animation_paused = function(p)  S.animation.state.paused = p and true or false end
API.set_animation_hold   = function(h)  S.animation.state.hold   = h and true or false end

API.get_animation_time = function()
    local st = S.animation.state
    if not st.is_playing or (st.total_duration or 0) <= 0 then return nil end
    return st.elapsed_time, st.total_duration, st.current_url
end

API.set_animation_time = function(t)
    local st = S.animation.state
    if not st.is_playing or (st.total_duration or 0) <= 0 then return end
    st.elapsed_time = math.clamp(tonumber(t) or 0, 0, st.total_duration - 1e-3)
end

API.on_animation_play = function(cb) if type(cb) == "function" then S.callbacks.on_play = cb end end
API.on_animation_stop = function(cb) if type(cb) == "function" then S.callbacks.on_stop = cb end end
API.on_deactivate     = function(cb) if type(cb) == "function" then S.callbacks.on_deactivate = cb end end

API.is_animation_playing = function()
    return S.animation.state.is_playing, S.animation.state.current_url
end

API.cancel_pending = function()
    S.animation.load_id = (S.animation.load_id or 0) + 1
end

----------------------------------------------------------------
-- Stop animation
----------------------------------------------------------------
API.stop_animation = function(keep)
    local prevUrl = S.animation.state.current_url
    if API.blend then API.blend.cancel() end
    if S.connections.animation_hb then
        S.connections.animation_hb:Disconnect()
        S.connections.animation_hb = nil
    end
    local old = S.animation.state
    S.animation.state = {
        is_playing = false, current_url = nil, speed = old.speed,
        dir = old.dir, paused = old.paused,
        keyframes = nil, total_duration = 0, elapsed_time = 0,
    }
    local player = lp()
    if typeof(player) == "string" then return end
    local cc = API.get_clone(player)
    if cc then
        for motor, orig in S.animation.original_motor_c0s do
            if not keep and motor and motor.Parent then motor.C0 = orig end
        end
        if S.animation.ac_joint_map then
            for _, jd in S.animation.ac_joint_map do
                if not keep and jd.constraint and jd.constraint.Parent then
                    pcall(function() jd.constraint.Transform = CFrame.identity end)
                end
            end
            local cas = cc:FindFirstChild("Animate")
            if cas then cas.Enabled = true end
        else
            local cas = cc:FindFirstChild("Animate")
            if cas then cas.Enabled = true end
        end
    end
    if prevUrl and S.callbacks.on_stop then
        pcall(S.callbacks.on_stop, prevUrl)
    end
end

----------------------------------------------------------------
-- Reanimate: enable / disable
----------------------------------------------------------------
API.reanimate = function(enable, remote, args)
    if enable ~= true and enable ~= false then
        return ("reanimate expects boolean, got %s"):format(typeof(enable))
    end
    local player = lp()
    if typeof(player) == "string" then return player end
    local isBindable = false
    if not remote then
        local ev, ga, gl = detectRagdoll(enable)
        if ev then remote, args, isBindable = ev, ga, gl end
    end
    local perma = false
    if enable and not remote and S.universal and replicateSignal() then perma = true end
    if enable then
        if S.flags.reanimated then return "Already active" end
        local realChar = charOf(player)
        if typeof(realChar) == "string" then return realChar end
        if not realChar:FindFirstChild("Humanoid") then return "Character has no Humanoid" end
        local realHRP = realChar:FindFirstChild("HumanoidRootPart")
        if not realHRP then return "Character has no HumanoidRootPart" end
        S.real_chars[player] = realChar
        local clone = cloneChar(realChar)
        if typeof(clone) == "string" then return clone end
        if not clone:FindFirstChild("Humanoid") then return "Clone lost its Humanoid" end
        S.clones[player] = clone
        local carryWelds = {}
        pcall(function() carryWelds = moveCarryWelds(realChar, clone) or {} end)
        alphaModel(clone, 1)
        local pg = player:FindFirstChildWhichIsA("PlayerGui")
        local flipped = {}
        if pg then
            for _, g in pg:GetChildren() do
                if g:IsA("ScreenGui") and g.ResetOnSpawn then
                    g.ResetOnSpawn = false
                    flipped[g] = true
                end
            end
        end
        if S.destroyBehavior == nil and typeof(sethiddenproperty) == "function" then
            pcall(function()
                S.destroyBehavior = gethiddenproperty(WS, "PlayerCharacterDestroyBehavior")
                sethiddenproperty(WS, "PlayerCharacterDestroyBehavior", Enum.PlayerCharacterDestroyBehavior.Disabled)
            end)
        end
        player.Character = clone
        if realChar.Parent == nil then pcall(function() realChar.Parent = WS end) end
        local realHum = realChar:FindFirstChildOfClass("Humanoid")
        if realHum then
            pcall(function() realHum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end)
        end
        local cloneHum = clone:WaitForChild("Humanoid", 6)
        if cloneHum then WS.CurrentCamera.CameraSubject = cloneHum end
        local animScript = clone:WaitForChild("Animate", 6)
        local wasCarried = #carryWelds > 0
        if animScript then
            animScript.Disabled = true
            if not wasCarried then animScript.Disabled = false end
        end
        S.carry = {welds = carryWelds, animate = animScript, active = wasCarried}
        local body = (not remote and not perma) and realChar or clone
        S.animation.body = body
        table.clear(S.animation.original_motor_c0s)
        table.clear(S.animation.joints)
        local hasMotors = false
        for _, d in body:GetDescendants() do
            if d:IsA("Motor6D") and d.Part1 then
                hasMotors = true
                S.animation.joints[d.Part1.Name] = d
                S.animation.original_motor_c0s[d] = d.C0
            end
        end
        if hasMotors then
            S.animation.ac_joint_map = nil
        else
            S.animation.ac_joint_map = buildJointMap(body)
        end
        if pg then
            for _, g in pg:GetChildren() do
                if g:IsA("ScreenGui") and flipped[g] then g.ResetOnSpawn = true end
            end
        end
        if realHum and realHum.Parent and not perma then realHum.Health = realHum.MaxHealth end
        for _, t in perma and {} or {0.1, 0.5, 1.0} do
            task.delay(t, function()
                if realHum and realHum.Parent and S.flags.reanimated then
                    realHum.Health = realHum.MaxHealth
                end
            end)
        end
        if not perma then pcall(function() realHum:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end) end
        pcall(function()
            realHum.HealthChanged:Connect(function(hp)
                if S.flags.reanimated and not perma and realHum and realHum.Parent and hp < realHum.MaxHealth then
                    realHum.Health = realHum.MaxHealth
                end
            end)
        end)
        if cloneHum then
            pcall(function() cloneHum.BreakJointsOnDeath = false end)
            pcall(function()
                cloneHum:SetStateEnabled(Enum.HumanoidStateType.Dead,       false)
                cloneHum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
                cloneHum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll,     false)
                cloneHum:SetStateEnabled(Enum.HumanoidStateType.Physics,     false)
            end)
            pcall(function()
                cloneHum.HealthChanged:Connect(function(hp)
                    if S.flags.reanimated and cloneHum and cloneHum.Parent and hp < cloneHum.MaxHealth then
                        cloneHum.Health = cloneHum.MaxHealth
                    end
                end)
            end)
            pcall(function()
                cloneHum.StateChanged:Connect(function(_, st)
                    local bad = st == Enum.HumanoidStateType.Dead
                             or st == Enum.HumanoidStateType.Ragdoll
                             or st == Enum.HumanoidStateType.Physics
                             or st == Enum.HumanoidStateType.FallingDown
                    if bad and S.flags.reanimated and cloneHum and cloneHum.Parent then
                        cloneHum.Health = cloneHum.MaxHealth
                        pcall(function() cloneHum:ChangeState(Enum.HumanoidStateType.Running) end)
                    end
                end)
            end)
        end
        -- Main heartbeat: puppet sync, carry tracking, shift-lock, tricks, pair.
        S.connections.hb = Run.Heartbeat:Connect(function()
            if realChar and realChar.Parent == nil then
                pcall(function() realChar.Parent = WS end)
            end
            if not realChar or not realChar.Parent or not clone or not clone.Parent then
                API.reanimate(false, remote, args); return
            end
            if S.carry and S.carry.active then
                local held = false
                for _, w in S.carry.welds do
                    if w and w.Parent and w.Part0 and w.Part1 then held = true; break end
                end
                if not held then
                    S.carry.active = false
                    if S.carry.animate then pcall(function() S.carry.animate.Disabled = false end) end
                end
            end
            local mb = UIS.MouseBehavior
            local panning = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
            local hrp = clone:FindFirstChild("HumanoidRootPart")
            if hrp then
                local bg = hrp:FindFirstChild("ShiftLockGyro")
                if not bg then
                    bg = Instance.new("BodyGyro")
                    bg.Name      = "ShiftLockGyro"
                    bg.P         = 5000
                    bg.D         = 300
                    bg.MaxTorque = Vector3.new(0, 0, 0)
                    bg.Parent    = hrp
                end
                if mb == Enum.MouseBehavior.LockCenter and not panning then
                    local cam = WS.CurrentCamera
                    if cam then
                        local look = cam.CFrame.LookVector
                        local flat = Vector3.new(look.X, 0, look.Z)
                        if flat.Magnitude > 0.001 then
                            bg.MaxTorque = Vector3.new(400000, 400000, 400000)
                            bg.CFrame = CFrame.new(Vector3.new(), flat)
                        end
                    end
                else
                    bg.MaxTorque = Vector3.new(0, 0, 0)
                end
            end
            if S.trickStep then pcall(S.trickStep) end
            if not S.puppet.active and not (perma and S.perma and S.perma.pending) then
                local pSkip = S.pole.skip
                local rSkip = S.reach.skip
                local fSkip = S.free.skip
                for _, part in realChar:GetChildren() do
                    local cp = clone:FindFirstChild(part.Name)
                    if part:IsA("BasePart") and cp and not pSkip[part] and not rSkip[part] and not fSkip[part] then
                        part.CFrame  = cp.CFrame
                        part.Velocity = Vector3.new()
                    end
                end
                if S.pairStep then
                    pcall(S.pairStep, realChar, clone, function(p) return pSkip[p] or rSkip[p] or fSkip[p] end)
                end
                -- Emote protection. Only when the real root is its own loose part (the ragdoll mode
                -- splits the body into separate parts); otherwise moving it would drag the body.
                local pr = S.protect
                local cRoot = hrp
                local torso = realChar:FindFirstChild("UpperTorso") or realChar:FindFirstChild("Torso")
                if pr.on and next(pr.holds) == nil and realHRP.Parent and cRoot and torso
                    and not pSkip[realHRP] and not rSkip[realHRP] and not fSkip[realHRP]
                    and realHRP.AssemblyRootPart == realHRP and torso.AssemblyRootPart ~= realHRP then
                    -- Glides smoothly 9-13 studs straight above your body (at most 1.5 studs to the
                    -- side) and turns slowly: a pose copied from the root is garbage, and your voice,
                    -- which comes from your root, stays steady above you. No random jumps, so nothing
                    -- still linked to the root can jerk your body around.
                    -- While another player is welded to you or mimicking you, it moves PROTECT_BOOST times faster, so
                    -- a copy of your pose is scrambled on nearly every frame.
                    local now = os.clock()
                    local dt = math.min(now - (pr.last or now), 0.1)
                    pr.last = now
                    if now >= (pr.scanAt or 0) then
                        pr.scanAt = now + 0.25
                        local was = pr.boost
                        local welded = protectWelded(realChar, clone, torso, now)
                        local mimicked = protectMimicked(clone, now)
                        pr.boost = welded or mimicked
                        if pr.boost and not was and now >= (pr.toldAt or 0) then
                            pr.toldAt = now + 15
                            notify("Emote protection", (welded and "Someone is welded to you" or "Someone is copying your pose") .. ", speeding up")
                        end
                    end
                    pr.phase = (pr.phase or 0) + dt * (pr.boost and PROTECT_BOOST or 1)
                    local t = pr.phase + pr.seed
                    -- Fast but smooth: the wobble and spin change quickly, so a copy taken from the
                    -- root is wrong in a different way almost every frame.
                    local off = Vector3.new(
                        math.sin(t * 3.7) * 1.5,
                        11 + math.sin(t * 5.3) * 2,
                        math.cos(t * 4.1) * 1.5)
                    realHRP.CFrame = CFrame.new(cRoot.Position + off) * CFrame.Angles(t * 4.3, t * 6.1, t * 3.2)
                    realHRP.AssemblyLinearVelocity = Vector3.zero
                    realHRP.AssemblyAngularVelocity = Vector3.zero
                    pr.parked = true
                else
                    pr.parked = false
                end
                local poles = S.pole.list
                local rroot = next(poles) and realHRP and realHRP.Parent and realHRP.AssemblyRootPart
                for _, entry in poles do
                    local base = entry.base
                    for _, it in base and entry.items or {} do
                        local part = it.part
                        if part.Parent and part.AssemblyRootPart ~= rroot then
                            part.CFrame = base * it.offset
                            part.AssemblyLinearVelocity  = Vector3.zero
                            part.AssemblyAngularVelocity = Vector3.zero
                        end
                    end
                end
                if next(S.reach.arms) and S.reach.step then S.reach.step(false) end
            end
            if not perma and realHum and realHum.Parent and realHum.Health < realHum.MaxHealth then
                realHum.Health = realHum.MaxHealth
            end
            if cloneHum and cloneHum.Parent and cloneHum.Health < cloneHum.MaxHealth then
                cloneHum.Health = cloneHum.MaxHealth
            end
        end)
        task.delay(1.5, function()
            if not S.flags.reanimated then return end
            if not perma then
                S.connections.died = realHum.Died:Connect(function()
                    API.reanimate(false, remote, args)
                end)
            end
            S.connections.real_char_child_removed = realChar.ChildRemoved:Connect(function(child)
                if child == realHum or child == realHRP then API.reanimate(false, remote, args) end
            end)
        end)
        S.connections.clone_char_child_removed = clone.ChildRemoved:Connect(function(child)
            if child == cloneHum then API.reanimate(false, remote, args) end
        end)
        S.connections.clone_died = cloneHum.Died:Connect(function()
            task.delay(0.35, function()
                if not S.flags.reanimated then return end
                if not cloneHum or not cloneHum.Parent then
                    API.reanimate(false, remote, args)
                end
            end)
        end)
        S.connections.character_removing = player.CharacterRemoving:Connect(function(ch)
            if ch == clone then API.reanimate(false, remote, args) end
        end)
        table.clear(S.noclip.parts)
        S.connections.noclip_real  = ncWatch(realChar)
        S.connections.noclip_clone = ncWatch(clone)
        S.connections.noclip      = Run.Stepped:Connect(ncTick)
        if remote then
            pcall(sendRemote, remote, isBindable, unpack(args or {}))
        elseif perma then
            S.perma = {pending = true}
            local waitFor = (tonumber(Players.RespawnTime) or 5) + 0.1
            notify("Reanimate", ("Universal mode: starting in about %d seconds"):format(math.ceil(waitFor)))
            pcall(replicateSignal(), player.ConnectDiedSignalBackend)
            S.connections.perma_respawn = player.CharacterAdded:Connect(function(ch)
                if ch ~= clone and S.flags.reanimated then
                    notify("Reanimate", "The game respawned you, so universal mode stopped")
                    API.reanimate(false, remote, args)
                end
            end)
            task.delay(waitFor, function()
                if not (S.flags.reanimated and S.perma and realChar.Parent and realHum.Parent) then return end
                pcall(function() realHum.BreakJointsOnDeath = true end)
                pcall(function() realHum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
                pcall(function() realHum:ChangeState(Enum.HumanoidStateType.Dead) end)
                task.wait(0.5)
                if not (S.flags.reanimated and S.perma) then return end
                local torso = realChar:FindFirstChild("UpperTorso") or realChar:FindFirstChild("Torso")
                if torso and realHRP.Parent and torso.AssemblyRootPart == realHRP.AssemblyRootPart then
                    notify("Reanimate", "Universal mode didn't work in this game. Rejoin to get your body back")
                    API.reanimate(false, remote, args)
                    return
                end
                S.perma.pending = false
                notify("Reanimate", "Universal mode on")
            end)
        else
            linkPuppet(realChar, clone)
        end
        S.flags.reanimated = true
        _G._chillzReanimRunning = API
    else
        -- DISABLE
        if not S.flags.reanimated then
            for key, conn in S.connections do
                if conn and type(conn) == "table" and type(conn.Disconnect) == "function" then
                    pcall(conn.Disconnect, conn); S.connections[key] = nil
                end
            end
            return
        end
        S.protect.holds.off = true
        if S.protect.parked then
            local rc0, cc0 = S.real_chars[player], S.clones[player]
            local r0 = rc0 and rc0:FindFirstChild("HumanoidRootPart")
            local c0 = cc0 and cc0:FindFirstChild("HumanoidRootPart")
            if r0 and c0 then
                r0.CFrame = c0.CFrame
                r0.AssemblyLinearVelocity = Vector3.zero
            end
            S.protect.parked = false
        end
        table.clear(S.protect.holds)
        if API.trick_clear then pcall(API.trick_clear) end
        API.set_arm_poles(false)
        API.pole_clear()
        API.reach_clear()
        API.stop_animation()
        unlinkPuppet(S.real_chars[player])
        ncRestore()
        S.animation.body = nil
        do
            local offClone = API.get_clone(player)
            if offClone and S.animation.ac_joint_map then
                toggleConstraints(offClone, true)
                S.animation.ac_joint_map = nil
            end
        end
        if remote then pcall(sendRemote, remote, isBindable, unpack(args or {})) end
        local wasPerma = S.perma ~= nil
        S.perma = nil
        if wasPerma then
            task.delay(0.5, function()
                notify("Reanimate", "Universal mode off. Rejoin (or reset) to get your normal body back")
            end)
        end
        for key, conn in S.connections do
            if conn then conn:Disconnect(); S.connections[key] = nil end
        end
        local cc = S.clones[player]
        local rc = S.real_chars[player]
        local snapCF
        if cc and cc.Parent then
            local cHRP = cc:FindFirstChild("HumanoidRootPart")
            if cHRP then snapCF = cHRP.CFrame end
        end
        if rc and rc.Parent then
            alphaModel(rc, 0)
            local hrp2 = rc:FindFirstChild("HumanoidRootPart")
            if hrp2 then hrp2.Transparency = 1 end
            local pg = player:FindFirstChildWhichIsA("PlayerGui")
            local fl = {}
            if pg then
                for _, g in pg:GetChildren() do
                    if g:IsA("ScreenGui") and g.ResetOnSpawn then
                        g.ResetOnSpawn = false; fl[g] = true
                    end
                end
            end
            player.Character = rc
            if cc then pcall(function() cc:Destroy() end); S.clones[player] = nil end
            local hum = rc:FindFirstChild("Humanoid")
            if hum then WS.CurrentCamera.CameraSubject = hum end
            if snapCF then
                local sRC = rc
                task.spawn(function()
                    local t0 = tick()
                    while tick() - t0 < 0.5 do
                        task.wait()
                        local h = sRC and sRC.Parent and sRC:FindFirstChild("HumanoidRootPart")
                        if not h then break end
                        h.CFrame = snapCF
                        pcall(function() h.Velocity = Vector3.new() end)
                        pcall(function() h.AssemblyLinearVelocity = Vector3.new() end)
                    end
                    if not (sRC and sRC.Parent) then return end
                    local wraps = {}
                    for _, d in sRC:GetDescendants() do
                        if d:IsA("WrapLayer") then
                            wraps[#wraps + 1] = d
                            pcall(function() d.Enabled = false end)
                        end
                    end
                    task.defer(function()
                        for _, wl in wraps do
                            pcall(function() if wl and wl.Parent then wl.Enabled = true end end)
                        end
                    end)
                    for _, acc in sRC:GetChildren() do
                        if acc:IsA("Accessory") then
                            local handle = acc:FindFirstChild("Handle")
                            if handle then
                                local weld = handle:FindFirstChildWhichIsA("Weld")
                                           or handle:FindFirstChildWhichIsA("AccessoryWeld")
                                if weld and weld.Part1 and weld.Part1.Parent then
                                    pcall(function()
                                        handle.CFrame = weld.Part1.CFrame * weld.C1 * weld.C0:Inverse()
                                    end)
                                end
                            end
                        end
                    end
                end)
            end
            if pg then
                for _, g in pg:GetChildren() do
                    if g:IsA("ScreenGui") and fl[g] then g.ResetOnSpawn = true end
                end
            end
        end
        S.real_chars[player] = nil
        if S.destroyBehavior ~= nil then
            pcall(sethiddenproperty, WS, "PlayerCharacterDestroyBehavior", S.destroyBehavior)
            S.destroyBehavior = nil
        end
        if S.callbacks.on_deactivate then pcall(S.callbacks.on_deactivate) end
        S.flags.reanimated = false
        if _G._chillzReanimRunning == API then _G._chillzReanimRunning = nil end
    end
end

----------------------------------------------------------------
-- Keyframe playback
----------------------------------------------------------------
local function beginPlayback(keyframes, speed, label)
    local player = lp()
    if typeof(player) == "string" then return player end
    local body = S.animation.body or API.get_clone(player)
    if not body then return "No body for animation" end
    if not keyframes or #keyframes == 0 then return "Empty keyframes" end
    local anim = S.animation
    local blendFrom, blendCarried, blendSrc
    if API.blend_capture then blendFrom, blendCarried, blendSrc = API.blend_capture() end
    API.stop_animation(blendFrom ~= nil and next(blendFrom) ~= nil)
    local ctrl = body:FindFirstChildOfClass("Humanoid") or body:FindFirstChildOfClass("AnimationController")
    if ctrl then
        local tracks = ctrl:GetPlayingAnimationTracks()
        if tracks then for _, t in tracks do t:Stop(0) end end
    end
    local cas = body:FindFirstChild("Animate")
    if cas then cas.Enabled = false end
    anim.state.speed          = tonumber(speed) or 1.0
    anim.state.dir            = anim.state.dir or 1
    anim.state.keyframes      = keyframes
    anim.state.is_playing     = true
    anim.state.current_url    = label
    anim.state.total_duration = keyframes[#keyframes].Time
    if anim.state.total_duration <= 0 then API.stop_animation(); return end
    anim.state.elapsed_time   = 0
    local hasMotors = next(anim.joints) ~= nil
    if not hasMotors then
        anim.ac_joint_map = buildJointMap(body)
        if not (anim.ac_joint_map and next(anim.ac_joint_map)) then
            anim.ac_joint_map = nil
        end
    end
    local blend = API.blend
    if blend then
        local st = anim.state
        blend.start(blendFrom, blendCarried, blendSrc)
        blend.source = {
            kfs = keyframes, total = st.total_duration,
            at   = function() return st.elapsed_time end,
            rate = function() return (st.paused or st.hold) and 0 or (st.speed or 1) * (st.dir or 1) end,
        }
    end
    if S.callbacks.on_play then pcall(S.callbacks.on_play, anim.state.current_url) end
    local animBody  = body
    local tickEvent = anim.ac_joint_map and Run.PreSimulation or Run.Heartbeat
    local animator  = anim.ac_joint_map and (function()
        local h = animBody:FindFirstChildOfClass("Humanoid") or animBody:FindFirstChildOfClass("AnimationController")
        return h and h:FindFirstChildOfClass("Animator")
    end)() or nil
    S.connections.animation_hb = tickEvent:Connect(function(dt)
        if not anim.state.is_playing then return end
        if not animBody or not animBody.Parent then API.stop_animation(); return end
        if not anim.state.paused and not anim.state.hold then
            local dir = anim.state.dir or 1
            anim.state.elapsed_time = (anim.state.elapsed_time + dt * anim.state.speed * dir) % anim.state.total_duration
        end
        local kfs = anim.state.keyframes
        local t   = anim.state.elapsed_time
        local lo, hi = 1, #kfs - 1
        while lo < hi do
            local mid = math.floor((lo + hi + 1) / 2)
            if kfs[mid].Time <= t then lo = mid else hi = mid - 1 end
        end
        local cf = kfs[lo]
        local nf = kfs[lo + 1] or kfs[1]
        local span = nf.Time - cf.Time
        if span <= 0 then span = (anim.state.total_duration - cf.Time) + nf.Time end
        local seg = t - cf.Time
        if seg < 0 then seg = seg + anim.state.total_duration end
        local alpha = math.clamp(seg / span, 0, 1)
        if anim.ac_joint_map then
            if animator and animator.EvaluationThrottled then return end
            local blending = blend and blend.step(dt)
            for _, entry in JOINT_TREE do
                local jd = anim.ac_joint_map[entry.part]
                if jd and jd.constraint and jd.constraint.Parent then
                    local poseCF = CFrame.identity
                    if cf.Data and cf.Data[entry.part] then
                        local p  = cf.Data[entry.part]
                        local np = nf.Data and nf.Data[entry.part]
                        poseCF = (np ~= nil) and p:Lerp(np, alpha) or p
                    end
                    if blending then poseCF = blend.mix(entry.part, poseCF) end
                    jd.constraint.Transform = poseCF
                end
            end
        else
            local blending = blend and blend.step(dt)
            for partName, poseCF in cf.Data do
                local motor = anim.joints[partName]
                if motor and anim.original_motor_c0s[motor] then
                    local orig = anim.original_motor_c0s[motor]
                    local np = nf.Data and nf.Data[partName]
                    local pose = np and poseCF:Lerp(np, alpha) or poseCF
                    if blending then pose = blend.mix(partName, pose) end
                    motor.C0 = orig * pose
                end
            end
            if blending then
                blend.rest(function(name, pose)
                    local motor = anim.joints[name]
                    local orig = motor and anim.original_motor_c0s[motor]
                    if orig and motor.Parent then motor.C0 = orig * pose end
                end)
            end
        end
    end)
end

API.play_animation = function(url, speed)
    if not S.flags.reanimated then return "Not reanimated" end
    if S.animation.state.is_playing and S.animation.state.current_url == url then
        API.stop_animation(); return
    end
    local anim = S.animation
    anim.load_id = (anim.load_id or 0) + 1
    local seq = anim.load_id
    local data, err = fetchAnim(url)
    if seq ~= anim.load_id then return end
    if not data then return err or "Animation load failed" end
    local keyframes = data[next(data)]
    if not keyframes or #keyframes == 0 then return "No keyframes in animation: " .. url end
    return beginPlayback(keyframes, speed, url)
end

API.play_keyframes = function(kfData, name, speed)
    if not S.flags.reanimated then return "Not reanimated" end
    local label = "local:" .. tostring(name)
    if S.animation.state.is_playing and S.animation.state.current_url == label then
        API.stop_animation(); return
    end
    local keyframes = type(kfData) == "table" and kfData[next(kfData)] or nil
    if not keyframes or #keyframes == 0 then return "No keyframes in recording" end
    return beginPlayback(keyframes, speed, label)
end

----------------------------------------------------------------
-- Arm poles (simple arm stretch)
----------------------------------------------------------------
local ARM_SETS = {
    r15 = {
        {pole = "LeftUpperArm",  hide = {"LeftLowerArm", "LeftHand"}},
        {pole = "RightUpperArm", hide = {"RightLowerArm", "RightHand"}},
    },
    r6 = {
        {pole = "Left Arm",  hide = {}},
        {pole = "Right Arm", hide = {}},
    },
}

API.are_arms_poles = function() return S.poles.active end

API.set_arm_poles = function(enable, length)
    local player = lp()
    if typeof(player) == "string" then return player end
    local rc = S.real_chars[player]
    if enable then
        if not S.flags.reanimated then return "Not reanimated" end
        if not (rc and rc.Parent) then return "No body found" end
        if S.poles.active then return end
        local L = math.max(4, tonumber(length) or S.poles.length)
        S.poles.length = L
        local r6 = rc:FindFirstChild("Torso") ~= nil and rc:FindFirstChild("Left Arm") ~= nil
        local sets = r6 and ARM_SETS.r6 or ARM_SETS.r15
        local items, hidden = {}, {}
        for _, set in sets do
            local part  = rc:FindFirstChild(set.pole)
            local motor = motorFor(rc, set.pole)
            if part and part:IsA("BasePart") and motor then
                items[#items + 1] = {
                    part = part, motor = motor,
                    origSize = part.Size, origC0 = motor.C0, anchorC0 = motor.C0,
                    origCanCollide = part.CanCollide,
                }
                pcall(function()
                    part.Size = Vector3.new(part.Size.X, L, part.Size.Z)
                    part.CanCollide = false
                end)
            end
            for _, hn in set.hide do
                local hp = rc:FindFirstChild(hn)
                if hp and hp:IsA("BasePart") then
                    hidden[#hidden + 1] = {part = hp, t = hp.Transparency}
                    pcall(function() hp.Transparency = 1 end)
                end
            end
        end
        if #items == 0 then return "No arm parts to convert" end
        S.poles.items  = items
        S.poles.hidden = hidden
        S.poles.active = true
        S.poles.conn = Run.Heartbeat:Connect(function()
            if not S.flags.reanimated then API.set_arm_poles(false); return end
            local down = Vector3.new(0, L * 0.5, 0)
            for _, it in S.poles.items do
                local m = it.motor
                if m and m.Parent and m.Part0 and m.Part1 then
                    local shoulder = m.Part0.CFrame * it.anchorC0
                    local target = CFrame.new(shoulder.Position - down)
                    if S.puppet.active then
                        m.C0 = m.Part0.CFrame:Inverse() * target * m.C1
                    else
                        pcall(function() it.part.CFrame = target end)
                    end
                end
            end
        end)
    else
        if S.poles.conn then
            pcall(function() S.poles.conn:Disconnect() end)
            S.poles.conn = nil
        end
        for _, it in S.poles.items do
            if it.part and it.part.Parent then
                pcall(function() it.part.Size = it.origSize end)
                pcall(function() it.part.CanCollide = it.origCanCollide end)
            end
            if it.motor and it.motor.Parent then pcall(function() it.motor.C0 = it.origC0 end) end
        end
        for _, h in S.poles.hidden do
            if h.part and h.part.Parent then pcall(function() h.part.Transparency = h.t end) end
        end
        S.poles.items  = {}
        S.poles.hidden = {}
        S.poles.active = false
    end
end

----------------------------------------------------------------
-- Limb pole placement system
----------------------------------------------------------------
local POLE_LIMBS = {
    rightArm = {r15 = {"RightUpperArm", "RightLowerArm", "RightHand"}, r6 = {"Right Arm"}},
    leftArm  = {r15 = {"LeftUpperArm",  "LeftLowerArm",  "LeftHand"},  r6 = {"Left Arm"}},
    rightLeg = {r15 = {"RightUpperLeg", "RightLowerLeg", "RightFoot"}, r6 = {"Right Leg"}},
    leftLeg  = {r15 = {"LeftUpperLeg",  "LeftLowerLeg",  "LeftFoot"},  r6 = {"Left Leg"}},
}
local POLE_FLIP = CFrame.Angles(math.pi, 0, 0)

local function poleLayout(parts, height)
    local list = {}
    local bottom, middle, top = parts[1], parts[2], parts[3]
    if not bottom then return list, 0 end
    local minH = bottom.Size.Y + (middle and middle.Size.Y or 0) + (top and top.Size.Y or 0)
    height = math.max(tonumber(height) or 0, minH)
    list[1] = {part = bottom, offset = CFrame.new(0, bottom.Size.Y * 0.5, 0) * POLE_FLIP}
    local tipH = top and top.Size.Y or 0
    if middle then
        list[#list + 1] = {part = middle, offset = CFrame.new(0, height - tipH - middle.Size.Y * 0.5, 0) * POLE_FLIP}
    end
    if top then
        list[#list + 1] = {part = top, offset = CFrame.new(0, height - top.Size.Y * 0.5, 0) * POLE_FLIP}
    end
    if not middle and not top then height = bottom.Size.Y end
    return list, height
end

local function poleRelayout(entry, height)
    local list, h = poleLayout(entry.parts, height)
    local byPart = {}
    for _, it in list do byPart[it.part] = it.offset end
    for _, it in entry.items do
        if byPart[it.part] then it.offset = byPart[it.part] end
    end
    entry.height = h
end

local function poleRelease(limb)
    local pole = S.pole
    local entry = pole.list[limb]
    if not entry then return end
    pole.list[limb] = nil
    if next(entry.collide) then
        local player = lp()
        local cc = typeof(player) ~= "string" and S.clones[player] or nil
        local rc = typeof(player) ~= "string" and S.real_chars[player] or nil
        local anchor = rc and rc:FindFirstChild("HumanoidRootPart")
        for _, it in entry.items do
            local part = it.part
            local src  = cc and cc:FindFirstChild(part.Name)
            local to   = src and src:IsA("BasePart") and src.CFrame or nil
            if not to and rc then
                local m = motorFor(rc, part.Name)
                if m and m.Part0 and m.Part0.Parent then to = m.Part0.CFrame * m.C0 * m.C1:Inverse() end
            end
            if not to and anchor then to = anchor.CFrame end
            if part.Parent and to then
                pcall(function()
                    part.CFrame = to
                    part.AssemblyLinearVelocity  = Vector3.zero
                    part.AssemblyAngularVelocity = Vector3.zero
                end)
            end
        end
    end
    for inst, was in entry.enabled do
        if inst.Parent then pcall(function() inst.Enabled = was end) end
    end
    for part, was in entry.collide do
        if part.Parent then pcall(function() part.CanCollide = was end) end
        pole.skip[part] = nil
    end
    for motor, c0 in entry.c0 do
        if motor.Parent then
            local rest = S.animation.original_motor_c0s[motor] or c0
            pcall(function() motor.C0 = rest end)
        end
    end
    if not next(pole.list) and pole.render then
        pcall(function() pole.render:Disconnect() end)
        pole.render = nil
    end
end

local function poleReleaseAll()
    local names = {}
    for limb in S.pole.list do names[#names + 1] = limb end
    for _, limb in names do poleRelease(limb) end
end

local function poleBuild(rc, setName, wantHeight)
    local pole  = S.pole
    local group = POLE_LIMBS[setName] or POLE_LIMBS.rightArm
    local r6    = rc:FindFirstChild("UpperTorso") == nil and rc:FindFirstChild("Torso") ~= nil
    local parts = {}
    for _, name in r6 and group.r6 or group.r15 do
        local part = rc:FindFirstChild(name)
        if part and part:IsA("BasePart") then parts[#parts + 1] = part end
    end
    local list, height = poleLayout(parts, wantHeight)
    if #list == 0 then return nil, "That limb is missing" end
    for _, part in parts do
        if pole.skip[part] or S.reach.skip[part] or S.free.skip[part] then return nil, "That limb is busy" end
    end
    local root    = rc:FindFirstChild("HumanoidRootPart")
    local visible = not S.puppet.active
    local items, seen, riders, riderCount = {}, {}, {}, 0
    for _, it in list do
        if visible then
            local ar = it.part.AssemblyRootPart
            if not (root and ar == root.AssemblyRootPart) then
                if ar and seen[ar] then
                    if it.part ~= parts[3] then return nil, "This game keeps your elbows and knees attached" end
                    riders[it.part] = true
                    riderCount += 1
                else
                    if ar then seen[ar] = true end
                    items[#items + 1] = it
                end
            end
        else
            it.motor = motorFor(rc, it.part.Name)
            if it.motor then items[#items + 1] = it end
        end
    end
    if #items == 0 then
        return nil, visible and "This game keeps your limbs attached" or "No joints found for your limbs"
    end
    if visible and #items + riderCount < #list then
        return nil, "This game keeps your shoulders and hips attached"
    end
    local entry = {items = items, parts = parts, height = height, limb = setName, enabled = {}, collide = {}, c0 = {}}
    local inPole = {}
    for _, it in items do inPole[it.part] = true end
    if visible then
        local function ownerPart(x)
            if x and x:IsA("Attachment") then x = x.Parent end
            if x and x:IsA("BasePart") then return x end
        end
        local function rides(x)
            return x ~= nil and not inPole[x] and (riders[x] == true or (x.Parent ~= rc and x:IsDescendantOf(rc)))
        end
        local function grabs(p0, p1)
            return (p0 ~= nil and inPole[p0] and not rides(p1)) or (p1 ~= nil and inPole[p1] and not rides(p0))
        end
        local function isJoint(d)
            return d:IsA("BallSocketConstraint") or d:IsA("HingeConstraint") or d:IsA("UniversalConstraint")
                or d:IsA("RodConstraint") or d:IsA("RopeConstraint") or d:IsA("SpringConstraint")
                or d:IsA("PrismaticConstraint") or d:IsA("CylindricalConstraint")
        end
        for _, d in rc:GetDescendants() do
            if d:IsA("Constraint") and not d:IsA("NoCollisionConstraint") and not isJoint(d) then
                if grabs(ownerPart(d.Attachment0), ownerPart(d.Attachment1)) then
                    entry.enabled[d] = d.Enabled
                    pcall(function() d.Enabled = false end)
                end
            elseif d:IsA("WeldConstraint") then
                if grabs(d.Part0, d.Part1) then
                    entry.enabled[d] = d.Enabled
                    pcall(function() d.Enabled = false end)
                end
            end
        end
        for _, it in items do
            entry.collide[it.part] = it.part.CanCollide
            pcall(function() it.part.CanCollide = false end)
            pole.skip[it.part] = true
        end
        for part in riders do
            entry.collide[part] = part.CanCollide
            pcall(function() part.CanCollide = false end)
            pole.skip[part] = true
        end
    else
        for _, it in items do entry.c0[it.motor] = it.motor.C0 end
        if not pole.render then
            pole.render = Run.RenderStepped:Connect(function()
                for _, e in S.pole.list do
                    if e.base then
                        local targets = {}
                        for _, it in e.items do targets[it.part] = e.base * it.offset end
                        for _, it in e.items do
                            local m = it.motor
                            if m and m.Parent and m.Part0 then
                                local parentCF = targets[m.Part0] or m.Part0.CFrame
                                m.C0 = parentCF:Inverse() * targets[it.part] * m.C1 * m.Transform:Inverse()
                            end
                        end
                    end
                end
            end)
        end
    end
    return entry
end

API.pole_place = function(cf, setName, height)
    local player = lp()
    if typeof(player) == "string" then return false, player end
    if not S.flags.reanimated then return false, "Reanimate first" end
    local rc = S.real_chars[player]
    if not rc or not rc.Parent then return false, "No character" end
    local pole  = S.pole
    local entry = pole.list[setName]
    if not entry then
        local built, err = poleBuild(rc, setName, height)
        if not built then return false, err end
        entry = built
        pole.list[setName] = entry
    elseif height and height ~= entry.height then
        poleRelayout(entry, height)
    end
    entry.base = cf
    return true, S.puppet.active and "local" or "shared", entry.height
end

API.pole_clear = function(setName)
    if setName then poleRelease(setName) else poleReleaseAll() end
end

API.pole_active = function(setName)
    if setName then return S.pole.list[setName] ~= nil end
    return next(S.pole.list) ~= nil
end

API.pole_height = function(setName)
    local entry = setName and S.pole.list[setName] or select(2, next(S.pole.list))
    return entry and entry.height or nil
end

API.pole_stretchable = function(setName)
    local entry = setName and S.pole.list[setName] or select(2, next(S.pole.list))
    return entry ~= nil and #entry.parts > 1
end

API.pole_mode = function()
    if not S.flags.reanimated then return nil end
    return S.puppet.active and "local" or "shared"
end

----------------------------------------------------------------
-- Reach / arm stretch system
----------------------------------------------------------------
local REACH_PARTS = {
    left              = {"LeftUpperArm",  "LeftLowerArm",  "LeftHand"},
    right             = {"RightUpperArm", "RightLowerArm", "RightHand"},
    leftLeg           = {"LeftUpperLeg",  "LeftLowerLeg",  "LeftFoot"},
    rightLeg          = {"RightUpperLeg", "RightLowerLeg", "RightFoot"},
    attach_leftArm    = {"LeftUpperArm",  "LeftLowerArm",  "LeftHand"},
    attach_rightArm   = {"RightUpperArm", "RightLowerArm", "RightHand"},
    attach_leftLeg    = {"LeftUpperLeg",  "LeftLowerLeg",  "LeftFoot"},
    attach_rightLeg   = {"RightUpperLeg", "RightLowerLeg", "RightFoot"},
}

local function reachEase(t, extending)
    t = math.clamp(t, 0, 1)
    if extending then
        local c = 1.25
        local y = t - 1
        return 1 + (c + 1) * y * y * y + c * y * y
    end
    return t * t * t
end

local function reachBasis(pos, dir, ref)
    local up  = -dir
    local fwd = ref.LookVector
    fwd = fwd - up * fwd:Dot(up)
    if fwd.Magnitude < 0.05 then fwd = ref.RightVector:Cross(up) end
    fwd = fwd.Unit
    return CFrame.fromMatrix(pos, up:Cross(-fwd), up, -fwd)
end

local function aimShoulder(arm, animated, e)
    local m = arm.motorUpper
    if not (m and m.Part0 and m.Part0.Parent) then return animated end
    local restC0 = S.animation.original_motor_c0s[m] or arm.restUpperC0 or m.C0
    local pivot  = (m.Part0.CFrame * restC0).Position
    local dir    = arm.target - pivot
    if dir.Magnitude < 0.05 then return animated end
    dir = dir.Unit
    local aimed = reachBasis(pivot + dir * (arm.upper.Size.Y * 0.5), dir, m.Part0.CFrame)
    return animated:Lerp(aimed, math.clamp(e, 0, 1))
end

local function ikLimb(arm, upperCF, rest, e)
    local elbow = (upperCF * CFrame.new(0, -arm.upper.Size.Y * 0.5, 0)).Position
    local tip   = rest:Lerp(arm.target, e)
    local dir   = tip - elbow
    if dir.Magnitude < 0.05 then dir = -upperCF.UpVector else dir = dir.Unit end
    local up  = -dir
    local fwd = upperCF.LookVector
    fwd = fwd - up * fwd:Dot(up)
    if fwd.Magnitude < 0.05 then fwd = upperCF.RightVector:Cross(up) end
    fwd = fwd.Unit
    local right   = up:Cross(-fwd)
    local handPos  = tip - dir * (arm.hand.Size.Y * 0.5)
    local lowerPos = handPos - dir * (arm.hand.Size.Y * 0.5 + arm.lower.Size.Y * 0.5)
    return CFrame.fromMatrix(lowerPos, right, up, -fwd),
           CFrame.fromMatrix(handPos,  right, up, -fwd)
end

local function reachRelease(side)
    local reach = S.reach
    local arm = reach.arms[side]
    if not arm then return end
    reach.arms[side] = nil
    for part, was in arm.collide do
        if part.Parent then pcall(function() part.CanCollide = was end) end
        reach.skip[part] = nil
    end
    for motor, c0 in arm.c0 do
        if motor.Parent then
            local rest = S.animation.original_motor_c0s[motor] or c0
            pcall(function() motor.C0 = rest end)
        end
    end
    if not next(reach.arms) and reach.render then
        pcall(function() reach.render:Disconnect() end)
        reach.render = nil
    end
end

S.reach.step = function(puppet)
    local reach = S.reach
    local now = os.clock()
    local dt  = math.min(now - (reach.last or now), 0.1)
    reach.last = now
    local player = lp()
    local cc = typeof(player) ~= "string" and S.clones[player] or nil
    for side, arm in reach.arms do
        if arm.goal == 1 then
            arm.t = math.min(1, arm.t + dt / 0.26)
        else
            arm.t = math.max(0, arm.t - dt / 0.18)
        end
        if arm.goal == 0 and arm.t <= 0 then
            reachRelease(side)
        elseif arm.upper.Parent and arm.lower.Parent and arm.hand.Parent then
            local surface = arm.surface
            if surface and surface.Parent and arm.grip then
                arm.target = surface.CFrame:PointToWorldSpace(arm.grip)
            elseif surface then
                arm.surface = nil
            end
            local e = reachEase(arm.t, arm.goal == 1)
            local animated
            local upperSrc = cc and cc:FindFirstChild(arm.upper.Name)
            local mu = arm.motorUpper
            if not puppet and upperSrc and upperSrc:IsA("BasePart") then
                animated = upperSrc.CFrame
            elseif mu and mu.Part0 and mu.Part0.Parent then
                animated = mu.Part0.CFrame * (S.animation.original_motor_c0s[mu] or arm.restUpperC0 or mu.C0) * mu.C1:Inverse()
            else
                animated = arm.upper.CFrame
            end
            local upperCF = aimShoulder(arm, animated, e)
            local src = cc and cc:FindFirstChild(arm.hand.Name)
            local rest
            if not puppet and src and src:IsA("BasePart") then
                rest = (src.CFrame * CFrame.new(0, -src.Size.Y * 0.5, 0)).Position
            else
                rest = (upperCF * CFrame.new(0, -arm.upper.Size.Y * 0.5 - arm.lower.Size.Y - arm.hand.Size.Y, 0)).Position
            end
            local lowerCF, handCF = ikLimb(arm, upperCF, rest, e)
            if puppet then
                local ml, mh = arm.motorLower, arm.motorHand
                if mu and mu.Parent and mu.Part0 then
                    mu.C0 = mu.Part0.CFrame:Inverse() * upperCF * mu.C1 * mu.Transform:Inverse()
                end
                if ml and ml.Parent then
                    ml.C0 = upperCF:Inverse() * lowerCF * ml.C1 * ml.Transform:Inverse()
                end
                if mh and mh.Parent then
                    mh.C0 = lowerCF:Inverse() * handCF * mh.C1 * mh.Transform:Inverse()
                end
            else
                if arm.aimUpper then
                    arm.upper.CFrame = upperCF
                    arm.upper.AssemblyLinearVelocity  = Vector3.zero
                    arm.upper.AssemblyAngularVelocity = Vector3.zero
                end
                arm.lower.CFrame = lowerCF
                arm.hand.CFrame  = handCF
                arm.lower.AssemblyLinearVelocity  = Vector3.zero
                arm.hand.AssemblyLinearVelocity   = Vector3.zero
                arm.lower.AssemblyAngularVelocity = Vector3.zero
                arm.hand.AssemblyAngularVelocity  = Vector3.zero
            end
        end
    end
end

API.reach_set = function(side, point, surface)
    local reach = S.reach
    local names = REACH_PARTS[side]
    if not names then return false, "Unknown arm" end
    if not point then
        local arm = reach.arms[side]
        if arm then arm.goal = 0 end
        return true
    end
    local player = lp()
    if typeof(player) == "string" then return false, player end
    if not S.flags.reanimated then return false, "Reanimate first" end
    local rc = S.real_chars[player]
    if not rc or not rc.Parent then return false, "No character" end
    local arm = reach.arms[side]
    if not arm then
        local upper = rc:FindFirstChild(names[1])
        local lower = rc:FindFirstChild(names[2])
        local hand  = rc:FindFirstChild(names[3])
        if not (upper and lower and hand and upper:IsA("BasePart") and lower:IsA("BasePart") and hand:IsA("BasePart")) then
            return false, "Your arms are one piece, so they cannot stretch"
        end
        local pskip = S.pole.skip
        if pskip[upper] or pskip[lower] or pskip[hand] then return false, "That arm is in your pole" end
        local rskip, fskip = reach.skip, S.free.skip
        if rskip[upper] or rskip[lower] or rskip[hand] or fskip[upper] or fskip[lower] or fskip[hand] then return false, "That limb is busy" end
        for _, other in reach.arms do
            if other.upper == upper or other.lower == lower or other.hand == hand then return false, "That limb is busy" end
        end
        local isPuppet = S.puppet.active
        arm = {upper = upper, lower = lower, hand = hand, t = 0, goal = 1, collide = {}, c0 = {}}
        arm.motorUpper = motorFor(rc, upper.Name)
        if arm.motorUpper then arm.restUpperC0 = arm.motorUpper.C0 end
        if isPuppet then
            arm.motorLower = motorFor(rc, lower.Name)
            arm.motorHand  = motorFor(rc, hand.Name)
            if not (arm.motorLower and arm.motorHand) then return false, "No arm joints found" end
            arm.c0[arm.motorLower] = arm.motorLower.C0
            arm.c0[arm.motorHand]  = arm.motorHand.C0
            if arm.motorUpper then arm.c0[arm.motorUpper] = arm.motorUpper.C0 end
        else
            local root = rc:FindFirstChild("HumanoidRootPart")
            local body = root and root.AssemblyRootPart
            if lower.AssemblyRootPart == body or hand.AssemblyRootPart == body or lower.AssemblyRootPart == upper.AssemblyRootPart then
                return false, "This game keeps your arms attached"
            end
            local driven = {lower, hand}
            if upper.AssemblyRootPart ~= body then
                arm.aimUpper = true
                driven[3] = upper
            end
            for _, part in driven do
                arm.collide[part] = part.CanCollide
                pcall(function() part.CanCollide = false end)
                reach.skip[part] = true
            end
        end
        reach.arms[side] = arm
        reach.last = os.clock()
        if isPuppet and not reach.render then
            reach.render = Run.RenderStepped:Connect(function()
                S.reach.step(true)
            end)
        end
    end
    arm.target = point
    if typeof(surface) == "Instance" and surface:IsA("BasePart") and not surface:IsA("Terrain") then
        arm.surface = surface
        arm.grip    = surface.CFrame:PointToObjectSpace(point)
    else
        arm.surface, arm.grip = nil, nil
    end
    arm.goal = 1
    return true, S.puppet.active and "local" or "shared"
end

API.reach_clear = function()
    for side in S.reach.arms do reachRelease(side) end
end

API.reach_active = function(side)
    local arm = S.reach.arms[side]
    return arm ~= nil and arm.goal == 1
end

----------------------------------------------------------------
-- Internal API for sub-modules
----------------------------------------------------------------
API._buildACJointMap  = buildJointMap
API._setACConstraints = toggleConstraints
API._AC_HIERARCHY     = JOINT_TREE

----------------------------------------------------------------
-- Load sub-modules
----------------------------------------------------------------
require("./reanimTricks")({
    API            = API,
    state          = S,
    findMotorByPart1 = motorFor,
})

require("./reanimPair")({
    API     = API,
    state   = S,
    require = require,
})

require("./reanimMimic")({
    API     = API,
    require = require,
})

require("./reanimBlend")({
    API     = API,
    state   = S,
})

----------------------------------------------------------------
-- Global registration
----------------------------------------------------------------
_G.loadReanimAPI = function(cb)
    if _G._reanimLoaded then if cb then cb() end; return end
    local ok, result = pcall(function() return API end)
    if ok and result and result.reanimate then
        _G._reanimAPI   = result
        _G._reanimLoaded = true
        if cb then cb() end
    else
        notify("Reanim", "Engine init failed")
    end
end

return API

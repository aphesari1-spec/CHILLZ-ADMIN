-- Reanimate core: clones your character, lets you drive the clone around normally while your
-- real body becomes a posable ragdoll puppet (fly/stretch/pole it, mimic another player's
-- movement onto it, pair it with a friend's, or play back a recorded/URL animation on it).
-- lua).
local env = ...
local _nvAny = env._nvAny
local _nvL = env._nvL
local _safeLoadstring = env._safeLoadstring
local createInstance = env.createInstance
local require = env.require
    local prev = _G._nv_reanimRunning
    if type(prev) == "table" and type(prev.reanimate) == "function" then pcall(prev.reanimate, false) end
    _G._nv_reanimRunning = nil
    local stalkie = {
        services = {
            players = game:GetService("Players"),
            workspace = game:GetService("Workspace"),
            replicated = game:GetService("ReplicatedStorage"),
            run_service = game:GetService("RunService"),
            user_input_service = game:GetService("UserInputService"),
            http_service = game:GetService("HttpService"),
        },
        flags = { reanimated = false },
        puppet = { weld = nil, parts = {}, active = false, animWasEnabled = false },
        noclip = { on = true, parts = {}, was = {} },
        poles = { active = false, conn = nil, items = {}, hidden = {}, length = 40 },
        pole = { list = {}, skip = {}, render = nil },
        reach = { arms = {}, skip = {}, render = nil, last = nil, step = nil },
        free = { skip = {} },
        trickStep = nil,
        pairStep = nil,
        clones = {},
        connections = { hb=nil, died=nil, real_char_child_removed=nil,
                        character_removing=nil, clone_died=nil,
                        clone_char_child_removed=nil, animation_hb=nil },
        real_chars = {},
        callbacks = { on_play=nil, on_stop=nil, on_deactivate=nil },
        animation = {
            cache = {},
            load_id = 0,
            state = { is_playing=false, current_url=nil, speed=1.0,
                      keyframes=nil, total_duration=0, elapsed_time=0 },
            original_motor_c0s = {},
            joints = {},
            ac_joint_map = nil,
            body = nil,
        },
    }

    local API = {}

    local ANIM_CACHE_DIR = "CHILLZ/anim_cache"
    local function animCachePath(url)
        local h = 0
        for i = 1, #url do
            h = (h * 31 + string.byte(url, i)) % 2147483647
        end
        return ANIM_CACHE_DIR .. "/" .. tostring(h) .. ".lua"
    end

    local function ensureAnimCacheDir()
        pcall(function()
            if typeof(isfolder) == "function" and typeof(makefolder) == "function" then
                if not isfolder("CHILLZ") then makefolder("CHILLZ") end
                if not isfolder(ANIM_CACHE_DIR) then makefolder(ANIM_CACHE_DIR) end
            end
        end)
    end

    local function decodeAnimSource(src)
        if type(src) ~= "string" or src == "" then return nil, "empty source" end
        local loaded_fn, load_err = _safeLoadstring(src)
        if not loaded_fn then return nil, "Invalid script from URL. " .. tostring(load_err) end
        local ok2, data = pcall(loaded_fn)
        if not ok2 then return nil, "Script from URL failed to execute. " .. tostring(data) end
        if typeof(data) ~= "table" then return nil, "Script from URL did not return a table." end
        return data, nil
    end

    local function resolveAnimData(url)
        local anim = stalkie.animation
        local cached = anim.cache[url]
        if cached then return cached, nil end

        local path = animCachePath(url)
        if typeof(isfile) == "function" and typeof(readfile) == "function" then
            local okFile, exists = pcall(isfile, path)
            if okFile and exists then
                local okRead, src = pcall(readfile, path)
                if okRead and type(src) == "string" and #src > 0 then
                    local data, _err = decodeAnimSource(src)
                    if data then
                        anim.cache[url] = data
                        return data, nil
                    end
                end
            end
        end

        local ok1, response = pcall(game.HttpGet, game, url)
        if not ok1 then return nil, "Animation Error: Failed to fetch URL." end
        local data, err = decodeAnimSource(response)
        if not data then return nil, "Animation Error: " .. tostring(err) end
        anim.cache[url] = data
        if typeof(writefile) == "function" and type(response) == "string" then
            ensureAnimCacheDir()
            pcall(writefile, path, response)
        end
        return data, nil
    end

    API.preload_animation = function(url)
        if type(url) ~= "string" or url:sub(1, 4) ~= "http" then return false end
        if stalkie.animation.cache[url] then return true end
        local data = resolveAnimData(url)
        return data ~= nil
    end

    local AC_HIERARCHY = {
        { part = "LowerTorso",    parent = "HumanoidRootPart" },
        { part = "UpperTorso",    parent = "LowerTorso"       },
        { part = "Head",          parent = "UpperTorso"       },
        { part = "LeftUpperArm",  parent = "UpperTorso"       },
        { part = "LeftLowerArm",  parent = "LeftUpperArm"     },
        { part = "LeftHand",      parent = "LeftLowerArm"     },
        { part = "RightUpperArm", parent = "UpperTorso"       },
        { part = "RightLowerArm", parent = "RightUpperArm"    },
        { part = "RightHand",     parent = "RightLowerArm"    },
        { part = "LeftUpperLeg",  parent = "LowerTorso"       },
        { part = "LeftLowerLeg",  parent = "LeftUpperLeg"     },
        { part = "LeftFoot",      parent = "LeftLowerLeg"     },
        { part = "RightUpperLeg", parent = "LowerTorso"       },
        { part = "RightLowerLeg", parent = "RightUpperLeg"    },
        { part = "RightFoot",     parent = "RightLowerLeg"    },
    }

    local function buildACJointMap(clone)
        local map = {}
        for _, c in clone:GetDescendants() do
            if c:IsA("AnimationConstraint")
            and c.Attachment0 and c.Attachment0.Parent
            and c.Attachment1 and c.Attachment1.Parent then
                local childName = c.Attachment1.Parent.Name
                map[childName] = {
                    constraint = c,
                    part0 = c.Attachment0.Parent,
                    part1 = c.Attachment1.Parent,
                    att0CF = c.Attachment0.CFrame,
                    att1CF = c.Attachment1.CFrame,
                }
            end
        end
        return map
    end

    local function setACConstraints(clone, enabled)
        for _, c in clone:GetDescendants() do
            if c:IsA("BallSocketConstraint") or c:IsA("AnimationConstraint") then
                pcall(function() c.Enabled = enabled end)
            end
        end
    end

    local function attachPuppet(real_char, clone_char)
        if not (real_char and clone_char) then return end
        local rHRP = real_char:FindFirstChild("HumanoidRootPart")
        local cHRP = clone_char:FindFirstChild("HumanoidRootPart")
        if not (rHRP and cHRP) then return end
        local parts = {}
        for _, d in real_char:GetDescendants() do
            if d:IsA("BasePart") then
                parts[d] = { massless = d.Massless, canCollide = d.CanCollide }
                pcall(function() d.Massless = true end)
                if d ~= rHRP then pcall(function() d.CanCollide = false end) end
            end
        end
        local rAnim = real_char:FindFirstChild("Animate")
        if rAnim then stalkie.puppet.animWasEnabled = not rAnim.Disabled; rAnim.Disabled = true end
        local weld = createInstance("Motor6D", {
          Name = "PuppetRoot",
          Part0 = cHRP,
          Part1 = rHRP,
          C0 = CFrame.identity,
          C1 = CFrame.identity,
          Parent = cHRP,
        })
        stalkie.puppet.weld = weld
        stalkie.puppet.parts = parts
        stalkie.puppet.active = true
    end

    local function detachPuppet(real_char)
        if stalkie.puppet.weld then
            pcall(function() stalkie.puppet.weld:Destroy() end)
        end
        if real_char then
            for d, st in stalkie.puppet.parts do
                if d and d.Parent then
                    pcall(function() d.Massless = st.massless end)
                    pcall(function() d.CanCollide = st.canCollide end)
                end
            end
            local rAnim = real_char:FindFirstChild("Animate")
            if rAnim and stalkie.puppet.animWasEnabled then rAnim.Disabled = false end
        end
        stalkie.puppet.weld = nil
        stalkie.puppet.parts = {}
        stalkie.puppet.active = false
    end

    -- Carry games (Mic Up and the like) weld your HumanoidRootPart to the carrier. Reanimate makes an
    -- invisible clone you control and leaves your real body as the VISIBLE puppet that follows it. If
    -- the carrier keeps holding the real body, it fights the puppet (jitter / torn off / killed). So
    -- move the carry weld onto the matching clone part: the carrier then holds the invisible clone,
    -- the real body follows it as usual, and you stay carried without the fight. Internal joints and
    -- accessory welds (both sides inside the real body) are left untouched.
    local function reparentCarryToClone(real_char, cloned_char)
        local moved = {}
        local realParts = {}
        for _, d in real_char:GetDescendants() do
            if d:IsA("BasePart") then realParts[d] = true end
        end
        if next(realParts) == nil then return moved end
        local function cloneEquiv(p)
            local c = cloned_char:FindFirstChild(p.Name, true)
            return (c and c:IsA("BasePart")) and c or nil
        end
        local function fix(d)
            if not (d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Motor6D")) then return end
            local aReal = d.Part0 ~= nil and realParts[d.Part0] == true
            local bReal = d.Part1 ~= nil and realParts[d.Part1] == true
            if aReal == bReal then return end -- both internal, or neither ours -> not a carry weld
            local ok
            if aReal then
                local ce = cloneEquiv(d.Part0)
                if ce then ok = pcall(function() d.Part0 = ce end) end
            else
                local ce = cloneEquiv(d.Part1)
                if ce then ok = pcall(function() d.Part1 = ce end) end
            end
            if ok then moved[#moved + 1] = d end
        end
        for _, d in real_char:GetDescendants() do fix(d) end
        for _, pl in stalkie.services.players:GetPlayers() do
            local ch = pl.Character
            if ch and ch ~= real_char and ch ~= cloned_char then
                for _, d in ch:GetDescendants() do fix(d) end
            end
        end
        return moved
    end

    local function noclipRestore()
        for part in stalkie.noclip.was do
            if part.Parent then pcall(function() part.CanCollide = true end) end
        end
        table.clear(stalkie.noclip.was)
    end

    local function noclipWatch(model)
        local parts = stalkie.noclip.parts
        for _, d in model:GetDescendants() do
            if d:IsA("BasePart") then parts[#parts + 1] = d end
        end
        return model.DescendantAdded:Connect(function(d)
            if d:IsA("BasePart") then parts[#parts + 1] = d end
        end)
    end

    local function noCollide(p)
        p.CanCollide = false
    end

    local function noclipStep()
        local nc = stalkie.noclip
        if not nc.on then return end
        for _, p in nc.parts do
            if p.CanCollide and p.Parent then
                nc.was[p] = true
                pcall(noCollide, p)
            end
        end
    end

    local get_game_ragdoll_info = function(enable)
        local place_id = game.PlaceId
        local rep = stalkie.services.replicated
        if place_id == 15546218972 or place_id == 6884319169 then
            local remote = rep:WaitForChild("event_rag", 4)
            if remote then return remote, {"Ball"}, false end
        elseif place_id == 5991163185 then
            local ok, remote = pcall(function() return rep.Remotes.Physics.Ragdoll end)
            if ok and remote then return remote, {}, false end
        elseif place_id == 5683833663 then
            local local_event = rep:WaitForChild("LocalRagdollEvent", 4)
            if local_event then return local_event, {enable}, true end
        elseif place_id == 86382196724726 or game.GameId == 10581310106 then
            local remotes = rep:WaitForChild("Remotes", 4)
            local toggle = remotes and remotes:WaitForChild("RagdollToggle", 4)
            if toggle then return toggle, {enable and "Ball" or false}, false end
            return nil, nil, false
        end
        local function findChild(parent, path)
            local cur = parent
            for part in path:gmatch("[^/]+") do
                if not cur then return nil end
                cur = cur:FindFirstChild(part)
            end
            return cur
        end
        local candidates = {
            "Ragdoll", "RagdollEvent", "event_rag", "Rag", "Ragdolled",
            "Remotes/Ragdoll", "Events/Ragdoll", "Remotes/Physics/Ragdoll",
            "RemoteEvents/Ragdoll", "RemoteEvents/RagdollEvent",
        }
        for _, path in candidates do
            local r = findChild(rep, path)
            if r then
                if r:IsA("BindableEvent") then
                    return r, {enable}, true
                elseif r:IsA("RemoteEvent") or r:IsA("RemoteFunction") then
                    return r, {}, false
                end
            end
        end
        return nil, nil, false
    end

    local set_model_transparency = function(model, transparency)
        if not model then return end
        for _, part in model:GetDescendants() do
            if part:IsA("BasePart") then part.Transparency = transparency end
        end
    end

    local get_local_player = function()
        local player = stalkie.services.players.LocalPlayer
        if not player then
            return "bad argument to 'get_local_player' (LocalPlayer not found; must run in a LocalScript)"
        end
        return player
    end

    local get_char = function(player)
        if typeof(player) ~= "Instance" or not player:IsA("Player") then
            return ("bad argument #1 to 'get_char' (Player expected, got %s)"):format(typeof(player))
        end
        local character = player.Character
        if not character or not character.Parent then
            return ("Player %s has no active character."):format(player.Name)
        end
        return character
    end

    local clone_char = function(model)
        if typeof(model) ~= "Instance" then
            return ("bad argument #1 to 'clone_char' (Instance expected, got %s)"):format(typeof(model))
        end
        for _, old in stalkie.services.workspace:GetChildren() do
            if old ~= model and old.Name == "Reanimation" and old:IsA("Model") then
                pcall(function() old:Destroy() end)
            end
        end
        model.Archivable = true
        local new_clone = model:Clone()
        model.Archivable = false
        new_clone.Name = "Reanimation"
        new_clone.Parent = stalkie.services.workspace
        local _animScript = new_clone:WaitForChild("Animate", 6)
        if _animScript then _animScript.Disabled = true end
        new_clone.Humanoid.RequiresNeck = false
        new_clone.Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        if new_clone:FindFirstChildWhichIsA("ForceField") then
            new_clone:FindFirstChildWhichIsA("ForceField"):Destroy()
        end
        return new_clone
    end

    local fire_remote = function(remote, is_local, ...)
        if typeof(remote) ~= "Instance" then
            return ("bad argument to 'fire_remote' (Instance expected, got %s)"):format(typeof(remote))
        end
        if is_local then
            if not remote:IsA("BindableEvent") then
                return ("bad argument to 'fire_remote' (BindableEvent expected for local event, got %s)"):format(remote.ClassName)
            end
            remote:Fire(...)
        else
            if not (remote:IsA("RemoteEvent") or remote:IsA("RemoteFunction")) then
                return ("bad argument to 'fire_remote' (RemoteEvent or RemoteFunction expected, got %s)"):format(remote.ClassName)
            end
            if remote:IsA("RemoteEvent") then remote:FireServer(...)
            else remote:InvokeServer(...) end
        end
    return end

    API.get_clone = function(player)
        player = player or get_local_player()
        if typeof(player) == "string" then return nil end
        return stalkie.clones[player]
    end

    API.get_real_character = function(player)
        player = player or get_local_player()
        if typeof(player) == "string" then return nil end
        return stalkie.real_chars[player]
    end

    API.get_anim_body = function(player)
        return stalkie.animation.body or API.get_clone(player)
    end

    API.get_original_c0s = function()
        return stalkie.animation.original_motor_c0s
    end

    API.is_reanimated = function()
        return stalkie.flags.reanimated
    end

    API.set_noclip = function(on)
        stalkie.noclip.on = on == true
        if not stalkie.noclip.on then noclipRestore() end
    end

    API.get_noclip = function()
        return stalkie.noclip.on
    end
    API.set_animation_speed = function(speed) stalkie.animation.state.speed = tonumber(speed) or 1.0 end
    API.set_animation_dir = function(dir)
        stalkie.animation.state.dir = (tonumber(dir) or 1) < 0 and -1 or 1
    end
    API.set_animation_paused = function(paused)
        stalkie.animation.state.paused = paused and true or false
    end
    API.set_animation_hold = function(on)
        stalkie.animation.state.hold = on and true or false
    end
    API.get_animation_time = function()
        local st = stalkie.animation.state
        if not st.is_playing or (st.total_duration or 0) <= 0 then return nil end
        return st.elapsed_time, st.total_duration, st.current_url
    end
    API.set_animation_time = function(t)
        local st = stalkie.animation.state
        if not st.is_playing or (st.total_duration or 0) <= 0 then return end
        st.elapsed_time = math.clamp(tonumber(t) or 0, 0, st.total_duration - 1e-3)
    end
    API.on_animation_play = function(cb2) if type(cb2)=="function" then stalkie.callbacks.on_play=cb2 end end
    API.on_animation_stop = function(cb2) if type(cb2)=="function" then stalkie.callbacks.on_stop=cb2 end end
    API.on_deactivate = function(cb2) if type(cb2)=="function" then stalkie.callbacks.on_deactivate=cb2 end end
    API.is_animation_playing = function()
        return stalkie.animation.state.is_playing, stalkie.animation.state.current_url
    end

    API.cancel_pending = function()
        stalkie.animation.load_id = (stalkie.animation.load_id or 0) + 1
    end

    API.stop_animation = function(keep)
        local stopped_url = stalkie.animation.state.current_url
        if API.blend then API.blend.cancel() end
        if stalkie.connections.animation_hb then
            stalkie.connections.animation_hb:Disconnect()
            stalkie.connections.animation_hb = nil
        end
        local _kept = stalkie.animation.state
        stalkie.animation.state = {
            is_playing=false, current_url=nil, speed=_kept.speed,
            dir=_kept.dir, paused=_kept.paused,
            keyframes=nil, total_duration=0, elapsed_time=0,
        }
        local player = get_local_player()
        if typeof(player) == "string" then return end
        local cc = API.get_clone(player)
        if cc then
            for motor, orig_c0 in stalkie.animation.original_motor_c0s do
                if not keep and motor and motor.Parent then motor.C0 = orig_c0 end
            end
            if stalkie.animation.ac_joint_map then
                for _, jd in stalkie.animation.ac_joint_map do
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
        if stopped_url and stalkie.callbacks.on_stop then
            pcall(stalkie.callbacks.on_stop, stopped_url)
        end
    end

    API.reanimate = function(bool, remote, args)
        if bool ~= true and bool ~= false then
            return ("bad argument #1 to 'reanimate' (boolean expected, got %s)"):format(typeof(bool))
        end
        local player = get_local_player()
        if typeof(player) == "string" then return player end
        local is_local_event = false
        if not remote then
            local game_remote, game_args, is_local = get_game_ragdoll_info(bool)
            if game_remote then remote=game_remote; args=game_args; is_local_event=is_local end
        end
        if bool then
            if stalkie.flags.reanimated then return "Already reanimated." end
            local real_char = get_char(player)
            if typeof(real_char) == "string" then return real_char end
            if not real_char:FindFirstChild("Humanoid") then return "Real character is missing a Humanoid." end
            local real_hrp = real_char:FindFirstChild("HumanoidRootPart")
            if not real_hrp then return "Real character is missing a HumanoidRootPart, cannot reanimate." end
            stalkie.real_chars[player] = real_char
            local cloned_char = clone_char(real_char)
            if typeof(cloned_char) == "string" then return cloned_char end
            if not cloned_char:FindFirstChild("Humanoid") then return "Cloned character failed to create or is missing a Humanoid." end
            stalkie.clones[player] = cloned_char
            -- If you were being carried (Mic Up etc.), hand the carry weld to the invisible clone so the
            -- carrier holds it while your real body follows as the puppet -- you stay carried, no fight.
            local carryWelds = {}
            pcall(function() carryWelds = reparentCarryToClone(real_char, cloned_char) or {} end)
            set_model_transparency(cloned_char, 1)
            local player_gui = player:FindFirstChildWhichIsA("PlayerGui")
            local _guisFlipped = {}
            if player_gui then
                for _, gui in player_gui:GetChildren() do
                    if gui:IsA("ScreenGui") and gui.ResetOnSpawn then
                        gui.ResetOnSpawn = false
                        _guisFlipped[gui] = true
                    end
                end
            end
            if stalkie.destroyBehavior == nil and typeof(sethiddenproperty) == "function" then
                pcall(function()
                    stalkie.destroyBehavior = gethiddenproperty(stalkie.services.workspace, "PlayerCharacterDestroyBehavior")
                    sethiddenproperty(stalkie.services.workspace, "PlayerCharacterDestroyBehavior", Enum.PlayerCharacterDestroyBehavior.Disabled)
                end)
            end
            player.Character = cloned_char
            if real_char.Parent == nil then pcall(function() real_char.Parent = stalkie.services.workspace end) end
            local _realHum = real_char:FindFirstChildOfClass("Humanoid")
            if _realHum then
                pcall(function() _realHum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end)
            end
            local _camHum = cloned_char:WaitForChild("Humanoid", 6)
            if _camHum then stalkie.services.workspace.CurrentCamera.CameraSubject = _camHum end
            local _animS2 = cloned_char:WaitForChild("Animate", 6)
            -- While carried, keep the clone's Animate off so it holds the pose it was cloned in (the
            -- carried/sitting pose). Otherwise the default Animate plays your idle/walk and the puppet
            -- mirrors that instead of looking carried. The heartbeat re-enables it once you're dropped.
            local _carried = #carryWelds > 0
            if _animS2 then
                _animS2.Disabled = true
                if not _carried then _animS2.Disabled = false end
            end
            stalkie.carry = { welds = carryWelds, animate = _animS2, active = _carried }
            local anim_body = (not remote) and real_char or cloned_char
            stalkie.animation.body = anim_body
            table.clear(stalkie.animation.original_motor_c0s)
            table.clear(stalkie.animation.joints)
            local hasMotor6D = false
            for _, descendant in anim_body:GetDescendants() do
                if descendant:IsA("Motor6D") and descendant.Part1 then
                    hasMotor6D = true
                    stalkie.animation.joints[descendant.Part1.Name] = descendant
                    stalkie.animation.original_motor_c0s[descendant] = descendant.C0
                end
            end
            if not hasMotor6D then
                stalkie.animation.ac_joint_map = buildACJointMap(anim_body)
            else
                stalkie.animation.ac_joint_map = nil
            end
            if player_gui then
                for _, gui in player_gui:GetChildren() do
                    if gui:IsA("ScreenGui") and _guisFlipped[gui] then gui.ResetOnSpawn=true end
                end
            end
            local real_humanoid = real_char.Humanoid
            local cloned_humanoid = cloned_char.Humanoid

            if real_humanoid and real_humanoid.Parent then
                real_humanoid.Health = real_humanoid.MaxHealth
            end
            for _, dt2 in {0.1, 0.5, 1.0} do
                task.delay(dt2, function()
                    if real_humanoid and real_humanoid.Parent and stalkie.flags.reanimated then
                        real_humanoid.Health = real_humanoid.MaxHealth
                    end
                end)
            end
            pcall(function()
                real_humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
            end)
            pcall(function()
                real_humanoid.HealthChanged:Connect(function(hp)
                    if stalkie.flags.reanimated
                    and real_humanoid and real_humanoid.Parent
                    and hp < real_humanoid.MaxHealth then
                        real_humanoid.Health = real_humanoid.MaxHealth
                    end
                end)
            end)

            if cloned_humanoid then
                pcall(function() cloned_humanoid.BreakJointsOnDeath = false end)
                pcall(function()
                    cloned_humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead,       false)
                    cloned_humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
                    cloned_humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll,     false)
                    cloned_humanoid:SetStateEnabled(Enum.HumanoidStateType.Physics,     false)
                end)
                pcall(function()
                    cloned_humanoid.HealthChanged:Connect(function(hp)
                        if stalkie.flags.reanimated
                        and cloned_humanoid and cloned_humanoid.Parent
                        and hp < cloned_humanoid.MaxHealth then
                            cloned_humanoid.Health = cloned_humanoid.MaxHealth
                        end
                    end)
                end)
                pcall(function()
                    cloned_humanoid.StateChanged:Connect(function(_, new)
                        local bad = new == Enum.HumanoidStateType.Dead
                                 or new == Enum.HumanoidStateType.Ragdoll
                                 or new == Enum.HumanoidStateType.Physics
                                 or new == Enum.HumanoidStateType.FallingDown
                        if bad and stalkie.flags.reanimated
                        and cloned_humanoid and cloned_humanoid.Parent then
                            cloned_humanoid.Health = cloned_humanoid.MaxHealth
                            pcall(function()
                                cloned_humanoid:ChangeState(Enum.HumanoidStateType.Running)
                            end)
                        end
                    end)
                end)
            end

            stalkie.connections.hb = stalkie.services.run_service.Heartbeat:Connect(
                function()
                    if real_char and real_char.Parent == nil then
                        pcall(function() real_char.Parent = stalkie.services.workspace end)
                    end
                    if not real_char or not real_char.Parent or not cloned_char or not cloned_char.Parent then
                        API.reanimate(false, remote, args); return
                    end
                    -- Carried + reanimated: once the carrier drops you (the re-pointed weld is gone),
                    -- turn the clone's Animate back on so you move and animate normally again.
                    if stalkie.carry and stalkie.carry.active then
                        local stillCarried = false
                        for _, w in stalkie.carry.welds do
                            if w and w.Parent and w.Part0 and w.Part1 then stillCarried = true break end
                        end
                        if not stillCarried then
                            stalkie.carry.active = false
                            if stalkie.carry.animate then
                                pcall(function() stalkie.carry.animate.Disabled = false end)
                            end
                        end
                    end
                    local mouse_behavior = stalkie.services.user_input_service.MouseBehavior
                    local is_panning = stalkie.services.user_input_service:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
                    local hrp = cloned_char:FindFirstChild("HumanoidRootPart")
                    if hrp then
                        local bg = hrp:FindFirstChild("ShiftLockGyro")
                        if not bg then
                            bg = createInstance("BodyGyro", {
                              Name = "ShiftLockGyro",
                              P = 5000,
                              D = 300,
                              MaxTorque = Vector3.new(0,0,0),
                              Parent = hrp,
                            })
                        end
                        if mouse_behavior==Enum.MouseBehavior.LockCenter and not is_panning then
                            local cam = stalkie.services.workspace.CurrentCamera
                            if cam then
                                local look = cam.CFrame.LookVector
                                local hzLook = Vector3.new(look.X,0,look.Z)
                                if hzLook.Magnitude > 0.001 then
                                    bg.MaxTorque = Vector3.new(400000,400000,400000)
                                    bg.CFrame = CFrame.new(Vector3.new(), hzLook)
                                end
                            end
                        else
                            bg.MaxTorque = Vector3.new(0, 0, 0)
                        end
                    end
                    if stalkie.trickStep then pcall(stalkie.trickStep) end
                    if not stalkie.puppet.active then
                        local skip = stalkie.pole.skip
                        local reachSkip = stalkie.reach.skip
                        local freeSkip = stalkie.free.skip
                        for _, p in real_char:GetChildren() do
                            local clone_part = cloned_char:FindFirstChild(p.Name)
                            if p:IsA("BasePart") and clone_part and not skip[p] and not reachSkip[p] and not freeSkip[p] then
                                p.CFrame=clone_part.CFrame; p.Velocity=Vector3.new()
                            end
                        end
                        if stalkie.pairStep then
                            pcall(stalkie.pairStep, real_char, cloned_char, function(p) return skip[p] or reachSkip[p] or freeSkip[p] end)
                        end
                        local poles = stalkie.pole.list
                        local rroot = _nvAny(poles) and real_hrp and real_hrp.Parent and real_hrp.AssemblyRootPart
                        for _, entry in poles do
                            local base = entry.base
                            for _, it in base and entry.items or {} do
                                local part = it.part
                                if part.Parent and part.AssemblyRootPart ~= rroot then
                                    part.CFrame = base * it.offset
                                    part.AssemblyLinearVelocity = Vector3.zero
                                    part.AssemblyAngularVelocity = Vector3.zero
                                end
                            end
                        end
                        if _nvAny(stalkie.reach.arms) and stalkie.reach.step then stalkie.reach.step(false) end
                    end
                    if real_humanoid and real_humanoid.Parent and real_humanoid.Health < real_humanoid.MaxHealth then
                        real_humanoid.Health = real_humanoid.MaxHealth
                    end
                    if cloned_humanoid and cloned_humanoid.Parent and cloned_humanoid.Health < cloned_humanoid.MaxHealth then
                        cloned_humanoid.Health = cloned_humanoid.MaxHealth
                    end
                end)
            task.delay(1.5, function()
                if not stalkie.flags.reanimated then return end
                stalkie.connections.died = real_humanoid.Died:Connect(function()
                    API.reanimate(false, remote, args)
                end)
                stalkie.connections.real_char_child_removed = real_char.ChildRemoved:Connect(function(child)
                    if child==real_humanoid or child==real_hrp then API.reanimate(false,remote,args) end
                end)
            end)
            stalkie.connections.clone_char_child_removed = cloned_char.ChildRemoved:Connect(function(child)
                if child==cloned_humanoid then API.reanimate(false,remote,args) end
            end)
            stalkie.connections.clone_died = cloned_humanoid.Died:Connect(function()
                task.delay(0.35, function()
                    if not stalkie.flags.reanimated then return end
                    if not cloned_humanoid or not cloned_humanoid.Parent then
                        API.reanimate(false, remote, args)
                    end
                end)
            end)
            stalkie.connections.character_removing = player.CharacterRemoving:Connect(function(cbr)
                if cbr == cloned_char then API.reanimate(false, remote, args) end
            end)
            table.clear(stalkie.noclip.parts)
            stalkie.connections.noclip_real = noclipWatch(real_char)
            stalkie.connections.noclip_clone = noclipWatch(cloned_char)
            stalkie.connections.noclip = stalkie.services.run_service.Stepped:Connect(noclipStep)
            if remote then
                pcall(fire_remote, remote, is_local_event, unpack(args or {}))
            else
                attachPuppet(real_char, cloned_char)
            end
            stalkie.flags.reanimated = true
            _G._nv_reanimRunning = API
        else
            if not stalkie.flags.reanimated then
                for key, conn in stalkie.connections do
                    if conn and type(conn) == "table" and type(conn.Disconnect) == "function" then
                        pcall(conn.Disconnect, conn); stalkie.connections[key] = nil
                    end
                end
                return
            end
            if API.trick_clear then pcall(API.trick_clear) end
            API.set_arm_poles(false)
            API.pole_clear()
            API.reach_clear()
            API.stop_animation()
            detachPuppet(stalkie.real_chars[player])
            noclipRestore()
            stalkie.animation.body = nil
            do
                local _cc_off = API.get_clone(player)
                if _cc_off and stalkie.animation.ac_joint_map then
                    setACConstraints(_cc_off, true)
                    stalkie.animation.ac_joint_map = nil
                end
            end
            if remote then
                pcall(fire_remote, remote, is_local_event, unpack(args or {}))
            end
            for key, connection in stalkie.connections do
                if connection then connection:Disconnect(); stalkie.connections[key]=nil end
            end
            local cc2 = stalkie.clones[player]
            local rc2 = stalkie.real_chars[player]
            local _savedHRPCF = nil
            if cc2 and cc2.Parent then
                local _cHRP = cc2:FindFirstChild("HumanoidRootPart")
                if _cHRP then _savedHRPCF = _cHRP.CFrame end
            end
            if rc2 and rc2.Parent then
                set_model_transparency(rc2, 0)
                local hrp2 = rc2:FindFirstChild("HumanoidRootPart")
                if hrp2 then hrp2.Transparency=1 end
                local pg2 = player:FindFirstChildWhichIsA("PlayerGui")
                local _guisFlipped2 = {}
                if pg2 then
                    for _, gui in pg2:GetChildren() do
                        if gui:IsA("ScreenGui") and gui.ResetOnSpawn then
                            gui.ResetOnSpawn = false
                            _guisFlipped2[gui] = true
                        end
                    end
                end
                player.Character = rc2
                if cc2 then pcall(function() cc2:Destroy() end); stalkie.clones[player]=nil end
                local crh2 = rc2:FindFirstChild("Humanoid")
                if crh2 then stalkie.services.workspace.CurrentCamera.CameraSubject=crh2 end
                if _savedHRPCF then
                    local _snapCF = _savedHRPCF
                    local _snapRC = rc2
                    task.spawn(function()
                        local t0 = tick()
                        while tick() - t0 < 0.5 do
                            task.wait()
                            local h = _snapRC and _snapRC.Parent
                                      and _snapRC:FindFirstChild("HumanoidRootPart")
                            if not h then break end
                            h.CFrame = _snapCF
                            pcall(function() h.Velocity = Vector3.new() end)
                            pcall(function() h.AssemblyLinearVelocity = Vector3.new() end)
                        end
                        if not (_snapRC and _snapRC.Parent) then return end
                        local wrapLayers = {}
                        for _, desc in _snapRC:GetDescendants() do
                            if desc:IsA("WrapLayer") then
                                wrapLayers[#wrapLayers + 1] = desc
                                pcall(function() desc.Enabled = false end)
                            end
                        end
                        task.defer(function()
                            for _, wl in wrapLayers do
                                pcall(function()
                                    if wl and wl.Parent then wl.Enabled = true end
                                end)
                            end
                        end)
                        for _, child in _snapRC:GetChildren() do
                            if child:IsA("Accessory") then
                                local handle = child:FindFirstChild("Handle")
                                if handle then
                                    local weld = handle:FindFirstChildWhichIsA("Weld")
                                               or handle:FindFirstChildWhichIsA("AccessoryWeld")
                                    if weld and weld.Part1 and weld.Part1.Parent then
                                        pcall(function()
                                            handle.CFrame = weld.Part1.CFrame
                                                          * weld.C1 * weld.C0:Inverse()
                                        end)
                                    end
                                end
                            end
                        end
                    end)
                end
                if pg2 then
                    for _, gui in pg2:GetChildren() do
                        if gui:IsA("ScreenGui") and _guisFlipped2[gui] then gui.ResetOnSpawn=true end
                    end
                end
            end
            stalkie.real_chars[player] = nil
            if stalkie.destroyBehavior ~= nil then
                pcall(sethiddenproperty, stalkie.services.workspace, "PlayerCharacterDestroyBehavior", stalkie.destroyBehavior)
                stalkie.destroyBehavior = nil
            end
            if stalkie.callbacks.on_deactivate then pcall(stalkie.callbacks.on_deactivate) end
            stalkie.flags.reanimated = false
            if _G._nv_reanimRunning == API then _G._nv_reanimRunning = nil end
        end
    return end

    -- Starts playing a resolved keyframe sequence on the clone/body. Shared by play_animation
    -- (keyframes resolved from a URL) and play_keyframes (keyframes supplied directly, e.g. from
    -- a locally saved recording).
    local function startKeyframePlayback(keyframes, speed, label)
        local player = get_local_player()
        if typeof(player) == "string" then return player end
        local cc = stalkie.animation.body or API.get_clone(player)
        if not cc then return "Cannot play animation, clone character not found." end
        if not keyframes or #keyframes == 0 then return "No keyframes to play." end

        local anim = stalkie.animation
        local blendFrom, blendCarried, blendSrc
        if API.blend_capture then blendFrom, blendCarried, blendSrc = API.blend_capture() end
        API.stop_animation(blendFrom ~= nil and next(blendFrom) ~= nil)
        local ctrl = cc:FindFirstChildOfClass("Humanoid") or cc:FindFirstChildOfClass("AnimationController")
        if ctrl then
            local tracks = ctrl:GetPlayingAnimationTracks()
            if tracks then for _, track in tracks do track:Stop(0) end end
        end
        local cas = cc:FindFirstChild("Animate")
        if cas then cas.Enabled = false end
        anim.state.speed = tonumber(speed) or 1.0
        anim.state.dir = anim.state.dir or 1
        anim.state.keyframes = keyframes
        anim.state.is_playing = true
        anim.state.current_url = label
        anim.state.total_duration = keyframes[#keyframes].Time
        if anim.state.total_duration <= 0 then API.stop_animation(); return end
        anim.state.elapsed_time = 0
        local hasMotor6D_pa = _nvAny(anim.joints) ~= nil
        if not hasMotor6D_pa then
            anim.ac_joint_map = buildACJointMap(cc)
            if not (anim.ac_joint_map and _nvAny(anim.ac_joint_map)) then
                anim.ac_joint_map = nil
            end
        end
        local blend = API.blend
        if blend then
            local st = anim.state
            blend.start(blendFrom, blendCarried, blendSrc)
            blend.source = {
                kfs = keyframes, total = st.total_duration,
                at = function() return st.elapsed_time end,
                rate = function() return (st.paused or st.hold) and 0 or (st.speed or 1) * (st.dir or 1) end,
            }
        end
        if stalkie.callbacks.on_play then pcall(stalkie.callbacks.on_play, anim.state.current_url) end
        local _animCC = cc
        local _animEvent = anim.ac_joint_map
            and stalkie.services.run_service.PreSimulation
            or  stalkie.services.run_service.Heartbeat
        local _animAnimator = anim.ac_joint_map and (function()
            local h = _animCC:FindFirstChildOfClass("Humanoid")
                   or _animCC:FindFirstChildOfClass("AnimationController")
            return h and h:FindFirstChildOfClass("Animator")
        end)() or nil
        stalkie.connections.animation_hb = _animEvent:Connect(
            function(dt)
                if not anim.state.is_playing then return end
                if not _animCC or not _animCC.Parent then
                    API.stop_animation(); return
                end
                if not anim.state.paused and not anim.state.hold then
                    local dir = anim.state.dir or 1
                    anim.state.elapsed_time =
                        (anim.state.elapsed_time + dt * anim.state.speed * dir) % anim.state.total_duration
                end
                local kfs = anim.state.keyframes
                local t = anim.state.elapsed_time
                local lo, hi = 1, #kfs - 1
                while lo < hi do
                    local mid = math.floor((lo + hi + 1) / 2)
                    if kfs[mid].Time <= t then lo = mid else hi = mid - 1 end
                end
                local cf = kfs[lo]
                local nf = kfs[lo + 1] or kfs[1]
                local fd = nf.Time - cf.Time
                if fd <= 0 then fd = (anim.state.total_duration - cf.Time) + nf.Time end
                local segElapsed = t - cf.Time
                if segElapsed < 0 then segElapsed = segElapsed + anim.state.total_duration end
                local alpha = math.clamp(segElapsed / fd, 0, 1)
                if anim.ac_joint_map then
                    if _animAnimator and _animAnimator.EvaluationThrottled then return end
                    local blending = blend and blend.step(dt)
                    for _, entry in AC_HIERARCHY do
                        local jd = anim.ac_joint_map[entry.part]
                        if jd and jd.constraint and jd.constraint.Parent then
                            local poseCF = CFrame.identity
                            if cf.Data and cf.Data[entry.part] then
                                local p = cf.Data[entry.part]
                                local np = nf.Data and nf.Data[entry.part]
                                poseCF = (np ~= nil) and p:Lerp(np, alpha) or p
                            end
                            if blending then poseCF = blend.mix(entry.part, poseCF) end
                            jd.constraint.Transform = poseCF
                        end
                    end
                else
                    local blending = blend and blend.step(dt)
                    for partName, pose_cf in cf.Data do
                        local motor = anim.joints[partName]
                        if motor and anim.original_motor_c0s[motor] then
                            local orig = anim.original_motor_c0s[motor]
                            local np = nf.Data and nf.Data[partName]
                            local pose = np and pose_cf:Lerp(np,alpha) or pose_cf
                            if blending then pose = blend.mix(partName, pose) end
                            motor.C0 = orig*pose
                        end
                    end
                    if blending then
                        blend.rest(function(name, pose)
                            local motor = anim.joints[name]
                            local orig = motor and anim.original_motor_c0s[motor]
                            if orig and motor.Parent then motor.C0 = orig*pose end
                        end)
                    end
                end
            end)
    return end

    API.play_animation = function(url, speed)
        if not stalkie.flags.reanimated then return "Cannot play animation, not reanimated." end
        if stalkie.animation.state.is_playing and stalkie.animation.state.current_url==url then
            API.stop_animation(); return
        end
        local anim = stalkie.animation
        anim.load_id = (anim.load_id or 0) + 1
        local loadId = anim.load_id
        local keyframe_data, resolveErr = resolveAnimData(url)
        if loadId ~= anim.load_id then return end
        if not keyframe_data then return resolveErr or "Animation Error: Failed to load." end
        local keyframes = keyframe_data[_nvAny(keyframe_data)]
        if not keyframes or #keyframes==0 then return "No keyframes array found for animation URL: "..url end
        return startKeyframePlayback(keyframes, speed, url)
    end

    -- Plays an already-resolved keyframe table directly (e.g. from a locally saved recording),
    -- bypassing the URL fetch/cache path that play_animation uses.
    API.play_keyframes = function(keyframe_data, name, speed)
        if not stalkie.flags.reanimated then return "Cannot play animation, not reanimated." end
        local label = "local:" .. tostring(name)
        if stalkie.animation.state.is_playing and stalkie.animation.state.current_url == label then
            API.stop_animation(); return
        end
        local keyframes = type(keyframe_data) == "table" and keyframe_data[_nvAny(keyframe_data)] or nil
        if not keyframes or #keyframes == 0 then return "No keyframes found in that recording." end
        return startKeyframePlayback(keyframes, speed, label)
    end

    local ARM_SETS = {
        r15 = {
            { pole = "LeftUpperArm",  hide = { "LeftLowerArm", "LeftHand" } },
            { pole = "RightUpperArm", hide = { "RightLowerArm", "RightHand" } },
        },
        r6 = {
            { pole = "Left Arm",  hide = {} },
            { pole = "Right Arm", hide = {} },
        },
    }

    local function findMotorByPart1(char, name)
        for _, d in char:GetDescendants() do
            if d:IsA("Motor6D") and d.Part1 and d.Part1.Name == name then return d end
        end
        return nil
    end

    API.are_arms_poles = function() return stalkie.poles.active end

    API.set_arm_poles = function(enable, length)
        local player = get_local_player()
        if typeof(player) == "string" then return player end
        local rc = stalkie.real_chars[player]
        if enable then
            if not stalkie.flags.reanimated then return "Cannot make poles, not reanimated." end
            if not (rc and rc.Parent) then return "Reanimated body not found." end
            if stalkie.poles.active then return end
            local L = math.max(4, tonumber(length) or stalkie.poles.length)
            stalkie.poles.length = L
            local isR6 = rc:FindFirstChild("Torso") ~= nil and rc:FindFirstChild("Left Arm") ~= nil
            local sets = isR6 and ARM_SETS.r6 or ARM_SETS.r15
            local items, hidden = {}, {}
            for _, set in sets do
                local part = rc:FindFirstChild(set.pole)
                local motor = findMotorByPart1(rc, set.pole)
                if part and part:IsA("BasePart") and motor then
                    items[#items+1] = {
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
                        hidden[#hidden+1] = { part = hp, t = hp.Transparency }
                        pcall(function() hp.Transparency = 1 end)
                    end
                end
            end
            if #items == 0 then return "No arm parts found to convert." end
            stalkie.poles.items = items
            stalkie.poles.hidden = hidden
            stalkie.poles.active = true
            stalkie.poles.conn = stalkie.services.run_service.Heartbeat:Connect(function()
                if not stalkie.flags.reanimated then API.set_arm_poles(false); return end
                local down = Vector3.new(0, L * 0.5, 0)
                for _, it in stalkie.poles.items do
                    local m = it.motor
                    if m and m.Parent and m.Part0 and m.Part1 then
                        local shoulder = m.Part0.CFrame * it.anchorC0
                        local targetCF = CFrame.new(shoulder.Position - down)
                        if stalkie.puppet.active then
                            m.C0 = m.Part0.CFrame:Inverse() * targetCF * m.C1
                        else
                            pcall(function() it.part.CFrame = targetCF end)
                        end
                    end
                end
            end)
        else
            if stalkie.poles.conn then
                pcall(function() stalkie.poles.conn:Disconnect() end)
                stalkie.poles.conn = nil
            end
            for _, it in stalkie.poles.items do
                if it.part and it.part.Parent then
                    pcall(function() it.part.Size = it.origSize end)
                    pcall(function() it.part.CanCollide = it.origCanCollide end)
                end
                if it.motor and it.motor.Parent then pcall(function() it.motor.C0 = it.origC0 end) end
            end
            for _, h in stalkie.poles.hidden do
                if h.part and h.part.Parent then pcall(function() h.part.Transparency = h.t end) end
            end
            stalkie.poles.items = {}
            stalkie.poles.hidden = {}
            stalkie.poles.active = false
        end
    return end

    local POLE_LIMBS = {
        rightArm = {r15 = {"RightUpperArm", "RightLowerArm", "RightHand"}, r6 = {"Right Arm"}},
        leftArm = {r15 = {"LeftUpperArm", "LeftLowerArm", "LeftHand"}, r6 = {"Left Arm"}},
        rightLeg = {r15 = {"RightUpperLeg", "RightLowerLeg", "RightFoot"}, r6 = {"Right Leg"}},
        leftLeg = {r15 = {"LeftUpperLeg", "LeftLowerLeg", "LeftFoot"}, r6 = {"Left Leg"}},
    }
    local POLE_FLIP = CFrame.Angles(math.pi, 0, 0)

    local function poleLayout(parts, height)
        local list = {}
        local bottom, middle, top = parts[1], parts[2], parts[3]
        if not bottom then return list, 0 end
        local floor = bottom.Size.Y + (middle and middle.Size.Y or 0) + (top and top.Size.Y or 0)
        height = math.max(tonumber(height) or 0, floor)
        list[1] = {part = bottom, offset = CFrame.new(0, bottom.Size.Y * 0.5, 0) * POLE_FLIP}
        local tip = top and top.Size.Y or 0
        if middle then
            list[#list + 1] = {part = middle, offset = CFrame.new(0, height - tip - middle.Size.Y * 0.5, 0) * POLE_FLIP}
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
        local pole = stalkie.pole
        local entry = pole.list[limb]
        if not entry then return end
        pole.list[limb] = nil
        if _nvAny(entry.collide) then
            local player = get_local_player()
            local cc = typeof(player) ~= "string" and stalkie.clones[player] or nil
            local rcHome = typeof(player) ~= "string" and stalkie.real_chars[player] or nil
            local anchor = rcHome and rcHome:FindFirstChild("HumanoidRootPart")
            for _, it in entry.items do
                local part = it.part
                local src = cc and cc:FindFirstChild(part.Name)
                local to = src and src:IsA("BasePart") and src.CFrame or nil
                if not to and rcHome then
                    local m = findMotorByPart1(rcHome, part.Name)
                    if m and m.Part0 and m.Part0.Parent then to = m.Part0.CFrame * m.C0 * m.C1:Inverse() end
                end
                if not to and anchor then to = anchor.CFrame end
                if part.Parent and to then
                    pcall(function()
                        part.CFrame = to
                        part.AssemblyLinearVelocity = Vector3.zero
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
                local rest = stalkie.animation.original_motor_c0s[motor] or c0
                pcall(function() motor.C0 = rest end)
            end
        end
        if not _nvAny(pole.list) and pole.render then
            pcall(function() pole.render:Disconnect() end)
            pole.render = nil
        end
    end

    local function poleReleaseAll()
        local names = {}
        for limb in stalkie.pole.list do names[#names + 1] = limb end
        for _, limb in names do poleRelease(limb) end
    end

    local function poleBuild(rc, setName, wantHeight)
        local pole = stalkie.pole
        local group = POLE_LIMBS[setName] or POLE_LIMBS.rightArm
        local r6 = rc:FindFirstChild("UpperTorso") == nil and rc:FindFirstChild("Torso") ~= nil
        local parts = {}
        for _, name in r6 and group.r6 or group.r15 do
            local part = rc:FindFirstChild(name)
            if part and part:IsA("BasePart") then parts[#parts + 1] = part end
        end
        local list, height = poleLayout(parts, wantHeight)
        if #list == 0 then return nil, "That limb is missing" end
        for _, part in parts do
            if pole.skip[part] or stalkie.reach.skip[part] or stalkie.free.skip[part] then return nil, "That limb is busy" end
        end
        local root = rc:FindFirstChild("HumanoidRootPart")
        local visible = not stalkie.puppet.active
        local items, seen, riders, riderCount = {}, {}, {}, 0
        for _, it in list do
            if visible then
                local ar = it.part.AssemblyRootPart
                if not (root and ar == root.AssemblyRootPart) then
                    if ar and seen[ar] then
                        if it.part ~= parts[3] then
                            return nil, "This game keeps your elbows and knees attached"
                        end
                        riders[it.part] = true
                        riderCount = riderCount + 1
                    else
                        if ar then seen[ar] = true end
                        items[#items + 1] = it
                    end
                end
            else
                it.motor = findMotorByPart1(rc, it.part.Name)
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
                return nil
            end
            local function rides(x)
                return x ~= nil and not inPole[x] and (riders[x] == true or (x.Parent ~= rc and x:IsDescendantOf(rc)))
            end
            local function grabs(p0, p1)
                return (p0 ~= nil and inPole[p0] and not rides(p1)) or (p1 ~= nil and inPole[p1] and not rides(p0))
            end
            local function joint(d)
                return d:IsA("BallSocketConstraint") or d:IsA("HingeConstraint") or d:IsA("UniversalConstraint")
                    or d:IsA("RodConstraint") or d:IsA("RopeConstraint") or d:IsA("SpringConstraint")
                    or d:IsA("PrismaticConstraint") or d:IsA("CylindricalConstraint")
            end
            for _, d in rc:GetDescendants() do
                if d:IsA("Constraint") and not d:IsA("NoCollisionConstraint") and not joint(d) then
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
                pole.render = stalkie.services.run_service.RenderStepped:Connect(function()
                    for _, e in stalkie.pole.list do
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
        local player = get_local_player()
        if typeof(player) == "string" then return false, player end
        if not stalkie.flags.reanimated then return false, "Reanimate first" end
        local rc = stalkie.real_chars[player]
        if not rc or not rc.Parent then return false, "No character" end
        local pole = stalkie.pole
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
        return true, stalkie.puppet.active and "local" or "shared", entry.height
    end

    API.pole_clear = function(setName)
        if setName then poleRelease(setName) else poleReleaseAll() end
    end

    API.pole_active = function(setName)
        if setName then return stalkie.pole.list[setName] ~= nil end
        return _nvAny(stalkie.pole.list) ~= nil
    end

    API.pole_height = function(setName)
        local entry = setName and stalkie.pole.list[setName] or select(2, _nvAny(stalkie.pole.list))
        return entry and entry.height or nil
    end

    API.pole_stretchable = function(setName)
        local entry = setName and stalkie.pole.list[setName] or select(2, _nvAny(stalkie.pole.list))
        return entry ~= nil and #entry.parts > 1
    end

    API.pole_mode = function()
        if not stalkie.flags.reanimated then return nil end
        return stalkie.puppet.active and "local" or "shared"
    end

    local REACH_PARTS = {
        left = {"LeftUpperArm", "LeftLowerArm", "LeftHand"},
        right = {"RightUpperArm", "RightLowerArm", "RightHand"},
        attach_leftArm = {"LeftUpperArm", "LeftLowerArm", "LeftHand"},
        attach_rightArm = {"RightUpperArm", "RightLowerArm", "RightHand"},
        attach_leftLeg = {"LeftUpperLeg", "LeftLowerLeg", "LeftFoot"},
        attach_rightLeg = {"RightUpperLeg", "RightLowerLeg", "RightFoot"},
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
        local up = -dir
        local fwd = ref.LookVector
        fwd = fwd - up * fwd:Dot(up)
        if fwd.Magnitude < 0.05 then fwd = ref.RightVector:Cross(up) end
        fwd = fwd.Unit
        return CFrame.fromMatrix(pos, up:Cross(-fwd), up, -fwd)
    end

    local function reachUpper(arm, animated, e)
        local m = arm.motorUpper
        if not (m and m.Part0 and m.Part0.Parent) then return animated end
        local restC0 = stalkie.animation.original_motor_c0s[m] or arm.restUpperC0 or m.C0
        local pivot = (m.Part0.CFrame * restC0).Position
        local dir = arm.target - pivot
        if dir.Magnitude < 0.05 then return animated end
        dir = dir.Unit
        local aimed = reachBasis(pivot + dir * (arm.upper.Size.Y * 0.5), dir, m.Part0.CFrame)
        return animated:Lerp(aimed, math.clamp(e, 0, 1))
    end

    local function reachFrames(arm, upperCF, rest, e)
        local elbow = (upperCF * CFrame.new(0, -arm.upper.Size.Y * 0.5, 0)).Position
        local tip = rest:Lerp(arm.target, e)
        local dir = tip - elbow
        if dir.Magnitude < 0.05 then
            dir = -upperCF.UpVector
        else
            dir = dir.Unit
        end
        local up = -dir
        local fwd = upperCF.LookVector
        fwd = fwd - up * fwd:Dot(up)
        if fwd.Magnitude < 0.05 then fwd = upperCF.RightVector:Cross(up) end
        fwd = fwd.Unit
        local right = up:Cross(-fwd)
        local handPos = tip - dir * (arm.hand.Size.Y * 0.5)
        local lowerPos = handPos - dir * (arm.hand.Size.Y * 0.5 + arm.lower.Size.Y * 0.5)
        return CFrame.fromMatrix(lowerPos, right, up, -fwd), CFrame.fromMatrix(handPos, right, up, -fwd)
    end

    local function reachRelease(side)
        local reach = stalkie.reach
        local arm = reach.arms[side]
        if not arm then return end
        reach.arms[side] = nil
        for part, was in arm.collide do
            if part.Parent then pcall(function() part.CanCollide = was end) end
            reach.skip[part] = nil
        end
        for motor, c0 in arm.c0 do
            if motor.Parent then
                local rest = stalkie.animation.original_motor_c0s[motor] or c0
                pcall(function() motor.C0 = rest end)
            end
        end
        if not _nvAny(reach.arms) and reach.render then
            pcall(function() reach.render:Disconnect() end)
            reach.render = nil
        end
    end

    stalkie.reach.step = function(puppet)
        local reach = stalkie.reach
        local now = os.clock()
        local dt = math.min(now - (reach.last or now), 0.1)
        reach.last = now
        local player = get_local_player()
        local cc = typeof(player) ~= "string" and stalkie.clones[player] or nil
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
                    animated = mu.Part0.CFrame * (stalkie.animation.original_motor_c0s[mu] or arm.restUpperC0 or mu.C0) * mu.C1:Inverse()
                else
                    animated = arm.upper.CFrame
                end
                local upperCF = reachUpper(arm, animated, e)
                local src = cc and cc:FindFirstChild(arm.hand.Name)
                local rest
                if not puppet and src and src:IsA("BasePart") then
                    rest = (src.CFrame * CFrame.new(0, -src.Size.Y * 0.5, 0)).Position
                else
                    rest = (upperCF * CFrame.new(0, -arm.upper.Size.Y * 0.5 - arm.lower.Size.Y - arm.hand.Size.Y, 0)).Position
                end
                local lowerCF, handCF = reachFrames(arm, upperCF, rest, e)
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
                        arm.upper.AssemblyLinearVelocity = Vector3.zero
                        arm.upper.AssemblyAngularVelocity = Vector3.zero
                    end
                    arm.lower.CFrame = lowerCF
                    arm.hand.CFrame = handCF
                    arm.lower.AssemblyLinearVelocity = Vector3.zero
                    arm.hand.AssemblyLinearVelocity = Vector3.zero
                    arm.lower.AssemblyAngularVelocity = Vector3.zero
                    arm.hand.AssemblyAngularVelocity = Vector3.zero
                end
            end
        end
    end

    API.reach_set = function(side, point, surface)
        local reach = stalkie.reach
        local names = REACH_PARTS[side]
        if not names then return false, "Unknown arm" end
        if not point then
            local arm = reach.arms[side]
            if arm then arm.goal = 0 end
            return true
        end
        local player = get_local_player()
        if typeof(player) == "string" then return false, player end
        if not stalkie.flags.reanimated then return false, "Reanimate first" end
        local rc = stalkie.real_chars[player]
        if not rc or not rc.Parent then return false, "No character" end
        local arm = reach.arms[side]
        if not arm then
            local upper, lower, hand = rc:FindFirstChild(names[1]), rc:FindFirstChild(names[2]), rc:FindFirstChild(names[3])
            if not (upper and lower and hand and upper:IsA("BasePart") and lower:IsA("BasePart") and hand:IsA("BasePart")) then
                return false, "Your arms are one piece, so they cannot stretch"
            end
            local pskip = stalkie.pole.skip
            if pskip[upper] or pskip[lower] or pskip[hand] then return false, "That arm is in your pole" end
            local rskip, fskip = reach.skip, stalkie.free.skip
            if rskip[upper] or rskip[lower] or rskip[hand] or fskip[upper] or fskip[lower] or fskip[hand] then return false, "That limb is busy" end
            for _, other in reach.arms do
                if other.upper == upper or other.lower == lower or other.hand == hand then return false, "That limb is busy" end
            end
            local puppet = stalkie.puppet.active
            arm = {upper = upper, lower = lower, hand = hand, t = 0, goal = 1, collide = {}, c0 = {}}
            arm.motorUpper = findMotorByPart1(rc, upper.Name)
            if arm.motorUpper then arm.restUpperC0 = arm.motorUpper.C0 end
            if puppet then
                arm.motorLower = findMotorByPart1(rc, lower.Name)
                arm.motorHand = findMotorByPart1(rc, hand.Name)
                if not (arm.motorLower and arm.motorHand) then return false, "No arm joints found" end
                arm.c0[arm.motorLower] = arm.motorLower.C0
                arm.c0[arm.motorHand] = arm.motorHand.C0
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
            if puppet and not reach.render then
                reach.render = stalkie.services.run_service.RenderStepped:Connect(function()
                    stalkie.reach.step(true)
                end)
            end
        end
        arm.target = point
        if typeof(surface) == "Instance" and surface:IsA("BasePart") and not surface:IsA("Terrain") then
            arm.surface = surface
            arm.grip = surface.CFrame:PointToObjectSpace(point)
        else
            arm.surface, arm.grip = nil, nil
        end
        arm.goal = 1
        return true, stalkie.puppet.active and "local" or "shared"
    end

    API.reach_clear = function()
        for side in stalkie.reach.arms do reachRelease(side) end
    end

    API.reach_active = function(side)
        local arm = stalkie.reach.arms[side]
        return arm ~= nil and arm.goal == 1
    end

    API._buildACJointMap = buildACJointMap
    API._setACConstraints = setACConstraints
    API._AC_HIERARCHY = AC_HIERARCHY

    require("./reanimTricks")({
        API = API,
        stalkie = stalkie,
        findMotorByPart1 = findMotorByPart1,
    })

    require("./reanimPair")({
        API = API,
        stalkie = stalkie,
        require = require,
    })

    require("./reanimMimic")({
        API = API,
        require = require,
    })

    require("./reanimBlend")({
        API = API,
        stalkie = stalkie,
    })

    _G.loadReanimAPI = function(cb)
        if _G._reanimLoaded then if cb then cb() end; return end
        local ok, result = pcall(function() return API end)
        if ok and result and result.reanimate then
            _G._reanimAPI = result
            _G._reanimLoaded = true
            if cb then cb() end
        else
            _nvL.notify("Reanim", "Failed to init integral Reanimation API")
        end
    end

    return API

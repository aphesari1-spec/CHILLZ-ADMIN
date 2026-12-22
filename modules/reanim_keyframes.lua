-- Keyframe recorder: records a player's (self or another's) live joint poses into a replayable
-- keyframe sequence, with executor file I/O for saving/listing/loading recordings. Self-contained
-- (no env dependency). Vendored verbatim, no changes needed.
return function()
	local K = { DIR = "Novoline/copied", SAMPLE = 1 / 30, MAX = 60, TEAR = 1024, LOOSE = 64, HELD = 1, ROOTED = 0.35, WINDOW = 1, STILL = 6, SPOOF = 4, JUMP = 10 }
	K.INDEX = K.DIR .. "/index.json"

	function K.match(text, players)
		text = tostring(text or ""):lower():gsub("^%s*@?", ""):gsub("%s+$", "")
		if text == "" then return nil end
		local best, bestScore
		for _, p in players do
			local n, d = p.Name:lower(), p.DisplayName:lower()
			local score = (n == text and 4)
				or (d == text and 3)
				or (n:sub(1, #text) == text and 2)
				or (d:sub(1, #text) == text and 1)
				or nil
			if score and (not best or score > bestScore or (score == bestScore and #p.Name < #best.Name)) then
				best, bestScore = p, score
			end
		end
		return best
	end

	function K.findPlayer(text)
		local Players = game:GetService("Players")
		local others = {}
		for _, p in Players:GetPlayers() do
			if p ~= Players.LocalPlayer then others[#others + 1] = p end
		end
		return K.match(text, others)
	end

	local R15 = {
		{ "HumanoidRootPart", "LowerTorso", "Root" }, { "LowerTorso", "UpperTorso", "Waist" }, { "UpperTorso", "Head", "Neck" },
		{ "UpperTorso", "LeftUpperArm", "LeftShoulder" }, { "LeftUpperArm", "LeftLowerArm", "LeftElbow" }, { "LeftLowerArm", "LeftHand", "LeftWrist" },
		{ "UpperTorso", "RightUpperArm", "RightShoulder" }, { "RightUpperArm", "RightLowerArm", "RightElbow" }, { "RightLowerArm", "RightHand", "RightWrist" },
		{ "LowerTorso", "LeftUpperLeg", "LeftHip" }, { "LeftUpperLeg", "LeftLowerLeg", "LeftKnee" }, { "LeftLowerLeg", "LeftFoot", "LeftAnkle" },
		{ "LowerTorso", "RightUpperLeg", "RightHip" }, { "RightUpperLeg", "RightLowerLeg", "RightKnee" }, { "RightLowerLeg", "RightFoot", "RightAnkle" },
	}
	local function r6(x, y, z, side)
		return side == 0 and CFrame.new(x, y, z, -1, 0, 0, 0, 0, 1, 0, 1, 0)
			or CFrame.new(x, y, z, 0, 0, side, 0, 1, 0, -side, 0, 0)
	end
	local R6 = {
		{ "HumanoidRootPart", "Torso", r6(0, 0, 0, 0), r6(0, 0, 0, 0) }, { "Torso", "Head", r6(0, 1, 0, 0), r6(0, -0.5, 0, 0) },
		{ "Torso", "Right Arm", r6(1, 0.5, 0, 1), r6(-0.5, 0.5, 0, 1) }, { "Torso", "Left Arm", r6(-1, 0.5, 0, -1), r6(0.5, 0.5, 0, -1) },
		{ "Torso", "Right Leg", r6(1, -1, 0, 1), r6(0.5, 1, 0, 1) }, { "Torso", "Left Leg", r6(-1, -1, 0, -1), r6(-0.5, 1, 0, -1) },
	}

	function K.rig(char)
		local hrp = char:FindFirstChild("HumanoidRootPart")
		if hrp and not hrp:IsA("BasePart") then hrp = nil end
		local hum = char:FindFirstChildOfClass("Humanoid")
		local r15 = (hum and hum.RigType == Enum.HumanoidRigType.R15) or (not hum and char:FindFirstChild("UpperTorso") ~= nil)
		local links = {}
		for _, d in char:GetDescendants() do
			if d:IsA("Motor6D") and d.Part0 and d.Part1 then
				links[#links + 1] = { p0 = d.Part0, p1 = d.Part1, c0 = d.C0, c1 = d.C1, link = d }
			elseif d:IsA("AnimationConstraint") and d.Attachment0 and d.Attachment1 then
				links[#links + 1] = { p0 = d.Attachment0.Parent, p1 = d.Attachment1.Parent, c0 = d.Attachment0.CFrame, c1 = d.Attachment1.CFrame, link = d }
			end
		end
		local function linkOf(p0, p1)
			for _, l in links do
				if l.p0 == p0 and l.p1 == p1 then return l.link end
			end
			return nil
		end
		local joints, seen, root = {}, {}, nil
		local function add(p0, p1, c0, c1, link)
			if not (p0 and p1 and p0:IsA("BasePart") and p1:IsA("BasePart") and p0.Parent == char and p1.Parent == char) then return end
			if seen[p1.Name] then return end
			seen[p1.Name] = true
			local j = { name = p1.Name, p0 = p0, p1 = p1, c0 = c0, c1 = c1, link = link or linkOf(p0, p1) }
			if p0 ~= hrp then
				joints[#joints + 1] = j
			elseif not root or p1.Name == "LowerTorso" or p1.Name == "Torso" then
				root = j
			end
		end
		local torso6 = char:FindFirstChild("Torso")
		local standard6 = torso6 and torso6:IsA("BasePart") and (torso6.Size - Vector3.new(2, 2, 1)).Magnitude < 0.05
		for _, e in r15 and R15 or R6 do
			local p0, p1 = char:FindFirstChild(e[1]), char:FindFirstChild(e[2])
			if r15 then
				local a0 = p0 and p0:FindFirstChild(e[3] .. "RigAttachment")
				local a1 = p1 and p1:FindFirstChild(e[3] .. "RigAttachment")
				if a0 and a1 and a0:IsA("Attachment") and a1:IsA("Attachment") then add(p0, p1, a0.CFrame, a1.CFrame) end
			elseif standard6 or not linkOf(p0, p1) then
				add(p0, p1, e[3], e[4])
			end
		end
		for _, l in links do add(l.p0, l.p1, l.c0, l.c1, l.link) end
		if not root then
			local torso = char:FindFirstChild(r15 and "LowerTorso" or "Torso")
			if not (torso and torso:IsA("BasePart")) then return nil end
			local at = r15 and torso:FindFirstChild("RootRigAttachment")
			local c = (at and at:IsA("Attachment") and at.CFrame) or (r15 and CFrame.identity) or R6[1][4]
			root = { name = torso.Name, p1 = torso, c0 = c, c1 = c }
		end
		local leg = char:FindFirstChild("Left Leg")
		local half = hrp and hrp.Size.Y / 2 or 1
		if not (half >= 0.5 and half <= 2) then half = 1 end
		local stand = ((r15 and hum and hum.HipHeight) or (leg and leg.Size.Y) or 2) + half
		local geo = root.p0 and K.restStand(root, joints)
		if geo and geo >= 0.5 and geo <= 24 and (not (stand >= 0.5 and stand <= 24) or math.abs(stand - geo) > 0.5) then stand = geo end
		if not (stand >= 0.5 and stand <= 24) then stand = 2 + half end
		return { joints = joints, root = root, stand = stand, rig = r15 and "R15" or "R6" }
	end

	local LIMBS = {}
	for _, e in R15 do LIMBS[e[2]] = true end
	for _, e in R6 do LIMBS[e[2]] = true end

	function K.restStand(root, joints)
		local rel = { [root.p1] = root.c0 * root.c1:Inverse() }
		for _ = 1, 8 do
			local grew = false
			for _, j in joints do
				if not rel[j.p1] and rel[j.p0] then
					rel[j.p1] = rel[j.p0] * j.c0 * j.c1:Inverse()
					grew = true
				end
			end
			if not grew then break end
		end
		local low, lowAny
		for p, c in rel do
			local z = p.Size
			local y = c.Y - (math.abs(c.RightVector.Y) * z.X + math.abs(c.UpVector.Y) * z.Y + math.abs(c.LookVector.Y) * z.Z) / 2
			lowAny = math.min(lowAny or y, y)
			if LIMBS[p.Name] then low = math.min(low or y, y) end
		end
		low = low or lowAny
		return low and -low
	end

	function K.upright(char, rig, floorY)
		local root = rig and rig.root
		local hrp = root and root.p0
		if not (hrp and hrp.Parent == char and root.p1 and root.p1.Parent == char) then return nil end
		local cf = hrp.CFrame
		if cf.UpVector.Y < 0.9 then return nil end
		if floorY and math.abs(cf.Y - (floorY + rig.stand)) > 1 then return nil end
		if K.rigid(root) then return hrp end
		if hrp.AssemblyAngularVelocity.Magnitude > 6 then return nil end
		local im = root.p1.CFrame * root.c1 * root.c0:Inverse()
		local d = im.Position - cf.Position
		if d.X * d.X + d.Z * d.Z > 6.25 or math.abs(d.Y) > 3 then return nil end
		local r, lv = im.RightVector, cf.LookVector
		local hm, lm = math.sqrt(r.Z * r.Z + r.X * r.X), math.sqrt(lv.X * lv.X + lv.Z * lv.Z)
		if hm > 0.3 and lm > 0.3 and (r.Z * lv.X - r.X * lv.Z) / (hm * lm) < 0.26 then return nil end
		return hrp
	end

	function K.rigid(j)
		local l = j.link
		if not (l and l.Parent and l.Enabled) then return false end
		if l:IsA("Motor6D") then return l.Part0 == j.p0 and l.Part1 == j.p1 end
		return true
	end

	function K.lowest(p)
		local c, z = p.CFrame, p.Size
		return c.Position.Y - (math.abs(c.RightVector.Y) * z.X + math.abs(c.UpVector.Y) * z.Y + math.abs(c.LookVector.Y) * z.Z) / 2
	end

	function K.pose(j)
		local t = (j.p0.CFrame * j.c0):Inverse() * (j.p1.CFrame * j.c1)
		if not (t.Position.Magnitude <= (K.rigid(j) and K.TEAR or K.LOOSE)) then return nil end
		return t
	end

	function K.build(frames, root, stand, protected)
		local n = #frames
		if n < 2 then return nil, "Recording too short" end
		if not next(frames[n].poses) then return nil, "No limb motion captured" end
		local rest = (root.c1 * root.c0:Inverse()).Rotation
		local hx, hz, gx, gz = {}, {}, 0, 0
		for i, f in frames do
			local h = f.torso.Rotation * rest
			local w = math.max(h.UpVector.Y, math.abs(h.LookVector.Y))
			hx[i], hz[i] = h.RightVector.Z * w, -h.RightVector.X * w
			gx += hx[i]
			gz += hz[i]
		end
		if gx * gx + gz * gz < 1e-6 then
			local lv = (frames[1].torso.Rotation * rest).LookVector
			gx, gz = lv.X, lv.Z
		end
		if gx * gx + gz * gz < 1e-6 then gx, gz = 0, -1 end

		local rooted = {}
		for _, f in frames do
			if f.floor and f.base and math.abs(f.base - f.floor) < K.ROOTED then rooted[#rooted + 1] = f.floor end
		end
		local floor
		if #rooted * 2 >= n then
			table.sort(rooted)
			floor = rooted[math.ceil(#rooted / 2)]
		else
			local low, gap = math.huge, 1
			for _, f in frames do low = math.min(low, f.low) end
			floor = low
			for _, f in frames do
				local d = f.floor and math.abs(f.floor - low)
				if d and d < gap then floor, gap = f.floor, d end
			end
		end

		local cx, cz, still = 0, 0, true
		for _, f in frames do
			cx += f.torso.X / n
			cz += f.torso.Z / n
		end
		for _, f in frames do
			local dx, dz = f.torso.X - cx, f.torso.Z - cz
			if dx * dx + dz * dz > K.STILL * K.STILL then
				still = false
				break
			end
		end
		local turned = still and not protected
		for _, f in turned and frames or {} do
			if not f.yaw then
				turned = false
				break
			end
		end
		local center = CFrame.new(cx, floor + stand, cz)
		local fixed = still and not turned and center * CFrame.Angles(0, math.atan2(-gx, -gz), 0)

		local out, t0, tn = {}, frames[1].t, frames[n].t
		local function follow(i, f)
			local h = math.min(K.WINDOW / 2, f.t - t0, tn - f.t)
			local lo, hi = i, i
			while lo > 1 and f.t - frames[lo - 1].t <= h do lo -= 1 end
			while hi < n and frames[hi + 1].t - f.t <= h do hi += 1 end
			local st, stt, ax, az, atx, atz, sx, sz = 0, 0, 0, 0, 0, 0, 0, 0
			for j = lo, hi do
				local p, d = frames[j].torso.Position, frames[j].t - f.t
				st += d
				stt += d * d
				ax += p.X
				az += p.Z
				atx += d * p.X
				atz += d * p.Z
				sx += hx[j]
				sz += hz[j]
			end
			if sx * sx + sz * sz < 1e-6 then sx, sz = gx, gz end
			local c = hi - lo + 1
			local mt, x, z = st / c, ax / c, az / c
			local var = stt / c - mt * mt
			if var > 1e-9 then
				x -= mt * (atx / c - mt * x) / var
				z -= mt * (atz / c - mt * z) / var
			end
			return CFrame.new(x, floor + stand, z) * CFrame.Angles(0, math.atan2(-sx, -sz), 0)
		end
		for i, f in frames do
			local ref = (turned and center * CFrame.Angles(0, f.yaw, 0)) or fixed or follow(i, f)
			local data = table.clone(f.poses)
			data[root.name] = (ref * root.c0):Inverse() * (f.torso * root.c1)
			out[i] = { Time = f.t - t0, Data = data }
		end
		for i = n - 1, 1, -1 do
			for name, c in out[i + 1].Data do
				if out[i].Data[name] == nil then out[i].Data[name] = c end
			end
		end
		return out
	end

	local function num(v)
		if v ~= v or v == math.huge or v == -math.huge then return "0" end
		local s = string.format("%.4f", v):gsub("%.?0+$", "")
		return (s == "" or s == "-0") and "0" or s
	end

	local function cfSource(c)
		local p = c.Position
		local axis, ang = c:ToAxisAngle()
		local s, w = math.sin(ang / 2), math.cos(ang / 2)
		if ang ~= ang or axis.X ~= axis.X then axis, s, w = Vector3.zero, 0, 1 end
		return "C(" .. table.concat({ num(p.X), num(p.Y), num(p.Z), num(axis.X * s), num(axis.Y * s), num(axis.Z * s), num(w) }, ",") .. ")"
	end

	function K.encode(name, kfs)
		local out = { "local C=CFrame.new return{[" .. string.format("%q", name) .. "]={\n" }
		for _, k in kfs do
			local parts = {}
			for part, c in k.Data do
				parts[#parts + 1] = "[" .. string.format("%q", part) .. "]=" .. cfSource(c)
			end
			table.sort(parts)
			out[#out + 1] = "{Time=" .. num(k.Time) .. ",Data={" .. table.concat(parts, ",") .. "}},\n"
		end
		out[#out + 1] = "}}"
		return table.concat(out)
	end

	function K.start(player)
		local char = player and player.Character
		if not char then return nil, "No character to record" end
		local rig = K.rig(char)
		if not rig or #rig.joints == 0 then return nil, "No joints to record" end
		local Players = game:GetService("Players")
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.RespectCanCollide = true
		local function ignoreBodies()
			local skip = {}
			for _, p in Players:GetPlayers() do
				if p.Character then skip[#skip + 1] = p.Character end
			end
			local api = _G._reanimAPI
			local mine = api and api.get_real_character and api.get_real_character()
			if typeof(mine) == "Instance" then skip[#skip + 1] = mine end
			params.FilterDescendantsInstances = skip
		end
		ignoreBodies()

		local s = { player = player, rig = rig.rig, frames = {}, last = {}, spoof = 0, elapsed = 0, active = true }
		local root, joints, stand = rig.root, rig.joints, rig.stand
		local acc, shift, prev, refreshAt = K.SAMPLE, Vector3.zero, nil, 0
		local hum = char:FindFirstChildOfClass("Humanoid")
		local alive = hum ~= nil and hum.Health > 0
		local function intact()
			if root.p1.Parent ~= char then return false end
			for _, j in joints do
				if j.p0.Parent ~= char or j.p1.Parent ~= char then return false end
			end
			return true
		end
		function s.stop()
			if not s.active then return end
			s.active = false
			if s.conn then s.conn:Disconnect() end
			if s.diedAt and (player.Character ~= char or hum.Health <= 0) then
				for i = #s.frames, 1, -1 do
					if s.frames[i].t <= s.diedAt then break end
					s.frames[i] = nil
				end
			end
			if s.onStop then task.spawn(s.onStop, s) end
		end
		function s.build()
			return K.build(s.frames, root, stand, K.protected(s))
		end
		s.conn = game:GetService("RunService").Heartbeat:Connect(function(dt)
			if player.Character ~= char then
				s.stop()
				return
			end
			if alive and not s.diedAt and hum.Health <= 0 then s.diedAt = s.elapsed end
			s.elapsed += dt
			acc += dt
			refreshAt += dt
			if acc < K.SAMPLE then return end
			acc %= K.SAMPLE
			if refreshAt >= 2 then
				refreshAt = 0
				ignoreBodies()
			end
			if not intact() then
				local fresh = K.rig(char)
				if not fresh or #fresh.joints == 0 then
					s.stop()
					return
				end
				root, joints, stand = fresh.root, fresh.joints, fresh.stand
			end
			if not root.p1:IsDescendantOf(workspace) then
				s.stop()
				return
			end
			local torso = root.p1.CFrame
			if not (torso.Position.Magnitude < 1e6) then return end
			local poses, low, held = {}, K.lowest(root.p1), { [root.p1] = true }
			for _, j in joints do
				local ok, r = pcall(K.pose, j)
				if ok and r then
					s.last[j.name] = r
					if held[j.p0] and r.Position.Magnitude <= K.HELD then
						held[j.p1] = true
						low = math.min(low, K.lowest(j.p1))
					end
				end
				poses[j.name] = s.last[j.name]
			end
			local hit = workspace:Raycast(torso.Position, Vector3.new(0, -200, 0), params)
			local upright = K.upright(char, { root = root, stand = stand }, hit and hit.Position.Y)
			local hrp = upright and upright.CFrame
			local base = hrp and hrp.Y - stand
			if root.p0 then
				s.spoof = math.max(s.spoof, (root.p0.Position - (torso * root.c1 * root.c0:Inverse()).Position).Magnitude)
			end
			if prev and (torso.Position - prev).Magnitude > K.JUMP then shift += torso.Position - prev end
			prev = torso.Position
			s.frames[#s.frames + 1] = {
				t = s.elapsed,
				poses = poses,
				torso = torso - shift,
				low = low - shift.Y,
				floor = hit and hit.Position.Y - shift.Y,
				base = base and base - shift.Y,
				yaw = hrp and select(2, hrp:ToOrientation()),
			}
			if s.elapsed >= K.MAX then s.stop() end
		end)
		return s
	end

	function K.protected(s)
		return s.spoof > K.SPOOF
	end

	local function readIndex()
		if type(readfile) ~= "function" or type(isfile) ~= "function" then return {} end
		local ok, list = pcall(function()
			return isfile(K.INDEX) and game:GetService("HttpService"):JSONDecode(readfile(K.INDEX)) or {}
		end)
		if ok and type(list) == "table" then return list end
		local out = {}
		local lok, files = pcall(listfiles, K.DIR)
		for _, f in lok and type(files) == "table" and files or {} do
			local stem = tostring(f):gsub("\\", "/"):match("([^/]+)%.lua$")
			if stem then out[#out + 1] = { name = stem, path = K.DIR .. "/" .. stem .. ".lua" } end
		end
		return out
	end

	local function writeIndex(list)
		pcall(function()
			writefile(K.INDEX, game:GetService("HttpService"):JSONEncode(list))
		end)
	end

	function K.list()
		local out = {}
		for _, rec in readIndex() do
			if type(rec) == "table" and type(rec.name) == "string" and type(rec.path) == "string" then
				local ok, exists = pcall(isfile, rec.path)
				if ok and exists then out[#out + 1] = rec end
			end
		end
		return out
	end

	function K.save(name, kfs, meta)
		if type(writefile) ~= "function" then return nil, "writefile not available" end
		pcall(function()
			if not isfolder("Novoline") then makefolder("Novoline") end
			if not isfolder(K.DIR) then makefolder(K.DIR) end
		end)
		name = tostring(name or ""):gsub("[^%w %-_]", ""):gsub("^%s+", ""):gsub("%s+$", "")
		if name == "" then name = "Copy" end
		local base, n = name, 2
		local path = K.DIR .. "/" .. name .. ".lua"
		while type(isfile) == "function" and isfile(path) and n <= 50 do
			name = base .. " " .. n
			path = K.DIR .. "/" .. name .. ".lua"
			n += 1
		end
		if type(isfile) == "function" and isfile(path) then return nil, "too many recordings named " .. base end
		local ok, err = pcall(writefile, path, K.encode(name, kfs))
		if not ok then return nil, tostring(err) end
		local rec = { name = name, path = path, duration = kfs[#kfs].Time, player = meta.player, rig = meta.rig, created = os.time() }
		local list = K.list()
		table.insert(list, 1, rec)
		writeIndex(list)
		return rec
	end

	function K.remove(rec)
		if type(delfile) == "function" then pcall(delfile, rec.path) end
		local list = {}
		for _, r in K.list() do
			if r.path ~= rec.path then list[#list + 1] = r end
		end
		writeIndex(list)
	end

	return K
end

-- Features module: movement/world state, player helpers, server helpers, and loops.
local ctx = ...
assert(type(ctx) == "table", "modules/features.lua expected context table")

local Players = ctx.services.Players
local RunService = ctx.services.RunService
local HttpService = ctx.services.HttpService
local LP = ctx.LP

local S = {
	fly = false,
	noclip = false,
	infjump = false,
	clicktp = false,
}

local F = {
	ws = ctx.cfg.ws or 16,
	jp = ctx.cfg.jp or 50,
	grav = workspace.Gravity,
	fov = workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView or 70,
}

local function getChar()
	return LP.Character
end

local function getHumanoid()
	local char = getChar()
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function getRoot()
	local char = getChar()
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function findPlayer(query)
	if not query or query == "" then
		return nil
	end
	local q = string.lower(query)
	for _, plr in ipairs(Players:GetPlayers()) do
		if string.find(string.lower(plr.Name), q, 1, true)
			or string.find(string.lower(plr.DisplayName), q, 1, true) then
			return plr
		end
	end
	return nil
end

local function gotoPlayer(target)
	local plr = typeof(target) == "Instance" and target or findPlayer(target)
	if not plr or not plr.Character then
		ctx.notify("Teleport", "Player not found.", 2)
		return
	end
	local myRoot = getRoot()
	local theirRoot = plr.Character:FindFirstChild("HumanoidRootPart")
	if myRoot and theirRoot then
		myRoot.CFrame = theirRoot.CFrame + Vector3.new(0, 3, 0)
	end
end

local function viewPlayer(target)
	local plr = typeof(target) == "Instance" and target or findPlayer(target)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local hum = plr and plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
	else
		cam.CameraSubject = getHumanoid()
	end
end

local function fetchServers(limit)
	local url = string.format(
		"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=%d",
		game.PlaceId,
		limit or 25
	)
	local ok, raw = pcall(game.HttpGet, game, url)
	if not ok then
		return {}
	end
	local okJson, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okJson or type(data) ~= "table" then
		return {}
	end
	return data.data or {}
end

local function joinServer(jobId)
	local TeleportService = game:GetService("TeleportService")
	TeleportService:TeleportToPlaceInstance(game.PlaceId, jobId, LP)
end

local function hop()
	local servers = fetchServers(50)
	for _, s in ipairs(servers) do
		if s.id ~= game.JobId and s.playing < s.maxPlayers then
			joinServer(s.id)
			return
		end
	end
	ctx.notify("Server Hop", "No open servers found.", 2.5)
end

-- Main loop for persistent humanoid / noclip state
ctx.bind(RunService.Stepped, function()
	local hum = getHumanoid()
	if hum then
		hum.WalkSpeed = F.ws
		hum.JumpPower = F.jp
	end
	if S.noclip then
		local char = getChar()
		if char then
			for _, part in ipairs(char:GetDescendants()) do
				if part:IsA("BasePart") then
					part.CanCollide = false
				end
			end
		end
	end
end)

local Features = {
	S = S,
	F = F,
	getChar = getChar,
	getHumanoid = getHumanoid,
	getRoot = getRoot,
	findPlayer = findPlayer,
	gotoPlayer = gotoPlayer,
	viewPlayer = viewPlayer,
	fetchServers = fetchServers,
	joinServer = joinServer,
	hop = hop,
}

ctx.S = S
ctx.F = F
ctx.features = Features
return Features
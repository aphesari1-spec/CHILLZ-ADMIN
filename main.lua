-- Entry point: loads modules from GitHub and coordinates shared state + cleanup.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local LP = Players.LocalPlayer
local BASE_URL = "https://raw.githubusercontent.com/aphesari1-spec/CHILLZ-ADMIN/refs/heads/claude/dreamy-meitner-gsnrai/"
local CACHE_BUSTER = "" -- Optional during active dev, e.g. "?v=1"
local _chillzEnv = nil
pcall(function() if type(getgenv) == "function" then _chillzEnv = getgenv() end end)
if rawget(_G, "_chillz_session") or (type(_chillzEnv) == "table" and rawget(_chillzEnv, "_chillz_session")) then
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", { Title = "CHILLZ ADMIN", Text = "Already running. Unload it first.", Duration = 3 })
	end)
	return
end
_G._chillz_session = true
if type(_chillzEnv) == "table" then _chillzEnv._chillz_session = true end

local function fetchSource(relPath)
	local url = BASE_URL .. relPath .. CACHE_BUSTER
	return game:HttpGet(url)
end

local ctx = {
	services = {
		Players = Players,
		TweenService = TweenService,
		RunService = RunService,
		UserInputService = UserInputService,
		HttpService = HttpService,
	},
	LP = LP,
	cfg = {},
	-- Test hooks (set by the test place harness through `shared`; nil when run normally)
	previewSize = shared and shared.CHILLZ_PREVIEW or nil,
	extraPlayers = shared and shared.CHILLZ_BOTS or nil,
	mockServers = shared and shared.CHILLZ_SERVERS or nil,
	C = {
		bg = Color3.fromRGB(18, 18, 22),
		panel = Color3.fromRGB(26, 26, 32),
		text = Color3.fromRGB(240, 240, 245),
		subtext = Color3.fromRGB(165, 165, 178),
		accent = Color3.fromRGB(90, 145, 255),
		border = Color3.fromRGB(45, 45, 56),
	},
	ui = {},
	modules = {},
	conns = {},
	cleanups = {},
}

function ctx.bind(signal, callback)
	local conn = signal:Connect(callback)
	table.insert(ctx.conns, conn)
	return conn
end

function ctx.onCleanup(fn)
	table.insert(ctx.cleanups, fn)
end

function ctx.notify(title, message, duration)
	if ctx.ui and type(ctx.ui.notify) == "function" then
		ctx.ui.notify(title, message, duration)
	else
		warn(string.format("[%s] %s", tostring(title), tostring(message)))
	end
end

-- Fetches (or reuses, in the test harness) the chunk at a module-relative path as an uncalled
-- factory function `function(env) ... end`, without running it. A few -- Reanimate system) load their own sub-files this way instead of through main.lua's module list.
local factoryCache = {}
local function loadFactory(relPath)
	local cached = factoryCache[relPath]
	if cached then return cached end
	local localMods = shared and shared.CHILLZ_LOCAL -- test place: pre-compiled module functions
	local fn = localMods and localMods[relPath]
	if not fn then
		local src = fetchSource(relPath)
		fn = assert(loadstring(src, "@" .. relPath))
	end
	factoryCache[relPath] = fn
	return fn
end
ctx.loadFactory = loadFactory

local function loadModule(relPath)
	local mod = loadFactory(relPath)(ctx)
	ctx.modules[relPath] = mod or true
	return mod
end

local function destroyAll()
	for i = #ctx.conns, 1, -1 do
		local conn = ctx.conns[i]
		if conn and conn.Connected then
			conn:Disconnect()
		end
		ctx.conns[i] = nil
	end

	for i = #ctx.cleanups, 1, -1 do
		local fn = ctx.cleanups[i]
		if type(fn) == "function" then
			pcall(fn)
		end
		ctx.cleanups[i] = nil
	end

	_G._chillz_session = nil
	if type(_chillzEnv) == "table" then _chillzEnv._chillz_session = nil end
end

-- Expose cleanup handle if desired
ctx.destroy = destroyAll
if shared then
	shared.CHILLZ_CTX = ctx
end
pcall(function() if type(getgenv) == "function" then getgenv().ModularAppDestroy = destroyAll end end)
do
	local qot = nil
	pcall(function() qot = queue_on_teleport or queueonteleport end)
	if type(qot) == "function" then
		local url = BASE_URL .. "main.lua" .. CACHE_BUSTER
		qot(string.format("do\n\tlocal LOCK = 'CHILLZ/.exec_lock'\n\tlocal now = os.time()\n\tlocal ok, raw = pcall(readfile, LOCK)\n\tif ok and tonumber(raw) and (now - tonumber(raw)) < 10 then return end\n\tpcall(function()\n\t\tif not isfolder('CHILLZ') then makefolder('CHILLZ') end\n\t\twritefile(LOCK, tostring(now))\n\tend)\nend\nif not game:IsLoaded() then game.Loaded:Wait() end\nloadstring(game:HttpGet(%q))()", url))
	end
end

-- Load modules in dependency order
loadModule("modules/config_theme.lua")
loadModule("modules/ui.lua")
loadModule("modules/bubble.lua")
loadModule("modules/infbaseplate.lua")
loadModule("modules/features.lua")
loadModule("modules/vcb.lua")
loadModule("modules/reanim.lua")
loadModule("modules/avatar.lua")
loadModule("modules/nametags.lua")
loadModule("modules/reanim_panel.lua")
loadModule("modules/pages.lua")

ctx.notify("CHILLZ ADMIN", "Tap the bar on the right to open.", 3.5)

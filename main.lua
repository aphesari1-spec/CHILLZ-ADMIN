-- Entry point: loads modules from GitHub and coordinates shared state + cleanup.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local LP = Players.LocalPlayer
local BASE_URL = "https://raw.githubusercontent.com/aphesari1-spec/CHILLZ-ADMIN/refs/heads/claude/dreamy-meitner-gsnrai/"
local BRANCH = BASE_URL:match("refs/heads/(.+)/") or "main"
local CACHE_BUSTER = "" -- Optional during active dev, e.g. "?v=1"
local env = (getgenv and getgenv()) or shared or {}

if env.CHILLZ_RUNNING == game.JobId or env.CHILLZ_LOADING == game.JobId then
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", { Title = "CHILLZ ADMIN", Text = "Already running or loading. Unload it first.", Duration = 4 })
	end)
	return
end
env.CHILLZ_LOADING = game.JobId

local function fetchSource(relPath)
	local url = BASE_URL .. relPath .. CACHE_BUSTER
	-- Retry transient HTTP failures (throttling, cold CDN) so one hiccup never aborts the load.
	local lastErr
	for attempt = 1, 4 do
		local ok, res = pcall(game.HttpGet, game, url)
		if ok and type(res) == "string" and #res > 0 then
			return res
		end
		lastErr = res
		task.wait(0.35 * attempt)
	end
	error("fetch failed for " .. relPath .. ": " .. tostring(lastErr))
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
	branch = BRANCH,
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
	-- Isolate each module: a failure (fetch, compile or runtime) is logged but does not stop the
	-- rest from loading, so one broken module can never take the whole UI (e.g. the sidebar) down.
	local ok, mod = pcall(function()
		return loadFactory(relPath)(ctx)
	end)
	if not ok then
		warn("[CHILLZ] module failed to load: " .. relPath .. " -> " .. tostring(mod))
		return nil
	end
	ctx.modules[relPath] = mod or true
	return mod
end

local AUTOEXEC_FLAG = "chillz_autoexec.txt"

local function setAutoexec(on)
	pcall(writefile, AUTOEXEC_FLAG, on and "1" or "0")
end
-- Settings -> Auto Execute turns the re-run after a teleport off or on with this.
ctx.setAutoexec = setAutoexec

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

	env.CHILLZ_RUNNING = nil
	env.CHILLZ_LOADING = nil
	env.CHILLZ_AUTO_REEXEC = false
	setAutoexec(false)
end

-- Expose cleanup handle if desired
ctx.destroy = destroyAll
if shared then
	shared.CHILLZ_CTX = ctx
end
if getgenv then
	getgenv().ModularAppDestroy = destroyAll
end
env.CHILLZ_RUNNING = game.JobId
env.CHILLZ_AUTO_REEXEC = true
setAutoexec(true)
if queue_on_teleport then
	queue_on_teleport(string.format(
		'task.wait(5) local ok, flag = pcall(readfile, %q) if ok and flag == "1" then loadstring(game:HttpGet(%q))() end',
		AUTOEXEC_FLAG, BASE_URL .. "main.lua" .. CACHE_BUSTER
	))
end

-- Key gate: loads the gate UI + verification. KEY_REQUIRED is false by default
-- so the script loads freely. Flip KEY_REQUIRED to true inside keygate.lua to enforce.
local keygate = loadModule("modules/keygate.lua")
if keygate and not keygate.gate() then
	env.CHILLZ_RUNNING = nil
	env.CHILLZ_LOADING = nil
	return
end

-- Load modules in dependency order
loadModule("modules/cloud_save.lua")
loadModule("modules/config_theme.lua")
loadModule("modules/ui.lua")
loadModule("modules/bubble.lua")
loadModule("modules/infbaseplate.lua")
loadModule("modules/features.lua")
loadModule("modules/vcb.lua")
loadModule("modules/reanim.lua")
loadModule("modules/nametags.lua")
loadModule("modules/minitabs.lua")
loadModule("modules/reanim_panel.lua")
loadModule("modules/esp_panel.lua")
loadModule("modules/aac_decoder.lua")
loadModule("modules/music_sc.lua")
loadModule("modules/music_player.lua")
loadModule("modules/chatcmds.lua")
loadModule("modules/tools.lua")
loadModule("modules/general.lua")
loadModule("modules/pages.lua")

env.CHILLZ_LOADING = nil
ctx.notify("CHILLZ ADMIN", "Tap the bar on the right to open.", 3.5)

-- Entry point: loads modules from GitHub and coordinates shared state + cleanup.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local LP = Players.LocalPlayer
local BASE_URL = "https://raw.githubusercontent.com/aphesari1-spec/CHILLZ-ADMIN/refs/heads/main/CHILLZ%20ADMIN"
local CACHE_BUSTER = "" -- Optional during active dev, e.g. "?v=1"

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

local function loadModule(relPath)
	local src = fetchSource(relPath)
	local fn = assert(loadstring(src, "@" .. relPath))
	local mod = fn(ctx)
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
end

-- Expose cleanup handle if desired
getgenv().ModularAppDestroy = destroyAll

-- Load modules in dependency order
loadModule("modules/ui.lua")
-- loadModule("modules/features.lua")
-- loadModule("modules/pages.lua")

ctx.notify("Loaded", "Core UI module initialized.", 3)

loadModule("modules/config_theme.lua")
loadModule("modules/ui.lua")
loadModule("modules/features.lua")
loadModule("modules/vcb.lua")
loadModule("modules/reanim.lua")
loadModule("modules/pages.lua")
-- Config & theme module: handles saved settings, theme presets, and color updates.
local ctx = ...
assert(type(ctx) == "table", "modules/config_theme.lua expected context table")

local HttpService = ctx.services.HttpService
local CONFIG_PATH = "ChillzAdmin/config.json"

local THEMES = {
	Midnight = {
		bg = Color3.fromRGB(18, 18, 22),
		panel = Color3.fromRGB(26, 26, 32),
		text = Color3.fromRGB(240, 240, 245),
		subtext = Color3.fromRGB(165, 165, 178),
		accent = Color3.fromRGB(90, 145, 255),
		border = Color3.fromRGB(45, 45, 56),
	},
	Emerald = {
		bg = Color3.fromRGB(14, 20, 18),
		panel = Color3.fromRGB(22, 30, 27),
		text = Color3.fromRGB(235, 245, 240),
		subtext = Color3.fromRGB(155, 178, 168),
		accent = Color3.fromRGB(52, 211, 153),
		border = Color3.fromRGB(40, 56, 50),
	},
	Rose = {
		bg = Color3.fromRGB(22, 16, 20),
		panel = Color3.fromRGB(32, 24, 29),
		text = Color3.fromRGB(246, 238, 242),
		subtext = Color3.fromRGB(180, 162, 172),
		accent = Color3.fromRGB(244, 114, 182),
		border = Color3.fromRGB(58, 42, 52),
	},
}

local DEFAULT_CFG = {
	theme = "Midnight",
	autoexec = false,
	notifications = true,
	ws = 16,
	jp = 50,
}

local themeListeners = {}
local transparencyListeners = {}

-- Debounced autosave: lets every setting change (theme, sliders, favorites, last page)
-- persist on its own, without needing a manual "Save config" tap.
local saveConfig
local autosaveToken = 0
local warnedNoSave = false
local function autosave()
	autosaveToken += 1
	local token = autosaveToken
	task.delay(1.5, function()
		if token == autosaveToken and saveConfig then
			local ok = saveConfig()
			if not ok and not warnedNoSave then
				warnedNoSave = true
				if ctx.notify then
					ctx.notify("Config", "Settings can't be saved on this executor (no writefile).", 4)
				end
			end
		end
	end)
end

local function applyTheme(themeName)
	local preset = THEMES[themeName] or THEMES.Midnight
	for k, v in pairs(preset) do
		ctx.C[k] = v
	end
	ctx.cfg.theme = THEMES[themeName] and themeName or "Midnight"
	for _, fn in ipairs(themeListeners) do
		pcall(fn, ctx.C)
	end
	autosave()
end

local function loadConfig()
	for k, v in pairs(DEFAULT_CFG) do
		ctx.cfg[k] = v
	end
	if ctx.cloudSave then
		local cloud = ctx.cloudSave.get("config")
		if type(cloud) == "table" then
			for k, v in pairs(cloud) do
				ctx.cfg[k] = v
			end
		end
	end
	if isfile and readfile and isfile(CONFIG_PATH) then
		local ok, decoded = pcall(function()
			return HttpService:JSONDecode(readfile(CONFIG_PATH))
		end)
		if ok and type(decoded) == "table" then
			for k, v in pairs(decoded) do
				ctx.cfg[k] = v
			end
		end
	end
	applyTheme(ctx.cfg.theme)
end

function saveConfig()
	if ctx.cloudSave then
		ctx.cloudSave.set("config", ctx.cfg)
	end
	if not writefile then
		return ctx.cloudSave ~= nil
	end
	if makefolder and not (isfolder and isfolder("ChillzAdmin")) then
		pcall(makefolder, "ChillzAdmin")
	end
	local ok = pcall(function()
		writefile(CONFIG_PATH, HttpService:JSONEncode(ctx.cfg))
	end)
	return ok
end

local function fireListeners()
	for _, fn in ipairs(themeListeners) do
		pcall(fn, ctx.C)
	end
end

local function fireTransparency()
	local alpha = math.clamp((ctx.cfg.panelTransparency or 0) / 100, 0, 0.9)
	for _, fn in ipairs(transparencyListeners) do
		pcall(fn, alpha)
	end
end

local ConfigTheme = {
	THEMES = THEMES,
	load = loadConfig,
	save = saveConfig,
	autosave = autosave,
	applyTheme = applyTheme,
	fireListeners = fireListeners,
	fireTransparency = fireTransparency,
	onThemeChanged = function(fn)
		table.insert(themeListeners, fn)
	end,
	onTransparencyChanged = function(fn)
		table.insert(transparencyListeners, fn)
	end,
}

loadConfig()
ctx.config = ConfigTheme
return ConfigTheme
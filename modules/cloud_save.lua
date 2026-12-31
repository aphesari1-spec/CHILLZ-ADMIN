local ctx = ...
assert(type(ctx) == "table", "modules/cloud_save.lua expected context table")

local HttpService = ctx.services.HttpService
local LP = ctx.LP

local RENDER_URL = "https://chillz-keys.onrender.com"
local LOCAL_PATH = "ChillzAdmin/cloud_cache.json"

local cloudData = {}
local dirty = false
local saveToken = 0
local loaded = false

local req = (typeof(request) == "function" and request)
	or (typeof(http_request) == "function" and http_request)
	or (typeof(syn) == "table" and syn.request)

local function httpGet(url)
	if not req then return nil end
	local ok, res = pcall(req, { Url = url, Method = "GET" })
	if not ok or not res then return nil end
	local body = res.Body or res.body
	if not body then return nil end
	local ok2, data = pcall(HttpService.JSONDecode, HttpService, body)
	if not ok2 then return nil end
	return data
end

local function httpPost(url, payload)
	if not req then return false end
	local ok, res = pcall(req, {
		Url = url,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode(payload),
	})
	if not ok or not res then return false end
	local status = res.StatusCode or res.status_code or 0
	return status >= 200 and status < 300
end

local function loadLocal()
	if typeof(isfile) ~= "function" or typeof(readfile) ~= "function" then return end
	local ok, raw = pcall(isfile, LOCAL_PATH)
	if not ok or not raw then return end
	local ok2, str = pcall(readfile, LOCAL_PATH)
	if not ok2 or type(str) ~= "string" then return end
	local ok3, data = pcall(HttpService.JSONDecode, HttpService, str)
	if ok3 and type(data) == "table" then
		cloudData = data
	end
end

local function saveLocal()
	if typeof(writefile) ~= "function" then return end
	pcall(function()
		if typeof(makefolder) == "function" and typeof(isfolder) == "function" then
			if not isfolder("ChillzAdmin") then makefolder("ChillzAdmin") end
		end
		writefile(LOCAL_PATH, HttpService:JSONEncode(cloudData))
	end)
end

local function pull()
	local uid = tostring(LP.UserId)
	local data = httpGet(RENDER_URL .. "/player-data?user=" .. uid)
	if data and data.success and type(data.data) == "table" then
		for k, v in pairs(data.data) do
			cloudData[k] = v
		end
		loaded = true
		saveLocal()
		return true
	end
	return false
end

local function push()
	if not dirty then return true end
	local uid = LP.UserId
	local ok = httpPost(RENDER_URL .. "/player-data", {
		user_id = uid,
		data = cloudData,
	})
	if ok then
		dirty = false
		saveLocal()
	end
	return ok
end

local function debouncedPush()
	saveToken += 1
	local token = saveToken
	dirty = true
	saveLocal()
	task.delay(3, function()
		if token == saveToken then
			push()
		end
	end)
end

local function get(key, default)
	local v = cloudData[key]
	if v == nil then return default end
	return v
end

local function set(key, value)
	cloudData[key] = value
	debouncedPush()
end

local function getTable(key)
	local v = cloudData[key]
	if type(v) ~= "table" then
		cloudData[key] = {}
		return cloudData[key]
	end
	return v
end

local CloudSave = {
	get = get,
	set = set,
	getTable = getTable,
	push = push,
	pull = pull,
	isLoaded = function() return loaded end,
	getRaw = function() return cloudData end,
}

loadLocal()
task.spawn(function()
	local ok = pull()
	if ok and ctx.notify then
		-- silent, no notification needed
	end
end)

ctx.cloudSave = CloudSave
return CloudSave

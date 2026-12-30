local env = ...
local ctx = env

local HttpService = ctx.services.HttpService
local SC = {}

local SONG_DIR = "Chillz/songs"
local ART_DIR  = "Chillz/art"
local scClientId = nil
local scClientAt = 0

local function ensureDir(path)
	pcall(function()
		local cur = ""
		for part in path:gmatch("[^/]+") do
			cur = cur == "" and part or (cur .. "/" .. part)
			if not isfolder(cur) then makefolder(cur) end
		end
	end)
end

local function httpSend(opts)
	local fn
	pcall(function()
		fn = (syn and syn.request) or http_request or request
			or (fluxus and fluxus.request)
			or (http and http.request)
			or _request
	end)
	if type(fn) ~= "function" then return nil end
	local ok, res = pcall(fn, opts)
	if ok and type(res) == "table" then return res end
	return nil
end

local function httpGet(url)
	if type(url) ~= "string" or url == "" then return nil end
	local res = httpSend({
		Url = url,
		Method = "GET",
		Headers = {
			["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
			["Accept"] = "*/*",
			["Origin"] = "https://soundcloud.com",
			["Referer"] = "https://soundcloud.com/",
		},
	})
	if res and type(res.Body) == "string" and #res.Body > 0 then
		local code = tonumber(res.StatusCode) or 0
		if res.Success == true or code == 0 or code < 400 then
			return res.Body
		end
	end
	local ok, data = pcall(function() return game:HttpGet(url, true) end)
	if ok and type(data) == "string" and #data > 0 then return data end
	return nil
end

local function jsonDecode(body)
	if type(body) ~= "string" or body == "" then return nil end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, body)
	return ok and data or nil
end

local function safeFileName(name)
	name = tostring(name or "track")
	name = name:gsub('[<>:"/\\|%?%*]', "")
	name = name:gsub("%s+", " ")
	name = name:match("^%s*(.-)%s*$") or name
	if #name > 80 then name = name:sub(1, 80) end
	if name == "" then name = "track" end
	return name
end

local function isValidMp3Sync(b1, b2, b3)
	if b1 ~= 0xFF then return false end
	if not b2 or b2 < 0xE0 then return false end
	local layer = bit32.band(bit32.rshift(b2, 1), 3)
	if layer == 0 then return false end
	if b3 then
		local bitrate = bit32.band(bit32.rshift(b3, 4), 0xF)
		if bitrate == 0xF then return false end
		local srate = bit32.band(bit32.rshift(b3, 2), 3)
		if srate == 3 then return false end
	end
	return true
end

local function extFromBody(data)
	if type(data) ~= "string" or #data < 12 then return nil end
	if data:sub(1, 4) == "RIFF" and data:sub(9, 12) == "WAVE" then return ".wav" end
	if data:sub(1, 4) == "OggS" then return ".ogg" end
	if data:sub(1, 3) == "ID3" then return ".mp3" end
	local b1, b2, b3 = string.byte(data, 1, 3)
	if isValidMp3Sync(b1, b2, b3) then return ".mp3" end
	return nil
end

local function stripMpegTs(data)
	if type(data) ~= "string" or #data < 376 then return nil end
	if data:byte(1) ~= 0x47 then return nil end
	if data:byte(189) ~= 0x47 then return nil end
	local chunks = {}
	local pos = 1
	local len = #data
	while pos + 187 <= len do
		if data:byte(pos) ~= 0x47 then break end
		local b4 = data:byte(pos + 3) or 0
		local hasPayload = bit32.band(b4, 0x10) ~= 0
		local hasAdapt = bit32.band(b4, 0x20) ~= 0
		if hasPayload then
			local pStart = pos + 4
			if hasAdapt then
				pStart = pos + 5 + (data:byte(pos + 4) or 0)
			end
			if pStart <= pos + 187 then
				if data:byte(pStart) == 0 and data:byte(pStart + 1) == 0
					and data:byte(pStart + 2) == 1 then
					local pesHdrLen = data:byte(pStart + 8) or 0
					local audioStart = pStart + 9 + pesHdrLen
					if audioStart <= pos + 187 then
						chunks[#chunks + 1] = data:sub(audioStart, pos + 187)
					end
				else
					chunks[#chunks + 1] = data:sub(pStart, pos + 187)
				end
			end
		end
		pos = pos + 188
	end
	if #chunks == 0 then return nil end
	local ok, out = pcall(table.concat, chunks)
	return ok and out or nil
end

local function findAudioStart(data)
	if type(data) ~= "string" or #data < 4 then return nil end
	if data:sub(1, 3) == "ID3" then return data end
	if data:sub(1, 4) == "OggS" then return data end
	if data:sub(1, 4) == "RIFF" and #data >= 12 and data:sub(9, 12) == "WAVE" then return data end
	local searchLen = math.min(#data - 2, 8192)
	for i = 1, searchLen do
		local b1, b2, b3 = data:byte(i, i + 2)
		if isValidMp3Sync(b1, b2, b3) then
			return data:sub(i)
		end
	end
	return nil
end

local function cleanAudioData(data)
	if type(data) ~= "string" or #data < 128 then return nil end
	if extFromBody(data) then return data end
	if data:byte(1) == 0x47 then
		local stripped = stripMpegTs(data)
		if stripped then
			if extFromBody(stripped) then return stripped end
			local trimmed = findAudioStart(stripped)
			if trimmed and extFromBody(trimmed) then return trimmed end
		end
	end
	local trimmed = findAudioStart(data)
	if trimmed and extFromBody(trimmed) then return trimmed end
	return nil
end

function SC.fetchClientId()
	if scClientId and (tick() - scClientAt) < 3600 then
		return scClientId
	end
	local html = httpGet("https://soundcloud.com")
	if type(html) ~= "string" then return nil end
	local scripts = {}
	for src in html:gmatch('src="(https://a%-v2%.sndcdn%.com/assets/[^"]+%.js)"') do
		scripts[#scripts + 1] = src
	end
	if #scripts == 0 then
		for src in html:gmatch("src='(https://a%-v2%.sndcdn%.com/assets/[^']+%.js)'") do
			scripts[#scripts + 1] = src
		end
	end
	if #scripts == 0 then
		for src in html:gmatch('src="(https://[^"]+sndcdn%.com[^"]+%.js)"') do
			scripts[#scripts + 1] = src
		end
	end
	table.sort(scripts, function(a, b)
		local as = (a:find("48%-", 1, true) or a:find("client", 1, true)) and 0 or 1
		local bs = (b:find("48%-", 1, true) or b:find("client", 1, true)) and 0 or 1
		return as < bs
	end)
	local maxCheck = math.min(#scripts, 15)
	for i = 1, maxCheck do
		local js = httpGet(scripts[i])
		if type(js) == "string" then
			local id = js:match('client_id%s*[:=]%s*"([%w%-_]+)"')
				or js:match("client_id%s*[:=]%s*'([%w%-_]+)'")
				or js:match(',client_id:"([%w%-_]+)"')
				or js:match('clientId%s*[:=]%s*"([%w%-_]+)"')
				or js:match('"client_id"%s*:%s*"([%w%-_]+)"')
				or js:match("client_id=([%w%-_]+)")
			if id and #id >= 16 then
				scClientId = id
				scClientAt = tick()
				return id
			end
		end
	end
	return nil
end

function SC.search(query)
	local cid = SC.fetchClientId()
	if not cid then return nil, "Could not get SoundCloud client ID" end
	local url = "https://api-v2.soundcloud.com/search/tracks?q="
		.. HttpService:UrlEncode(query)
		.. "&client_id=" .. tostring(cid)
		.. "&limit=20&offset=0&linked_partitioning=1&app_locale=en"
	local body = httpGet(url)
	if not body then
		scClientId = nil
		cid = SC.fetchClientId()
		if not cid then return nil, "Could not get SoundCloud client ID" end
		body = httpGet(url:gsub("client_id=[%w%-_]+", "client_id=" .. cid))
	end
	if not body then return nil, "Search request failed" end
	local data = jsonDecode(body)
	if type(data) ~= "table" then return nil, "Bad search response" end
	local collection = data.collection
	if type(collection) ~= "table" then return nil, "No results" end
	local out = {}
	for _, tr in ipairs(collection) do
		if type(tr) == "table" and (tr.kind == "track" or (tr.id and tr.title)) then
			local user = tr.user or {}
			local isProtected = false
			local trans = type(tr.media) == "table" and tr.media.transcodings
			if type(trans) == "table" and #trans > 0 then
				isProtected = true
				for _, t in ipairs(trans) do
					local proto = type(t) == "table" and type(t.format) == "table" and t.format.protocol
					if proto == "progressive" or proto == "hls" then isProtected = false break end
				end
			end
			if not isProtected then
				out[#out + 1] = {
					id = tr.id,
					title = tostring(tr.title or "Untitled"),
					artist = tostring(user.username or user.full_name or ""),
					permalink = tostring(tr.permalink_url or ""),
					duration = (tonumber(tr.duration) or 0) / 1000,
					artwork = tostring(tr.artwork_url or user.avatar_url or ""),
					media = tr.media,
					streamable = tr.streamable ~= false,
					policy = tostring(tr.policy or ""),
					raw = tr,
				}
			end
		end
	end
	return out
end

local function resolveTranscodingUrl(t, cid)
	if type(t) ~= "table" or type(t.url) ~= "string" or t.url == "" then return nil end
	local url = t.url
	if not url:find("client_id=", 1, true) then
		local sep = url:find("?", 1, true) and "&" or "?"
		url = url .. sep .. "client_id=" .. tostring(cid)
	end
	local body = httpGet(url)
	if not body then return nil end
	local info = jsonDecode(body)
	if type(info) == "table" and type(info.url) == "string" then
		return info.url
	end
	return nil
end

local function joinUrl(base, rel)
	rel = tostring(rel or "")
	if rel:find("^https?://") then return rel end
	base = tostring(base or "")
	if rel:sub(1, 1) == "/" then
		local host = base:match("^(https?://[^/]+)")
		if host then return host .. rel end
	end
	local dir = base:match("^(https?://.+)/[^%s?]*")
	if dir then return dir .. "/" .. rel end
	return rel
end

local function concatHls(playlistUrl, playlistBody, depth, onProgress)
	depth = tonumber(depth) or 0
	if depth > 2 then return nil end
	if type(playlistBody) ~= "string" or playlistBody == "" then
		playlistBody = httpGet(playlistUrl)
	end
	if type(playlistBody) ~= "string" or not playlistBody:find("#EXTM3U", 1, true) then
		return nil
	end
	local refs = {}
	for line in playlistBody:gmatch("[^\r\n]+") do
		line = line:match("^%s*(.-)%s*$") or line
		if line ~= "" and line:sub(1, 1) ~= "#" then
			refs[#refs + 1] = joinUrl(playlistUrl, line)
		end
	end
	if #refs == 0 then return nil end
	if refs[1]:find("%.m3u8") or refs[1]:find("playlist", 1, true) then
		return concatHls(refs[1], nil, depth + 1, onProgress)
	end
	local chunks = {}
	local isTs = nil
	local maxSeg = math.min(#refs, 180)
	for i = 1, maxSeg do
		local part = httpGet(refs[i])
		if type(part) == "string" and #part > 0 then
			if isTs == nil and #part >= 188 then
				isTs = (part:byte(1) == 0x47)
			end
			if isTs then
				local stripped = stripMpegTs(part)
				if stripped and #stripped > 0 then
					chunks[#chunks + 1] = stripped
				end
			else
				chunks[#chunks + 1] = part
			end
		end
		if onProgress then pcall(onProgress, i, maxSeg) end
	end
	if #chunks == 0 then return nil end
	local ok, joined = pcall(table.concat, chunks)
	return ok and joined or nil
end

local function streamFailReason(track)
	local raw = (track and track.raw) or {}
	local policy = tostring((track and track.policy) or raw.policy or "")
	if policy == "BLOCK" then return "SoundCloud blocked this track" end
	if policy == "SNIP" then return "SoundCloud only offers a preview for this track" end
	if track and track.streamable == false then return "This track is not streamable" end
	return "SoundCloud did not provide a playable stream"
end

local function tryOriginalDownload(track)
	local ok, body, ext = pcall(function()
		local cid = SC.fetchClientId()
		if not cid then return nil end
		local raw = (track and track.raw) or track or {}
		local id = track and track.id or raw.id
		if not id then return nil end
		local fmt = tostring(raw.original_format or "")
		local wantsOrig = raw.downloadable == true
			or raw.has_downloads_left == true
			or (fmt ~= "" and fmt ~= "mp3" and fmt ~= "mpeg")
		if not wantsOrig then return nil end
		local urls = {}
		if type(raw.download_url) == "string" and raw.download_url ~= "" then
			urls[#urls + 1] = raw.download_url
		end
		urls[#urls + 1] = "https://api-v2.soundcloud.com/tracks/" .. tostring(id) .. "/download"
		for _, u in ipairs(urls) do
			local url = u
			if not url:find("client_id=", 1, true) then
				local sep = url:find("?", 1, true) and "&" or "?"
				url = url .. sep .. "client_id=" .. tostring(cid)
			end
			local data = httpGet(url)
			if extFromBody(data) then return data, extFromBody(data) end
		end
		return nil
	end)
	if not ok then return nil end
	return body, ext
end

function SC.resolveStream(track, onProgress)
	local cid = SC.fetchClientId()
	if not cid then return nil, "No client ID" end

	local origBody, origExt = tryOriginalDownload(track)
	if origBody then return origBody, nil, "original" end

	local media = track and track.media
	local trans = media and media.transcodings
	if type(trans) ~= "table" then
		if track and track.id then
			local body = httpGet(
				"https://api-v2.soundcloud.com/tracks/" .. tostring(track.id)
				.. "?client_id=" .. tostring(cid)
			)
			if not body and type(track.permalink) == "string" and track.permalink ~= "" then
				body = httpGet(
					"https://api-v2.soundcloud.com/resolve?url="
					.. HttpService:UrlEncode(track.permalink)
					.. "&client_id=" .. tostring(cid)
				)
			end
			if body then
				local full = jsonDecode(body)
				if type(full) == "table" then
					media = full.media
					trans = media and media.transcodings
					track.media = media
					if full.policy then track.policy = tostring(full.policy) end
					if full.streamable ~= nil then track.streamable = full.streamable ~= false end
					track.raw = track.raw or full
				end
			end
		end
	end

	local progressiveUrl, hlsMp3Url, hlsMpegurlUrl, hlsAacUrl = nil, nil, nil, nil
	local onlyProtected = false
	local debugLog = {}
	local function dbg(msg)
		debugLog[#debugLog + 1] = msg
		print("[ChillzMusic] " .. msg)
	end

	if type(trans) == "table" then
		onlyProtected = #trans > 0
		dbg("Transcodings found: " .. #trans)
		for i, t in ipairs(trans) do
			if type(t) == "table" then
				local fmt = t.format or {}
				local proto = tostring(fmt.protocol or "")
				local mime = tostring(fmt.mime_type or ""):lower()
				dbg("  [" .. i .. "] proto=" .. proto .. " mime=" .. mime)
				local isMp3 = mime:find("audio/mpeg", 1, true) ~= nil
					and not mime:find("mpegurl", 1, true)
				local isMpegurl = mime:find("mpegurl", 1, true) ~= nil
				local isAac = mime:find("mp4a", 1, true) ~= nil or mime:find("audio/mp4", 1, true) ~= nil
				if proto == "progressive" or proto == "hls" then
					onlyProtected = false
				end
				if type(t.url) == "string" and t.url ~= "" then
					if proto == "progressive" and isMp3 then
						progressiveUrl = progressiveUrl or t.url
					elseif proto == "hls" and isMp3 then
						hlsMp3Url = hlsMp3Url or t.url
					elseif proto == "hls" and isMpegurl then
						hlsMpegurlUrl = hlsMpegurlUrl or t.url
					elseif proto == "hls" and isAac then
						hlsAacUrl = hlsAacUrl or t.url
					elseif proto == "hls" then
						hlsAacUrl = hlsAacUrl or t.url
					end
				end
			end
		end
	else
		dbg("No transcodings table (type=" .. type(trans) .. ")")
	end

	dbg("progressive=" .. tostring(progressiveUrl ~= nil) .. " hlsMp3=" .. tostring(hlsMp3Url ~= nil) .. " hlsMpegurl=" .. tostring(hlsMpegurlUrl ~= nil) .. " hlsAac=" .. tostring(hlsAacUrl ~= nil))

	for _, pick in ipairs({{progressiveUrl, "mp3"}, {hlsMp3Url, "hls-mp3"}, {hlsMpegurlUrl, "hls-mpegurl"}}) do
		if pick[1] then
			dbg("Trying " .. pick[2] .. "...")
			local direct = resolveTranscodingUrl({url = pick[1]}, cid)
			if type(direct) == "string" and #direct > 0 then
				dbg("  Stream URL resolved (" .. #direct .. " chars)")
				local data = httpGet(direct)
				if type(data) == "string" then
					dbg("  Raw data: " .. #data .. " bytes, first4=0x" .. string.format("%02X%02X%02X%02X", data:byte(1, 4)))
					local isHls = data:find("#EXTM3U", 1, true)
					if isHls then
						dbg("  HLS manifest detected, concatenating segments...")
						data = concatHls(direct, data, 0, onProgress)
						if type(data) == "string" then
							dbg("  Concat result: " .. #data .. " bytes, first4=0x" .. string.format("%02X%02X%02X%02X", data:byte(1, 4)))
						else
							dbg("  Concat returned nil")
						end
					end
					if type(data) == "string" and #data > 512 then
						local rawExt = extFromBody(data)
						dbg("  extFromBody=" .. tostring(rawExt))
						local cleaned = cleanAudioData(data)
						if cleaned then
							local cleanExt = extFromBody(cleaned)
							dbg("  cleanAudioData succeeded, ext=" .. tostring(cleanExt) .. " size=" .. #cleaned)
							return cleaned, nil, pick[2]
						else
							dbg("  cleanAudioData returned nil (not playable)")
						end
					elseif type(data) == "string" then
						dbg("  Data too small: " .. #data .. " bytes")
					end
				else
					dbg("  httpGet returned nil")
				end
			else
				dbg("  resolveTranscodingUrl failed")
			end
		end
	end

	if onlyProtected then
		return nil, "This track is DRM-protected"
	end
	if hlsAacUrl then
		local aacUrl = hlsAacUrl
		dbg("Track only has AAC audio, attempting AAC decode...")
		local decoder = ctx.aacDecoder
		if not decoder then
			dbg("No AAC decoder available")
			return nil, "This track only has AAC audio (decoder not loaded)"
		end
		local direct = resolveTranscodingUrl({url = aacUrl}, cid)
		if type(direct) ~= "string" or #direct == 0 then
			dbg("Failed to resolve AAC stream URL")
			return nil, "Could not resolve AAC stream"
		end
		local playlist = httpGet(direct)
		if type(playlist) ~= "string" or not playlist:find("#EXTM3U", 1, true) then
			dbg("AAC stream is not an HLS playlist")
			return nil, "AAC stream format not recognized"
		end
		if playlist:find("#EXT%-X%-KEY", 1, false) then
			return nil, "This track is DRM-protected"
		end
		local initUrl = playlist:match('#EXT%-X%-MAP:[^\r\n]*URI="([^"]+)"')
		local segUrls = {}
		for line in playlist:gmatch("[^\r\n]+") do
			line = line:match("^%s*(.-)%s*$") or line
			if line ~= "" and line:sub(1, 1) ~= "#" then
				segUrls[#segUrls + 1] = joinUrl(direct, line)
			end
		end
		if not initUrl or #segUrls == 0 then
			dbg("No init segment or no media segments in AAC playlist")
			return nil, "AAC stream missing segments"
		end
		dbg("AAC HLS: init segment + " .. #segUrls .. " media segments")
		local initData = httpGet(joinUrl(direct, initUrl))
		if type(initData) ~= "string" or #initData < 16 then
			return nil, "Failed to download AAC init segment"
		end
		local segments = {}
		local failed = false
		local got = 0
		local active = 0
		local nextIdx = 1
		while (nextIdx <= #segUrls or active > 0) and not failed do
			while active < 4 and nextIdx <= #segUrls do
				local i = nextIdx
				nextIdx = nextIdx + 1
				active = active + 1
				task.spawn(function()
					local body
					for _ = 1, 3 do
						body = httpGet(segUrls[i])
						if type(body) == "string" and #body > 0 then break end
						task.wait(0.4)
					end
					if type(body) == "string" and #body > 0 then
						segments[i] = body
					else
						failed = true
					end
					got = got + 1
					active = active - 1
					if onProgress then pcall(onProgress, got, #segUrls) end
				end)
			end
			task.wait()
		end
		if failed then
			return nil, "Failed to download AAC segments"
		end
		dbg("All AAC segments downloaded, decoding to WAV...")
		local wavData, decErr = decoder.hlsToWav(initData, segments, function(frac)
			if onProgress then pcall(onProgress, math.floor(frac * #segUrls), #segUrls) end
		end)
		if not wavData then
			dbg("AAC decode failed: " .. tostring(decErr))
			return nil, "AAC decode failed: " .. tostring(decErr)
		end
		dbg("AAC decoded to WAV: " .. #wavData .. " bytes")
		return wavData, nil, "aac-wav"
	end
	return nil, streamFailReason(track)
end

function SC.download(track, onProgress)
	local name = safeFileName(track.artist .. " - " .. track.title)
	ensureDir(SONG_DIR)

	local existing
	pcall(function()
		for _, ext in ipairs({".mp3", ".ogg", ".wav"}) do
			local path = SONG_DIR .. "/" .. name .. ext
			if isfile(path) then existing = path break end
		end
	end)
	if existing then
		local ok, asset = pcall(getcustomasset, existing)
		if ok and type(asset) == "string" and asset ~= "" then
			return asset, existing
		end
		pcall(delfile, existing)
		print("[ChillzMusic] Deleted stale file: " .. existing)
	end

	local data, err, kind = SC.resolveStream(track, onProgress)
	if not data then
		print("[ChillzMusic] resolveStream failed: " .. tostring(err))
		return nil, err
	end
	print("[ChillzMusic] resolveStream ok: kind=" .. tostring(kind) .. " size=" .. #data .. " first4=0x" .. string.format("%02X%02X%02X%02X", data:byte(1, 4)))
	if #data < 1024 then return nil, "Audio too small (" .. #data .. " bytes)" end

	local ext = extFromBody(data)
	print("[ChillzMusic] extFromBody=" .. tostring(ext))
	if not ext then
		print("[ChillzMusic] REJECTED: data not recognized as audio. First 32 bytes: " .. data:sub(1, 32):gsub(".", function(c) return string.format("%02X ", c:byte()) end))
		return nil, "Downloaded data is not playable audio"
	end

	local path = SONG_DIR .. "/" .. name .. ext
	local ok = pcall(writefile, path, data)
	if not ok then return nil, "Could not save file" end

	local okA, asset = pcall(getcustomasset, path)
	if okA and type(asset) == "string" and asset ~= "" then
		return asset, path
	end
	return nil, "Could not create asset"
end

function SC.fetchArt(track)
	if type(track.artwork) == "string" and track.artwork ~= "" then
		local url = track.artwork:gsub("%-large%.", "-t500x500.")
		local body = httpGet(url)
		if type(body) == "string" and #body > 200 then
			return body
		end
	end
	local term = HttpService:UrlEncode(
		((track.artist or "") .. " " .. (track.title or "")):gsub("%s+", " ")
	)
	local dz = jsonDecode(httpGet("https://api.deezer.com/search?limit=5&q=" .. term))
	if type(dz) == "table" and type(dz.data) == "table" then
		for _, r in ipairs(dz.data) do
			if type(r) == "table" and type(r.album) == "table" then
				local url = r.album.cover_xl or r.album.cover_big
				if type(url) == "string" then
					local body = httpGet(url)
					if type(body) == "string" and #body > 200 then return body end
				end
			end
		end
	end
	local itunes = jsonDecode(httpGet(
		"https://itunes.apple.com/search?media=music&entity=song&limit=5&term=" .. term
	))
	if type(itunes) == "table" and type(itunes.results) == "table" then
		for _, r in ipairs(itunes.results) do
			if type(r) == "table" and type(r.artworkUrl100) == "string" then
				local url = r.artworkUrl100:gsub("100x100bb", "600x600bb")
				local body = httpGet(url)
				if type(body) == "string" and #body > 200 then return body end
			end
		end
	end
	return nil
end

function SC.saveArt(track)
	ensureDir(ART_DIR)
	local id = tostring(track.id or "")
	if id == "" then return nil end
	local jpgPath = ART_DIR .. "/" .. id .. ".jpg"
	local ok, exists = pcall(isfile, jpgPath)
	if ok and exists then
		local okA, asset = pcall(getcustomasset, jpgPath)
		if okA and type(asset) == "string" and asset ~= "" then
			return asset
		end
	end
	local body = SC.fetchArt(track)
	if not body then return nil end
	local writeOk = pcall(writefile, jpgPath, body)
	if not writeOk then return nil end
	local okA, asset = pcall(getcustomasset, jpgPath)
	if okA and type(asset) == "string" and asset ~= "" then
		return asset
	end
	return nil
end

local MANIFEST_PATH = SONG_DIR .. "/manifest.json"

function SC.saveManifest(tracks)
	ensureDir(SONG_DIR)
	local list = {}
	for _, tr in ipairs(tracks) do
		list[#list + 1] = {
			id = tr.id,
			title = tr.title,
			artist = tr.artist,
			duration = tr.duration,
			artwork = tr.artwork or "",
			permalink = tr.permalink or "",
			filePath = tr.filePath or "",
		}
	end
	pcall(writefile, MANIFEST_PATH, HttpService:JSONEncode(list))
end

function SC.loadManifest()
	local ok, data = pcall(readfile, MANIFEST_PATH)
	if not ok or type(data) ~= "string" or data == "" then return {} end
	local list = jsonDecode(data)
	if type(list) ~= "table" then return {} end
	local out = {}
	for _, entry in ipairs(list) do
		if type(entry) == "table" and entry.title then
			local hasFile = false
			local name = safeFileName((entry.artist or "") .. " - " .. (entry.title or ""))
			for _, ext in ipairs({".mp3", ".ogg", ".wav"}) do
				local path = SONG_DIR .. "/" .. name .. ext
				local fok, exists = pcall(isfile, path)
				if fok and exists then
					hasFile = true
					entry.filePath = path
					break
				end
			end
			if hasFile then
				out[#out + 1] = entry
			end
		end
	end
	return out
end

function SC.deleteSong(track)
	if not track then return false end
	local name = safeFileName((track.artist or "") .. " - " .. (track.title or ""))
	local deleted = false
	for _, ext in ipairs({".mp3", ".ogg", ".wav"}) do
		local path = SONG_DIR .. "/" .. name .. ext
		pcall(function()
			if isfile(path) then delfile(path) deleted = true end
		end)
	end
	if track.id then
		local artPath = ART_DIR .. "/" .. tostring(track.id) .. ".jpg"
		pcall(function()
			if isfile(artPath) then delfile(artPath) end
		end)
	end
	return deleted
end

SC.httpSend = httpSend
SC.httpGet = httpGet
SC.jsonDecode = jsonDecode
SC.ensureDir = ensureDir

ctx.musicSC = SC

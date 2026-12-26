-- VCB module: V1 and V2 voice chat bypass with HUD/mute sync and cleanup.
local ctx = ...
assert(type(ctx) == "table", "modules/vcb.lua expected context table")

local CoreGui = game:GetService("CoreGui")
local LP = ctx.LP
local ref = cloneref or function(v) return v end

local state = {
	version = 1,      -- 1 or 2 (selected in UI)
	mode = nil,       -- "v1" or "v2" once started
	status = "Idle",  -- "Idle", "Bypassing...", "Bypassed"
	executed = false,
	muted = false,
	hud = nil,
	ctrlGui = nil,
	stateConn = nil,
	setV2Muted = nil,
}

local function refreshVoicePage()
	if ctx.ui and ctx.ui.currentPage and ctx.ui.currentPage() == "voice" and not ctx.ui.isSearching() then
		ctx.ui.refresh()
	end
end

local function getVoice()
	local okV, v = pcall(function() return ref(game:GetService("VoiceChatService")) end)
	local okI, vi = pcall(function() return ref(game:GetService("VoiceChatInternal")) end)
	return okV and v or nil, okI and vi or nil
end

local function publishMute()
	local _, vi = getVoice()
	if vi then
		pcall(function() vi:PublishPause(state.muted) end)
	end
end

local function waitMicUnmuted()
	local mutedImg = "rbxasset://textures/ui/VoiceChat/MicLight/Muted.png"
	local tba = CoreGui:WaitForChild("TopBarApp", 5)
	tba = tba and tba:WaitForChild("TopBarApp", 5)
	local lf = tba and tba:WaitForChild("UnibarLeftFrame", 5)
	local um = lf and lf:WaitForChild("UnibarMenu", 5)
	local n2 = um and um:WaitForChild("2", 5)
	local n3 = n2 and n2:WaitForChild("3", 5)
	local tmi = n3 and n3:FindFirstChild("toggle_mic_mute", true)
	if not tmi then return end

	local function getIcon(b)
		local f = b:WaitForChild("IntegrationIconFrame", 5)
		local i = f and f:WaitForChild("IntegrationIcon", 5)
		return i and i:FindFirstChild("1")
	end

	repeat
		task.wait(1)
		local ico = getIcon(tmi)
	until not ico or ico.Image ~= mutedImg
end

local function cleanupGuis()
	if state.stateConn then
		pcall(function() state.stateConn:Disconnect() end)
		state.stateConn = nil
	end
	if state.hud then
		pcall(function() state.hud:Destroy() end)
		state.hud = nil
	end
	if state.ctrlGui then
		pcall(function() state.ctrlGui:Destroy() end)
		state.ctrlGui = nil
	end
	pcall(function()
		local cg = ref(CoreGui)
		local oldHud = cg:FindFirstChild("Chillz_MicToggleGUI")
		if oldHud then oldHud:Destroy() end
		local oldCtrl = cg:FindFirstChild("CustomVoiceController")
		if oldCtrl then oldCtrl:Destroy() end
	end)
end

local function ensureV1MicHud()
	cleanupGuis()
	local parentGui = (gethui and gethui()) or ref(CoreGui) or LP:WaitForChild("PlayerGui")
	local topOrder = 49
	pcall(function()
		local tba = ref(CoreGui):FindFirstChild("TopBarApp")
		if tba and tba:IsA("ScreenGui") then topOrder = tba.DisplayOrder end
	end)

	local micSG = ctx.ui.new("ScreenGui", {
		Name = "Chillz_MicToggleGUI",
		ResetOnSpawn = false,
		DisplayOrder = topOrder + 1,
		Parent = parentGui,
	})
	state.hud = micSG

	local micFrame = ctx.ui.new("Frame", {
		Name = "StatusFrame",
		Position = UDim2.new(0, 165, 0, -45),
		Size = UDim2.fromOffset(40, 40),
		Active = true,
		BackgroundColor3 = ctx.C.panel,
		BorderSizePixel = 0,
		Parent = micSG,
	})
	ctx.ui.corner(micFrame, 20)
	ctx.ui.new("UIStroke", { Color = ctx.C.border, Thickness = 1, Parent = micFrame })

	local micLbl = ctx.ui.new("TextLabel", {
		Name = "MicStateLabel",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Font = Enum.Font.GothamBold,
		TextSize = 11,
		Text = state.muted and "MUTE" or "MIC",
		TextColor3 = state.muted and Color3.fromRGB(248, 113, 113) or ctx.C.text,
		Parent = micFrame,
	})

	local micBtn = ctx.ui.new("TextButton", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Text = "",
		ZIndex = 2,
		Parent = micFrame,
	})

	micBtn.Activated:Connect(function()
		state.muted = not state.muted
		micLbl.Text = state.muted and "MUTE" or "MIC"
		micLbl.TextColor3 = state.muted and Color3.fromRGB(248, 113, 113) or ctx.C.text
		pcall(publishMute)
		refreshVoicePage()
	end)
end

local function runV1()
	local v, vi = getVoice()
	if not v or not vi then error("VoiceChat services unavailable") end

	ctx.notify("VC Bypass", "Unmute your mic to continue...", 4)
	pcall(waitMicUnmuted)

	v:leaveVoice()
	task.wait(3)
	if getconnections then
		local conns = getconnections(vi.StateChanged)
		for i = 7, #conns do
			if conns[i] and conns[i].Disable then
				conns[i]:Disable()
			end
		end
	end
	task.wait(3)
	v:joinVoice()
	vi:PublishPause(state.muted)
	pcall(ensureV1MicHud)
end

local function runV2()
	local g, h = getVoice()
	if not g or not h then error("VoiceChat services unavailable") end

	local j = ref(CoreGui)
	local l = LP:WaitForChild("PlayerGui")
	local mutedImg = "rbxasset://textures/ui/VoiceChat/MicLight/Muted.png"
	local talkImg = "rbxasset://textures/ui/VoiceChat/MicLight/Talking0.png"

	local q, r, s, t = nil, nil, nil, nil
	local function findMicUI()
		for _, item in ipairs(j:GetDescendants()) do
			if item.Name == "toggle_mic_mute" then
				q = item
			elseif item.Name == "RedVoiceDot" and item:IsA("GuiObject") then
				t = item
			end
		end
		if q then
			r = q:FindFirstChild("IntegrationIconFrame", true)
			if r then s = r:FindFirstChild("IntegrationIcon", true) end
		end
	end

	findMicUI()
	if not q then
		task.spawn(function() pcall(function() g:joinVoice() end) end)
		task.wait(1.5)
		findMicUI()
	end

	ctx.notify("VC Bypass", "Unmute your mic to continue...", 4)
	while true do
		local img = s and s:FindFirstChild("1") and s["1"].Image
		if img and img ~= mutedImg and img ~= "" then
			talkImg = img
			break
		end
		task.wait(0.5)
	end

	task.wait(1)
	task.spawn(function() pcall(function() g:leaveVoice() end) end)
	task.wait(2)

	if getconnections then
		local conns = getconnections(h.StateChanged)
		for i = 7, #conns do
			if conns[i] and conns[i].Disable then
				conns[i]:Disable()
			end
		end
	end

	task.wait(2)
	task.spawn(function() pcall(function() g:joinVoice() end) end)
	task.wait(1)
	findMicUI()

	if q then
		for _, obj in ipairs(q:GetDescendants()) do
			if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
				obj.ImageTransparency = 1
			elseif obj:IsA("TextLabel") or obj:IsA("TextButton") then
				obj.TextTransparency = 1
			end
		end
	end

	cleanupGuis()
	local parentGui = (gethui and gethui()) or j or l
	local old = parentGui:FindFirstChild("CustomVoiceController")
	if old then old:Destroy() end

	local sg = ctx.ui.new("ScreenGui", {
		Name = "CustomVoiceController",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 999999,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = parentGui,
	})
	state.ctrlGui = sg

	local hitBtn = ctx.ui.new("TextButton", {
		Name = "MicHitArea",
		Size = UDim2.fromOffset(35, 35),
		Position = UDim2.fromOffset(164, 17),
		BackgroundTransparency = 1,
		Text = "",
		Active = true,
		ZIndex = 10000,
		Parent = sg,
	})

	local icon = ctx.ui.new("ImageLabel", {
		Name = "MicIcon",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = mutedImg,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 10001,
		Parent = hitBtn,
	})

	local function applyMuted(isMuted)
		state.muted = isMuted and true or false
		icon.Image = state.muted and mutedImg or talkImg
		if t and t.Parent then t.Visible = not state.muted end
		task.spawn(function() pcall(function() h:PublishPause(state.muted) end) end)
		refreshVoicePage()
	end

	state.setV2Muted = applyMuted
	hitBtn.Activated:Connect(function()
		applyMuted(not state.muted)
	end)

	local pos = (s and s.AbsolutePosition.X > 50 and s.AbsolutePosition)
		or (q and q.AbsolutePosition.X > 50 and q.AbsolutePosition)
	if pos and pos.X > 0 and pos.Y >= 0 then
		hitBtn.Position = UDim2.fromOffset(pos.X + 14, pos.Y + 13)
	end

	applyMuted(true)
	state.stateConn = h.StateChanged:Connect(function()
		local paused = false
		pcall(function() paused = h:IsPublishPaused() end)
		state.muted = paused
		if t and t.Parent then t.Visible = not paused end
		refreshVoicePage()
	end)
end

local function setVersion(ver)
	local target = (ver == 2) and 2 or 1
	if state.version == target then return end
	if state.mode then
		ctx.notify("VC Bypass", "Already running " .. string.upper(state.mode) .. ". Rejoin to switch.", 3)
		refreshVoicePage()
		return
	end
	state.version = target
	refreshVoicePage()
end

local function execute(version)
	local targetVer = version or state.version
	local targetMode = (targetVer == 2) and "v2" or "v1"
	if state.mode then
		ctx.notify("VC Bypass", state.executed and "Already bypassed." or "Already running.", 3)
		return
	end

	state.version = targetVer
	state.mode = targetMode
	state.status = "Bypassing..."
	refreshVoicePage()

	task.spawn(function()
		local ok, err = pcall(targetMode == "v2" and runV2 or runV1)
		if ok then
			state.executed = true
			state.status = "Bypassed (" .. string.upper(targetMode) .. ")"
			ctx.notify("VC Bypass", "Bypass active. Use the mic toggle to mute/unmute.", 4)
		else
			state.mode = nil
			state.status = "Idle"
			cleanupGuis()
			ctx.notify("VC Bypass", "Failed: " .. tostring(err), 4)
		end
		refreshVoicePage()
	end)
end

local function toggleMute()
	if not state.executed then
		ctx.notify("VC Bypass", "Execute bypass first.", 2)
		refreshVoicePage()
		return state.muted
	end
	state.muted = not state.muted
	if state.mode == "v2" and state.setV2Muted then
		pcall(state.setV2Muted, state.muted)
	else
		publishMute()
		if state.hud then
			local sf = state.hud:FindFirstChild("StatusFrame")
			local lbl = sf and sf:FindFirstChild("MicStateLabel")
			if lbl then
				lbl.Text = state.muted and "MUTE" or "MIC"
				lbl.TextColor3 = state.muted and Color3.fromRGB(248, 113, 113) or ctx.C.text
			end
		end
	end
	ctx.notify("Voice", state.muted and "Muted" or "Unmuted", 2)
	refreshVoicePage()
	return state.muted
end

local VCB = {
	state = state,
	setVersion = setVersion,
	execute = execute,
	toggleMute = toggleMute,
	cleanupGuis = cleanupGuis,
}

ctx.vcb = VCB
ctx.onCleanup(cleanupGuis)
return VCB
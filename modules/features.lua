-- Features module: movement/world state, player helpers, server helpers, and loops.
local ctx = ...
assert(type(ctx) == "table", "modules/features.lua expected context table")

local Players = ctx.services.Players
local RunService = ctx.services.RunService
local UserInputService = ctx.services.UserInputService
local HttpService = ctx.services.HttpService
local LP = ctx.LP

-- These always start off: silently reactivating Fly/Noclip/Click TP on join would be
-- surprising (and risky — easy to forget one is on). Their last value still saves below,
-- but only the passive settings (speed, theme, layout, favorites) auto-restore.
local S = {
	fly = false,
	noclip = false,
	infjump = false,
	clicktp = false,
}

-- Infinite Yield style flight: the Humanoid is put in PlatformStand, a BodyVelocity carries the
-- body and holds its height, and a BodyGyro keeps it upright, facing the camera's yaw. The default
-- animation is turned off while flying so the body stays still.
local flyMovers = nil -- { velocity, gyro, hum, animate, animateWas } while Fly is on

local function clearFlyMovers()
	local m = flyMovers
	if not m then
		return
	end
	flyMovers = nil
	pcall(function() m.velocity:Destroy() end)
	pcall(function() m.gyro:Destroy() end)
	if m.hum and m.hum.Parent then
		m.hum.PlatformStand = false
		m.hum.AutoRotate = m.autoRotateWas
	end
	if m.animate and m.animate.Parent then
		m.animate.Disabled = m.animateWas
	end
end

local function ensureFlyMovers(root, hum)
	if flyMovers and flyMovers.velocity.Parent == root then
		return flyMovers
	end
	clearFlyMovers()
	local char = root.Parent
	local animate = char and char:FindFirstChild("Animate")
	local animateWas = animate and animate.Disabled or false
	if animate then
		animate.Disabled = true
	end
	local bv = Instance.new("BodyVelocity")
	bv.Name = "CHILLZ_FlyVelocity"
	bv.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
	bv.Velocity = Vector3.zero
	bv.Parent = root
	local bg = Instance.new("BodyGyro")
	bg.Name = "CHILLZ_FlyGyro"
	bg.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
	bg.P = 9e4
	bg.CFrame = root.CFrame
	bg.Parent = root
	-- Auto-rotate turns the body toward movement and would fight the gyro's tilt.
	local autoRotateWas = hum.AutoRotate
	hum.AutoRotate = false
	hum.PlatformStand = true
	flyMovers = {
		autoRotateWas = autoRotateWas,
		velocity = bv,
		gyro = bg,
		hum = hum,
		animate = animate,
		animateWas = animateWas,
		animator = hum:FindFirstChildOfClass("Animator"),
	}
	return flyMovers
end

-- Up/down from the on-screen buttons, or Space/E (up) and Ctrl/Q (down) on PC.
local function flyVerticalInput(buttonUp)
	local up = buttonUp
	if not UserInputService:GetFocusedTextBox() then
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsKeyDown(Enum.KeyCode.E) then
			up += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.Q) then
			up -= 1
		end
	end
	return math.clamp(up, -1, 1)
end

local function setFly(v)
	S.fly = v
	if not v then
		clearFlyMovers()
	end
	ctx.cfg.fly = v
	ctx.config.autosave()
	if ctx.ui and ctx.ui.setFlyControlsVisible then
		ctx.ui.setFlyControlsVisible(v)
	end
end

local function setNoclip(v)
	S.noclip = v
	ctx.cfg.noclip = v
	ctx.config.autosave()
end

local function setInfJump(v)
	S.infjump = v
	ctx.cfg.infjump = v
	ctx.config.autosave()
end

local F = {
	ws = ctx.cfg.ws or 16,
	jp = ctx.cfg.jp or 50,
	flySpeed = ctx.cfg.flySpeed or 60,
	flyVertical = 0, -- -1/0/1, set by the on-screen fly up/down buttons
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

local function asPlayer(target)
	if typeof(target) == "Instance" or type(target) == "table" then
		return target
	end
	return findPlayer(target)
end

local function gotoPlayer(target)
	local plr = asPlayer(target)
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
	local plr = target ~= nil and asPlayer(target) or nil
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local hum = plr and plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
		F.viewing = plr
	else
		cam.CameraSubject = getHumanoid()
		F.viewing = nil
	end
end

local function isViewing(plr)
	return F.viewing ~= nil and F.viewing == plr
end

-- Stop viewing automatically when the viewed player leaves or respawns away
ctx.bind(Players.PlayerRemoving, function(plr)
	if F.viewing == plr then
		viewPlayer(nil)
	end
end)
ctx.bind(LP.CharacterAdded, function()
	F.viewing = nil
end)

local function fetchServers(limit)
	if ctx.mockServers then
		return ctx.mockServers
	end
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

-- Join with automatic retries. Keeps trying the same server until Roblox accepts the teleport,
-- which is when a full server stops failing. The status bubble shows the retry count.
local TeleportService = game:GetService("TeleportService")
local RETRY_DELAY = 1.5 -- seconds to wait after a failed attempt before the next one
local ATTEMPT_WAIT = 25 -- longest wait for one attempt to report a failure; a slow success is not re-sent before this
local join = {
	gen = 0, -- bumped to stop an old retry loop
	active = false,
	target = nil,
	attempts = 0,
	failed = false, -- set by TeleportInitFailed for the current attempt
	lastReason = nil,
}

local function shortId(id)
	return string.sub(tostring(id), 1, 8)
end

local function cancelJoin()
	if not join.active then
		return
	end
	join.gen += 1
	join.active = false
	join.target = nil
	ctx.bubble.hide()
	ctx.notify("Join", "Retries cancelled.", 2)
end

ctx.bind(TeleportService.TeleportInitFailed, function(plr, result, message)
	if plr ~= LP or not join.active then
		return
	end
	join.failed = true
	if typeof(result) == "EnumItem" then
		join.lastReason = result.Name
	else
		join.lastReason = tostring(message or result)
	end
end)

-- Roblox shows its own "Teleport Failed" box after a failed teleport, and that box keeps the screen
-- locked until its Ok button is pressed. While a join is retrying, the script finds that box in
-- CoreGui or PlayerGui, presses its Ok the way a tap would, waits a moment, then turns off the
-- container so the dim and the box go away. The container is turned back on when the join ends.
-- Each prompt sends a notification saying what was found and what was pressed.
local CoreGui = game:GetService("CoreGui")
local PROMPT_TEXTS = { "Teleport Failed", "Server is full" }
local hiddenGuis = {}
local promptRunning = true
ctx.onCleanup(function()
	promptRunning = false
end)

local function isPromptText(obj)
	if not (obj:IsA("TextLabel") or obj:IsA("TextButton")) then
		return false
	end
	for _, t in ipairs(PROMPT_TEXTS) do
		if string.find(obj.Text, t, 1, true) then
			return true
		end
	end
	return false
end

-- The top-level object under the root that holds this element
local function topOf(obj, root)
	local cur = obj
	while cur and cur.Parent ~= root do
		cur = cur.Parent
	end
	return cur
end

local function buttonText(btn)
	if btn:IsA("TextButton") and btn.Text ~= "" then
		return btn.Text
	end
	for _, d in ipairs(btn:GetDescendants()) do
		if d:IsA("TextLabel") and d.Text ~= "" then
			return d.Text
		end
	end
	return ""
end

-- Fires the button's click the way a tap would, through both the click and the activated signals
-- (Roblox CoreGui prompts connect their dismiss to one or the other). Returns the method, or nil.
local function clickButton(btn)
	local method = nil
	if firesignal then
		pcall(firesignal, btn.MouseButton1Click)
		pcall(firesignal, btn.Activated)
		method = "firesignal"
	end
	if getconnections then
		for _, sig in ipairs({ btn.MouseButton1Click, btn.Activated }) do
			local ok, conns = pcall(getconnections, sig)
			if ok and conns then
				for _, conn in ipairs(conns) do
					pcall(function()
						conn:Fire()
					end)
					method = method or "getconnections"
				end
			end
		end
	end
	return method
end

-- Safe dismiss labels: these close the teleport-failure dialog without leaving the game or kicking
-- off another teleport (so no "Leave", "Rejoin", "Retry", "Reconnect").
local DISMISS_TEXT = {
	["ok"] = true, ["okay"] = true, ["close"] = true, ["cancel"] = true,
	["no"] = true, ["dismiss"] = true, ["back"] = true, ["continue"] = true,
}

-- Presses every dismiss button inside the box. Returns how many were found and how many were pressed.
local function pressOk(top)
	local found, pressed, method = 0, 0, nil
	for _, d in ipairs(top:GetDescendants()) do
		if d:IsA("GuiButton") then
			local t = string.lower((buttonText(d) or ""):gsub("%s+", ""))
			if DISMISS_TEXT[t] then
				found += 1
				local m = clickButton(d)
				if m then
					pressed += 1
					method = m
				end
			end
		end
	end
	return found, pressed, method
end

-- Diagnostic: finds full-screen, visible, tappable frames and lighting effects that could still be
-- covering the screen. Errors are reported instead of silently stopping the scan.
local function scanBlockers()
	local ok, err = pcall(function()
		local cam = workspace.CurrentCamera
		local screen = cam and cam.ViewportSize or Vector2.new(1, 1)
		local frames, effects = {}, {}
		local roots = { CoreGui, LP:FindFirstChild("PlayerGui") }
		for _, root in ipairs(roots) do
			if root then
				for _, d in ipairs(root:GetDescendants()) do
					if d:IsA("GuiObject") and d.Visible and d.Active and d.AbsoluteSize.X >= screen.X * 0.9 and d.AbsoluteSize.Y >= screen.Y * 0.9 then
						table.insert(frames, d.ClassName .. ":" .. d.Name)
					end
				end
			end
		end
		local lighting = game:GetService("Lighting")
		for _, parent in ipairs({ lighting, cam }) do
			if parent then
				for _, e in ipairs(parent:GetChildren()) do
					if (e:IsA("BlurEffect") or e:IsA("ColorCorrectionEffect") or e:IsA("DepthOfFieldEffect")) and e.Enabled then
						table.insert(effects, e.ClassName .. ":" .. e.Name)
					end
				end
			end
		end
		local parts = {}
		if #frames > 0 then
			table.insert(parts, #frames .. " tappable frame(s): " .. table.concat(frames, ", ", 1, math.min(#frames, 3)))
		end
		if #effects > 0 then
			table.insert(parts, #effects .. " effect(s): " .. table.concat(effects, ", ", 1, math.min(#effects, 3)))
		end
		ctx.notify("Blockers", #parts == 0 and "Nothing covering the screen." or table.concat(parts, " · "), 4)

		-- Input-state diagnostic: tells us exactly what is locking movement/taps.
		local function b(v) return v and "T" or "F" end
		local UIS = game:GetService("UserInputService")
		local GuiService = game:GetService("GuiService")
		local pg = LP:FindFirstChild("PlayerGui")
		local touch = pg and pg:FindFirstChild("TouchGui")
		local char = LP.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local ctrlEnabled = "?"
		pcall(function()
			local ps = LP:FindFirstChild("PlayerScripts")
			local pm = ps and ps:FindFirstChild("PlayerModule")
			if pm then
				local m = require(pm)
				local c = m.GetControls and m:GetControls()
				if c then
					local mv = c:GetMoveVector()
					ctrlEnabled = (mv ~= nil) and "has" or "nil"
				end
			end
		end)
		ctx.notify("InputState", string.format(
			"Modal=%s Menu=%s Touch=%s WS=%s Anch=%s PS=%s Sit=%s Ctrl=%s",
			b(UIS.ModalEnabled), b(GuiService.MenuIsOpen),
			touch and b(touch.Enabled) or "none",
			hum and tostring(math.floor(hum.WalkSpeed)) or "?",
			hrp and b(hrp.Anchored) or "?",
			hum and b(hum.PlatformStand) or "?",
			hum and b(hum.Sit) or "?",
			ctrlEnabled
		), 5)
	end)
	if not ok then
		ctx.notify("Blockers", "scan error: " .. tostring(err), 4)
	end
end

local disableModals, neutralizeOverlays -- forward declarations; real definitions below

-- A failed teleport leaves the character controls (and the mobile thumbstick) disabled by Roblox's
-- PlayerModule, so movement and taps stay dead even once no GUI is covering the screen. Re-enable
-- them. Runs every pass while joining, since each retry disables them again.
local function reEnableControls()
	pcall(function()
		local ps = LP:FindFirstChild("PlayerScripts")
		local pm = ps and ps:FindFirstChild("PlayerModule")
		if pm then
			local playerModule = require(pm)
			local controls = playerModule.GetControls and playerModule:GetControls()
			if controls and controls.Enable then
				controls:Enable()
			end
		end
	end)
	pcall(function()
		local char = LP.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			if hum.PlatformStand then hum.PlatformStand = false end
			if not hum.AutoRotate then hum.AutoRotate = true end
		end
	end)
	-- The mobile touch controls live in PlayerGui.TouchGui; a teleport often disables it.
	pcall(function()
		local pg = LP:FindFirstChild("PlayerGui")
		local touch = pg and pg:FindFirstChild("TouchGui")
		if touch and not touch.Enabled then
			touch.Enabled = true
		end
	end)
	-- Backstop: a stuck GuiService.MenuIsOpen locks all input. Try to clear it directly (no-op on
	-- clients without the setter; the real fix is dismissing the dialog above).
	pcall(function()
		game:GetService("GuiService"):SetMenuIsOpen(false)
	end)
end

local function hidePromptGuis()
	reEnableControls()
	-- Clear any .Modal button (sinks all input). The teleport-failure dialog is dismissed below by
	-- pressing its real button, never by hiding it (hiding strands GuiService.MenuIsOpen = true).
	disableModals()

	local tops = {}
	local roots = { CoreGui, LP:FindFirstChild("PlayerGui") }
	for _, root in ipairs(roots) do
		for _, d in ipairs(root:GetDescendants()) do
			if isPromptText(d) then
				local top = topOf(d, root)
				-- Never switch off Roblox's main UI, only the prompt container
				if top and top:IsA("ScreenGui") and top.Name ~= "RobloxGui" and top.Enabled and not tops[top] then
					tops[top] = true
				end
			end
		end
	end
	if next(tops) == nil then
		return
	end

	local totalFound, totalPressed, method = 0, 0, nil
	for top in pairs(tops) do
		local f, p, m = pressOk(top)
		totalFound += f
		totalPressed += p
		method = method or m
	end
	ctx.notify(
		"Teleport box",
		string.format("Dismiss buttons found: %d · pressed: %d%s", totalFound, totalPressed, method and (" (" .. method .. ")") or ""),
		3
	)

	-- Do NOT disable the dialog's ScreenGui: hiding it strands GuiService.MenuIsOpen = true, which
	-- locks movement and taps. Pressing its real dismiss button lets Roblox close it and clear the
	-- menu state itself. scanBlockers reports what is left.
	scanBlockers()
end

local OUR_GUI_NAME = "ModularUI_Gui"

local function underOurGui(obj)
	local cur = obj
	while cur do
		if cur.Name == OUR_GUI_NAME then
			return true
		end
		cur = cur.Parent
	end
	return false
end

-- A GuiButton with .Modal = true sinks ALL input to every other GUI and the touch thumbstick,
-- however small or invisible it is, so the screen looks clear yet nothing is tappable. Roblox's
-- teleport prompt uses one. Clear .Modal (and Active/Visible for the classic "Modal" button) on
-- every such button outside our own UI, saving state to restore when the join ends.
local modalSaved = {}

function disableModals()
	local roots = { CoreGui, LP:FindFirstChild("PlayerGui") }
	local foundName = nil
	for _, root in ipairs(roots) do
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("GuiButton") and (d.Modal or d.Name == "Modal") and not underOurGui(d) then
					if modalSaved[d] == nil then
						modalSaved[d] = { Active = d.Active, Visible = d.Visible, Modal = d.Modal }
						foundName = d.Name .. (d.Modal and " (.Modal)" or "")
					end
					pcall(function() d.Modal = false end)
					if d.Name == "Modal" then
						pcall(function() d.Active = false; d.Visible = false end)
					end
				end
			end
		end
	end
	if foundName then
		ctx.notify("Modal", "Cleared input-blocking button: " .. foundName, 3)
	end
end

-- Some teleport-failure prompts (e.g. GameFull) are a full-screen Active Frame such as
-- "promptOverlay" that swallows every tap and the mobile joystick. Neutralise any full-screen,
-- visible, Active GuiObject outside our own UI: clear Active so input passes through, and hide
-- obvious dim/overlay frames.
local overlaySaved = {}

function neutralizeOverlays()
	local cam = workspace.CurrentCamera
	local screen = (cam and cam.ViewportSize) or Vector2.new(1, 1)
	local roots = { CoreGui, LP:FindFirstChild("PlayerGui") }
	for _, root in ipairs(roots) do
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("GuiObject") and d.Visible and d.Active
					and d.AbsoluteSize.X >= screen.X * 0.85 and d.AbsoluteSize.Y >= screen.Y * 0.85
					and not underOurGui(d) then
					if overlaySaved[d] == nil then
						overlaySaved[d] = { Active = d.Active, Visible = d.Visible }
					end
					pcall(function() d.Active = false end)
					local n = string.lower(d.Name)
					if string.find(n, "overlay") or string.find(n, "shade") or string.find(n, "dim")
						or string.find(n, "background") or string.find(n, "blur") or string.find(n, "modal") then
						pcall(function() d.Visible = false end)
					end
				end
			end
		end
	end
end

local function restoreOverlays()
	for obj, s in pairs(overlaySaved) do
		pcall(function()
			obj.Active = s.Active
			obj.Visible = s.Visible
		end)
	end
	overlaySaved = {}
end

local function restorePromptGuis()
	for gui in pairs(hiddenGuis) do
		pcall(function()
			gui.Enabled = true
		end)
	end
	hiddenGuis = {}
	for btn, saved in pairs(modalSaved) do
		pcall(function()
			btn.Active = saved.Active
			btn.Visible = saved.Visible
			btn.Modal = saved.Modal
		end)
	end
	modalSaved = {}
	restoreOverlays()
	reEnableControls()
end

task.spawn(function()
	while promptRunning do
		if join.active then
			pcall(hidePromptGuis)
		elseif next(hiddenGuis) ~= nil or next(modalSaved) ~= nil or next(overlaySaved) ~= nil then
			pcall(restorePromptGuis)
		end
		task.wait(0.3)
	end
	pcall(restorePromptGuis)
end)

local POLL_DELAY = 0.75 -- seconds between server-list checks while waiting for a free slot

-- Looks up one server in the public list. Returns the entry, or nil and a short reason.
local function findServer(jobId)
	local list = fetchServers(100)
	if #list == 0 then
		return nil, "server list unavailable"
	end
	for _, s in ipairs(list) do
		if s.id == jobId then
			return s, "found"
		end
	end
	return nil, "not in the list"
end

local function joinServer(jobId)
	if ctx.mockServers then
		ctx.notify("Join (test)", "Would join " .. shortId(jobId), 2)
		return
	end
	jobId = tostring(jobId)
	if jobId == game.JobId then
		ctx.notify("Join", "You are already in this server.", 2)
		return
	end

	-- A new join replaces any loop that is still running
	join.gen += 1
	local gen = join.gen
	join.active = true
	join.target = jobId
	join.attempts = 0
	join.checks = 0
	join.lastReason = nil

	ctx.bubble.show("Joining " .. shortId(jobId), "Checking the server list…", cancelJoin)

	-- Only call TeleportToPlaceInstance when the server list shows a free slot. Calling it against a
	-- full server makes Roblox show its "Teleport Failed" box, which locks the screen until it is dismissed.
	task.spawn(function()
		while join.gen == gen do
			if game.JobId == jobId then
				join.active = false
				ctx.bubble.hide()
				return
			end

			join.checks += 1
			local server, why = findServer(jobId)
			if join.gen ~= gen then
				return
			end

			if not server then
				ctx.bubble.update(string.format("Checks: %d · %s, still waiting", join.checks, why))
			elseif server.playing >= server.maxPlayers then
				ctx.bubble.update(string.format("Checks: %d · full (%d/%d), waiting", join.checks, server.playing, server.maxPlayers))
			else
				join.attempts += 1
				join.failed = false
				ctx.bubble.update(string.format("Tries: %d · slot open (%d/%d)", join.attempts, server.playing, server.maxPlayers))

				local ok, err = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, jobId, LP)
				if not ok then
					join.failed = true
					join.lastReason = tostring(err)
				end

				-- Wait for this attempt to fail, or stop waiting after ATTEMPT_WAIT seconds
				local deadline = os.clock() + ATTEMPT_WAIT
				while join.gen == gen and not join.failed and os.clock() < deadline do
					task.wait(0.25)
				end
				if join.gen ~= gen then
					return
				end

				if join.failed then
					ctx.bubble.update(string.format("Tries: %d · last: %s", join.attempts, join.lastReason or "failed"))
					task.wait(RETRY_DELAY)
				end
			end

			task.wait(POLL_DELAY)
		end
	end)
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

local function rejoin()
	local TeleportService = game:GetService("TeleportService")
	if #Players:GetPlayers() <= 1 then
		TeleportService:Teleport(game.PlaceId, LP)
	else
		TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
	end
end

local function setFov(v)
	F.fov = v
	if workspace.CurrentCamera then
		workspace.CurrentCamera.FieldOfView = v
	end
end

local function setGravity(v)
	F.grav = v
	workspace.Gravity = v
end

local function setFlyVertical(dir)
	F.flyVertical = dir
end

-- Infinite jump
ctx.bind(UserInputService.JumpRequest, function()
	if S.infjump then
		local hum = getHumanoid()
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
end)

-- Click / tap teleport: gives the player a "Click TP" tool (works with touch: equip it, then tap).
local mouse = LP:GetMouse()
local clickTool

local function removeClickTool()
	if clickTool then
		clickTool:Destroy()
		clickTool = nil
	end
end

local function giveClickTool()
	removeClickTool()
	local backpack = LP:FindFirstChildOfClass("Backpack") or LP:WaitForChild("Backpack", 5)
	if not backpack then
		return
	end
	local tool = Instance.new("Tool")
	tool.Name = "Click TP"
	tool.ToolTip = "Equip, then tap the world to teleport"
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.Activated:Connect(function()
		local root = getRoot()
		local hit = mouse.Hit
		if root and hit then
			root.CFrame = CFrame.new(hit.Position + Vector3.new(0, 3, 0)) * (root.CFrame - root.CFrame.Position)
		end
	end)
	tool.Parent = backpack
	clickTool = tool
end

-- PC (mouse and keyboard) teleports on left click. Phones and tablets get the Click TP tool.
local UserInputService = game:GetService("UserInputService")
local function isPC()
	return UserInputService.MouseEnabled and UserInputService.KeyboardEnabled
end

local pcClickConn
local function startPcClick()
	if pcClickConn then
		return
	end
	pcClickConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or not S.clicktp then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		-- If a modifier key is saved, it must be held while clicking
		if ctx.cfg.clickKey then
			local kc = Enum.KeyCode[ctx.cfg.clickKey]
			if kc and not UserInputService:IsKeyDown(kc) then
				return
			end
		end
		local root = getRoot()
		local hit = mouse.Hit
		if root and hit then
			root.CFrame = CFrame.new(hit.Position + Vector3.new(0, 3, 0)) * (root.CFrame - root.CFrame.Position)
		end
	end)
end

local function stopPcClick()
	if pcClickConn then
		pcClickConn:Disconnect()
		pcClickConn = nil
	end
end

-- Asks for one keyboard key and saves it as the Click TP modifier. Esc clears it.
local function captureClickKey(onDone)
	ctx.notify("Click TP", "Press a key on your keyboard. Esc clears it.", 3)
	local conn
	conn = UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		conn:Disconnect()
		if input.KeyCode == Enum.KeyCode.Escape then
			ctx.cfg.clickKey = nil
		else
			ctx.cfg.clickKey = input.KeyCode.Name
		end
		ctx.config.autosave()
		if ctx.cfg.clickKey then
			ctx.notify("Click TP", "Hold " .. ctx.cfg.clickKey .. " and click to teleport.", 3)
		else
			ctx.notify("Click TP", "Key cleared. A plain click teleports.", 3)
		end
		if onDone then
			onDone()
		end
	end)
end

local function setClickTp(on)
	S.clicktp = on
	ctx.cfg.clicktp = on
	ctx.config.autosave()
	if on and isPC() then
		removeClickTool()
		startPcClick()
		ctx.notify("Click TP", "Click anywhere to teleport.", 3)
	elseif on then
		stopPcClick()
		giveClickTool()
		ctx.notify("Click TP", "Tool added to your backpack. Equip it, then tap.", 3)
	else
		stopPcClick()
		removeClickTool()
	end
end

ctx.bind(LP.CharacterAdded, function()
	if S.clicktp and not isPC() then
		task.wait(0.5)
		giveClickTool()
	end
end)
ctx.onCleanup(function()
	stopPcClick()
	removeClickTool()
end)

-- Turn PC click-to-teleport back on after a restart, if it was saved as on
if S.clicktp and isPC() then
	startPcClick()
end

-- Main loop for persistent humanoid / noclip state
ctx.bind(RunService.Stepped, function()
	local hum = getHumanoid()
	if hum then
		hum.WalkSpeed = F.ws
		hum.UseJumpPower = true -- games that use JumpHeight ignore JumpPower unless this is on
		hum.JumpPower = F.jp
	end
	if S.fly then
		local root, cam = getRoot(), workspace.CurrentCamera
		if root and hum and cam then
			local m = ensureFlyMovers(root, hum)
			-- Horizontal input is Humanoid.MoveDirection, relative to the camera's yaw. Looking up or
			-- down does not change height; height comes from the up/down input only.
			local vertical = flyVerticalInput(F.flyVertical)
			-- Forward and back follow where the camera points, including up and down (as in Infinite
			-- Yield). Left and right follow the camera's horizontal right. Height from the buttons is added on top.
			local look, right = cam.CFrame.LookVector, cam.CFrame.RightVector
			local flatLook = Vector3.new(look.X, 0, look.Z)
			flatLook = flatLook.Magnitude > 1e-3 and flatLook.Unit or Vector3.zero
			local flatRight = Vector3.new(right.X, 0, right.Z)
			flatRight = flatRight.Magnitude > 1e-3 and flatRight.Unit or Vector3.zero
			local md = hum.MoveDirection
			local fwd, side = md:Dot(flatLook), md:Dot(flatRight)
			local dir = look * fwd + flatRight * side
			m.velocity.Velocity = dir * F.flySpeed + Vector3.new(0, vertical * F.flySpeed, 0)
			-- Turning Animate off does not stop tracks that are already playing (such as the fall
			-- animation), so stop whatever is playing each frame while flying.
			if m.animator and m.animator.Parent then
				for _, track in m.animator:GetPlayingAnimationTracks() do
					track:Stop(0)
				end
			end
			-- The body tilts with the camera's full look direction, as in Infinite Yield. This only
			-- changes the body's tilt; movement and height above stay as they are.
			local look = cam.CFrame.LookVector
			if look.Magnitude > 1e-3 then
				local aim = CFrame.lookAt(root.Position, root.Position + look)
				m.gyro.CFrame = aim
				-- The gyro alone did not visibly tilt the body, so the root's orientation is also
				-- set directly each frame. Position stays where physics put it.
				root.CFrame = aim
			end
		end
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

-- Reset walk speed and jump power to Roblox defaults and save them
local function resetMovement()
	F.ws = 16
	F.jp = 50
	ctx.cfg.ws = 16
	ctx.cfg.jp = 50
	ctx.config.autosave()
end

-- Friends and presence need the executor's HTTP request function. The endpoints are not
-- verified on every executor, so every call fails soft and returns an empty list.
local HttpService = game:GetService("HttpService")

local function httpJson(opts)
	local req = request or http_request or (syn and syn.request)
	if not req then
		return nil, "no request function"
	end
	local ok, res = pcall(req, opts)
	if not ok or not res then
		return nil, "request failed"
	end
	local body = res.Body or res.body
	if not body then
		return nil, "empty response"
	end
	local okJ, data = pcall(HttpService.JSONDecode, HttpService, body)
	if not okJ then
		return nil, "bad json"
	end
	return data
end

local function fetchFriends()
	local data, err = httpJson({
		Url = "https://friends.roblox.com/v1/users/" .. tostring(LP.UserId) .. "/friends?limit=100",
		Method = "GET",
	})
	if not data or type(data.data) ~= "table" then
		return {}, err or "no list"
	end
	local out = {}
	for _, f in ipairs(data.data) do
		out[#out + 1] = { id = f.id, name = f.name, displayName = f.displayName or f.name }
	end
	return out
end

-- Returns a table keyed by userId. userPresenceType 2 means in a game.
local function friendPresence(ids)
	local out = {}
	if #ids == 0 then
		return out
	end
	local data = httpJson({
		Url = "https://presence.roblox.com/v1/presence/users",
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode({ userIds = ids }),
	})
	if data and type(data.userPresences) == "table" then
		for _, p in ipairs(data.userPresences) do
			out[p.userId] = p
		end
	end
	return out
end

local function joinFriend(p)
	if not p or p.userPresenceType ~= 2 or not p.gameId or not p.placeId then
		ctx.notify("Friends", "That friend is not in a joinable game.", 2)
		return
	end
	if tostring(p.gameId) == game.JobId then
		ctx.notify("Friends", "You are already in their server.", 2)
		return
	end
	local ok, err = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, p.placeId, p.gameId, LP)
	if not ok then
		ctx.notify("Friends", "Teleport failed: " .. tostring(err), 3)
	end
end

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
	isViewing = isViewing,
	setClickTp = setClickTp,
	captureClickKey = captureClickKey,
	setFly = setFly,
	setNoclip = setNoclip,
	setInfJump = setInfJump,
	rejoin = rejoin,
	setFov = setFov,
	setGravity = setGravity,
	setFlyVertical = setFlyVertical,
	resetMovement = resetMovement,
	fetchFriends = fetchFriends,
	friendPresence = friendPresence,
	joinFriend = joinFriend,
}

ctx.S = S
ctx.F = F
ctx.features = Features
return Features

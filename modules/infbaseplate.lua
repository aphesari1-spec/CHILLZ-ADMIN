-- Infinite baseplate: endless anchored floor tiles that follow your character.
-- The floor height is measured while you are grounded, then kept. Reanimate does not move it:
-- the floor search ignores every character model (the visible reanimate copy and the real
-- puppet body included), so neither can be mistaken for the floor.
local ctx = ...
assert(type(ctx) == "table", "modules/infbaseplate.lua expected context table")

local Players = ctx.services.Players
local RunService = game:GetService("RunService")
local LP = ctx.LP

local TILE = 2000 -- studs per tile side
local THICK = 4 -- tile thickness
local REFRESH = 0.5 -- seconds between tile placement checks
local RANGE = 1 -- tiles in each direction: a 3x3 grid around the player
local MEASURE_DEPTH = 500 -- studs below the root searched for the floor

local STYLES = {
	Normal = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(163, 162, 165), Transparency = 0 },
	Glass = { Material = Enum.Material.Glass, Color = Color3.fromRGB(200, 225, 255), Transparency = 0.55 },
	Invisible = { Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(163, 162, 165), Transparency = 1 },
}
local STYLE_ORDER = { "Normal", "Glass", "Invisible" }

local state = {
	enabled = false,
	folder = nil,
	tiles = {},
	top = nil, -- floor height the tile tops sit on; nil until measured while grounded
	gen = 0, -- bumped to stop an old loop
	style = "Normal",
	jumpConn = nil, -- Heartbeat watch that raises the floor at the top of each jump
}

local M = {}

local function applyStyle(tile)
	local st = STYLES[state.style] or STYLES.Normal
	tile.Material = st.Material
	tile.Color = st.Color
	tile.Transparency = st.Transparency
end

-- True while a reanimate copy exists in the world.
local function reanimActive()
	return workspace:FindFirstChild("Reanimation") ~= nil
end

-- Floor height under a root. Every character model (real puppet, reanimate copy, other players)
-- and our own tiles are excluded, so no body can be read as the floor.
local function floorHeight(root)
	local ignore = { root.Parent }
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and (child.Name == "Reanimation" or child:FindFirstChildOfClass("Humanoid")) then
			table.insert(ignore, child)
		end
	end
	for _, plr in Players:GetPlayers() do
		if plr.Character then
			table.insert(ignore, plr.Character)
		end
	end
	if state.folder then
		table.insert(ignore, state.folder)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -MEASURE_DEPTH, 0), params)
	return hit and hit.Position.Y or nil
end

-- Only measure the floor when the body is on it, not mid-jump, falling or ragdolled.
local function isGrounded(hum)
	if not hum then
		return false
	end
	local st = hum:GetState()
	return st ~= Enum.HumanoidStateType.Freefall
		and st ~= Enum.HumanoidStateType.Jumping
		and st ~= Enum.HumanoidStateType.FallingDown
		and st ~= Enum.HumanoidStateType.Ragdoll
end

-- Moves existing tiles to a new floor height. X and Z stay as they are.
local function setTop(y)
	state.top = y
	for _, tile in pairs(state.tiles) do
		if tile.Parent then
			tile.Position = Vector3.new(tile.Position.X, y - THICK / 2, tile.Position.Z)
		end
	end
end

local function spawnTiles(root)
	if not state.folder or not state.folder.Parent or not state.top then
		return
	end
	local cx = math.floor(root.Position.X / TILE)
	local cz = math.floor(root.Position.Z / TILE)
	for dx = -RANGE, RANGE do
		for dz = -RANGE, RANGE do
			local ix, iz = cx + dx, cz + dz
			local key = ix .. "," .. iz
			local tile = state.tiles[key]
			if not tile or not tile.Parent then
				tile = Instance.new("Part")
				tile.Name = "CHILLZ_Baseplate"
				tile.Size = Vector3.new(TILE, THICK, TILE)
				tile.Anchored = true
				tile.CanCollide = true
				applyStyle(tile)
				-- Center the tile so its top face sits on the floor height
				tile.Position = Vector3.new((ix + 0.5) * TILE, state.top - THICK / 2, (iz + 0.5) * TILE)
				tile.Parent = state.folder
				state.tiles[key] = tile
			end
		end
	end
end

-- The body you are moving: the reanimate copy while reanimated, otherwise your character.
local function activeBody()
	local R = ctx.reanim
	if R and R.is_reanimated and R.get_clone then
		local okR, on = pcall(R.is_reanimated)
		local clone = okR and on and R.get_clone(LP)
		local r = clone and clone:FindFirstChild("HumanoidRootPart")
		if r then
			return r, clone:FindFirstChildOfClass("Humanoid"), clone
		end
	end
	local c = LP.Character
	return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid"), c
end

-- Distance from the root's center down to the soles of the feet.
local function feetDepth(root, hum, char)
	if hum and hum.RigType == Enum.HumanoidRigType.R15 then
		return hum.HipHeight + root.Size.Y / 2
	end
	local leg = char and (char:FindFirstChild("Left Leg") or char:FindFirstChild("Right Leg"))
	return root.Size.Y / 2 + (leg and leg.Size.Y or 2)
end

local function jumpRaiseOn()
	return ctx.cfg.infbaseplateJump ~= false
end

-- At the top of each jump, lift the floor to just under your feet. Only while jumping: not when
-- flying or being flung, and never lower (use "Lower to ground" for that).
local function watchJumps()
	local rising = false
	return RunService.Heartbeat:Connect(function()
		if not (state.enabled and state.top and jumpRaiseOn()) or (ctx.S and ctx.S.fly) then
			rising = false
			return
		end
		local root, hum, char = activeBody()
		if not root then return end
		local vy = root.AssemblyLinearVelocity.Y
		if vy > 4 then
			local st = hum and hum:GetState()
			if st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall then
				rising = true
			end
		elseif rising and vy <= 0 then
			rising = false
			local feet = root.Position.Y - feetDepth(root, hum, char)
			if feet > state.top + 0.3 and feet - state.top < 100 then
				setTop(feet - 0.05)
				spawnTiles(root)
			end
		end
	end)
end

local function stop()
	state.gen += 1
	state.enabled = false
	if state.jumpConn then
		state.jumpConn:Disconnect()
		state.jumpConn = nil
	end
	if state.folder then
		pcall(function()
			state.folder:Destroy()
		end)
	end
	state.folder = nil
	state.tiles = {}
	state.top = nil
end

local function start()
	stop()
	local folder = Instance.new("Folder")
	folder.Name = "CHILLZ_Baseplates"
	folder.Parent = workspace
	state.folder = folder
	state.enabled = true
	state.gen += 1
	local gen = state.gen
	state.jumpConn = watchJumps()

	task.spawn(function()
		while gen == state.gen and state.folder and state.folder.Parent do
			local char = LP.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if root and hum then
				if not state.top and isGrounded(hum) then
					local y = floorHeight(root)
					if y then
						setTop(y - 0.05)
					end
				end
				spawnTiles(root)
			end
			task.wait(REFRESH)
		end
	end)
	return true
end

-- A respawn can land on a different floor, so measure again. Turning reanimate on or off
-- swaps the character too; that is not a respawn, so the floor height is kept.
ctx.bind(LP.CharacterAdded, function()
	if not state.enabled then return end
	if reanimActive() then return end
	local savedTop = state.top
	start()
	if savedTop and not state.top then
		setTop(savedTop)
		local char = LP.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root then
			spawnTiles(root)
		end
	end
end)

function M.set(on)
	if on then
		start()
	else
		stop()
	end
	ctx.cfg.infbaseplate = state.enabled
	ctx.config.autosave()
	return state.enabled
end

function M.get()
	return state.enabled
end

function M.getJumpRaise()
	return jumpRaiseOn()
end

function M.setJumpRaise(on)
	ctx.cfg.infbaseplateJump = on
	ctx.config.autosave()
end

-- Puts the floor back on the ground below you (undoes any raising from jumps).
function M.lowerToGround()
	if not state.enabled then
		ctx.notify("Baseplate", "Turn the baseplate on first", 2)
		return
	end
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local y = root and floorHeight(root)
	if y then
		setTop(y - 0.05)
		spawnTiles(root)
		ctx.notify("Baseplate", "Back on the ground", 2)
	else
		ctx.notify("Baseplate", "No ground below you to go back to", 2)
	end
end

function M.styleNames()
	return table.clone(STYLE_ORDER)
end

function M.getStyle()
	return state.style
end

-- Changes the look of tiles that already exist, as well as new ones.
function M.setStyle(name)
	if not STYLES[name] then
		return
	end
	state.style = name
	ctx.cfg.infbaseplateStyle = name
	ctx.config.autosave()
	for _, tile in pairs(state.tiles) do
		if tile.Parent then
			applyStyle(tile)
		end
	end
end

-- Restore the saved settings. Tiles start once the character exists (the loop waits for it).
if STYLES[ctx.cfg.infbaseplateStyle] then
	state.style = ctx.cfg.infbaseplateStyle
end
if ctx.cfg.infbaseplate then
	task.spawn(start)
end

ctx.onCleanup(stop)
ctx.infbaseplate = M
return M

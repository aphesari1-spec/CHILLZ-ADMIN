-- Infinite baseplate: endless anchored floor tiles that follow your character.
local ctx = ...
assert(type(ctx) == "table", "modules/infbaseplate.lua expected context table")

local LP = ctx.LP

local TILE = 2000 -- studs per tile side
local THICK = 4 -- tile thickness
local REFRESH = 2 -- seconds between tile checks
local RANGE = 1 -- tiles in each direction: a 3x3 grid around the player

-- Looks for the floor. Invisible tiles keep CanCollide, so you still stand on them.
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
	top = nil, -- floor height the tiles sit on, measured once per character
	gen = 0, -- bumped to stop an old loop
	style = "Normal",
}

local M = {}

local function applyStyle(tile)
	local st = STYLES[state.style] or STYLES.Normal
	tile.Material = st.Material
	tile.Color = st.Color
	tile.Transparency = st.Transparency
end

local function rootPart()
	local char = LP.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Floor height directly under the root. The character and our own tiles are ignored.
local function floorY(root)
	local ignore = { root.Parent }
	if state.folder then
		ignore[#ignore + 1] = state.folder
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -2000, 0), params)
	return hit and hit.Position.Y or nil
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
			if not state.tiles[key] then
				local tile = Instance.new("Part")
				tile.Name = "CHILLZ_Baseplate"
				tile.Size = Vector3.new(TILE, THICK, TILE)
				tile.Anchored = true
				tile.CanCollide = true
				applyStyle(tile)
				-- Center the tile so its top face sits on the measured floor
				tile.Position = Vector3.new((ix + 0.5) * TILE, state.top - THICK / 2, (iz + 0.5) * TILE)
				tile.Parent = state.folder
				state.tiles[key] = tile
			end
		end
	end
end

local function stop()
	state.gen += 1
	state.enabled = false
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

	task.spawn(function()
		while gen == state.gen and state.folder and state.folder.Parent do
			local root = rootPart()
			if root then
				if not state.top then
					local y = floorY(root)
					if y then
						state.top = y - 0.05
					end
				end
				spawnTiles(root)
			end
			task.wait(REFRESH)
		end
	end)
	return true
end

-- Respawning can put you on a different floor, so measure again.
ctx.bind(LP.CharacterAdded, function()
	if state.enabled then
		start()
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

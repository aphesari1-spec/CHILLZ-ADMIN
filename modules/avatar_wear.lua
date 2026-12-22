-- Avatar wear: client-only, local-only avatar try-on by username (clones a HumanoidDescription
-- onto your own character model purely for your own screen). Also contains a Catalog-Avatar-
-- Creator-only "wear through catalog" path that is inert outside that one specific experience.
-- Vendored verbatim, no changes needed. Loaded by modules/avatar.lua.
return function(env)
local _nvAny = env._nvAny
local _nvL = env._nvL
local createInstance = env.createInstance
local saveSettings = env.saveSettings
	local vars = {}
	local function say(text)
		if type(_nvL.notify) == "function" then pcall(_nvL.notify, "Char", tostring(text), 4) end
	end
	local ok, err = pcall(function()
		vars.ui = {}
		vars.WearButton = {Active = true, Visible = true}
		vars.Status = setmetatable({}, {__newindex = function(t, k, v)
			rawset(t, k, v)
			if k == "Text" and type(v) == "string" and string.sub(v, 1, 3) == "[!]" then say(string.gsub(v, "^%[!%]%s*", "")) end
		end})
		vars.stopPlayerSelection = function() end
		vars.updateWearButtonState = function() end
		vars.clearDiagnostics = function() end
		vars.showDiagnostics = function(summary) say(string.gsub(tostring(summary or "Could not wear that avatar."), "^%[!%]%s*", "")) end
		vars.getService = function(name)	local ok, service = pcall(function()
				local s = game:GetService(name)
				return (type(cloneref) == "function") and cloneref(s) or s
			end)
			return ok and service or game:GetService(name)
		end

		vars.UI_FONT_FAMILY = "rbxasset://fonts/families/BuilderExtended.json"

		vars.UI_WEIGHT = Enum.FontWeight.SemiBold

		vars.Players = vars.getService("Players")

		vars.HttpService = vars.getService("HttpService")

		vars.UserInputService = vars.getService("UserInputService")

		vars.RunService = vars.getService("RunService")

		vars.ContentProvider = vars.getService("ContentProvider")

		vars.TweenService = vars.getService("TweenService")

		vars.Workspace = vars.getService("Workspace")

		vars.CoreGui = vars.getService("CoreGui")

		vars.InsertService = vars.getService("InsertService")

		vars.StarterGui = vars.getService("StarterGui")

		vars.ReplicatedStorage = vars.getService("ReplicatedStorage")

		vars.IS_CATALOG_AVATAR_CREATOR = (game.PlaceId == 7041939546)

		vars.CATALOG_EVENTS = vars.ReplicatedStorage:FindFirstChild("Events")

		vars.CATALOG_GUI_REMOTE = vars.CATALOG_EVENTS and vars.CATALOG_EVENTS:FindFirstChild("CatalogGuiRemote")

		vars.SAVED_OUTFITS_REMOTE = vars.CATALOG_EVENTS and vars.CATALOG_EVENTS:FindFirstChild("SavedOutfitsRemote")

		vars.LocalPlayer = vars.Players.LocalPlayer

		if not vars.LocalPlayer then
			error("LocalPlayer was not available.")
		end

		vars.FOLDER_NAME = "Novoline"

		vars.FILE_PATH = vars.FOLDER_NAME .. "/SavedAvatars.json"

		vars.AVATARS_FOLDER = "Avatars"

		vars.AVATAR_FILE_PREFIX = "Avatar"

		vars.AVATAR_FILE_EXTENSION = ".ava"

		vars.SCREEN_GUI_NAME = "NovolineCharUnused"

		vars.uiFont = function(weight)
			local ok, font = pcall(function()
				return Font.new(vars.UI_FONT_FAMILY, weight or Enum.FontWeight.Regular)
			end)
			if ok then return font end
			return Font.new(Enum.Font.Gotham, weight or Enum.FontWeight.Regular)
		end

		vars.runtimeConnections = {}

		vars.scriptAlive = true

		vars.tryOnActive = false

		vars.localTryOnModel = nil

		vars.hiddenCharacterParts = {}

		vars.hiddenCharacterDecals = {}

		vars.localTryOnConnections = {}

		vars.localTryOnRootPart = nil

		vars.localTryOnGroundOffset = Vector3.zero

		vars.localTryOnGroundOffsetValid = false

		vars.localTryOnNeutralCloneFeetRootOffsetY = nil

		vars.localTryOnSwimOffset = Vector3.zero

		vars.currentVerticalOffset = Vector3.zero

		vars.localTryOnSeatedHipOffsetLocal = Vector3.zero

		vars.localTryOnSeatedHipOffsetValid = false

		vars.localTryOnSeatTransitionActive = false

		vars.localTryOnSeatTransitionStartLocal = Vector3.zero

		vars.localTryOnSeatTransitionStartedAt = 0

		vars.localTryOnSwimTransitionActive = false

		vars.localTryOnSwimTransitionStart = Vector3.zero

		vars.localTryOnSwimTransitionStartedAt = 0

		vars.localTryOnLastSwimming = false

		vars.localTryOnSeatPart = nil

		vars.localTryOnPositionMode = "Ground"

		vars.localTryOnSeatCalibrationPending = false

		vars.localTryOnSeatCalibrationToken = 0

		vars.localTryOnGroundCalibrationFrames = 0

		vars.localTryOnHiddenInFirstPerson = false

		vars.localTryOnBuilding = false

		vars.localTryOnBuildId = 0

		vars.localTryOnMissingRecoveryPending = false

		vars.localTryOnCollisionParts = {}

		vars.placeholderMode = false

		vars.placeholderR6Active = false

		vars.placeholderR6Building = false

		vars.placeholderR6Backup = nil

		vars.deathConnection = nil

		vars.characterAddedConnection = nil

		vars.searchDebounceThread = nil

		vars.activeCloneTracks = {}

		vars.activeCloneStopConnections = {}

		vars.activeCloneEmoteAnimations = {}

		vars.activeEmotePlayerTrack = nil

		vars.animPlayedConnection = nil

		vars.emoteAssetAnimationCache = {}

		vars.parseAssetId = function(val)	if not val then return nil end
			if type(val) == "number" then return val > 0 and val or nil end
			local digits = string.match(tostring(val), "%d+")
			return digits and tonumber(digits) or nil
		end

		vars.cloneEmoteTable = function(emotes)	local copy = {}
			if type(emotes) ~= "table" then return copy end
			for name, ids in emotes do
				if type(name) == "string" and type(ids) == "table" then
					local idList = {}
					for _, assetId in ids do
						local parsed = vars.parseAssetId(assetId)
						if parsed then idList[#idList + 1] = parsed end
					end
					if #idList > 0 then copy[name] = idList end
				end
			end
			return copy
		end

		vars.BLUE_NORMAL = Color3.fromRGB(25, 115, 230)

		vars.BLUE_HOVER = Color3.fromRGB(45, 135, 255)

		vars.GREEN_NORMAL = Color3.fromRGB(35, 175, 80)

		vars.GREEN_HOVER = Color3.fromRGB(50, 200, 95)

		vars.R6_DEFAULTS = {
			Idle = "rbxassetid://180435571",
			Walk = "rbxassetid://180426354",
			Run = "rbxassetid://180426354",
			Jump = "rbxassetid://125750702",
			Fall = "rbxassetid://180436148",
			Climb = "rbxassetid://180436334",
			Swim = "rbxassetid://180426354",
			SwimIdle = "rbxassetid://180435571",
			Sit = "rbxassetid://178130996"
		}

		vars.R15_DEFAULTS = {
			Idle = "rbxassetid://507766388",
			Walk = "rbxassetid://913403211",
			Run = "rbxassetid://913384386",
			Jump = "rbxassetid://507765000",
			Fall = "rbxassetid://507767968",
			Climb = "rbxassetid://507765644",
			Swim = "rbxassetid://913389285",
			SwimIdle = "rbxassetid://507785072",
			Sit = "rbxassetid://507768133"
		}

		vars.R6_EMOTE_LIBRARY = {
			wave = { "rbxassetid://128777973" },
			point = { "rbxassetid://128853357" },
			dance = {
				"rbxassetid://182435998",
				"rbxassetid://182491037",
				"rbxassetid://182491065"
			},
			dance1 = {
				"rbxassetid://182435998",
				"rbxassetid://182491037",
				"rbxassetid://182491065"
			},
			dance2 = {
				"rbxassetid://182436842",
				"rbxassetid://182491248",
				"rbxassetid://182491277"
			},
			dance3 = {
				"rbxassetid://182436935",
				"rbxassetid://182491368",
				"rbxassetid://182491423"
			},
			laugh = { "rbxassetid://129423131" },
			cheer = { "rbxassetid://129423030" }
		}

		vars.R6_EMOTE_LOOPED = {
			wave = false,
			point = false,
			dance = true,
			dance1 = true,
			dance2 = true,
			dance3 = true,
			laugh = false,
			cheer = false
		}

		vars.PLAYER_LEGACY_EMOTE_IDS = {
			["507770239"] = "wave",
			["507770453"] = "point",
			["507771019"] = "dance",
			["507771955"] = "dance",
			["507772104"] = "dance",
			["507776043"] = "dance2",
			["507776720"] = "dance2",
			["507776879"] = "dance2",
			["507777268"] = "dance3",
			["507777451"] = "dance3",
			["507777623"] = "dance3",
			["507770818"] = "laugh",
			["507770677"] = "cheer",
		}

		for emoteName, assetList in vars.R6_EMOTE_LIBRARY do
			for _, assetId in assetList do
				local parsed = vars.parseAssetId(assetId)
				if parsed then vars.PLAYER_LEGACY_EMOTE_IDS[tostring(parsed)] = emoteName end
			end
		end

		vars.previewQueue = {}

		vars.previewQueueRunning = false

		vars.previewQueueGeneration = 0

		vars.previewStates = {}

		vars.previewModelCache = {}

		vars.previewCacheOrder = {}

		vars.PREVIEW_CACHE_LIMIT = 24

		vars.getPreviewCacheKey = function(data)	if not data then return nil end
			local stableId = data.Signature or data.FileName or data.UserId or data.Name
			if stableId ~= nil then
				return tostring(stableId) .. "|" .. tostring(data.RigType)
			end
			local ok, encoded = pcall(function()
				return vars.HttpService:JSONEncode({
					Properties = data.Properties,
					RigType = tostring(data.RigType)
				})
			end)
			if ok and encoded then return encoded end
			return tostring(data)
		end

		vars.clearPreviewModelCache = function()	for key, model in vars.previewModelCache do
				pcall(function() if model then model:Destroy() end end)
				vars.previewModelCache[key] = nil
			end
			table.clear(vars.previewCacheOrder)
		end

		vars.touchPreviewCache = function(key)	for i = #vars.previewCacheOrder, 1, -1 do
				if vars.previewCacheOrder[i] == key then table.remove(vars.previewCacheOrder, i) end
			end
			table.insert(vars.previewCacheOrder, key)
			while #vars.previewCacheOrder > vars.PREVIEW_CACHE_LIMIT do
				local oldKey = table.remove(vars.previewCacheOrder, 1)
				local oldModel = vars.previewModelCache[oldKey]
				vars.previewModelCache[oldKey] = nil
				pcall(function() if oldModel then oldModel:Destroy() end end)
			end
		end

		vars.wire = function(signal, callback)	local connection = signal:Connect(callback)
			vars.runtimeConnections[#vars.runtimeConnections + 1] = connection
			return connection
		end

		vars.disconnectConnection = function(connection)	if connection then
				pcall(function()
					if connection.Connected then connection:Disconnect() end
				end)
			end
		end

		vars.setLocalTryOnConnection = function(name, signal, callback)	vars.disconnectConnection(vars.localTryOnConnections[name])
			if signal and callback then
				vars.localTryOnConnections[name] = signal:Connect(callback)
			else
				vars.localTryOnConnections[name] = nil
			end
			return vars.localTryOnConnections[name]
		end

		vars.disconnectLocalTryOnConnections = function()	for name, connection in vars.localTryOnConnections do
				vars.disconnectConnection(connection)
				vars.localTryOnConnections[name] = nil
			end
			table.clear(vars.localTryOnCollisionParts)
		end

		vars.resetLocalTryOnState = function()	vars.localTryOnRootPart = nil
			vars.localTryOnGroundOffset = Vector3.zero
			vars.localTryOnGroundOffsetValid = false
			vars.localTryOnNeutralCloneFeetRootOffsetY = nil
			vars.localTryOnSwimOffset = Vector3.zero
			vars.currentVerticalOffset = Vector3.zero
			vars.localTryOnSeatedHipOffsetLocal = Vector3.zero
			vars.localTryOnSeatedHipOffsetValid = false
			vars.localTryOnSeatTransitionActive = false
			vars.localTryOnSeatTransitionStartLocal = Vector3.zero
			vars.localTryOnSeatTransitionStartedAt = 0
			vars.localTryOnSwimTransitionActive = false
			vars.localTryOnSwimTransitionStart = Vector3.zero
			vars.localTryOnSwimTransitionStartedAt = 0
			vars.localTryOnLastSwimming = false
			vars.localTryOnSeatPart = nil
			vars.localTryOnPositionMode = "Ground"
			vars.localTryOnSeatCalibrationPending = false
			vars.localTryOnSeatCalibrationToken = vars.localTryOnSeatCalibrationToken + 1
			vars.localTryOnGroundCalibrationFrames = 0
			vars.localTryOnHiddenInFirstPerson = false
		end

		vars.vector3FromSaved = function(value, fallback)	if typeof(value) == "Vector3" then return value end
			if type(value) == "table" then
				return Vector3.new(
					tonumber(value.X or value.x) or fallback.X,
					tonumber(value.Y or value.y) or fallback.Y,
					tonumber(value.Z or value.z) or fallback.Z
				)
			end
			return fallback
		end

		vars.getEnumRigType = function(value)	if typeof(value) == "EnumItem" then return value end
			local text = tostring(value or "")
			if text:find("R6") then return Enum.HumanoidRigType.R6 end
			return Enum.HumanoidRigType.R15
		end

		vars.stopAllCloneTracks = function(fadeTime)	for _, stoppedConnection in vars.activeCloneStopConnections do
				vars.disconnectConnection(stoppedConnection)
			end
			table.clear(vars.activeCloneStopConnections)

			for playerTrack, cloneTrack in vars.activeCloneTracks do
				pcall(function() cloneTrack:Stop(fadeTime or 0.05) end)
				local animation = vars.activeCloneEmoteAnimations[playerTrack]
				if animation then pcall(function() animation:Destroy() end) end
				vars.activeCloneEmoteAnimations[playerTrack] = nil
			end
			table.clear(vars.activeCloneTracks)
			table.clear(vars.activeCloneEmoteAnimations)
			vars.activeEmotePlayerTrack = nil
		end

		vars.cleanupAnimationSync = function()	vars.stopAllCloneTracks()
			vars.disconnectConnection(vars.animPlayedConnection)
			vars.animPlayedConnection = nil
		end

		vars.cleanup = function()	vars.scriptAlive = false
			if vars.ui and vars.stopPlayerSelection then pcall(vars.stopPlayerSelection) end
			vars.localTryOnBuildId = vars.localTryOnBuildId + 1
			vars.localTryOnBuilding = false
			vars.tryOnActive = false
			vars.cleanupAnimationSync()

			if vars.searchDebounceThread then
				task.cancel(vars.searchDebounceThread)
				vars.searchDebounceThread = nil
			end

			vars.previewQueueGeneration = vars.previewQueueGeneration + 1
			vars.clearPreviewModelCache()
			table.clear(vars.previewQueue)
			table.clear(vars.previewStates)
			vars.previewQueueRunning = false

			vars.disconnectConnection(vars.deathConnection)
			vars.deathConnection = nil
			vars.disconnectConnection(vars.characterAddedConnection)
			vars.characterAddedConnection = nil
			vars.disconnectLocalTryOnConnections()

			pcall(function() if vars.localTryOnModel then vars.localTryOnModel:Destroy() end end)
			vars.localTryOnModel = nil
			vars.resetLocalTryOnState()

			for part, oldTransparency in vars.hiddenCharacterParts do
				pcall(function()
					if part and part.Parent then
						part.LocalTransparencyModifier = oldTransparency
					end
				end)
			end
			table.clear(vars.hiddenCharacterParts)

			for decal, oldTransparency in vars.hiddenCharacterDecals do
				pcall(function()
					if decal and decal.Parent then
						decal.Transparency = oldTransparency
					end
				end)
			end
			table.clear(vars.hiddenCharacterDecals)

			for _, connection in vars.runtimeConnections do
				vars.disconnectConnection(connection)
			end
			table.clear(vars.runtimeConnections)

			pcall(function()
				local roots = {}
				if type(gethui) == "function" then table.insert(roots, gethui()) end
				table.insert(roots, vars.CoreGui)
				if vars.LocalPlayer then table.insert(roots, vars.LocalPlayer:FindFirstChildOfClass("PlayerGui")) end
				for _, root in roots do
					if root then
						local screenUi = root:FindFirstChild(vars.SCREEN_GUI_NAME)
						if screenUi then screenUi:Destroy() end
					end
				end
			end)

			pcall(function()
				if type(getgenv) == "function" and getgenv().__NovolineCharCleanup == vars.cleanup then
					getgenv().__NovolineCharCleanup = nil
				end
			end)
		end

		pcall(function()
			if type(getgenv) == "function" and type(getgenv().__NovolineCharCleanup) == "function" then
				pcall(getgenv().__NovolineCharCleanup)
			end
		end)

		vars.cleanup()

		vars.scriptAlive = true

		pcall(function()
			if type(getgenv) == "function" then
				getgenv().__NovolineCharCleanup = vars.cleanup
			end
		end)

		vars.mainCamera = vars.Workspace.CurrentCamera

		vars.viewportSize = vars.mainCamera and vars.mainCamera.ViewportSize or Vector2.new(1024, 768)

		vars.mainWidth = 500

		vars.mainHeight = 400

		vars.minimizedWidth = 180

		vars.COLORS = {
			Background = Color3.fromRGB(9, 9, 10),
			Surface = Color3.fromRGB(15, 15, 17),
			Surface2 = Color3.fromRGB(21, 21, 23),
			Surface3 = Color3.fromRGB(28, 28, 31),
			Border = Color3.fromRGB(58, 58, 62),
			Text = Color3.fromRGB(242, 242, 242),
			Muted = Color3.fromRGB(145, 145, 150),
			Accent = Color3.fromRGB(205, 205, 210),
			AccentHover = Color3.fromRGB(190, 190, 190),
			Accent2 = Color3.fromRGB(105, 105, 110),
			Success = Color3.fromRGB(82, 130, 120),
			SuccessHover = Color3.fromRGB(105, 170, 142),
			Danger = Color3.fromRGB(225, 65, 80),
			DangerHover = Color3.fromRGB(245, 82, 98),
		}

		vars.SEATED_TRY_ON_BLOCK_MESSAGE = "Please wear avatars while standing still. Cannot wear avatars while sitting at the moment because of the avatar placement glitch similar to wearing while flying and wearing while doing a forward/backward swim. The bug/glitch is under maintenance and is fixing right away. Thank you for understanding.\n\nKnightingale."

		vars.isCharacterCurrentlySitting = function(character, humanoid)	humanoid = humanoid or (character and character:FindFirstChildOfClass("Humanoid"))
			if not humanoid then return false end

			local state = humanoid:GetState()
			return humanoid.Sit
				or humanoid.SeatPart ~= nil
				or state == Enum.HumanoidStateType.Seated
		end

		vars.showSeatedTryOnBlocked = function()	vars.showDiagnostics("[!] Cannot wear avatars while sitting.", vars.SEATED_TRY_ON_BLOCK_MESSAGE)
		end

		vars.accessoryPropertyNames = {
			"HatAccessory", "HairAccessory", "FaceAccessory", "NeckAccessory",
			"ShouldersAccessory", "FrontAccessory", "BackAccessory", "WaistAccessory",
			"JacketAccessory", "ShortsAccessory", "SweaterAccessory", "TShirtAccessory",
			"PantsAccessory", "ShoesAccessory", "DressSkirtAccessory", "EyelashAccessory",
			"EyebrowAccessory", "MoodAccessory"
		}

		vars.rgbForSave = function(color)
			if not color then return {r = 255, g = 255, b = 255} end
			return {
				r = math.floor(color.R * 255 + 0.5),
				g = math.floor(color.G * 255 + 0.5),
				b = math.floor(color.B * 255 + 0.5)
			}
		end

		vars.vectorForSave = function(value, fallback)
			fallback = fallback or Vector3.zero
			if typeof(value) == "Vector3" then
				return {X = value.X, Y = value.Y, Z = value.Z}
			end
			if type(value) == "table" then
				return {
					X = tonumber(value.X or value.x) or fallback.X,
					Y = tonumber(value.Y or value.y) or fallback.Y,
					Z = tonumber(value.Z or value.z) or fallback.Z
				}
			end
			return {X = fallback.X, Y = fallback.Y, Z = fallback.Z}
		end

		vars.getSavedHeadShape = function(desc)
			local shape = ""
			pcall(function()
				for _, child in desc:GetChildren() do
					if child:IsA("BodyPartDescription") and child.BodyPart == Enum.BodyPart.Head then
						local value = tostring(child.HeadShape or "")
						if value ~= "" then shape = value; break end
					end
				end
			end)
			return shape
		end

		vars.getSavedMakeups = function(desc)
			local result, seen = {}, {}
			local function addMakeup(makeup)
				if not makeup then return end
				local assetId = tonumber(makeup.AssetId)
				if not assetId or assetId <= 0 then return end
				local makeupType = makeup.MakeupType
				local typeName = makeupType and makeupType.Name or tostring(makeupType or "")
				local order = tonumber(makeup.Order) or 1
				local key = tostring(assetId) .. "|" .. typeName .. "|" .. tostring(order)
				if seen[key] then return end
				seen[key] = true
				result[#result + 1] = {Order = order, AssetId = assetId, MakeupType = typeName}
			end
			pcall(function()
				for _, child in desc:GetChildren() do
					if child:IsA("MakeupDescription") then addMakeup(child) end
				end
			end)
			pcall(function()
				if #result == 0 and type(desc.GetMakeups) == "function" then
					for _, makeup in desc:GetMakeups() do addMakeup(makeup) end
				end
			end)
			return result
		end

		vars.getSavedLayeredAccessories = function(desc)
			local result = {}
			pcall(function()
				if type(desc.GetAccessories) ~= "function" then return end
				for _, accessory in desc:GetAccessories(true) do
					if accessory.IsLayered then
						result[#result + 1] = {
							Rotation = vars.vectorForSave(accessory.Rotation),
							AssetId = accessory.AssetId,
							AccessoryType = accessory.AccessoryType and accessory.AccessoryType.Name or "Unknown",
							Position = vars.vectorForSave(accessory.Position),
							Order = accessory.Order or 1,
							IsLayered = true,
							Puffiness = accessory.Puffiness or 0.5,
							Scale = vars.vectorForSave(accessory.Scale, Vector3.one)
						}
					end
				end
			end)
			return result
		end

		vars.getSavedAccessoryRefinements = function(desc, character)
			local refinements = {}
			pcall(function()
				if character then
					local raw = character:GetAttribute("AccessoryRefinements") or desc:GetAttribute("AccessoryRefinements")
					if raw then
						local decoded = type(raw) == "string" and vars.HttpService:JSONDecode(raw) or raw
						if type(decoded) == "table" then
							for id, value in decoded do refinements[tostring(id)] = value end
						end
					end
				end
			end)
			pcall(function()
				if type(desc.GetAccessories) ~= "function" then return end
				for _, accessory in desc:GetAccessories(true) do
					local id = tostring(accessory.AssetId or 0)
					if id ~= "0" then
						local pos = accessory.Position
						local scale = accessory.Scale
						local rot = accessory.Rotation
						local hasPos = pos and pos.Magnitude > 0.0001
						local hasScale = scale and (math.abs(scale.X - 1) > 0.0001 or math.abs(scale.Y - 1) > 0.0001 or math.abs(scale.Z - 1) > 0.0001)
						local hasRot = rot and rot.Magnitude > 0.0001
						if hasPos or hasScale or hasRot then
							local ref = type(refinements[id]) == "table" and refinements[id] or {}
							if hasPos then ref.Position = vars.vectorForSave(pos) end
							if hasScale then ref.Scale = vars.vectorForSave(scale, Vector3.one) end
							if hasRot then ref.Rotation = vars.vectorForSave(rot) end
							refinements[id] = ref
						end
					end
				end
			end)
			return refinements
		end

		vars.createCopiedProperties = function(desc, character)
			if not desc then return nil end
			local categories = {
				"HatAccessory", "HairAccessory", "FaceAccessory", "NeckAccessory", "ShouldersAccessory",
				"FrontAccessory", "BackAccessory", "WaistAccessory", "JacketAccessory", "ShortsAccessory",
				"SweaterAccessory", "TShirtAccessory", "PantsAccessory", "ShoesAccessory", "DressSkirtAccessory",
				"EyelashAccessory", "EyebrowAccessory", "MoodAccessory"
			}
			local accLists = {}
			for _, category in categories do accLists[category] = {} end
			local function add(category, id)
				if not accLists[category] then return end
				id = tostring(id or "")
				if id ~= "" and id ~= "0" and not table.find(accLists[category], id) then table.insert(accLists[category], id) end
			end
			for _, category in categories do
				pcall(function()
					for id in tostring(desc[category] or ""):gmatch("%d+") do add(category, id) end
				end)
			end
			pcall(function()
				if type(desc.GetAccessories) == "function" then
					local typeToCategory = {
						[Enum.AccessoryType.Hat] = "HatAccessory", [Enum.AccessoryType.Hair] = "HairAccessory",
						[Enum.AccessoryType.Face] = "FaceAccessory", [Enum.AccessoryType.Neck] = "NeckAccessory",
						[Enum.AccessoryType.Shoulder] = "ShouldersAccessory", [Enum.AccessoryType.Front] = "FrontAccessory",
						[Enum.AccessoryType.Back] = "BackAccessory", [Enum.AccessoryType.Waist] = "WaistAccessory",
						[Enum.AccessoryType.TShirt] = "TShirtAccessory", [Enum.AccessoryType.Shirt] = "ShirtAccessory",
						[Enum.AccessoryType.Pants] = "PantsAccessory", [Enum.AccessoryType.Jacket] = "JacketAccessory",
						[Enum.AccessoryType.Sweater] = "SweaterAccessory", [Enum.AccessoryType.Shorts] = "ShortsAccessory",
						[Enum.AccessoryType.LeftShoe] = "ShoesAccessory", [Enum.AccessoryType.RightShoe] = "ShoesAccessory",
						[Enum.AccessoryType.DressSkirt] = "DressSkirtAccessory", [Enum.AccessoryType.Eyebrow] = "EyebrowAccessory",
						[Enum.AccessoryType.Eyelash] = "EyelashAccessory"
					}
					for _, accessory in desc:GetAccessories(true) do
						if not accessory.IsLayered then
							local category = typeToCategory[accessory.AccessoryType]
							if category then add(category, accessory.AssetId) end
						end
					end
				end
			end)
			local props = {
				WalkAnimation = desc.WalkAnimation or 0, MoodAnimation = desc.MoodAnimation or 0,
				ClimbAnimation = desc.ClimbAnimation or 0, FallAnimation = desc.FallAnimation or 0,
				RunAnimation = desc.RunAnimation or 0, SwimAnimation = desc.SwimAnimation or 0,
				IdleAnimation = desc.IdleAnimation or 0, JumpAnimation = desc.JumpAnimation or 0,
				Face = desc.Face or 0, Shirt = desc.Shirt or 0, Pants = desc.Pants or 0, GraphicTShirt = desc.GraphicTShirt or 0,
				RightArmColor = vars.rgbForSave(desc.RightArmColor), TorsoColor = vars.rgbForSave(desc.TorsoColor),
				RightLegColor = vars.rgbForSave(desc.RightLegColor), LeftLegColor = vars.rgbForSave(desc.LeftLegColor),
				LeftArmColor = vars.rgbForSave(desc.LeftArmColor), HeadColor = vars.rgbForSave(desc.HeadColor),
				Head = desc.Head or 0, Torso = desc.Torso or 0, LeftArm = desc.LeftArm or 0, RightArm = desc.RightArm or 0,
				LeftLeg = desc.LeftLeg or 0, RightLeg = desc.RightLeg or 0, HeadShape = vars.getSavedHeadShape(desc),
				MakeupItems = vars.getSavedMakeups(desc), ProportionScale = desc.ProportionScale or 0, DepthScale = desc.DepthScale or 1,
				HeightScale = desc.HeightScale or 1, WidthScale = desc.WidthScale or 1, BodyTypeScale = desc.BodyTypeScale or 0,
				HeadScale = desc.HeadScale or 1, LayeredAccessories = vars.getSavedLayeredAccessories(desc),
				AccessoryRefinements = vars.getSavedAccessoryRefinements(desc, character), StaticFacialAnimation = false
			}
			for _, category in categories do props[category] = table.concat(accLists[category], ",") end
			pcall(function() props.StaticFacialAnimation = desc.StaticFacialAnimation == true end)
			pcall(function()
				local all = {}
				for _, accessory in desc:GetAccessories(true) do
					local entry = {AssetId = accessory.AssetId, AccessoryType = accessory.AccessoryType and accessory.AccessoryType.Name or "Unknown", IsLayered = accessory.IsLayered == true}
					if accessory.Order ~= nil then entry.Order = accessory.Order end
					if accessory.Puffiness ~= nil then entry.Puffiness = accessory.Puffiness end
					all[#all + 1] = entry
				end
				props.AllAccessories = all
			end)
			pcall(function() if type(desc.GetEmotes) == "function" then props.Emotes = desc:GetEmotes() end end)
			pcall(function() if type(desc.GetEquippedEmotes) == "function" then props.EquippedEmotes = desc:GetEquippedEmotes() end end)
			return props
		end

		vars.getAvatarSignature = function(properties, rigType)
			local ok, result = pcall(function()
				return vars.HttpService:JSONEncode({Properties = properties, RigType = tostring(rigType)})
			end)
			return ok and result or tostring(properties)
		end

		vars.getCatalogWearRemotes = function()
			if not vars.IS_CATALOG_AVATAR_CREATOR then return nil, nil end
			if not vars.CATALOG_EVENTS or not vars.CATALOG_EVENTS.Parent then
				vars.CATALOG_EVENTS = vars.ReplicatedStorage:FindFirstChild("Events")
			end
			vars.CATALOG_GUI_REMOTE = vars.CATALOG_EVENTS and vars.CATALOG_EVENTS:FindFirstChild("CatalogGuiRemote")
			vars.SAVED_OUTFITS_REMOTE = vars.CATALOG_EVENTS and vars.CATALOG_EVENTS:FindFirstChild("SavedOutfitsRemote")
			return vars.CATALOG_GUI_REMOTE, vars.SAVED_OUTFITS_REMOTE
		end

		vars.wearAvatarThroughCatalog = function(data)
			if not vars.IS_CATALOG_AVATAR_CREATOR then return false, "Not in Catalog Avatar Creator." end
			if not data or type(data.Properties) ~= "table" then return false, "Avatar has no saved properties." end
			local catalogGuiRemote = vars.getCatalogWearRemotes()
			if not catalogGuiRemote then return false, "CatalogGuiRemote was not found." end

			local rigTypeEnum = (tostring(data.RigType):find("R6") and Enum.HumanoidRigType.R6) or Enum.HumanoidRigType.R15
			local cleanProps = {}
			for key, value in data.Properties do
				if key ~= "Emotes" and key ~= "EquippedEmotes" and key ~= "AllAccessories" then
					cleanProps[key] = value
				end
			end

			local payload = {
				Properties = cleanProps,
				Action = "CreateAndWearHumanoidDescription",
				RigType = rigTypeEnum
			}
			local ok, result = pcall(function()
				return catalogGuiRemote:InvokeServer(payload)
			end)
			if not ok then return false, tostring(result) end
			return true, result
		end

		vars.saveAvatarToCatalogOutfit = function(data)
			if not vars.IS_CATALOG_AVATAR_CREATOR then return false, "Not in Catalog Avatar Creator." end
			if not data or not data.Properties then return false, "Avatar has no saved properties." end
			local _, savedOutfitsRemote = vars.getCatalogWearRemotes()
			if not savedOutfitsRemote then return false, "SavedOutfitsRemote was not found." end

			local okWear, wearErr = vars.wearAvatarThroughCatalog(data)
			if not okWear then return false, wearErr end

			local username = tostring(data.Name or data.Username or "Unknown")
			local outfitName = "Avatar Saver: " .. username
			local ok, result = pcall(function()
				return savedOutfitsRemote:InvokeServer({
					OutfitName = outfitName,
					Configs = {},
					Action = "CreateNewOutfit"
				})
			end)
			if not ok then return false, tostring(result) end
			return true, outfitName, result
		end

		vars.buildSavedAvatarDataFromUsername = function(username)
			username = tostring(username or ""):gsub("^%s+", ""):gsub("%s+$", "")
			username = username:gsub("^@", "")
			if username == "" then return nil, "Enter a Roblox username first." end

			local okId, userId = pcall(function()
				return vars.Players:GetUserIdFromNameAsync(username)
			end)
			if not okId or not userId then
				return nil, "Could not find Roblox user @" .. username .. "."
			end

			local desc
			local descOk, descResult = pcall(function()
				if type(vars.Players.GetHumanoidDescriptionFromUserIdAsync) == "function" then
					return vars.Players:GetHumanoidDescriptionFromUserIdAsync(userId)
				end
				return vars.Players:GetHumanoidDescriptionFromUserId(userId)
			end)
			if not descOk or not descResult then
				return nil, "Could not load the profile avatar for @" .. username .. "."
			end
			desc = descResult

			local properties = vars.createCopiedProperties(desc, nil)
			if type(properties) ~= "table" then
				return nil, "Could not serialize the profile avatar for @" .. username .. "."
			end

			local localHumanoid = vars.LocalPlayer.Character and vars.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
			local rigType = localHumanoid and localHumanoid.RigType or Enum.HumanoidRigType.R6
			local displayName = username
			pcall(function()
				local fetchedPlayer = vars.Players:GetPlayerByUserId(userId)
				if fetchedPlayer then displayName = fetchedPlayer.DisplayName end
			end)

			local data = {
				Name = username,
				Username = username,
				UserId = userId,
				DisplayName = displayName,
				Properties = properties,
				RigType = (rigType == Enum.HumanoidRigType.R6) and "R6" or "R15",
				Signature = vars.getAvatarSignature(properties, rigType),
				Order = 1
			}
			return data
		end

		vars.applyBodyColors = function(character, props)	if not character or type(props) ~= "table" then return end
			local bodyColors = character:FindFirstChildOfClass("BodyColors") or createInstance("BodyColors")
			bodyColors.Parent = character
			local colorProps = {
				HeadColor = "HeadColor3", TorsoColor = "TorsoColor3", LeftArmColor = "LeftArmColor3",
				RightArmColor = "RightArmColor3", LeftLegColor = "LeftLegColor3", RightLegColor = "RightLegColor3"
			}
			for propKey, colorKey in colorProps do
				local colorData = props[propKey]
				if type(colorData) == "table" then
					pcall(function()
						bodyColors[colorKey] = Color3.fromRGB(
							colorData.r or colorData.R or 255,
							colorData.g or colorData.G or 255,
							colorData.b or colorData.B or 255
						)
					end)
				end
			end
		end

		vars.applyHeadShapeToModel = function(model, props)	if not model or type(props) ~= "table" or props.HeadShape == nil then return end
			local head = model:FindFirstChild("Head")
			if not head then return end

			local shapeStr = tostring(props.HeadShape):lower()
			local specialMesh = head:FindFirstChildOfClass("SpecialMesh")

			if specialMesh then
				if shapeStr:find("block") then
					specialMesh.MeshType = Enum.MeshType.Brick
				elseif shapeStr:find("round") or shapeStr:find("standard") then
					specialMesh.MeshType = Enum.MeshType.Head
				end
			end
		end

		vars.applyHeadShapeToDescription = function(description, props)	if not description or type(props) ~= "table" then return false end

			local rawShape = props.HeadShape
			local shape = tostring(rawShape or "")
			shape = string.match(shape, "^%s*(.-)%s*$")
			if shape == "" then return false end

			local headAssetId = vars.parseAssetId(props.Head)
				or vars.parseAssetId(props.HeadAssetId)
				or vars.parseAssetId(props.HeadId)
				or (type(props.BodyParts) == "table" and vars.parseAssetId(props.BodyParts.Head))
				or (type(props.EquippedAssets) == "table" and vars.parseAssetId(props.EquippedAssets.Head))
			if not headAssetId then return false end

			local ok = pcall(function()
				local headDescription = createInstance("BodyPartDescription", {
					BodyPart = Enum.BodyPart.Head,
					AssetId = headAssetId,
					HeadShape = shape,
					Parent = description,
				})
			end)

			return ok
		end

		vars.reconstructHumanoidDescription = function(props)	local desc = createInstance("HumanoidDescription")
			if type(props) ~= "table" then return desc end

			local headShape = tostring(props.HeadShape or "")
			headShape = string.match(headShape, "^%s*(.-)%s*$")
			local hasHeadShape = headShape ~= ""
			local headShapeApplied = vars.applyHeadShapeToDescription(desc, props)

			local directProps = {
				"Face", "Shirt", "Pants", "GraphicTShirt", "Head", "Torso",
				"LeftArm", "RightArm", "LeftLeg", "RightLeg", "WalkAnimation",
				"MoodAnimation", "ClimbAnimation", "FallAnimation", "RunAnimation",
				"SwimAnimation", "IdleAnimation", "JumpAnimation"
			}
			for _, prop in directProps do
				local parsedId = vars.parseAssetId(props[prop])
				if parsedId and not (prop == "Head" and hasHeadShape and headShapeApplied) then
					pcall(function() desc[prop] = parsedId end)
				end
			end

			if not headShapeApplied and (desc.Head == 0 or not desc.Head) then
				local fallbackHeadId = vars.parseAssetId(props.HeadAssetId) or vars.parseAssetId(props.HeadId)
					or (type(props.BodyParts) == "table" and vars.parseAssetId(props.BodyParts.Head))
					or (type(props.EquippedAssets) == "table" and vars.parseAssetId(props.EquippedAssets.Head))
				if fallbackHeadId then pcall(function() desc.Head = fallbackHeadId end) end
			end

			if props.StaticFacialAnimation ~= nil then
				pcall(function() desc.StaticFacialAnimation = props.StaticFacialAnimation == true end)
			end
			if type(props.Emotes) == "table" then pcall(function() desc:SetEmotes(props.Emotes) end) end
			if type(props.EquippedEmotes) == "table" then pcall(function() desc:SetEquippedEmotes(props.EquippedEmotes) end) end

			if type(props.MakeupItems) == "table" then
				for _, makeup in props.MakeupItems do
					pcall(function()
						local assetId = vars.parseAssetId(makeup.AssetId)
						local makeupType = Enum.MakeupType[tostring(makeup.MakeupType)]
						if assetId and makeupType then
							local makeupDescription = createInstance("MakeupDescription", {
								AssetId = assetId,
								Order = tonumber(makeup.Order) or 1,
								MakeupType = makeupType,
								Parent = desc,
							})
						end
					end)
				end
			end

			local refinements = props.AccessoryRefinements or {}
			if props.AllAccessories and type(props.AllAccessories) == "table" then
				local accessories = {}
				for _, entry in props.AllAccessories do
					if type(entry) == "table" and entry.AssetId and entry.AccessoryType then
						local parsedAssetId = vars.parseAssetId(entry.AssetId)
						local accessoryType = Enum.AccessoryType[entry.AccessoryType]
						if parsedAssetId and accessoryType then
							local accessory = { AssetId = parsedAssetId, AccessoryType = accessoryType }
							local refData = refinements[tostring(parsedAssetId)] or entry
							if refData then
								if refData.Position then accessory.Position = vars.vector3FromSaved(refData.Position, Vector3.zero) end
								if refData.Rotation then accessory.Rotation = vars.vector3FromSaved(refData.Rotation, Vector3.zero) end
								if refData.Scale then accessory.Scale = vars.vector3FromSaved(refData.Scale, Vector3.one) end
							end
							if entry.IsLayered then
								accessory.IsLayered = true
								accessory.Order = tonumber(entry.Order) or 0
								if entry.Puffiness ~= nil then accessory.Puffiness = tonumber(entry.Puffiness) or 0 end
							end
							table.insert(accessories, accessory)
						end
					end
				end
				pcall(function() desc:SetAccessories(accessories, true) end)
			else
				for _, propertyName in vars.accessoryPropertyNames do
					if props[propertyName] ~= nil then
						pcall(function() desc[propertyName] = tostring(props[propertyName]) end)
					end
				end
			end

			local colorProps = { "RightArmColor", "TorsoColor", "RightLegColor", "LeftLegColor", "LeftArmColor", "HeadColor" }
			for _, colorName in colorProps do
				local colorData = props[colorName]
				if type(colorData) == "table" then
					pcall(function()
						desc[colorName] = Color3.fromRGB(
							colorData.r or colorData.R or 255,
							colorData.g or colorData.G or 255,
							colorData.b or colorData.B or 255
						)
					end)
				end
			end

			local scaleProps = { "ProportionScale", "DepthScale", "HeightScale", "WidthScale", "BodyTypeScale", "HeadScale" }
			for _, scaleName in scaleProps do
				if props[scaleName] ~= nil then pcall(function() desc[scaleName] = tonumber(props[scaleName]) or 1 end) end
			end

			return desc
		end

		vars.applyRigidAccessoryRefinements = function(model, props)	local refinements = props and props.AccessoryRefinements
			if type(refinements) ~= "table" then return 0 end
			local matched = 0
			local used = {}
			for _, accessory in model:GetDescendants() do
				if accessory:IsA("Accessory") then
					local handle = accessory:FindFirstChild("Handle")
					if handle then
						local assetId = nil
						pcall(function() assetId = vars.parseAssetId(accessory:GetAttribute("AssetId")) end)
						if not assetId then pcall(function() assetId = vars.parseAssetId(handle:GetAttribute("AssetId")) end) end
						if not assetId then
							local specialMesh = handle:FindFirstChildOfClass("SpecialMesh")
							if specialMesh and specialMesh.MeshId then assetId = vars.parseAssetId(specialMesh.MeshId) end
						end
						if not assetId and handle:IsA("MeshPart") and handle.MeshId then assetId = vars.parseAssetId(handle.MeshId) end

						local ref = (assetId and refinements[tostring(assetId)]) or refinements[accessory.Name]
						if ref and type(ref) == "table" then
							local key = assetId or accessory.Name
							if not used[key] then
								local position = vars.vector3FromSaved(ref.Position, Vector3.zero)
								local rotation = vars.vector3FromSaved(ref.Rotation, Vector3.zero)
								local scale = vars.vector3FromSaved(ref.Scale, Vector3.one)

								local offsetCF = CFrame.new(position) * CFrame.Angles(
									math.rad(rotation.X), math.rad(rotation.Y), math.rad(rotation.Z)
								)

								local attachment = handle:FindFirstChildOfClass("Attachment")
								if attachment then
									attachment.CFrame = attachment.CFrame * offsetCF
								else
									local weld = handle:FindFirstChildOfClass("Weld") or handle:FindFirstChildOfClass("WeldConstraint") or handle:FindFirstChildOfClass("ManualWeld")
									if weld and weld:IsA("Weld") then weld.C0 = weld.C0 * offsetCF end
								end

								if scale ~= Vector3.one then
									handle.Size = handle.Size * scale
									local specialMesh = handle:FindFirstChildOfClass("SpecialMesh")
									if specialMesh then specialMesh.Scale = specialMesh.Scale * scale end
								end
								used[key] = true
								matched = matched + 1
							end
						end
					end
				end
			end
			return matched
		end

		vars.getAnimationIdFromFolder = function(container, animName)	if not container then return nil end
			local target = container:FindFirstChild(animName)
				or container:FindFirstChild(string.lower(animName))
				or (animName == "SwimIdle" and (container:FindFirstChild("swimidle") or container:FindFirstChild("SwimIdle")))
				or (animName == "Swim" and (container:FindFirstChild("swim") or container:FindFirstChild("Swim")))
			if not target then return nil end

			if target:IsA("Animation") and target.AnimationId ~= "" then return target.AnimationId
			elseif target:IsA("StringValue") and target.Value ~= "" then return target.Value end

			for _, child in target:GetChildren() do
				if child:IsA("Animation") and child.AnimationId ~= "" then return child.AnimationId
				elseif child:IsA("StringValue") and child.Value ~= "" then return child.Value end
			end
			return nil
		end

		vars.resolveAnimationIds = function(cloneModel, savedProps, isR6)	local defaults = isR6 and vars.R6_DEFAULTS or vars.R15_DEFAULTS
			local animFolder = cloneModel:FindFirstChild("Animate")
			local animIds = {}
			local animKeys = {"Idle", "Walk", "Run", "Jump", "Fall", "Climb", "Swim", "SwimIdle", "Sit"}

			for _, key in animKeys do
				if key == "Sit" then
					local cloneSitId = vars.getAnimationIdFromFolder(animFolder, "Sit")
					animIds[key] = cloneSitId or defaults[key]
				elseif isR6 then
					animIds[key] = defaults[key]
				else
					local idFromAnimate = vars.getAnimationIdFromFolder(animFolder, key)
					local propKey = key .. "Animation"
					local rawPropVal = savedProps and savedProps[propKey]
					local parsedPropId = vars.parseAssetId(rawPropVal)

					local finalId = (idFromAnimate and idFromAnimate ~= "") and idFromAnimate or nil
					if not finalId and parsedPropId then finalId = "rbxassetid://" .. tostring(parsedPropId) end
					if not finalId or finalId == "" then finalId = defaults[key] end
					animIds[key] = finalId
				end
			end
			return animIds
		end

		vars.getAppliedPlayerEmoteData = function(humanoid)	if not humanoid then return {}, {} end
			local description = nil
			local ok = pcall(function()
				description = humanoid:GetAppliedDescription()
			end)
			if not ok or not description then return {}, {} end

			local emotes = {}
			local equipped = {}
			pcall(function()
				emotes = vars.cloneEmoteTable(description:GetEmotes())
			end)
			pcall(function()
				local value = description:GetEquippedEmotes()
				if type(value) == "table" then
					for _, entry in value do
						if type(entry) == "table" and type(entry.Name) == "string" and entry.Name ~= "" then
							equipped[#equipped + 1] = {
								Slot = tonumber(entry.Slot) or (#equipped + 1),
								Name = entry.Name
							}
						end
					end
				end
			end)
			pcall(function() description:Destroy() end)
			return emotes, equipped
		end

		vars.mergePlayerEmotesIntoDescription = function(description, playerHumanoid, rigType)	if not description or vars.getEnumRigType(rigType) ~= Enum.HumanoidRigType.R15 then
				return
			end

			local playerEmotes, playerEquippedEmotes = vars.getAppliedPlayerEmoteData(playerHumanoid)
			local merged = {}
			pcall(function()
				merged = vars.cloneEmoteTable(description:GetEmotes())
			end)
			for name, ids in playerEmotes do
				merged[name] = ids
			end

			if _nvAny(merged) ~= nil then
				pcall(function() description:SetEmotes(merged) end)
			end

			if #playerEquippedEmotes > 0 then
				local validEquipped = {}
				for _, entry in playerEquippedEmotes do
					if merged[entry.Name] then
						validEquipped[#validEquipped + 1] = entry
					end
				end
				if #validEquipped > 0 then
					pcall(function() description:SetEquippedEmotes(validEquipped) end)
				end
			end
		end

		vars.bindAnimationSync = function(playerCharacter, cloneModel)
			vars.cleanupAnimationSync()
			local playerHumanoid = playerCharacter and playerCharacter:FindFirstChildOfClass("Humanoid")
			local cloneHumanoid = cloneModel and cloneModel:FindFirstChildOfClass("Humanoid")
			local playerAnimator = playerHumanoid and playerHumanoid:FindFirstChildOfClass("Animator")
			if not playerAnimator or not cloneHumanoid then return function() end end
			local cloneAnimator = cloneHumanoid:FindFirstChildOfClass("Animator") or createInstance("Animator", { Parent = cloneHumanoid })
			local cloneAnimate = cloneModel:FindFirstChild("Animate")
			local playerAnimate = playerCharacter:FindFirstChild("Animate")
			if cloneAnimate then
				pcall(function() cloneAnimate.Disabled = true end)
				if playerAnimate then
					for _, folder in playerAnimate:GetChildren() do
						local mine = cloneAnimate:FindFirstChild(folder.Name)
						if mine then
							for _, anim in folder:GetChildren() do
								local twin = anim:IsA("Animation") and mine:FindFirstChild(anim.Name)
								if twin and twin:IsA("Animation") then twin.AnimationId = anim.AnimationId end
							end
						end
					end
				end
			end
			for _, track in cloneAnimator:GetPlayingAnimationTracks() do pcall(function() track:Stop(0) end) end
			local loaded = {}
			local function mirror(playerTrack)
				if not vars.scriptAlive or vars.activeCloneTracks[playerTrack] then return end
				local source = playerTrack.Animation
				local id = source and source.AnimationId
				if not id or id == "" then return end
				local animation = loaded[id]
				if not animation then
					animation = createInstance("Animation", { AnimationId = id })
					loaded[id] = animation
				end
				local ok, cloneTrack = pcall(function() return cloneAnimator:LoadAnimation(animation) end)
				if not ok or not cloneTrack then return end
				pcall(function()
					cloneTrack.Priority = playerTrack.Priority
					cloneTrack.Looped = playerTrack.Looped
				end)
				pcall(function() cloneTrack:Play(0.1, math.max(playerTrack.WeightTarget, 0.001), playerTrack.Speed) end)
				pcall(function() cloneTrack.TimePosition = playerTrack.TimePosition end)
				vars.activeCloneTracks[playerTrack] = cloneTrack
				vars.activeCloneStopConnections[playerTrack] = playerTrack.Stopped:Connect(function()
					vars.disconnectConnection(vars.activeCloneStopConnections[playerTrack])
					vars.activeCloneStopConnections[playerTrack] = nil
					local active = vars.activeCloneTracks[playerTrack]
					vars.activeCloneTracks[playerTrack] = nil
					if active then pcall(function() active:Stop(0.15) end) end
				end)
			end
			for _, track in playerAnimator:GetPlayingAnimationTracks() do mirror(track) end
			vars.animPlayedConnection = playerAnimator.AnimationPlayed:Connect(mirror)
			local joints = {}
			local cloneMotors = {}
			for _, m in cloneModel:GetDescendants() do
				if m:IsA("Motor6D") and m.Part1 then cloneMotors[m.Name .. "|" .. m.Part1.Name] = m end
			end
			for _, motor in playerCharacter:GetDescendants() do
				if motor:IsA("Motor6D") and motor.Part1 then
					local twin = cloneMotors[motor.Name .. "|" .. motor.Part1.Name]
					if twin then joints[#joints + 1] = {motor, twin, motor.C0, twin.C0} end
				end
			end
			vars.setLocalTryOnConnection("pose", vars.RunService.PreSimulation, function()
				if not vars.scriptAlive or not cloneModel.Parent then return end
				for i = 1, #joints do
					local joint = joints[i]
					local source, target = joint[1], joint[2]
					local p0, p1 = source.Part0, source.Part1
					if p0 and p1 and target.Parent then
						target.Transform = (p0.CFrame * joint[3]):Inverse() * (p1.CFrame * source.C1)
						if target.C0 ~= joint[4] then target.C0 = joint[4] end
					end
				end
			end)
			return function()
				if not vars.scriptAlive or not cloneModel.Parent then return end
				for playerTrack, cloneTrack in vars.activeCloneTracks do
					if not playerTrack.IsPlaying then
						vars.activeCloneTracks[playerTrack] = nil
						pcall(function() cloneTrack:Stop(0.15) end)
					else
						if math.abs(cloneTrack.WeightTarget - playerTrack.WeightTarget) > 0.01 then
							pcall(function() cloneTrack:AdjustWeight(math.max(playerTrack.WeightTarget, 0.001), 0.1) end)
						end
						if math.abs(cloneTrack.Speed - playerTrack.Speed) > 0.01 then
							pcall(function() cloneTrack:AdjustSpeed(playerTrack.Speed) end)
						end
						local length = playerTrack.Length
						local drift = math.abs(cloneTrack.TimePosition - playerTrack.TimePosition)
						if length > 0 and drift > 0.12 and drift < length - 0.12 then
							pcall(function() cloneTrack.TimePosition = playerTrack.TimePosition end)
						end
					end
				end
			end
		end

		vars.preloadAvatarVisualContent = function(model)	if not model then return false end
			local targets = {}
			for _, instance in model:GetDescendants() do
				if instance:IsA("MeshPart")
					or instance:IsA("SpecialMesh")
					or instance:IsA("Decal")
					or instance:IsA("Texture") then
					targets[#targets + 1] = instance
				end
			end
			if #targets == 0 then return true end
			return pcall(function() vars.ContentProvider:PreloadAsync(targets) end)
		end

		vars.restoreLocalCharacter = function()	for part, oldTransparency in vars.hiddenCharacterParts do
				pcall(function()
					if part and part.Parent then part.LocalTransparencyModifier = oldTransparency end
				end)
			end
			table.clear(vars.hiddenCharacterParts)

			for decal, oldTransparency in vars.hiddenCharacterDecals do
				pcall(function()
					if decal and decal.Parent then decal.Transparency = oldTransparency end
				end)
			end
			table.clear(vars.hiddenCharacterDecals)
		end

		vars.destroyOrphanedLocalTryOnModels = function(exceptModel)	for _, instance in vars.Workspace:GetDescendants() do
				if instance:IsA("Model") and instance.Name == "LocalWearer_LocalTryOn" and instance ~= exceptModel then
					pcall(function() instance:Destroy() end)
				end
			end
		end

		vars.capturePlaceholderR6Backup = function(character)
			if not character or not character.Parent then return nil end
			local backup = {Character = character, Items = {}, PartAppearance = {}, HeadVisuals = {}}
			for _, child in character:GetChildren() do
				if child:IsA("Accessory") or child:IsA("Shirt") or child:IsA("Pants")
					or child:IsA("ShirtGraphic") or child:IsA("BodyColors") or child:IsA("CharacterMesh") then
					local ok, clone = pcall(function() return child:Clone() end)
					if ok and clone then backup.Items[#backup.Items + 1] = clone end
				end
			end
			for _, name in {"Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg"} do
				local part = character:FindFirstChild(name)
				if part and part:IsA("BasePart") then
					backup.PartAppearance[name] = {Color = part.Color, Material = part.Material}
				end
			end
			local head = character:FindFirstChild("Head")
			if head then
				for _, child in head:GetChildren() do
					if child:IsA("SpecialMesh") or child:IsA("Mesh") or child:IsA("Decal") then
						local ok, clone = pcall(function() return child:Clone() end)
						if ok and clone then backup.HeadVisuals[#backup.HeadVisuals + 1] = clone end
					end
				end
			end
			return backup
		end

		vars.clearPlaceholderR6Appearance = function(character)
			if not character then return end
			for _, child in character:GetChildren() do
				if child:IsA("Accessory") or child:IsA("Shirt") or child:IsA("Pants")
					or child:IsA("ShirtGraphic") or child:IsA("BodyColors") or child:IsA("CharacterMesh") then
					pcall(function() child:Destroy() end)
				end
			end
			local head = character:FindFirstChild("Head")
			if head then
				for _, child in head:GetChildren() do
					if child:IsA("SpecialMesh") or child:IsA("Mesh") or child:IsA("Decal") then
						pcall(function() child:Destroy() end)
					end
				end
			end
		end

		vars.restorePlaceholderR6 = function()
			local backup = vars.placeholderR6Backup
			vars.placeholderR6Backup = nil
			vars.placeholderR6Active = false
			vars.placeholderR6Building = false
			if not backup then return end
			local character = backup.Character
			if not character or not character.Parent then
				for _, item in backup.Items or {} do pcall(function() item:Destroy() end) end
				for _, item in backup.HeadVisuals or {} do pcall(function() item:Destroy() end) end
				return
			end
			vars.clearPlaceholderR6Appearance(character)
			for name, appearance in backup.PartAppearance or {} do
				local part = character:FindFirstChild(name)
				if part and part:IsA("BasePart") then
					pcall(function() part.Color = appearance.Color end)
					pcall(function() part.Material = appearance.Material end)
				end
			end
			local head = character:FindFirstChild("Head")
			if head then
				for _, item in backup.HeadVisuals or {} do pcall(function() item.Parent = head end) end
			end
			for _, item in backup.Items or {} do pcall(function() item.Parent = character end) end
		end

		vars.applyPlaceholderR6 = function(selectedData)
			if vars.placeholderR6Building then return false, "Already applying placeholder mode." end

			if vars.placeholderR6Active or vars.placeholderR6Backup then
				vars.restorePlaceholderR6()
			end
			local character = vars.LocalPlayer.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not character or not character.Parent or not humanoid then return false, "Your character is not available." end
			if humanoid.RigType ~= Enum.HumanoidRigType.R6 then
				return false, "R15 uses the normal local try-on path."
			end
			if not selectedData or not selectedData.Properties then return false, "The selected avatar has no saved properties." end

			vars.placeholderR6Building = true
			vars.placeholderR6Backup = vars.capturePlaceholderR6Backup(character)
			if not vars.placeholderR6Backup then
				vars.placeholderR6Building = false
				return false, "Could not back up your current R6 appearance."
			end

			local description = vars.reconstructHumanoidDescription(selectedData.Properties)
			local okCreate, modelOrError = pcall(function()
				return vars.Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R6)
			end)
			pcall(function() description:Destroy() end)
			if not okCreate or not modelOrError or not modelOrError:IsA("Model") then
				vars.restorePlaceholderR6()
				return false, tostring(modelOrError)
			end

			local model = modelOrError
			local ok, err = xpcall(function()
				vars.clearPlaceholderR6Appearance(character)
				local bp = {
					Head = character:FindFirstChild("Head"), Torso = character:FindFirstChild("Torso"),
					["Left Arm"] = character:FindFirstChild("Left Arm"), ["Right Arm"] = character:FindFirstChild("Right Arm"),
					["Left Leg"] = character:FindFirstChild("Left Leg"), ["Right Leg"] = character:FindFirstChild("Right Leg"),
				}
				for _, child in model:GetChildren() do
					if child:IsA("Accessory") then
						local a = child:Clone()
						local handle = a:FindFirstChild("Handle")
						if handle then
							handle.Anchored = false
							handle.CanCollide = false
							handle.CanTouch = false
							handle.CanQuery = false
							handle.Massless = true
							local at = handle:FindFirstChildWhichIsA("Attachment")
							local targetAttachment = at and character:FindFirstChild(at.Name, true)
							local part = targetAttachment and targetAttachment.Parent:IsA("BasePart") and targetAttachment.Parent or bp.Head or bp.Torso
							if targetAttachment and targetAttachment.Parent:IsA("BasePart") then
								handle.CFrame = targetAttachment.WorldCFrame * at.CFrame:Inverse()
							elseif at and part then
								handle.CFrame = part.CFrame * CFrame.new(at.Position)
							elseif part then
								handle.CFrame = part.CFrame
							end
							if part then
								local weld = createInstance("WeldConstraint", { Part0 = handle, Part1 = part, Parent = handle })
							end
							for _, q in a:GetDescendants() do
								if q:IsA("BasePart") and q ~= handle then
									q.CanCollide = false; q.CanTouch = false; q.CanQuery = false; q.Massless = true
									if part then
										local weld = createInstance("WeldConstraint", { Part0 = q, Part1 = handle, Parent = q })
									end
								end
							end
							a.Parent = character
						else a:Destroy() end
					elseif child:IsA("Shirt") or child:IsA("Pants") or child:IsA("ShirtGraphic") or child:IsA("BodyColors") or child:IsA("CharacterMesh") then
						child:Clone().Parent = character
					end
				end
				for _, name in {"Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg"} do
					local sourcePart, targetPart = model:FindFirstChild(name), character:FindFirstChild(name)
					if sourcePart and targetPart and sourcePart:IsA("BasePart") and targetPart:IsA("BasePart") then
						targetPart.Color = sourcePart.Color
						targetPart.Material = sourcePart.Material
					end
				end
				local sourceHead, targetHead = model:FindFirstChild("Head"), character:FindFirstChild("Head")
				if sourceHead and targetHead then
					for _, child in sourceHead:GetChildren() do
						if child:IsA("SpecialMesh") or child:IsA("Mesh") or child:IsA("Decal") then
							child:Clone().Parent = targetHead
						end
					end
				end
			end, debug.traceback)
			pcall(function() model:Destroy() end)
			if not ok then
				vars.restorePlaceholderR6()
				return false, tostring(err)
			end
			vars.placeholderR6Building = false
			vars.placeholderR6Active = true
			return true
		end

		vars.stopLocalTryOn = function(preserveActiveState)	vars.localTryOnBuildId = vars.localTryOnBuildId + 1
			if vars.placeholderR6Active or vars.placeholderR6Backup then vars.restorePlaceholderR6() end
			vars.localTryOnBuilding = false
			vars.localTryOnMissingRecoveryPending = false
			if not preserveActiveState then vars.tryOnActive = false end

			vars.cleanupAnimationSync()
			vars.disconnectLocalTryOnConnections()

			if vars.localTryOnModel then
				pcall(function() vars.localTryOnModel:Destroy() end)
				vars.localTryOnModel = nil
			end

			vars.destroyOrphanedLocalTryOnModels(nil)

			vars.resetLocalTryOnState()
			vars.restoreLocalCharacter()
			vars.updateWearButtonState()
		end

		vars.abortLocalTryOnForSeatedPlayer = function()	vars.stopLocalTryOn(false)
			vars.WearButton.Active = true
			vars.updateWearButtonState()
			vars.showSeatedTryOnBlocked()
		end

		vars.CHARACTER_BODY_PART_NAMES = {
			Head = true,
			HumanoidRootPart = true,
			Torso = true,
			UpperTorso = true,
			LowerTorso = true,
			["Left Arm"] = true,
			["Right Arm"] = true,
			["Left Leg"] = true,
			["Right Leg"] = true,
			LeftUpperArm = true,
			LeftLowerArm = true,
			LeftHand = true,
			RightUpperArm = true,
			RightLowerArm = true,
			RightHand = true,
			LeftUpperLeg = true,
			LeftLowerLeg = true,
			LeftFoot = true,
			RightUpperLeg = true,
			RightLowerLeg = true,
			RightFoot = true,
		}

		vars.getCharacterTopLevel = function(instance, character)	local current = instance
			while current and current.Parent and current.Parent ~= character do
				current = current.Parent
			end
			return current and current.Parent == character and current or nil
		end

		vars.isExternalCharacterAttachment = function(instance, character)	if instance:FindFirstAncestorOfClass("Tool") or instance:FindFirstAncestorOfClass("VehicleSeat") then
				return true
			end

			local topLevel = vars.getCharacterTopLevel(instance, character)
			if not topLevel then return true end

			if topLevel:IsA("Accessory") then
				return false
			end

			local modelAncestor = instance:FindFirstAncestorOfClass("Model")
			if modelAncestor and modelAncestor ~= character then
				return true
			end

			if topLevel:IsA("BasePart") and vars.CHARACTER_BODY_PART_NAMES[topLevel.Name] then
				if instance:IsA("BasePart") and instance ~= topLevel and instance.Parent == topLevel and not vars.CHARACTER_BODY_PART_NAMES[instance.Name] then
					return true
				end
				return false
			end

			return true
		end

		vars.hideCharacterInstance = function(instance)	if not instance then return end
			local character = vars.LocalPlayer.Character
			if not character or not instance:IsDescendantOf(character) then return end
			if vars.isExternalCharacterAttachment(instance, character) then return end

			if instance:IsA("BasePart") then
				if vars.hiddenCharacterParts[instance] == nil then
					vars.hiddenCharacterParts[instance] = instance.LocalTransparencyModifier
				end
				instance.LocalTransparencyModifier = 1
			elseif instance:IsA("Decal") or instance:IsA("Texture") then
				if vars.hiddenCharacterDecals[instance] == nil then
					vars.hiddenCharacterDecals[instance] = instance.Transparency
				end
				instance.Transparency = 1
			end
		end

		vars.hideCharacterLocally = function(character)	if not character then return end
			for _, instance in character:GetDescendants() do
				vars.hideCharacterInstance(instance)
			end
			vars.setLocalTryOnConnection("visibility", character.DescendantAdded, vars.hideCharacterInstance)
		end

		vars.enforceCharacterHidden = function()	for part in vars.hiddenCharacterParts do
				if part and part.Parent and part.LocalTransparencyModifier ~= 1 then
					part.LocalTransparencyModifier = 1
				end
			end
			for decal in vars.hiddenCharacterDecals do
				if decal and decal.Parent and decal.Transparency ~= 1 then
					decal.Transparency = 1
				end
			end
		end

		vars.isFirstPersonCamera = function(character)	local camera = vars.Workspace.CurrentCamera
			local head = character and character:FindFirstChild("Head", true)
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not camera or not head or not humanoid then return false end

			local cameraDistance = (camera.CFrame.Position - head.Position).Magnitude
			local cameraFollowsCharacter = camera.CameraSubject == humanoid or (camera.CameraSubject and camera.CameraSubject:IsDescendantOf(character))
			return cameraFollowsCharacter and cameraDistance <= 1.65
		end

		vars.setLocalTryOnFirstPersonVisibility = function(hidden)	if not vars.localTryOnModel or vars.localTryOnHiddenInFirstPerson == hidden then return end
			vars.localTryOnHiddenInFirstPerson = hidden

			for _, instance in vars.localTryOnModel:GetDescendants() do
				if instance:IsA("BasePart") then
					instance.LocalTransparencyModifier = hidden and 1 or 0
				elseif instance:IsA("Decal") or instance:IsA("Texture") then
					pcall(function() instance.LocalTransparencyModifier = hidden and 1 or 0 end)
				end
			end
		end

		vars.disableLocalTryOnCollision = function(instance)	if not instance or not instance:IsA("BasePart") then return end
			vars.localTryOnCollisionParts[instance] = true
			pcall(function()
				if instance.CanCollide then instance.CanCollide = false end
				if instance.CanTouch then instance.CanTouch = false end
				if instance.CanQuery then instance.CanQuery = false end
				if not instance.Massless then instance.Massless = true end
			end)
		end

		vars.enforceLocalTryOnNoCollision = function()
			for instance in vars.localTryOnCollisionParts do
				if instance and instance.Parent then
					pcall(function()
						if instance.CanCollide then instance.CanCollide = false end
						if instance.CanTouch then instance.CanTouch = false end
						if instance.CanQuery then instance.CanQuery = false end
						if not instance.Massless then instance.Massless = true end
					end)
				else
					vars.localTryOnCollisionParts[instance] = nil
				end
			end
		end

		vars.isLocalTryOnModelValid = function(model)	if not model or not model:IsA("Model") then return false end
			if not model:IsDescendantOf(vars.Workspace) then return false end
			if not model:FindFirstChildOfClass("Humanoid") then return false end
			local root = model:FindFirstChild("HumanoidRootPart", true) or model.PrimaryPart or model:FindFirstChild("Head", true)
			return root ~= nil and root:IsA("BasePart")
		end

		vars.prepareLocalModel = function(model)	local modelHumanoid = model:FindFirstChildOfClass("Humanoid")
			if modelHumanoid then
				modelHumanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				modelHumanoid.RequiresNeck = false
				modelHumanoid.AutomaticScalingEnabled = false
				pcall(function() modelHumanoid.EvaluateStateMachine = false end)
				pcall(function()
					for _, state in Enum.HumanoidStateType:GetEnumItems() do
						if state ~= Enum.HumanoidStateType.None then modelHumanoid:SetStateEnabled(state, false) end
					end
					modelHumanoid:ChangeState(Enum.HumanoidStateType.None)
				end)
			end

			local rootPart = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
			for _, instance in model:GetDescendants() do
				if instance:IsA("BasePart") then
					instance.Anchored = (instance == rootPart)
					instance.CanCollide = false
					instance.CanTouch = false
					instance.CanQuery = false
					instance.Massless = true
					instance.LocalTransparencyModifier = 0
				elseif instance:IsA("Decal") or instance:IsA("Texture") then
					pcall(function() instance.LocalTransparencyModifier = 0 end)
				elseif instance:IsA("Script") or instance:IsA("LocalScript") then
					pcall(function() instance.Disabled = true end)
				end
			end
		end

		vars.setLocalTryOnStagingVisibility = function(model, hidden)	if not model then return end
			for _, instance in model:GetDescendants() do
				if instance:IsA("BasePart") then
					instance.LocalTransparencyModifier = hidden and 1 or 0
				elseif instance:IsA("Decal") or instance:IsA("Texture") then
					pcall(function() instance.LocalTransparencyModifier = hidden and 1 or 0 end)
				end
			end
		end

		vars.getPartBottomY = function(part)	local halfSize = part.Size / 2
			local lowestY = math.huge
			for _, x in {-halfSize.X, halfSize.X} do
				for _, y in {-halfSize.Y, halfSize.Y} do
					for _, z in {-halfSize.Z, halfSize.Z} do
						lowestY = math.min(lowestY, part.CFrame:PointToWorldSpace(Vector3.new(x, y, z)).Y)
					end
				end
			end
			return lowestY
		end

		vars.getFeetBottomY = function(model)	local footNames = {"LeftFoot", "RightFoot", "Left Leg", "Right Leg"}
			local lowestY = math.huge
			local foundFoot = false
			local seen = {}

			for _, footName in footNames do
				local foot = model:FindFirstChild(footName, true)
				if foot and foot:IsA("BasePart") and not seen[foot] then
					seen[foot] = true
					foundFoot = true
					lowestY = math.min(lowestY, vars.getPartBottomY(foot))
				end
			end
			return foundFoot and lowestY or nil
		end

		vars.calculateLocalTryOnSwimOffset = function(character, model, characterRoot, generatedRoot)	local charTorso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or characterRoot
			local modelTorso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso") or generatedRoot
			local charTorsoY = characterRoot.CFrame:ToObjectSpace(charTorso.CFrame).Y
			local modelTorsoY = generatedRoot.CFrame:ToObjectSpace(modelTorso.CFrame).Y
			return Vector3.new(0, charTorsoY - modelTorsoY, 0)
		end

		vars.calculateGroundOffsetFromCurrentPlacement = function(character, model, currentOffset)	if not character or not model then return nil end
			local characterFeetY = vars.getFeetBottomY(character)
			local modelFeetY = vars.getFeetBottomY(model)
			if not characterFeetY or not modelFeetY then return nil end

			local currentOffsetY = currentOffset and currentOffset.Y or 0
			return Vector3.new(0, characterFeetY - modelFeetY + currentOffsetY, 0)
		end

		vars.calculateGroundOffsetFromNeutralCloneFeet = function(character, characterRoot)	if not character or not characterRoot or vars.localTryOnNeutralCloneFeetRootOffsetY == nil then return nil end
			local characterFeetY = vars.getFeetBottomY(character)
			if not characterFeetY then return nil end
			return Vector3.new(0, characterFeetY - characterRoot.Position.Y - vars.localTryOnNeutralCloneFeetRootOffsetY, 0)
		end

		vars.getLocalTryOnHipReference = function(model)	if not model then return nil end

			local lowerTorso = model:FindFirstChild("LowerTorso", true)
			if lowerTorso and lowerTorso:IsA("BasePart") then
				local leftHipRigAttachment = lowerTorso:FindFirstChild("LeftHipRigAttachment")
				local rightHipRigAttachment = lowerTorso:FindFirstChild("RightHipRigAttachment")
				if leftHipRigAttachment and leftHipRigAttachment:IsA("Attachment")
					and rightHipRigAttachment and rightHipRigAttachment:IsA("Attachment") then
					return (leftHipRigAttachment.WorldPosition + rightHipRigAttachment.WorldPosition) * 0.5
				end

				local leftUpperLeg = model:FindFirstChild("LeftUpperLeg", true)
				local rightUpperLeg = model:FindFirstChild("RightUpperLeg", true)
				local leftHipAttachment = leftUpperLeg and leftUpperLeg:FindFirstChild("LeftHipAttachment")
				local rightHipAttachment = rightUpperLeg and rightUpperLeg:FindFirstChild("RightHipAttachment")
				if leftHipAttachment and leftHipAttachment:IsA("Attachment")
					and rightHipAttachment and rightHipAttachment:IsA("Attachment") then
					return (leftHipAttachment.WorldPosition + rightHipAttachment.WorldPosition) * 0.5
				end
			end

			local torso = model:FindFirstChild("Torso", true)
			if torso and torso:IsA("BasePart") then
				local leftHip = torso:FindFirstChild("Left Hip")
				local rightHip = torso:FindFirstChild("Right Hip")
				if leftHip and leftHip:IsA("Motor6D") and rightHip and rightHip:IsA("Motor6D") then
					local leftPart0 = leftHip.Part0 or torso
					local rightPart0 = rightHip.Part0 or torso
					local leftJointWorld = leftPart0.CFrame * leftHip.C0 * leftHip.Transform
					local rightJointWorld = rightPart0.CFrame * rightHip.C0 * rightHip.Transform
					return (leftJointWorld.Position + rightJointWorld.Position) * 0.5
				end
			end

			return nil
		end

		vars.calculateLocalTryOnSeatedHipOffset = function(character, model, currentOffset)	if not vars.scriptAlive or not model or model ~= vars.localTryOnModel or not model:IsDescendantOf(vars.Workspace) then return nil end
			if not character or not character.Parent then return nil end

			local characterHip = vars.getLocalTryOnHipReference(character)
			local modelHip = vars.getLocalTryOnHipReference(model)
			if not characterHip or not modelHip then return nil end

			local baseOffset = currentOffset or Vector3.zero
			return baseOffset + (characterHip - modelHip)
		end

		vars.getLocalTryOnSeatedHipOffsetLocal = function(characterRoot, worldOffset)	if not characterRoot or not worldOffset then return Vector3.zero end
			return characterRoot.CFrame:VectorToObjectSpace(worldOffset)
		end

		vars.isCloneSitAnimationSettled = function(model)	if not model then return false end

			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if not humanoid then return false end

			local animator = humanoid:FindFirstChildOfClass("Animator")
			if not animator then return false end

			local enumRig = humanoid.RigType
			local isR6 = enumRig == Enum.HumanoidRigType.R6
				or (model:FindFirstChild("Torso") ~= nil and model:FindFirstChild("UpperTorso") == nil)
			local resolved = vars.resolveAnimationIds(model, nil, isR6)
			local sitId = vars.parseAssetId(resolved and resolved.Sit)
			if not sitId then return false end

			local sitTrack = nil
			for _, track in animator:GetPlayingAnimationTracks() do
				if track and track.Animation then
					local trackId = vars.parseAssetId(track.Animation.AnimationId)
					if trackId == sitId and track.IsPlaying then
						sitTrack = track
						break
					end
				end
			end
			if not sitTrack then return false end

			if sitTrack.WeightTarget < 0.95 then return false end
			if math.abs(sitTrack.WeightCurrent - sitTrack.WeightTarget) > 0.02 then return false end

			for _, track in animator:GetPlayingAnimationTracks() do
				if track ~= sitTrack and track.IsPlaying and track.WeightCurrent > 0.05 then
					return false
				end
			end

			return true
		end

		vars.isPlayerSitAnimationCleared = function(character)	if not character then return true end

			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if not humanoid then return true end

			local animator = humanoid:FindFirstChildOfClass("Animator")
			if not animator then return true end

			local isR6 = humanoid.RigType == Enum.HumanoidRigType.R6
				or (character:FindFirstChild("Torso") ~= nil and character:FindFirstChild("UpperTorso") == nil)
			local resolved = vars.resolveAnimationIds(character, nil, isR6)
			local sitId = vars.parseAssetId(resolved and resolved.Sit)
			if not sitId then return true end

			for _, track in animator:GetPlayingAnimationTracks() do
				if track and track.Animation then
					local trackId = vars.parseAssetId(track.Animation.AnimationId)
					if trackId == sitId and (track.IsPlaying or track.WeightCurrent > 0.05 or track.WeightTarget > 0.05) then
						return false
					end
				end
			end

			return true
		end

		vars.waitForCloneSitAnimationToSettle = function(character, model, playerHumanoid, seatPart, timeoutSeconds)	local deadline = os.clock() + (timeoutSeconds or 0.6)

			while vars.scriptAlive and os.clock() < deadline do
				if not character or not character.Parent or not playerHumanoid then return false end
				if not model or model ~= vars.localTryOnModel or not model:IsDescendantOf(vars.Workspace) then return false end

				local state = playerHumanoid:GetState()
				local stillSeated = playerHumanoid.Sit
					or playerHumanoid.SeatPart ~= nil
					or state == Enum.HumanoidStateType.Seated
				if not stillSeated or playerHumanoid.SeatPart ~= seatPart then return false end

				if vars.isCloneSitAnimationSettled(model) then
					return true
				end

				vars.RunService.Heartbeat:Wait()
			end

			return false
		end

		vars.scheduleSeatHipCalibrationAfterHeartbeat = function(character, model, playerHumanoid, seatPart, baseGroundOffset)	vars.localTryOnSeatCalibrationToken = vars.localTryOnSeatCalibrationToken + 1
			local calibrationToken = vars.localTryOnSeatCalibrationToken
			vars.localTryOnSeatCalibrationPending = true

			task.spawn(function()
				local settled = vars.waitForCloneSitAnimationToSettle(character, model, playerHumanoid, seatPart, 0.6)

				if not vars.scriptAlive or calibrationToken ~= vars.localTryOnSeatCalibrationToken then return end
				if not settled then
					vars.localTryOnSeatCalibrationPending = false
					return
				end
				if not model or model ~= vars.localTryOnModel or not model:IsDescendantOf(vars.Workspace) then
					vars.localTryOnSeatCalibrationPending = false
					return
				end
				if not character or not character.Parent or not playerHumanoid then
					vars.localTryOnSeatCalibrationPending = false
					return
				end

				local state = playerHumanoid:GetState()
				local stillSeated = playerHumanoid.Sit or playerHumanoid.SeatPart ~= nil or state == Enum.HumanoidStateType.Seated
				if not stillSeated or playerHumanoid.SeatPart ~= seatPart then
					vars.localTryOnSeatCalibrationPending = false
					return
				end

				local characterRoot = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
				if not characterRoot then
					vars.localTryOnSeatCalibrationPending = false
					return
				end

				local seatedOffset = vars.calculateLocalTryOnSeatedHipOffset(character, model, baseGroundOffset)
				if seatedOffset then
					vars.localTryOnSeatedHipOffsetLocal = vars.getLocalTryOnSeatedHipOffsetLocal(characterRoot, seatedOffset)
					vars.localTryOnSeatedHipOffsetValid = true
					vars.localTryOnPositionMode = "Seat"
				end
				vars.localTryOnSeatCalibrationPending = false
			end)
		end

		vars.isGroundPlacementState = function(state)
			return state == Enum.HumanoidStateType.Running
				or state == Enum.HumanoidStateType.Landed
				or state == Enum.HumanoidStateType.Standing
				or state == Enum.HumanoidStateType.PlatformStanding
		end

		vars.tryOnSelectedAvatarLocally = function()	if vars.localTryOnBuilding then return end
			vars.boundCharacter = vars.LocalPlayer.Character

			local selectedData = vars.ui.selectedAvatar
			if not selectedData or not selectedData.Properties then
				vars.Status.Text = "[!] Select an avatar first."
				vars.clearDiagnostics()
				return
			end

			if vars.IS_CATALOG_AVATAR_CREATOR then
				local ok, err = vars.wearAvatarThroughCatalog(selectedData)
				if ok then
					vars.tryOnActive = true
					vars.Status.Text = "[FE] Avatar worn through Catalog Avatar Creator."
					vars.clearDiagnostics()
					return
				end
				vars.tryOnActive = false
				vars.showDiagnostics("CAC avatar wear failed.", tostring(err))
				return
			end

			local character = vars.LocalPlayer.Character
			local initialHumanoid = character and character:FindFirstChildOfClass("Humanoid")
			if vars.placeholderMode and initialHumanoid and initialHumanoid.RigType == Enum.HumanoidRigType.R6 then
				vars.tryOnActive = true
				vars.Status.Text = "[...] Applying R6 placeholder..."
				vars.clearDiagnostics()
				local ok, err = vars.applyPlaceholderR6(selectedData)
				if ok then
					vars.Status.Text = "[OK] R6 placeholder active!"
					return
				end
				vars.tryOnActive = false
				vars.showDiagnostics("R6 placeholder failed.", tostring(err))
				return
			end
			if not character or not character.Parent then
				vars.showDiagnostics("Local try-on failed.", "Your character is not available yet. Waiting for spawn...")
				return
			end

			if vars.isCharacterCurrentlySitting(character, initialHumanoid) then
				vars.abortLocalTryOnForSeatedPlayer()
				return
			end

			vars.tryOnActive = true
			vars.stopLocalTryOn(true)
			vars.localTryOnBuildId = vars.localTryOnBuildId + 1
			local currentBuildId = vars.localTryOnBuildId
			vars.localTryOnBuilding = true
			vars.WearButton.Active = false
			vars.updateWearButtonState()
			vars.Status.Text = "[...] Building local avatar..."
			vars.clearDiagnostics()

			local rigType = vars.getEnumRigType(selectedData.RigType)
			local playerHumanoidForEmotes = initialHumanoid
			local lastTryOnError = "Unknown local avatar creation failure."
			local seatDetectedDuringBuild = false

			if initialHumanoid then
				vars.setLocalTryOnConnection("buildSeat", initialHumanoid.Seated, function(active)
					if active then
						seatDetectedDuringBuild = true
					end
				end)
			end

			local function seatBlockedDuringBuild()
				return seatDetectedDuringBuild or vars.isCharacterCurrentlySitting(character, initialHumanoid)
			end

			for attempt = 1, 3 do
				if seatBlockedDuringBuild() then
					vars.abortLocalTryOnForSeatedPlayer()
					return
				end
				if not vars.scriptAlive or currentBuildId ~= vars.localTryOnBuildId then
					vars.localTryOnBuilding = false
					vars.WearButton.Active = true
					vars.updateWearButtonState()
					return
				end

				if attempt > 1 then
					vars.Status.Text = string.format("[...] Retrying local avatar... (%d/3)", attempt)
					task.wait(0.1 * (attempt - 1))
					if seatBlockedDuringBuild() then
						vars.abortLocalTryOnForSeatedPlayer()
						return
					end
					if not vars.scriptAlive or currentBuildId ~= vars.localTryOnBuildId then
						vars.localTryOnBuilding = false
						vars.WearButton.Active = true
						vars.updateWearButtonState()
						return
					end
				end

				local description = vars.reconstructHumanoidDescription(selectedData.Properties)
				vars.mergePlayerEmotesIntoDescription(description, playerHumanoidForEmotes, rigType)

				local okCreate, modelOrError = pcall(function()
					return vars.Players:CreateHumanoidModelFromDescriptionAsync(description, rigType)
				end)
				pcall(function() description:Destroy() end)

				if seatBlockedDuringBuild() then
					if typeof(modelOrError) == "Instance" then
						pcall(function() modelOrError:Destroy() end)
					end
					vars.abortLocalTryOnForSeatedPlayer()
					return
				end

				if not okCreate or typeof(modelOrError) ~= "Instance" or not modelOrError:IsA("Model") then
					lastTryOnError = tostring(modelOrError)
					if modelOrError and typeof(modelOrError) == "Instance" then
						pcall(function() modelOrError:Destroy() end)
					end
					continue
				end

				local model = modelOrError
				local updateCloneAnims = nil
				local okSetup, setupError = pcall(function()
					model.Name = "LocalWearer_LocalTryOn"
					vars.applyBodyColors(model, selectedData.Properties)
					vars.applyHeadShapeToModel(model, selectedData.Properties)
					vars.applyRigidAccessoryRefinements(model, selectedData.Properties)

					local generatedRoot = model:FindFirstChild("HumanoidRootPart", true) or model.PrimaryPart or model:FindFirstChild("Head", true)
					local characterRoot = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart

					if not generatedRoot then error("Generated avatar missing root part.") end
					if not characterRoot then error("Your character missing root part.") end

					vars.prepareLocalModel(model)

					for _, instance in model:GetDescendants() do
						vars.disableLocalTryOnCollision(instance)
					end

					vars.setLocalTryOnConnection("collision", model.DescendantAdded, vars.disableLocalTryOnCollision)

					vars.setLocalTryOnConnection("preSimulation", vars.RunService.PreSimulation, vars.enforceLocalTryOnNoCollision)
					vars.enforceLocalTryOnNoCollision()

					vars.setLocalTryOnStagingVisibility(model, true)
					generatedRoot.CFrame = characterRoot.CFrame + Vector3.new(0, 100, 0)
					model.Parent = vars.Workspace
					if not vars.isLocalTryOnModelValid(model) then
						error("Generated avatar was removed or invalid immediately after entering Workspace.")
					end

					vars.localTryOnModel = model

					vars.RunService.Heartbeat:Wait()
					if seatBlockedDuringBuild() then
						error("Local try-on blocked: player became seated during avatar build.")
					end
					if not vars.isLocalTryOnModelValid(model) then
						error("Generated avatar did not survive initial rig settling.")
					end

					generatedRoot = model:FindFirstChild("HumanoidRootPart", true) or model.PrimaryPart or model:FindFirstChild("Head", true)
					if not generatedRoot then error("Generated avatar root disappeared after rig settling.") end

					generatedRoot.CFrame = characterRoot.CFrame

					local initialState = initialHumanoid and initialHumanoid:GetState()
					local initiallySwimming = initialState == Enum.HumanoidStateType.Swimming

					vars.currentVerticalOffset = Vector3.zero
					vars.localTryOnRootPart = generatedRoot
					vars.localTryOnSwimOffset = vars.calculateLocalTryOnSwimOffset(character, model, characterRoot, generatedRoot)
					local cloneFeetY = vars.getFeetBottomY(model)
					vars.localTryOnNeutralCloneFeetRootOffsetY = cloneFeetY and (cloneFeetY - characterRoot.Position.Y) or nil
					vars.localTryOnGroundOffset = vars.calculateGroundOffsetFromCurrentPlacement(character, model, Vector3.zero)
					if not vars.localTryOnGroundOffset then
						error("Could not establish initial feet-to-feet ground alignment.")
					end
					vars.localTryOnGroundOffsetValid = true
					vars.localTryOnSeatedHipOffsetValid = false
					vars.localTryOnPositionMode = "Ground"
					vars.localTryOnSeatCalibrationPending = false
					vars.localTryOnSeatCalibrationToken = vars.localTryOnSeatCalibrationToken + 1
					vars.localTryOnGroundCalibrationFrames = 0
					vars.localTryOnSwimTransitionActive = false
					vars.localTryOnSwimTransitionStart = Vector3.zero
					vars.localTryOnSwimTransitionStartedAt = 0
					vars.localTryOnLastSwimming = initiallySwimming
					vars.localTryOnSeatPart = nil

					vars.currentVerticalOffset = initiallySwimming and vars.localTryOnSwimOffset or vars.localTryOnGroundOffset
					vars.localTryOnRootPart.CFrame = characterRoot.CFrame + vars.currentVerticalOffset

					vars.enforceLocalTryOnNoCollision()
					vars.setLocalTryOnStagingVisibility(model, false)
					vars.localTryOnHiddenInFirstPerson = false
					vars.setLocalTryOnFirstPersonVisibility(vars.isFirstPersonCamera(character))

					updateCloneAnims = vars.bindAnimationSync(character, model, selectedData.Properties, selectedData.RigType)

					if seatBlockedDuringBuild() then
						error("Local try-on blocked: player became seated during avatar build.")
					end

					if not vars.isLocalTryOnModelValid(model) then
						error("Generated avatar did not survive animation setup.")
					end

					vars.hideCharacterLocally(character)

					task.spawn(function()
						if vars.scriptAlive and model.Parent and model:IsDescendantOf(vars.Workspace) then
							vars.preloadAvatarVisualContent(model)
						end
					end)
				end)

				if not okSetup then
					if vars.localTryOnModel == model then vars.localTryOnModel = nil end
					vars.setLocalTryOnConnection("collision", nil)
					vars.setLocalTryOnConnection("preSimulation", nil)
					pcall(function() model:Destroy() end)
					lastTryOnError = tostring(setupError)
					if seatBlockedDuringBuild() then
						vars.abortLocalTryOnForSeatedPlayer()
						return
					end
				end

				if okSetup and vars.scriptAlive and currentBuildId == vars.localTryOnBuildId and vars.isLocalTryOnModelValid(model) then
					if seatBlockedDuringBuild() then
						vars.abortLocalTryOnForSeatedPlayer()
						return
					end

					vars.destroyOrphanedLocalTryOnModels(model)
					vars.enforceLocalTryOnNoCollision()
					vars.setLocalTryOnConnection("buildSeat", nil)
					vars.localTryOnBuilding = false
					vars.WearButton.Active = true
					vars.setLocalTryOnConnection("position", vars.RunService.RenderStepped, function()
						if not vars.scriptAlive then return end

						if not vars.localTryOnModel or not vars.localTryOnModel:IsDescendantOf(vars.Workspace) then
							if vars.tryOnActive and not vars.localTryOnBuilding and not vars.localTryOnMissingRecoveryPending then
								vars.localTryOnMissingRecoveryPending = true
								local missingBuildId = vars.localTryOnBuildId
								task.delay(0.15, function()
									vars.localTryOnMissingRecoveryPending = false
									if not vars.scriptAlive or missingBuildId ~= vars.localTryOnBuildId or vars.localTryOnBuilding or not vars.tryOnActive then return end
									if not vars.localTryOnModel or not vars.localTryOnModel:IsDescendantOf(vars.Workspace) then
										vars.stopLocalTryOn(false)
										vars.Status.Text = "[!] Local try-on was removed by this experience. Original avatar restored."
										vars.showDiagnostics(
											"Local try-on unavailable in this experience.",
											"The generated avatar was removed after creation. Your real avatar has been restored. Try again; some games replace or restrict local Humanoid models."
										)
									end
								end)
							end
							return
						end

						vars.localTryOnMissingRecoveryPending = false
						vars.enforceLocalTryOnNoCollision()

						if not character or not character.Parent then
							vars.stopLocalTryOn(vars.tryOnActive)
							vars.updateWearButtonState()
							if vars.tryOnActive then vars.Status.Text = "[...] Character respawning..." end
							return
						end

						local characterRoot = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
						local playerHumanoid = character:FindFirstChildOfClass("Humanoid")

						if not characterRoot or not vars.localTryOnRootPart then
							vars.stopLocalTryOn(vars.tryOnActive)
							vars.updateWearButtonState()
							if vars.tryOnActive then vars.Status.Text = "[...] Waiting for character..." end
							return
						end

						local currentState = playerHumanoid and playerHumanoid:GetState()
						local isSwimming = (currentState == Enum.HumanoidStateType.Swimming)
						local isSeated = playerHumanoid and (playerHumanoid.Sit or playerHumanoid.SeatPart ~= nil or currentState == Enum.HumanoidStateType.Seated) or false
						local seatPart = playerHumanoid and playerHumanoid.SeatPart or nil

						if not isSeated and isSwimming ~= vars.localTryOnLastSwimming then
							vars.localTryOnLastSwimming = isSwimming
							vars.localTryOnSwimTransitionActive = isSwimming or vars.localTryOnGroundOffsetValid
							vars.localTryOnSwimTransitionStart = vars.currentVerticalOffset
							vars.localTryOnSwimTransitionStartedAt = os.clock()
						elseif isSeated then
							vars.localTryOnLastSwimming = isSwimming
							vars.localTryOnSwimTransitionActive = false
						end

						if updateCloneAnims then updateCloneAnims() end

						local targetOffset = vars.currentVerticalOffset

						if isSeated then
							if (vars.localTryOnPositionMode ~= "Seat" and not vars.localTryOnSeatCalibrationPending) or vars.localTryOnSeatPart ~= seatPart then
								vars.localTryOnPositionMode = "SeatCalibration"
								vars.localTryOnGroundCalibrationFrames = 0
								vars.localTryOnSeatPart = seatPart
								vars.localTryOnSeatedHipOffsetValid = false
								vars.localTryOnSeatTransitionActive = false
								if not vars.localTryOnSeatCalibrationPending then
									vars.scheduleSeatHipCalibrationAfterHeartbeat(character, vars.localTryOnModel, playerHumanoid, seatPart, vars.localTryOnGroundOffset)
								end
							end

							if vars.localTryOnSeatedHipOffsetValid then
								if not vars.localTryOnSeatTransitionActive then
									vars.localTryOnSeatTransitionActive = true
									vars.localTryOnSeatTransitionStartLocal = characterRoot.CFrame:VectorToObjectSpace(vars.currentVerticalOffset)
									vars.localTryOnSeatTransitionStartedAt = os.clock()
								end

								local alpha = math.clamp((os.clock() - vars.localTryOnSeatTransitionStartedAt) / 0.16, 0, 1)
								local eased = alpha * alpha * (3 - 2 * alpha)
								local blendedLocalOffset = vars.localTryOnSeatTransitionStartLocal:Lerp(vars.localTryOnSeatedHipOffsetLocal, eased)
								targetOffset = characterRoot.CFrame:VectorToWorldSpace(blendedLocalOffset)
							else
								targetOffset = vars.currentVerticalOffset
							end
						else
							if vars.localTryOnPositionMode == "Seat" or vars.localTryOnPositionMode == "SeatCalibration" then
								vars.localTryOnSeatCalibrationToken = vars.localTryOnSeatCalibrationToken + 1
								vars.localTryOnSeatCalibrationPending = false
								vars.localTryOnSeatPart = nil
								vars.localTryOnSeatedHipOffsetValid = false
								vars.localTryOnSeatTransitionActive = false
								vars.localTryOnSeatTransitionStartLocal = Vector3.zero
								vars.localTryOnSeatTransitionStartedAt = 0
								if vars.localTryOnGroundOffsetValid then
									vars.localTryOnPositionMode = "Ground"
									vars.localTryOnGroundCalibrationFrames = 0
									targetOffset = isSwimming and vars.localTryOnSwimOffset or vars.localTryOnGroundOffset
								else
									vars.localTryOnPositionMode = "GroundCalibration"
									vars.localTryOnGroundCalibrationFrames = 2
								end
							end

							if vars.localTryOnPositionMode == "GroundCalibration" then
								if not isSwimming and vars.isGroundPlacementState(currentState) then
									if not vars.isPlayerSitAnimationCleared(character) then
										vars.localTryOnGroundCalibrationFrames = 2
									elseif vars.localTryOnGroundCalibrationFrames > 0 then
										vars.localTryOnGroundCalibrationFrames = vars.localTryOnGroundCalibrationFrames - 1
									end
									if vars.localTryOnGroundCalibrationFrames == 0 and vars.isPlayerSitAnimationCleared(character) then
										local groundOffset = vars.calculateGroundOffsetFromNeutralCloneFeet(character, characterRoot)
										if groundOffset then
											vars.localTryOnGroundOffset = groundOffset
											vars.localTryOnGroundOffsetValid = true
											vars.localTryOnPositionMode = "Ground"
											targetOffset = groundOffset
										else
											vars.localTryOnGroundCalibrationFrames = 1
										end
									end
								else
									vars.localTryOnGroundCalibrationFrames = 2
								end
								targetOffset = (vars.localTryOnPositionMode == "Ground") and vars.localTryOnGroundOffset or targetOffset
							elseif isSwimming then
								local desiredSwimOffset = vars.localTryOnSwimOffset
								if vars.localTryOnSwimTransitionActive then
									local alpha = math.clamp((os.clock() - vars.localTryOnSwimTransitionStartedAt) / 0.16, 0, 1)
									local eased = alpha * alpha * (3 - 2 * alpha)
									targetOffset = vars.localTryOnSwimTransitionStart:Lerp(desiredSwimOffset, eased)
									if alpha >= 1 then
										vars.localTryOnSwimTransitionActive = false
										targetOffset = desiredSwimOffset
									end
								else
									targetOffset = desiredSwimOffset
								end
							else
								local desiredGroundOffset = vars.localTryOnGroundOffset
								if vars.localTryOnSwimTransitionActive then
									local alpha = math.clamp((os.clock() - vars.localTryOnSwimTransitionStartedAt) / 0.16, 0, 1)
									local eased = alpha * alpha * (3 - 2 * alpha)
									targetOffset = vars.localTryOnSwimTransitionStart:Lerp(desiredGroundOffset, eased)
									if alpha >= 1 then
										vars.localTryOnSwimTransitionActive = false
										targetOffset = desiredGroundOffset
									end
								else
									targetOffset = desiredGroundOffset
								end
							end
						end

						vars.currentVerticalOffset = targetOffset
						vars.localTryOnRootPart.CFrame = characterRoot.CFrame + vars.currentVerticalOffset
						if vars.retargetTags then pcall(vars.retargetTags) end

						vars.enforceCharacterHidden()
						vars.setLocalTryOnFirstPersonVisibility(vars.isFirstPersonCamera(character))
					end)

					vars.updateWearButtonState()
					vars.Status.Text = "[OK] Local try-on active!"
					return
				end

				lastTryOnError = tostring(setupError)
				pcall(function() model:Destroy() end)
				vars.localTryOnModel = nil
				vars.localTryOnRootPart = nil
				vars.localTryOnGroundOffset = Vector3.zero
				vars.localTryOnSwimOffset = Vector3.zero
				vars.currentVerticalOffset = Vector3.zero
				vars.localTryOnSeatedHipOffsetValid = false
				vars.localTryOnSeatPart = nil
				vars.localTryOnPositionMode = "Ground"
				vars.localTryOnSeatCalibrationPending = false
				vars.localTryOnSeatCalibrationToken = vars.localTryOnSeatCalibrationToken + 1
				vars.resetLocalTryOnState()
				vars.disconnectLocalTryOnConnections()
			end

			vars.setLocalTryOnConnection("buildSeat", nil)
			vars.localTryOnBuilding = false
			vars.WearButton.Active = true
			vars.updateWearButtonState()
			vars.showDiagnostics("Local try-on failed.", lastTryOnError)
		end

		vars.bindCharacterLifecycle = function(character)
			local bound = vars.boundCharacter
			local model = vars.localTryOnModel
			if bound and character and bound.Parent and model and model.Parent then
				if bound == character then return end
				local boundHumanoid = bound:FindFirstChildOfClass("Humanoid")
				if boundHumanoid and boundHumanoid.Health > 0 then return end
			end
			vars.disconnectConnection(vars.deathConnection)
			vars.deathConnection = nil

			if not character then return end

			task.spawn(function()
				local humanoid = character:WaitForChild("Humanoid", 10)
				local root = character:WaitForChild("HumanoidRootPart", 10)

				if not humanoid or not root or not vars.scriptAlive then return end

				vars.deathConnection = humanoid.Died:Connect(function()
					if vars.tryOnActive or vars.localTryOnModel or vars.localTryOnBuilding then
						vars.stopLocalTryOn(true)
						vars.WearButton.Active = false
						vars.updateWearButtonState()
						vars.Status.Text = "[...] Character died. Respawning try-on..."
					end
				end)

				if vars.tryOnActive and vars.ui.selectedAvatar and vars.scriptAlive then
					task.wait(0.15)
					if vars.scriptAlive and vars.LocalPlayer.Character == character then
						vars.tryOnSelectedAvatarLocally()
					end
				else
					vars.WearButton.Active = true
					vars.updateWearButtonState()
				end
			end)
		end

		vars.characterAddedConnection = vars.LocalPlayer.CharacterAdded:Connect(vars.bindCharacterLifecycle)
		if vars.LocalPlayer.Character then vars.bindCharacterLifecycle(vars.LocalPlayer.Character) end
		local tags = {}
		local images = {}
		local myId = tostring(vars.LocalPlayer.UserId)
		local idPattern = "%f[%d]" .. myId .. "%f[%D]"
		local tagModel = nil
		local function liftOf(gui, state)
			if not (state and state.lift) then return end
			local cur = gui.StudsOffsetWorldSpace
			if state.wrote and cur == state.wrote then return end
			state.base = cur
			state.wrote = cur - Vector3.new(0, state.lift, 0)
			gui.StudsOffsetWorldSpace = state.wrote
		end
		local function redirect(gui)
			local state = tags[gui]
			if state == nil then return end
			local ad = gui.Adornee
			if state and state.twin and ad == state.twin then ad = state.real end
			local model, character = tagModel, vars.LocalPlayer.Character
			local target = ad
			local nextState = false
			if model and character and ad and ad:IsA("BasePart") and ad:IsDescendantOf(character) then
				local twin = model:FindFirstChild(ad.Name) or model:FindFirstChild(ad.Name, true)
				local lift = nil
				if ad.Name == "HumanoidRootPart" and string.sub(gui.Name, 1, 11) == "BubbleChat_" then
					local head, root = model:FindFirstChild("Head"), model:FindFirstChild("HumanoidRootPart")
					if head and root and head:IsA("BasePart") and root:IsA("BasePart") then
						twin = head
						lift = root.CFrame:PointToObjectSpace(head.Position).Y
					end
				end
				if twin and twin:IsA("BasePart") then
					target = twin
					nextState = {real = ad, twin = twin, lift = lift}
					if lift and state and state.lift then
						nextState.base, nextState.wrote = state.base, state.wrote
					end
				end
			end
			local restore = state and state.lift and not (nextState and nextState.lift) and state.wrote and gui.StudsOffsetWorldSpace == state.wrote
			tags[gui] = nextState
			if restore then gui.StudsOffsetWorldSpace = state.base end
			if gui.Adornee ~= target then gui.Adornee = target end
			if tags[gui] ~= nextState then return end
			if nextState and nextState.lift then
				if nextState.wrote and gui.StudsOffsetWorldSpace == nextState.wrote then
					local want = nextState.base - Vector3.new(0, nextState.lift, 0)
					if want ~= nextState.wrote then
						nextState.wrote = want
						gui.StudsOffsetWorldSpace = want
					end
				else
					nextState.wrote = nil
					liftOf(gui, nextState)
				end
			end
		end
		local function retarget()
			local model = vars.tryOnActive and vars.localTryOnModel or nil
			if model and not model.Parent then model = nil end
			if model == tagModel then return end
			tagModel = model
			for gui in tags do
				if gui.Parent then
					pcall(redirect, gui)
				else
					tags[gui] = nil
				end
			end
		end
		vars.retargetTags = retarget
		local function swapImage(obj)
			local img = obj.Image
			local to = tonumber(_G._nv_charUserId)
			if to and string.find(img, idPattern) then
				images[obj] = img
				obj.Image = string.gsub(img, idPattern, tostring(to))
			elseif not to and images[obj] then
				local original = images[obj]
				images[obj] = false
				obj.Image = original
			end
		end
		local worn = {}
		local redirecting = false
		local function learnNames(userId)
			worn = {id = userId}
			task.spawn(function()
				local ok, info = pcall(function()
					return game:GetService("UserService"):GetUserInfosByUserIdsAsync({userId})[1]
				end)
				if worn.id ~= userId then return end
				if ok and type(info) == "table" then
					worn.display, worn.name = info.DisplayName, info.Username
				else
					local okName, name = pcall(function() return vars.Players:GetNameFromUserIdAsync(userId) end)
					if okName then worn.display, worn.name = name, name end
				end
			end)
		end
		local function shownName()
			local fake = _G._nv_spoof_display
			if type(fake) == "string" and fake ~= "" then return fake end
			return vars.LocalPlayer.DisplayName
		end
		local function swapWord(text, from, to)
			local i, j = string.find(text, from, 1, true)
			if not i then return nil end
			return string.sub(text, 1, i - 1) .. to .. string.sub(text, j + 1)
		end
		local function inspectHeader(label)
			local wornId = tonumber(_G._nv_charUserId)
			if not wornId then return end
			local text = label.Text
			if text == "" or label:GetAttribute("NvCharWrote") == text then return end
			local renamed = worn.display and worn.display ~= "" and swapWord(text, worn.display, shownName())
			if renamed then
				label:SetAttribute("NvCharWrote", renamed)
				label.Text = renamed
				return
			end
			local me = vars.LocalPlayer.DisplayName
			local fake = _G._nv_spoof_display
			local isMe = string.find(text, me, 1, true) or (type(fake) == "string" and fake ~= "" and string.find(text, fake, 1, true))
			if not isMe or redirecting then return end
			redirecting = true
			task.defer(function()
				local guiService = game:GetService("GuiService")
				pcall(function() guiService:CloseInspectMenu() end)
				task.wait(0.1)
				pcall(function() guiService:InspectPlayerFromUserId(wornId) end)
				task.delay(1, function() redirecting = false end)
			end)
		end
		local function watch(obj)
			if obj:IsA("BillboardGui") then
				if tags[obj] == nil then
					tags[obj] = false
					obj:GetPropertyChangedSignal("Adornee"):Connect(function() pcall(redirect, obj) end)
					obj:GetPropertyChangedSignal("StudsOffsetWorldSpace"):Connect(function()
						local state = tags[obj]
						if state and state.lift then pcall(liftOf, obj, state) end
					end)
					pcall(redirect, obj)
				end
			elseif obj:IsA("TextLabel") and obj.Name == "HeaderText" and obj:FindFirstAncestor("InspectAndBuy") then
				obj:GetPropertyChangedSignal("Text"):Connect(function() pcall(inspectHeader, obj) end)
				pcall(inspectHeader, obj)
			elseif (obj:IsA("ImageLabel") or obj:IsA("ImageButton")) and images[obj] == nil then
				images[obj] = false
				obj:GetPropertyChangedSignal("Image"):Connect(function() swapImage(obj) end)
				obj.Destroying:Connect(function() images[obj] = nil end)
				if tonumber(_G._nv_charUserId) then swapImage(obj) end
			end
		end
		local function refreshImages()
			for obj in images do
				if obj.Parent then pcall(swapImage, obj) end
			end
		end
		local watched = false
		local function startWatching()
			if watched then return end
			watched = true
			local roots = {}
			pcall(function() roots[#roots + 1] = vars.CoreGui end)
			pcall(function() roots[#roots + 1] = vars.LocalPlayer:WaitForChild("PlayerGui", 5) end)
			for _, root in roots do
				pcall(function()
					for _, obj in root:GetDescendants() do watch(obj) end
					root.DescendantAdded:Connect(function(obj) pcall(watch, obj) end)
				end)
			end
			pcall(function()
				vars.RunService:BindToRenderStep("NovolineCharTags", Enum.RenderPriority.Last.Value + 1, function()
					if vars.scriptAlive then pcall(retarget) end
				end)
			end)
		end
		local function refreshPictures()
			if _G._nv_refreshSelfThumbs then pcall(_G._nv_refreshSelfThumbs) end
			pcall(refreshImages)
		end
		_G._nv_charWear = function(username)
			if vars.localTryOnBuilding then return false, "Still loading the last avatar." end
			local data, problem = vars.buildSavedAvatarDataFromUsername(username)
			if not data then return false, problem end
			if vars.tryOnActive or vars.localTryOnModel or vars.placeholderR6Active then
				vars.tryOnActive = false
				vars.stopLocalTryOn(false)
			end
			vars.ui.selectedAvatar = data
			task.spawn(vars.tryOnSelectedAvatarLocally)
			_G._nv_charUserId = data.UserId
			learnNames(data.UserId)
			startWatching()
			refreshPictures()
			return true, data
		end
		_G._nv_charStop = function()
			vars.ui.selectedAvatar = nil
			_G._nv_charUserId = nil
			refreshPictures()
			pcall(retarget)
			if not (vars.tryOnActive or vars.localTryOnModel or vars.localTryOnBuilding or vars.placeholderR6Active) then return false end
			vars.tryOnActive = false
			vars.stopLocalTryOn(false)
			return true
		end
		local function remember()
			if type(saveSettings) == "function" then pcall(saveSettings) end
		end
		_G._nv_charSet = function(name)
			name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("^@", "")
			if name == "" then
				_G._nv_charName = ""
				_G._nv_charStop()
				remember()
				return true
			end
			local ok, res = _G._nv_charWear(name)
			if not ok then return false, res end
			_G._nv_charName = res.Username or name
			remember()
			return true, res
		end
		_G._nv_charApply = function()
			local name = _G._nv_charName
			if type(name) ~= "string" or name == "" then
				if vars.tryOnActive or vars.localTryOnModel then _G._nv_charStop() end
				return
			end
			local picked = vars.ui.selectedAvatar
			if picked and picked.Username == name then return end
			task.spawn(function()
				local me = vars.LocalPlayer
				local character = me.Character or me.CharacterAdded:Wait()
				character:WaitForChild("HumanoidRootPart", 10)
				if _G._nv_charName ~= name then return end
				local ok, problem = _G._nv_charWear(name)
				if not ok then say(problem) end
			end)
		end
		task.defer(_G._nv_charApply)
	end)
	if not ok then warn("Novoline char: " .. tostring(err)) end
end

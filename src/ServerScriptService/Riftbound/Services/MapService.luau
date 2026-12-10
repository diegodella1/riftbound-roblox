--!strict
-- Riftbound: Map Lifecycle & Lighting Service

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapsConfig = require(ReplicatedStorage.Riftbound.Config.MapsConfig)
local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local MapBuilderService = require(script.Parent.MapBuilderService)
local NavigationService = require(script.Parent.NavigationService)

local MapService = {}

local lobbyFolder: Folder = Workspace:FindFirstChild("RiftboundLobby") :: Folder
local mapFolder: Folder = Workspace:FindFirstChild("RiftboundMap") :: Folder
local lobbySpawnPos = Vector3.new(0, 204, 14)

local currentMapId: string? = nil
local currentHazards: { BasePart } = {}
local currentCoreModel: Model? = nil

function MapService.Init()
	lobbyFolder = Workspace:WaitForChild("RiftboundLobby") :: Folder
	mapFolder = Workspace:WaitForChild("RiftboundMap") :: Folder
	lobbySpawnPos = MapBuilderService.BuildLobby(lobbyFolder)
end

function MapService.GetLobbySpawn(): Vector3
	return lobbySpawnPos
end

function MapService.GetCurrentMapId(): string?
	return currentMapId
end

function MapService.GetCurrentMapDef()
	if not currentMapId then
		return nil
	end
	return MapsConfig.Items[currentMapId]
end

function MapService.GetHazardParts(): { BasePart }
	return currentHazards
end

function MapService.GetCoreModel(): Model?
	return currentCoreModel
end

function MapService.ApplyLighting(mapId: string?)
	local def = if mapId then MapsConfig.Items[mapId] else MapsConfig.Items.TheGate
	if not def then
		return
	end
	Lighting.ClockTime = def.Lighting.ClockTime
	Lighting.Ambient = def.Lighting.Ambient
	Lighting.OutdoorAmbient = def.Lighting.OutdoorAmbient
	Lighting.Brightness = def.Lighting.Brightness
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmo then
		atmo.Color = def.Lighting.FogColor
		atmo.Decay = def.Lighting.Ambient
		atmo.Density = 0.28
	end
end

function MapService.TweenAtmosphere(preset: any, duration: number?)
	if not preset then return end
	local dur = duration or 2.2
	local info = TweenInfo.new(dur, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	TweenService:Create(Lighting, info, {
		ClockTime = preset.ClockTime,
		Brightness = preset.Brightness,
		Ambient = preset.Ambient,
		OutdoorAmbient = preset.OutdoorAmbient,
	}):Play()

	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmo then
		atmo = Instance.new("Atmosphere")
		atmo.Parent = Lighting
	end
	TweenService:Create(atmo, info, {
		Color = preset.FogColor,
		Decay = preset.FogDecay,
		Density = preset.FogDensity or 0.34,
	}):Play()
end

function MapService._BuildCoreRefugeRing(coreModel: Model?)
	if not coreModel or not coreModel.PrimaryPart then return end
	local corePos = coreModel.PrimaryPart.Position
	local r = GameConfig.CORE_REFUGE.Radius
	local ring = Instance.new("Part")
	ring.Name = "CoreRefugeAura"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.25, r * 2, r * 2)
	ring.CFrame = CFrame.new(corePos.X, 0.22, corePos.Z) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = Color3.fromRGB(95, 225, 175)
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.84
	ring.Anchored = true
	ring.CanCollide = false
	ring.CastShadow = false
	ring.Parent = mapFolder

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(110, 235, 185)
	light.Brightness = 1.6
	light.Range = r + 6
	light.Parent = coreModel.PrimaryPart
end

function MapService.UnloadMap()
	mapFolder:ClearAllChildren()
	currentMapId = nil
	currentHazards = {}
	currentCoreModel = nil
	MapService.ApplyLighting(nil)
end

function MapService.LoadMap(mapId: string): boolean
	local mapDef = MapsConfig.Items[mapId]
	if not mapDef then
		return false
	end

	MapService.UnloadMap()
	currentMapId = mapId

	local blockedCells, hazards, coreModel = MapBuilderService.BuildMap(mapFolder, mapId)
	currentHazards = hazards
	currentCoreModel = coreModel
	MapService._BuildCoreRefugeRing(coreModel)

	NavigationService.InitGrid(
		mapDef.Origin,
		mapDef.GridWidth,
		mapDef.GridDepth,
		mapDef.CoreCell,
		mapDef.Spawns,
		blockedCells
	)

	MapService.ApplyLighting(mapId)
	return true
end

function MapService.GetPlayerMatchSpawn(index: number): Vector3
	local def = MapService.GetCurrentMapDef()
	if not def then
		return lobbySpawnPos
	end
	local offset = Vector3.new(((index - 1) % 4 - 1.5) * 4, 0, 0)
	return def.PlayerSpawn + offset
end

return MapService

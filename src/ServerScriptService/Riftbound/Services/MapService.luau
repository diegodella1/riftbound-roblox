--!strict
-- Riftbound: Map Lifecycle & Lighting Service

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapsConfig = require(ReplicatedStorage.Riftbound.Config.MapsConfig)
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
	end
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

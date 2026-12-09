--!strict
-- Riftbound: Trap Placement Preview & Inspection Controller (Colorblind-Safe Valid/Invalid Ghost, Rotation, Inspect)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local TrapsConfig = require(ReplicatedStorage.Riftbound.Config.TrapsConfig)
local MapsConfig = require(ReplicatedStorage.Riftbound.Config.MapsConfig)
local TrapGrid = require(ReplicatedStorage.Riftbound.Shared.TrapGrid)

local BuildController = {}

local localPlayer = Players.LocalPlayer
local RequestAction: RemoteEvent

local selectedTrapId: string? = nil
local rotationSteps = 0
local ghostPart: Part? = nil
local ghostLabel: TextLabel? = nil
local lastValid = false
local lastPlacePos = Vector3.zero
local lastPlaceNormal = Vector3.yAxis
local currentMapId = "TheGate"
local currentGold = 0

BuildController.OnInspectTrap = nil :: ((trapInfo: any) -> ())?
BuildController.OnBuildModeChanged = nil :: ((trapId: string?) -> ())?

local function destroyGhost()
	if ghostPart then
		ghostPart:Destroy()
		ghostPart = nil
		ghostLabel = nil
	end
end

local function createGhost(trapId: string)
	destroyGhost()
	local def = TrapsConfig.Items[trapId]
	if not def then return end

	local p = Instance.new("Part")
	p.Name = "RiftTrapGhost"
	p.Anchored = true
	p.CanCollide = false
	p.Material = Enum.Material.ForceField
	p.Transparency = 0.45
	p.Size = if def.Surface == "Wall" then Vector3.new(4.8, 4.8, 1.0)
		elseif def.Id == "Barricade" then Vector3.new(5.5, 5.4, 2.4)
		elseif def.Surface == "Ceiling" then Vector3.new(4.8, 2.5, 4.8)
		else Vector3.new(5.4, 0.8, 5.4)
	p.Parent = Workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 210, 0, 34)
	bb.StudsOffset = Vector3.new(0, 3.8, 0)
	bb.AlwaysOnTop = true
	bb.Parent = p

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(16, 14, 22)
	lbl.BackgroundTransparency = 0.2
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = lbl

	ghostPart = p
	ghostLabel = lbl
end

function BuildController.Init()
	RequestAction = ReplicatedStorage.Riftbound.Remotes:WaitForChild("RequestAction") :: RemoteEvent

	RunService.RenderStepped:Connect(function()
		if not selectedTrapId or not ghostPart then
			return
		end
		BuildController._UpdateGhost()
	end)
end

function BuildController.SetContext(mapId: string, gold: number)
	currentMapId = mapId
	currentGold = gold
end

function BuildController.IsBuilding(): boolean
	return selectedTrapId ~= nil
end

function BuildController.SelectTrap(trapId: string?)
	if trapId == selectedTrapId then
		selectedTrapId = nil
		destroyGhost()
	else
		selectedTrapId = trapId
		rotationSteps = 0
		if trapId then
			createGhost(trapId)
		else
			destroyGhost()
		end
	end
	if BuildController.OnBuildModeChanged then
		BuildController.OnBuildModeChanged(selectedTrapId)
	end
end

function BuildController.Cancel()
	if selectedTrapId then
		BuildController.SelectTrap(nil)
	end
end

function BuildController.Rotate()
	if selectedTrapId then
		rotationSteps = (rotationSteps + 1) % 4
	end
end

function BuildController._UpdateGhost()
	local trapId = selectedTrapId
	local gp = ghostPart
	local lbl = ghostLabel
	if not trapId or not gp or not lbl then return end
	local def = TrapsConfig.Items[trapId]
	local mapDef = MapsConfig.Items[currentMapId]
	local cam = Workspace.CurrentCamera
	local char = localPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not def or not mapDef or not cam or not hrp then return end

	local mousePos = UserInputService:GetMouseLocation()
	local ray = cam:ViewportPointToRay(mousePos.X, mousePos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local mapFolder = Workspace:FindFirstChild("RiftboundMap")
	if mapFolder then
		params.FilterDescendantsInstances = { mapFolder }
	end

	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 120, params)
	if not hit then
		gp.CFrame = CFrame.new(0, -500, 0)
		lastValid = false
		return
	end

	local surface = TrapGrid.ClassifySurface(hit.Normal)
	local dist = (hrp.Position - hit.Position).Magnitude
	local valid = true
	local reason = "OK [Click para colocar | R rotar]"

	if dist > GameConfig.PLAYER.BuildMaxDistance then
		valid = false
		reason = "X DEMASIADO LEJOS"
	elseif surface ~= def.Surface then
		valid = false
		reason = "X REQUIERE " .. string.upper(def.Surface)
	elseif currentGold < def.GoldCost then
		valid = false
		reason = "X ORO INSUFICIENTE (" .. tostring(def.GoldCost) .. ")"
	end

	local gx, gz = TrapGrid.WorldToCell(mapDef.Origin, mapDef.GridWidth, mapDef.GridDepth, hit.Position)
	if surface == "Floor" then
		local snapped = TrapGrid.CellToWorld(mapDef.Origin, mapDef.GridWidth, mapDef.GridDepth, gx, gz, mapDef.Origin.Y + gp.Size.Y * 0.5)
		gp.CFrame = CFrame.new(snapped) * CFrame.Angles(0, math.rad(rotationSteps * 90), 0)
		lastPlacePos = TrapGrid.CellToWorld(mapDef.Origin, mapDef.GridWidth, mapDef.GridDepth, gx, gz, mapDef.Origin.Y)
	elseif surface == "Wall" then
		local pos, cf = TrapGrid.SnapWallPosition(hit.Position, hit.Normal)
		gp.CFrame = cf
		lastPlacePos = hit.Position
	else
		local snapped = TrapGrid.CellToWorld(mapDef.Origin, mapDef.GridWidth, mapDef.GridDepth, gx, gz, hit.Position.Y - gp.Size.Y * 0.5)
		gp.CFrame = CFrame.new(snapped)
		lastPlacePos = hit.Position
	end

	lastPlaceNormal = hit.Normal
	lastValid = valid

	gp.Color = if valid then Color3.fromRGB(65, 235, 130) else Color3.fromRGB(240, 70, 70)
	lbl.TextColor3 = if valid then Color3.fromRGB(110, 255, 165) else Color3.fromRGB(255, 115, 115)
	lbl.Text = def.Name .. " | " .. reason
end

function BuildController.TryConfirmPlacement(): boolean
	if not selectedTrapId then
		return false
	end
	if not lastValid then
		return true -- Consume click so we don't accidentally attack while building
	end
	RequestAction:FireServer("PlaceTrap", {
		TrapId = selectedTrapId,
		Position = lastPlacePos,
		Normal = lastPlaceNormal,
		Rotation = rotationSteps,
	})
	return true
end

-- Inspect nearest owned placed trap for Upgrade / Sell
function BuildController.InspectNearestTrap()
	local char = localPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local trapsFolder = Workspace:FindFirstChild("RiftboundTraps")
	if not hrp or not trapsFolder then return end

	local bestModel: Model? = nil
	local bestDist = 14
	for _, m in ipairs(trapsFolder:GetChildren()) do
		if m:IsA("Model") and m.PrimaryPart then
			local d = (m.PrimaryPart.Position - hrp.Position).Magnitude
			if d < bestDist then
				bestDist = d
				bestModel = m
			end
		end
	end

	if bestModel and BuildController.OnInspectTrap then
		BuildController.OnInspectTrap({
			InstanceId = bestModel:GetAttribute("TrapInstanceId"),
			TrapType = bestModel:GetAttribute("TrapType"),
			OwnerUserId = bestModel:GetAttribute("OwnerUserId"),
			OwnerName = bestModel:GetAttribute("OwnerName"),
			Tier = bestModel:GetAttribute("Tier") or 1,
		})
	end
end

return BuildController

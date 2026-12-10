--!strict
-- Riftbound: Trap Service (All 15 Traps, Atomic Placement, Barricade BFS, 3 Tiers, Animated Parts, Owner Security)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local TrapsConfig = require(ReplicatedStorage.Riftbound.Config.TrapsConfig)
local TrapGrid = require(ReplicatedStorage.Riftbound.Shared.TrapGrid)
local NavigationService = require(script.Parent.NavigationService)
local EconomyService = require(script.Parent.EconomyService)
local StatusEffectService = require(script.Parent.StatusEffectService)
local EnemyService = require(script.Parent.EnemyService)
local MapService = require(script.Parent.MapService)
local AchievementService = require(script.Parent.AchievementService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local TrapService = {}

export type PlacedTrap = {
	Id: string,
	TrapId: string,
	Def: any,
	OwnerUserId: number,
	Tier: number,
	TotalInvested: number,
	Surface: string,
	CellKey: string,
	GridX: number,
	GridZ: number,
	Position: Vector3,
	Forward: Vector3,
	Model: Model,
	AnimPart: BasePart?,
	AnimBaseCF: CFrame?,
	State: string, -- "Ready" | "Anticipate" | "Active" | "Cooldown" | "TarRecover"
	CooldownUntil: number,
	Hp: number,
	MaxHp: number,
	Alive: boolean,
}

local trapsFolder: Folder = Workspace:FindFirstChild("RiftboundTraps") :: Folder
local StateSync: RemoteEvent = ReplicatedStorage.Riftbound.Remotes:FindFirstChild("StateSync") :: RemoteEvent
local CombatFX: RemoteEvent = ReplicatedStorage.Riftbound.Remotes:FindFirstChild("CombatFX") :: RemoteEvent

local placedTraps: { [string]: PlacedTrap } = {}
local occupiedCells: { [string]: string } = {} -- cellKey -> trapId
local nextTrapNum = 0
local placedBarricadeInMatch = false

TrapService.IsWaveActive = function(): boolean
	return false
end

TrapService.IsBuildAllowed = function(): boolean
	return true
end

TrapService.GetCooldownMultiplier = function(): number
	return 1.0
end

local function makePart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, canCollide: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = if canCollide == nil then false else canCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function tryCloneTrapMesh(meshName: string, parent: Instance, cf: CFrame, canCollide: boolean): BasePart?
	local assets = ReplicatedStorage.Riftbound:FindFirstChild("Assets")
	local meshes = assets and assets:FindFirstChild("Meshes")
	local tpl = meshes and meshes:FindFirstChild(meshName)
	if not tpl then return nil end
	local clone = tpl:Clone()
	local primary: BasePart? = nil
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = canCollide
			if not primary then primary = d end
		end
	end
	if clone:IsA("BasePart") then
		clone.Anchored = true
		clone.CanCollide = canCollide
		primary = clone
	end
	if clone:IsA("Model") and primary then
		clone.PrimaryPart = primary
		clone:PivotTo(cf)
	elseif primary then
		primary.CFrame = cf
	end
	clone.Parent = parent
	return primary
end

local function buildTrapModel(def: any, baseCF: CFrame, ownerName: string): (Model, BasePart?)
	local m = Instance.new("Model")
	m.Name = "Trap_" .. def.Id
	local iron = Color3.fromRGB(56, 58, 68)
	local animPart: BasePart? = nil

	if def.Surface == "Floor" then
		local plate = makePart(m, "BasePlate", Vector3.new(5.4, 0.35, 5.4), baseCF * CFrame.new(0, 0.18, 0), iron, Enum.Material.Metal, false)
		m.PrimaryPart = plate

		if def.Id == "Spikes" then
			animPart = tryCloneTrapMesh("Spikes", m, baseCF * CFrame.new(0, 0.2, 0), false)
				or makePart(m, "SpikeCluster", Vector3.new(4.2, 2.2, 4.2), baseCF * CFrame.new(0, -0.7, 0), def.AccentColor, Enum.Material.Metal, false)
		elseif def.Id == "Tar" then
			animPart = makePart(m, "TarPool", Vector3.new(5.0, 0.22, 5.0), baseCF * CFrame.new(0, 0.36, 0), Color3.fromRGB(32, 24, 42), Enum.Material.SmoothPlastic, false)
		elseif def.Id == "Embers" then
			animPart = makePart(m, "EmberGrate", Vector3.new(4.6, 0.28, 4.6), baseCF * CFrame.new(0, 0.38, 0), def.AccentColor, Enum.Material.Neon, false)
		elseif def.Id == "Frost" then
			animPart = makePart(m, "FrostRune", Vector3.new(4.8, 0.26, 4.8), baseCF * CFrame.new(0, 0.36, 0), def.AccentColor, Enum.Material.Ice, false)
		elseif def.Id == "Launcher" then
			animPart = makePart(m, "FlipPlate", Vector3.new(4.8, 0.35, 4.8), baseCF * CFrame.new(0, 0.45, 0), def.AccentColor, Enum.Material.Metal, false)
		elseif def.Id == "Barricade" then
			animPart = tryCloneTrapMesh("Barricade", m, baseCF * CFrame.new(0, 2.0, 0), true)
			if not animPart then
				local wall = makePart(m, "BarricadeWall", Vector3.new(5.5, 5.4, 2.4), baseCF * CFrame.new(0, 2.7, 0), def.AccentColor, Enum.Material.WoodPlanks, true)
				makePart(m, "BarricadeIron", Vector3.new(5.6, 1.0, 2.6), baseCF * CFrame.new(0, 3.8, 0), iron, Enum.Material.Metal, false)
				makePart(m, "BarricadeRune", Vector3.new(1.4, 1.4, 2.7), baseCF * CFrame.new(0, 2.5, 0), Color3.fromRGB(115, 220, 255), Enum.Material.Neon, false)
				animPart = wall
			end
		elseif def.Id == "Decoy" then
			animPart = tryCloneTrapMesh("Decoy", m, baseCF * CFrame.new(0, 2.4, 0), false)
			if not animPart then
				makePart(m, "DecoyStand", Vector3.new(2.2, 1.0, 2.2), baseCF * CFrame.new(0, 0.5, 0), iron, Enum.Material.Metal, false)
				animPart = makePart(m, "DecoyCrystal", Vector3.new(1.8, 3.8, 1.8), baseCF * CFrame.new(0, 3.2, 0), def.AccentColor, Enum.Material.Neon, false)
			end
		elseif def.Id == "AmpTotem" then
			animPart = tryCloneTrapMesh("AmpTotem", m, baseCF * CFrame.new(0, 2.7, 0), false)
			if not animPart then
				makePart(m, "TotemBase", Vector3.new(2.4, 4.6, 2.4), baseCF * CFrame.new(0, 2.3, 0), iron, Enum.Material.Slate, false)
				animPart = makePart(m, "TotemOrb", Vector3.new(1.8, 1.8, 1.8), baseCF * CFrame.new(0, 5.6, 0), def.AccentColor, Enum.Material.Neon, false)
			end
		end
	elseif def.Surface == "Wall" then
		local mount = makePart(m, "WallMount", Vector3.new(4.6, 4.6, 0.7), baseCF, iron, Enum.Material.Metal, false)
		m.PrimaryPart = mount
		animPart = makePart(m, "WallMechanism", Vector3.new(3.4, 3.4, 0.8), baseCF * CFrame.new(0, 0, -0.55), def.AccentColor, Enum.Material.Metal, false)
	else
		-- Ceiling trap
		local mount = makePart(m, "CeilingMount", Vector3.new(4.8, 0.8, 4.8), baseCF, iron, Enum.Material.Metal, false)
		m.PrimaryPart = mount
		if def.Id == "Pendulum" then
			animPart = makePart(m, "PendulumBlade", Vector3.new(0.5, 9.5, 3.6), baseCF * CFrame.new(0, -5.2, 0), def.AccentColor, Enum.Material.Metal, false)
		elseif def.Id == "Crusher" then
			animPart = makePart(m, "CrusherBlock", Vector3.new(4.6, 3.8, 4.6), baseCF * CFrame.new(0, -2.5, 0), def.AccentColor, Enum.Material.Slate, false)
		else
			animPart = makePart(m, "ShockCore", Vector3.new(2.4, 3.2, 2.4), baseCF * CFrame.new(0, -2.0, 0), def.AccentColor, Enum.Material.Neon, false)
		end
	end

	m:SetAttribute("OwnerName", ownerName)
	m.Parent = trapsFolder
	return m, animPart
end

function TrapService.Init()
	trapsFolder = Workspace:WaitForChild("RiftboundTraps") :: Folder
	StateSync = ReplicatedStorage.Riftbound.Remotes:WaitForChild("StateSync") :: RemoteEvent
	CombatFX = ReplicatedStorage.Riftbound.Remotes:WaitForChild("CombatFX") :: RemoteEvent

	-- Connect EnemyService hooks
	EnemyService.GetDestructibleTraps = function()
		local out = {}
		for _, tr in pairs(placedTraps) do
			if tr.Alive and tr.Def.Destructible then
				table.insert(out, tr)
			end
		end
		return out
	end

	EnemyService.DamageTrap = function(trapId: string, amount: number)
		TrapService.DamageTrap(trapId, amount)
	end

	EnemyService.GetAmpMultiplierAt = function(pos: Vector3): number
		local best = 1.0
		for _, tr in pairs(placedTraps) do
			if tr.Alive and tr.TrapId == "AmpTotem" then
				local tierCfg = tr.Def.Tiers[tr.Tier]
				if (tr.Position - pos).Magnitude <= (tierCfg.Range or 18) then
					best = math.max(best, 1.0 + (tierCfg.EffectPower or 0.25))
				end
			end
		end
		return best
	end

	-- Trap evaluation loop (10 Hz)
	task.spawn(function()
		while true do
			task.wait(0.1)
			TrapService._TickAll()
		end
	end)
end

function TrapService.ClearAll()
	for _, tr in pairs(placedTraps) do
		if tr.Model then
			tr.Model:Destroy()
		end
	end
	placedTraps = {}
	occupiedCells = {}
	placedBarricadeInMatch = false
	trapsFolder:ClearAllChildren()
end

function TrapService.WasBarricadeUsedInMatch(): boolean
	return placedBarricadeInMatch
end

function TrapService.RemovePlayerTraps(userId: number)
	for id, tr in pairs(placedTraps) do
		if tr.OwnerUserId == userId then
			TrapService._DestroyTrapInternal(id)
		end
	end
end

function TrapService._DestroyTrapInternal(id: string)
	local tr = placedTraps[id]
	if not tr then
		return
	end
	tr.Alive = false
	occupiedCells[tr.CellKey] = nil
	if tr.Def.BlocksPath then
		NavigationService.SetBarricade(tr.GridX, tr.GridZ, false)
	end
	if tr.Model then
		tr.Model:Destroy()
	end
	placedTraps[id] = nil
end

function TrapService.DamageTrap(id: string, amount: number)
	local tr = placedTraps[id]
	if not tr or not tr.Alive or not tr.Def.Destructible then
		return
	end
	tr.Hp = math.max(0, tr.Hp - amount)
	if tr.Hp <= 0 then
		-- Decoy explodes on death!
		if tr.TrapId == "Decoy" then
			local tierCfg = tr.Def.Tiers[tr.Tier]
			for _, e in ipairs(EnemyService.GetAllAlive()) do
				if (e.Root.Position - tr.Position).Magnitude <= (tierCfg.Range or 14) then
					EnemyService.DamageEnemy(e.Id, tierCfg.Damage or 70, "Arcane", tr.OwnerUserId, "TrapFloor", "Decoy", false)
				end
			end
			CombatFX:FireAllClients("TrapActivate", { TrapId = "Decoy", Position = tr.Position, Color = tr.Def.AccentColor })
		end
		TrapService._DestroyTrapInternal(id)
	end
end

function TrapService.TryPlaceTrap(player: Player, trapId: string, worldPos: Vector3, normal: Vector3, rotSteps: number): (boolean, string)
	if not TrapService.IsBuildAllowed() then
		return false, "No puedes construir en este estado"
	end
	local def = TrapsConfig.Items[trapId]
	if not def then
		return false, "Trampa desconocida"
	end
	-- Red/Blue Security Fix: verify trap is unlocked AND equipped in player's loadout!
	local profile = PlayerDataService.GetProfile(player.UserId)
	if profile then
		local equipped = table.find(profile.EquippedTraps, trapId) ~= nil
		if not profile.UnlockedTraps[trapId] or not equipped then
			return false, "Trampa no equipada en tu loadout"
		end
	end
	-- Red/Blue Security Fix: validate finite rotation integer
	if type(rotSteps) ~= "number" or rotSteps ~= rotSteps or math.abs(rotSteps) > 1e6 then
		rotSteps = 0
	end
	rotSteps = math.floor(rotSteps) % 4
	local mapDef = MapService.GetCurrentMapDef()
	if not mapDef then
		return false, "No hay mapa activo"
	end
	if not TrapGrid.IsFiniteVector3(worldPos) or not TrapGrid.IsFiniteVector3(normal) then
		return false, "Coordenadas invalidas"
	end

	-- Distance from player check
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp or (hrp.Position - worldPos).Magnitude > GameConfig.PLAYER.BuildMaxDistance then
		return false, "Demasiado lejos"
	end

	-- Surface type validation
	local surface = TrapGrid.ClassifySurface(normal)
	if surface ~= def.Surface then
		return false, "Superficie invalida (requiere " .. def.Surface .. ")"
	end

	local gx, gz = TrapGrid.WorldToCell(mapDef.Origin, mapDef.GridWidth, mapDef.GridDepth, worldPos)
	local cellKey: string
	local placeCF: CFrame
	local forward: Vector3

	if surface == "Floor" then
		if not NavigationService.IsWalkable(gx, gz) then
			return false, "Celda no construible"
		end
		if NavigationService.IsCoreOrSpawnCell(gx, gz) then
			return false, "No puedes construir junto al nucleo o portal"
		end
		cellKey = TrapGrid.CellKey(gx, gz, "Floor")
		if occupiedCells[cellKey] then
			return false, "Espacio ocupado"
		end
		if def.BlocksPath and not NavigationService.CanPlaceBarricade(gx, gz) then
			return false, "Bloquea la ultima ruta al nucleo"
		end
		local snapped = TrapGrid.CellToWorld(mapDef.Origin, mapDef.GridWidth, mapDef.GridDepth, gx, gz, mapDef.Origin.Y)
		local yaw = math.rad((rotSteps % 4) * 90)
		placeCF = CFrame.new(snapped) * CFrame.Angles(0, yaw, 0)
		forward = placeCF.LookVector
	elseif surface == "Wall" then
		local snappedPos, wallCF = TrapGrid.SnapWallPosition(worldPos, normal)
		cellKey = string.format("Wall_%d_%d_%d", math.floor(snappedPos.X / 4), math.floor(snappedPos.Y / 4), math.floor(snappedPos.Z / 4))
		if occupiedCells[cellKey] then
			return false, "Pared ocupada"
		end
		placeCF = wallCF
		forward = normal.Unit
	else
		-- Ceiling
		if gx < 1 or gx > mapDef.GridWidth or gz < 1 or gz > mapDef.GridDepth then
			return false, "Fuera del mapa"
		end
		cellKey = TrapGrid.CellKey(gx, gz, "Ceiling")
		if occupiedCells[cellKey] then
			return false, "Techo ocupado"
		end
		local snapped = TrapGrid.CellToWorld(mapDef.Origin, mapDef.GridWidth, mapDef.GridDepth, gx, gz, worldPos.Y)
		placeCF = CFrame.new(snapped)
		forward = Vector3.new(0, -1, 0)
	end

	-- Atomic server purchase
	if not EconomyService.TrySpend(player.UserId, def.GoldCost) then
		return false, "Oro insuficiente"
	end

	nextTrapNum += 1
	local id = "T_" .. tostring(nextTrapNum)
	local model, animPart = buildTrapModel(def, placeCF, player.Name)
	model:SetAttribute("TrapInstanceId", id)
	model:SetAttribute("TrapType", def.Id)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("Tier", 1)

	local tier1 = def.Tiers[1]
	local trap: PlacedTrap = {
		Id = id,
		TrapId = def.Id,
		Def = def,
		OwnerUserId = player.UserId,
		Tier = 1,
		TotalInvested = def.GoldCost,
		Surface = surface,
		CellKey = cellKey,
		GridX = gx,
		GridZ = gz,
		Position = placeCF.Position,
		Forward = forward,
		Model = model,
		AnimPart = animPart,
		AnimBaseCF = if animPart then animPart.CFrame else nil,
		State = "Ready",
		CooldownUntil = 0,
		Hp = tier1.MaxHp or 100,
		MaxHp = tier1.MaxHp or 100,
		Alive = true,
	}

	placedTraps[id] = trap
	occupiedCells[cellKey] = id

	if def.BlocksPath then
		NavigationService.SetBarricade(gx, gz, true)
		placedBarricadeInMatch = true
	end

	CombatFX:FireAllClients("TrapPlaced", { Position = placeCF.Position, Color = def.AccentColor })
	return true, "Colocada: " .. def.Name
end

function TrapService.TryUpgradeTrap(player: Player, trapInstanceId: string): (boolean, string)
	local tr = placedTraps[trapInstanceId]
	if not tr or not tr.Alive then
		return false, "Trampa no encontrada"
	end
	if tr.OwnerUserId ~= player.UserId then
		return false, "Solo el propietario puede mejorarla"
	end
	if tr.Tier >= #tr.Def.Tiers then
		return false, "Nivel maximo alcanzado"
	end
	local nextTier = tr.Def.Tiers[tr.Tier + 1]
	if not EconomyService.TrySpend(player.UserId, nextTier.Cost) then
		return false, "Oro insuficiente"
	end

	tr.Tier += 1
	tr.TotalInvested += nextTier.Cost
	if nextTier.MaxHp then
		tr.MaxHp = nextTier.MaxHp
		tr.Hp = nextTier.MaxHp
	end
	tr.Model:SetAttribute("Tier", tr.Tier)
	CombatFX:FireAllClients("TrapUpgraded", { Position = tr.Position, Tier = tr.Tier, Color = tr.Def.AccentColor })
	return true, tr.Def.Name .. " mejorada a Nivel " .. tostring(tr.Tier)
end

function TrapService.TrySellTrap(player: Player, trapInstanceId: string): (boolean, string)
	local tr = placedTraps[trapInstanceId]
	if not tr or not tr.Alive then
		return false, "Trampa no encontrada"
	end
	if tr.OwnerUserId ~= player.UserId then
		return false, "Solo el propietario puede venderla"
	end
	local ratio = if TrapService.IsWaveActive() then GameConfig.ECONOMY.SellRefundDuringWave else GameConfig.ECONOMY.SellRefundBetweenWaves
	local refund = math.floor(tr.TotalInvested * ratio)
	TrapService._DestroyTrapInternal(trapInstanceId)
	EconomyService.AddGold(player.UserId, refund)
	return true, "Vendida por +" .. tostring(refund) .. " oro"
end

function TrapService.IgniteNearbyTar(pos: Vector3, radius: number)
	local now = os.clock()
	for _, tr in pairs(placedTraps) do
		if tr.Alive and tr.TrapId == "Tar" and tr.State ~= "TarRecover" and (tr.Position - pos).Magnitude <= radius then
			tr.State = "TarRecover"
			tr.CooldownUntil = now + 6.0
			if tr.AnimPart then
				tr.AnimPart.Color = Color3.fromRGB(255, 110, 35)
				tr.AnimPart.Material = Enum.Material.Neon
			end
		end
	end
end

function TrapService._AnimateTrap(tr: PlacedTrap)
	local p = tr.AnimPart
	local base = tr.AnimBaseCF
	if not p or not base then
		return
	end
	if tr.TrapId == "Spikes" then
		TweenService:Create(p, TweenInfo.new(0.12, Enum.EasingStyle.Back), { CFrame = base * CFrame.new(0, 2.2, 0) }):Play()
		task.delay(0.45, function()
			if p and p.Parent then
				TweenService:Create(p, TweenInfo.new(0.35), { CFrame = base }):Play()
			end
		end)
	elseif tr.TrapId == "Launcher" then
		TweenService:Create(p, TweenInfo.new(0.1, Enum.EasingStyle.Quad), { CFrame = base * CFrame.new(0, 1.2, 0) * CFrame.Angles(math.rad(-35), 0, 0) }):Play()
		task.delay(0.35, function()
			if p and p.Parent then
				TweenService:Create(p, TweenInfo.new(0.4), { CFrame = base }):Play()
			end
		end)
	elseif tr.TrapId == "WallPusher" then
		TweenService:Create(p, TweenInfo.new(0.12), { CFrame = base * CFrame.new(0, 0, -4.5) }):Play()
		task.delay(0.35, function()
			if p and p.Parent then
				TweenService:Create(p, TweenInfo.new(0.4), { CFrame = base }):Play()
			end
		end)
	elseif tr.TrapId == "Crusher" then
		TweenService:Create(p, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = base * CFrame.new(0, -10.5, 0) }):Play()
		task.delay(0.55, function()
			if p and p.Parent then
				TweenService:Create(p, TweenInfo.new(0.7), { CFrame = base }):Play()
			end
		end)
	elseif tr.TrapId == "Pendulum" then
		TweenService:Create(p, TweenInfo.new(0.28, Enum.EasingStyle.Sine), { CFrame = base * CFrame.Angles(0, 0, math.rad(48)) }):Play()
		task.delay(0.32, function()
			if p and p.Parent then
				TweenService:Create(p, TweenInfo.new(0.28, Enum.EasingStyle.Sine), { CFrame = base * CFrame.Angles(0, 0, math.rad(-48)) }):Play()
			end
		end)
		task.delay(0.64, function()
			if p and p.Parent then
				TweenService:Create(p, TweenInfo.new(0.25), { CFrame = base }):Play()
			end
		end)
	end
end

function TrapService._TickAll()
	local now = os.clock()
	local aliveEnemies = EnemyService.GetAllAlive()
	if #aliveEnemies == 0 then
		return
	end

	for _, tr in pairs(placedTraps) do
		if not tr.Alive then
			continue
		end
		if tr.TrapId == "Barricade" or tr.TrapId == "AmpTotem" or tr.TrapId == "Decoy" then
			continue
		end

		if tr.State == "TarRecover" then
			if now >= tr.CooldownUntil then
				tr.State = "Ready"
				if tr.AnimPart then
					tr.AnimPart.Color = Color3.fromRGB(32, 24, 42)
					tr.AnimPart.Material = Enum.Material.SmoothPlastic
				end
			end
			continue
		end

		if now < tr.CooldownUntil then
			continue
		end

		local tierCfg = tr.Def.Tiers[tr.Tier]
		local range = tierCfg.Range or 5.0
		local targets: { any } = {}

		for _, e in ipairs(aliveEnemies) do
			if not e.Alive then continue end
			if tr.Surface == "Floor" and e.Def.IsFlying then
				continue -- Flyers bypass floor traps!
			end

			if tr.Surface == "Floor" then
				local d = (Vector3.new(e.Root.Position.X, 0, e.Root.Position.Z) - Vector3.new(tr.Position.X, 0, tr.Position.Z)).Magnitude
				if d <= range then
					table.insert(targets, e)
				end
			elseif tr.Surface == "Wall" then
				local delta = e.Root.Position - tr.Position
				local along = delta:Dot(tr.Forward)
				if along > 0 and along <= range then
					local perp = (delta - tr.Forward * along).Magnitude
					if perp <= 4.5 then
						table.insert(targets, e)
					end
				end
			else
				-- Ceiling hits both ground and flying enemies underneath!
				local horiz = (Vector3.new(e.Root.Position.X, 0, e.Root.Position.Z) - Vector3.new(tr.Position.X, 0, tr.Position.Z)).Magnitude
				if horiz <= range then
					table.insert(targets, e)
				end
			end
		end

		if #targets == 0 then
			continue
		end

		-- Activate trap!
		tr.CooldownUntil = now + (tierCfg.Cooldown * TrapService.GetCooldownMultiplier())
		TrapService._AnimateTrap(tr)

		local sourceType = "Trap" .. tr.Surface
		local hitCount = 0

		for _, e in ipairs(targets) do
			if not e.Alive then continue end
			hitCount += 1

			if tr.Def.StatusEffect then
				local dur = tr.Def.StatusDuration or 2.5
				local pwr = tierCfg.EffectPower or 1
				StatusEffectService.ApplyStatus(e.Id, tr.Def.StatusEffect, dur, pwr, tr.OwnerUserId)
			end
			if tr.Def.Element == "Fire" then
				TrapService.IgniteNearbyTar(e.Root.Position, 10)
			end
			if tierCfg.Damage > 0 then
				EnemyService.DamageEnemy(e.Id, tierCfg.Damage, tr.Def.Element, tr.OwnerUserId, sourceType, tr.TrapId, false)
			end
			if tr.Def.Knockback and e.Alive then
				local pushDir = if tr.Surface == "Wall" then tr.Forward else tr.Forward
				EnemyService.ApplyKnockback(e.Id, pushDir, tierCfg.EffectPower or tr.Def.Knockback, tr.OwnerUserId)
			end
		end

		if hitCount >= 6 then
			AchievementService.AddProgress(tr.OwnerUserId, "mega_trigger_20", 1)
		end

		CombatFX:FireAllClients("TrapActivate", {
			TrapId = tr.TrapId,
			Position = tr.Position,
			Forward = tr.Forward,
			Range = range,
			Color = tr.Def.AccentColor,
			SFX = tr.Def.SFX,
		})
	end
end

return TrapService

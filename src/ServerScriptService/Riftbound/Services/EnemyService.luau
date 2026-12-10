--!strict
-- Riftbound: Articulated Enemy Service (8 Archetypes, Staggered AI, Boss 3-Action Pattern, Hazard & Stuck Handling)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local EnemiesConfig = require(ReplicatedStorage.Riftbound.Config.EnemiesConfig)
local NavigationService = require(script.Parent.NavigationService)
local StatusEffectService = require(script.Parent.StatusEffectService)
local EconomyService = require(script.Parent.EconomyService)
local AchievementService = require(script.Parent.AchievementService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local MapService = require(script.Parent.MapService)

local EnemyService = {}

export type EnemyInstance = {
	Id: string,
	TypeId: string,
	Def: any,
	Model: Model,
	Root: BasePart,
	LeftLeg: BasePart?,
	RightLeg: BasePart?,
	LeftArm: BasePart?,
	RightArm: BasePart?,
	Hp: number,
	MaxHp: number,
	Speed: number,
	Damage: number,
	GoldReward: number,
	Alive: boolean,
	HasEnteredCore: boolean,
	IsElite: boolean,
	AttackCooldownUntil: number,
	SpecialCooldownUntil: number,
	VulnerableUntil: number,
	LastPos: Vector3,
	StuckTime: number,
	LastDisplacerUserId: number?,
	LastDisplaceTime: number,
	RecentDamagers: { [number]: number }, -- userId -> os.clock()
	WalkPhase: number,
	HpBarFill: Frame?,
}

local enemiesFolder: Folder = Workspace:FindFirstChild("RiftboundEnemies") :: Folder
local CombatFX: RemoteEvent = ReplicatedStorage.Riftbound.Remotes:FindFirstChild("CombatFX") :: RemoteEvent
local enemies: { [string]: EnemyInstance } = {}
local enemyList: { EnemyInstance } = {}
local nextId = 0

-- External hooks injected by MatchService / TrapService / CombatService to avoid circular requires
EnemyService.OnCoreReached = nil :: ((coreDamage: number, enemyName: string) -> ())?
EnemyService.OnEnemySpawned = nil :: ((enemy: EnemyInstance) -> ())?
EnemyService.OnEnemyKilled = nil :: ((enemy: EnemyInstance, killerUserId: number?, sourceType: string) -> ())?
EnemyService.OnEnemyDamaged = nil :: ((enemy: EnemyInstance, amount: number, sourceUserId: number?, sourceType: string) -> ())?
EnemyService.OnDamagePlayer = nil :: ((player: Player, amount: number, sourcePos: Vector3) -> ())?
EnemyService.GetDestructibleTraps = nil :: (() -> { any })?
EnemyService.DamageTrap = nil :: ((trapId: string, amount: number) -> ())?
EnemyService.GetAmpMultiplierAt = nil :: ((pos: Vector3) -> number)?
EnemyService.OnBossSummon = nil :: ((pos: Vector3) -> ())?
EnemyService.GetGoldMultiplier = function(): number return 1.0 end
EnemyService.GetVolatileConfig = function(): (number, number) return 0, 0 end

local function makeLimb(parent: Instance, name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function buildArticulatedEnemyModel(def: any, isElite: boolean, spawnPos: Vector3): (Model, BasePart, BasePart, BasePart, BasePart, BasePart, Frame)
	local s = def.Scale * (if isElite then 1.15 else 1.0)
	local m = Instance.new("Model")
	m.Name = def.Id .. (if isElite then "_Elite" else "")

	local root = makeLimb(m, "HumanoidRootPart", Vector3.new(2.2 * s, 2.6 * s, 1.4 * s), def.PrimaryColor, Enum.Material.SmoothPlastic)
	root.CFrame = CFrame.new(spawnPos)

	-- Armor chestplate detail
	local chest = makeLimb(m, "ChestArmor", Vector3.new(2.45 * s, 1.6 * s, 1.65 * s), def.SecondaryColor, Enum.Material.Metal)
	chest.CFrame = root.CFrame * CFrame.new(0, 0.25 * s, 0)

	-- Head & glowing eyes for clear dark-fantasy readability
	local head = makeLimb(m, "Head", Vector3.new(1.5 * s, 1.5 * s, 1.5 * s), def.PrimaryColor, Enum.Material.Slate)
	head.CFrame = root.CFrame * CFrame.new(0, 2.05 * s, 0)

	local eyeL = makeLimb(m, "EyeL", Vector3.new(0.28 * s, 0.22 * s, 0.18 * s), def.EyeColor, Enum.Material.Neon)
	eyeL.CFrame = head.CFrame * CFrame.new(-0.34 * s, 0.1 * s, -0.74 * s)
	local eyeR = makeLimb(m, "EyeR", Vector3.new(0.28 * s, 0.22 * s, 0.18 * s), def.EyeColor, Enum.Material.Neon)
	eyeR.CFrame = head.CFrame * CFrame.new(0.34 * s, 0.1 * s, -0.74 * s)

	-- Articulated limbs
	local leftLeg = makeLimb(m, "LeftLeg", Vector3.new(0.85 * s, 2.2 * s, 0.85 * s), def.SecondaryColor, Enum.Material.Slate)
	leftLeg.CFrame = root.CFrame * CFrame.new(-0.55 * s, -2.3 * s, 0)
	local rightLeg = makeLimb(m, "RightLeg", Vector3.new(0.85 * s, 2.2 * s, 0.85 * s), def.SecondaryColor, Enum.Material.Slate)
	rightLeg.CFrame = root.CFrame * CFrame.new(0.55 * s, -2.3 * s, 0)

	local leftArm = makeLimb(m, "LeftArm", Vector3.new(0.75 * s, 2.2 * s, 0.75 * s), def.PrimaryColor, Enum.Material.SmoothPlastic)
	leftArm.CFrame = root.CFrame * CFrame.new(-1.55 * s, 0.05 * s, 0)
	local rightArm = makeLimb(m, "RightArm", Vector3.new(0.75 * s, 2.2 * s, 0.75 * s), def.PrimaryColor, Enum.Material.SmoothPlastic)
	rightArm.CFrame = root.CFrame * CFrame.new(1.55 * s, 0.05 * s, 0)

	-- Distinct silhouette attachments per archetype!
	if def.Silhouette == "Armored" then
		makeLimb(m, "PauldronL", Vector3.new(1.4 * s, 1.0 * s, 1.5 * s), def.AccentColor, Enum.Material.Metal).CFrame = leftArm.CFrame * CFrame.new(-0.1 * s, 0.8 * s, 0)
		makeLimb(m, "PauldronR", Vector3.new(1.4 * s, 1.0 * s, 1.5 * s), def.AccentColor, Enum.Material.Metal).CFrame = rightArm.CFrame * CFrame.new(0.1 * s, 0.8 * s, 0)
		makeLimb(m, "TowerShield", Vector3.new(0.4 * s, 3.2 * s, 2.2 * s), def.SecondaryColor, Enum.Material.Metal).CFrame = leftArm.CFrame * CFrame.new(-0.6 * s, -0.2 * s, -0.7 * s)
	elseif def.Silhouette == "Saboteur" then
		makeLimb(m, "BombPack", Vector3.new(1.6 * s, 1.6 * s, 1.2 * s), def.AccentColor, Enum.Material.Neon).CFrame = root.CFrame * CFrame.new(0, 0.2 * s, 1.1 * s)
	elseif def.Silhouette == "Shaman" then
		makeLimb(m, "Hood", Vector3.new(1.8 * s, 0.9 * s, 1.8 * s), def.SecondaryColor, Enum.Material.Fabric).CFrame = head.CFrame * CFrame.new(0, 0.65 * s, 0)
		makeLimb(m, "Staff", Vector3.new(0.28 * s, 5.2 * s, 0.28 * s), Color3.fromRGB(92, 68, 48), Enum.Material.Wood).CFrame = rightArm.CFrame * CFrame.new(0.2 * s, 0.4 * s, -0.7 * s)
		makeLimb(m, "StaffOrb", Vector3.new(0.85 * s, 0.85 * s, 0.85 * s), def.EyeColor, Enum.Material.Neon).CFrame = rightArm.CFrame * CFrame.new(0.2 * s, 3.1 * s, -0.7 * s)
	elseif def.Silhouette == "Brute" or def.Silhouette == "Boss" then
		-- Iconic horns + massive weapon
		makeLimb(m, "HornL", Vector3.new(0.35 * s, 1.4 * s, 0.35 * s), def.AccentColor, Enum.Material.Metal).CFrame = head.CFrame * CFrame.new(-0.75 * s, 0.85 * s, -0.1 * s) * CFrame.Angles(0, 0, math.rad(28))
		makeLimb(m, "HornR", Vector3.new(0.35 * s, 1.4 * s, 0.35 * s), def.AccentColor, Enum.Material.Metal).CFrame = head.CFrame * CFrame.new(0.75 * s, 0.85 * s, -0.1 * s) * CFrame.Angles(0, 0, math.rad(-28))
		makeLimb(m, "GreatWeapon", Vector3.new(0.7 * s, 4.8 * s, 0.7 * s), def.AccentColor, Enum.Material.Metal).CFrame = rightArm.CFrame * CFrame.new(0.3 * s, -0.8 * s, -1.0 * s) * CFrame.Angles(math.rad(35), 0, 0)
		if def.Silhouette == "Boss" then
			makeLimb(m, "BossCore", Vector3.new(1.1 * s, 1.1 * s, 0.4 * s), def.EyeColor, Enum.Material.Neon).CFrame = chest.CFrame * CFrame.new(0, 0, -0.85 * s)
		end
	elseif def.Silhouette == "Flyer" then
		-- Spread bat-like arcane wings
		makeLimb(m, "WingL", Vector3.new(3.8 * s, 0.25 * s, 1.8 * s), def.AccentColor, Enum.Material.SmoothPlastic).CFrame = root.CFrame * CFrame.new(-2.6 * s, 0.6 * s, 0.5 * s) * CFrame.Angles(0, 0, math.rad(16))
		makeLimb(m, "WingR", Vector3.new(3.8 * s, 0.25 * s, 1.8 * s), def.AccentColor, Enum.Material.SmoothPlastic).CFrame = root.CFrame * CFrame.new(2.6 * s, 0.6 * s, 0.5 * s) * CFrame.Angles(0, 0, math.rad(-16))
	else
		-- Grunt / Runner cleaver blade
		makeLimb(m, "Blade", Vector3.new(0.25 * s, 2.6 * s, 0.55 * s), def.AccentColor, Enum.Material.Metal).CFrame = rightArm.CFrame * CFrame.new(0, -1.2 * s, -0.6 * s) * CFrame.Angles(math.rad(65), 0, 0)
	end

	-- Elite crown glow
	if isElite then
		local hl = Instance.new("Highlight")
		hl.FillTransparency = 0.85
		hl.OutlineColor = Color3.fromRGB(255, 200, 65)
		hl.OutlineTransparency = 0.1
		hl.Parent = m
	end

	-- Clean overhead HP bar BillboardGui
	local bb = Instance.new("BillboardGui")
	bb.Name = "EnemyHP"
	bb.Size = UDim2.new(0, if def.IsBoss then 130 else 68, 0, if def.IsBoss then 18 else 10)
	bb.StudsOffset = Vector3.new(0, 3.6 * s, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 90
	bb.Adornee = head
	bb.Parent = head

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 16, 24)
	bg.BorderSizePixel = 0
	bg.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 3)
	corner.Parent = bg

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = if def.IsBoss then Color3.fromRGB(235, 65, 130) else Color3.fromRGB(225, 68, 62)
	fill.BorderSizePixel = 0
	fill.Parent = bg
	local fCorner = Instance.new("UICorner")
	fCorner.CornerRadius = UDim.new(0, 3)
	fCorner.Parent = fill

	-- Store relative offsets so moving the rig is a single fast CFrame pass
	for _, child in ipairs(m:GetChildren()) do
		if child:IsA("BasePart") and child ~= root then
			child:SetAttribute("RelCF", root.CFrame:ToObjectSpace(child.CFrame))
		end
	end

	m.PrimaryPart = root
	m.Parent = enemiesFolder
	return m, root, leftLeg, rightLeg, leftArm, rightArm, fill
end

local function syncRigParts(e: EnemyInstance, swingAngle: number)
	local rootCF = e.Root.CFrame
	for _, child in ipairs(e.Model:GetChildren()) do
		if child:IsA("BasePart") and child ~= e.Root then
			local rel = child:GetAttribute("RelCF")
			if typeof(rel) == "CFrame" then
				local extra = CFrame.identity
				if child == e.LeftLeg then
					extra = CFrame.Angles(swingAngle, 0, 0)
				elseif child == e.RightLeg then
					extra = CFrame.Angles(-swingAngle, 0, 0)
				elseif child == e.LeftArm then
					extra = CFrame.Angles(-swingAngle * 0.7, 0, 0)
				elseif child == e.RightArm then
					extra = CFrame.Angles(swingAngle * 0.7, 0, 0)
				end
				child.CFrame = rootCF * rel * extra
			end
		end
	end
end

function EnemyService.Init()
	enemiesFolder = Workspace:WaitForChild("RiftboundEnemies") :: Folder
	CombatFX = ReplicatedStorage.Riftbound.Remotes:WaitForChild("CombatFX") :: RemoteEvent

	-- Staggered AI & status tick loop (15 Hz batch update instead of 60Hz per-enemy loops)
	task.spawn(function()
		local dotAccum = 0
		while true do
			local dt = task.wait(1 / 15)
			dotAccum += dt
			local doDot = dotAccum >= 0.5
			local dotDt = dotAccum
			if doDot then
				dotAccum = 0
			end
			EnemyService._StepAll(dt, doDot, dotDt)
		end
	end)
end

function EnemyService.ClearAll()
	for id, e in pairs(enemies) do
		if e.Model then
			e.Model:Destroy()
		end
		StatusEffectService.ClearEnemy(id)
	end
	enemies = {}
	enemyList = {}
	if enemiesFolder then enemiesFolder:ClearAllChildren() end
end

function EnemyService.GetAliveCount(): number
	local n = 0
	for _, e in ipairs(enemyList) do
		if e.Alive then
			n += 1
		end
	end
	return n
end

function EnemyService.GetAllAlive(): { EnemyInstance }
	local out = {}
	for _, e in ipairs(enemyList) do
		if e.Alive then
			table.insert(out, e)
		end
	end
	return out
end

function EnemyService.GetById(enemyId: string): EnemyInstance?
	return enemies[enemyId]
end

function EnemyService.SpawnEnemy(typeId: string, spawnPos: Vector3, hpMult: number, dmgMult: number, spdMult: number, isElite: boolean?): EnemyInstance?
	local def = EnemiesConfig.Items[typeId]
	if not def then
		return nil
	end
	nextId += 1
	local id = "E_" .. tostring(nextId)
	local elite = isElite == true
	local yOffset = if def.IsFlying then 9.5 else (3.4 * def.Scale)
	local actualSpawn = Vector3.new(spawnPos.X, yOffset, spawnPos.Z)

	local model, root, lLeg, rLeg, lArm, rArm, hpFill = buildArticulatedEnemyModel(def, elite, actualSpawn)
	model:SetAttribute("EnemyId", id)
	model:SetAttribute("EnemyType", typeId)

	local maxHp = math.floor(def.MaxHp * hpMult * (if elite then 1.55 else 1.0))
	local inst: EnemyInstance = {
		Id = id,
		TypeId = typeId,
		Def = def,
		Model = model,
		Root = root,
		LeftLeg = lLeg,
		RightLeg = rLeg,
		LeftArm = lArm,
		RightArm = rArm,
		Hp = maxHp,
		MaxHp = maxHp,
		Speed = def.WalkSpeed * spdMult * (if elite then 1.08 else 1.0),
		Damage = math.floor(def.Damage * dmgMult * (if elite then 1.25 else 1.0)),
		GoldReward = math.floor(def.GoldReward * (if elite then 1.6 else 1.0)),
		Alive = true,
		HasEnteredCore = false,
		IsElite = elite,
		AttackCooldownUntil = 0,
		SpecialCooldownUntil = os.clock() + 4.5,
		VulnerableUntil = 0,
		LastPos = actualSpawn,
		StuckTime = 0,
		LastDisplacerUserId = nil,
		LastDisplaceTime = 0,
		RecentDamagers = {},
		WalkPhase = math.random() * math.pi * 2,
		HpBarFill = hpFill,
	}

	enemies[id] = inst
	table.insert(enemyList, inst)

	if EnemyService.OnEnemySpawned then
		EnemyService.OnEnemySpawned(inst)
	end
	if CombatFX then
		CombatFX:FireAllClients("EnemySpawn", { Position = actualSpawn, Color = def.EyeColor, IsBoss = def.IsBoss })
	end
	return inst
end

function EnemyService.ApplyKnockback(enemyId: string, impulseDir: Vector3, strength: number, sourceUserId: number?)
	local e = enemies[enemyId]
	if not e or not e.Alive then
		return
	end
	local effective = strength * (1.0 - (e.Def.KnockbackResist or 0))
	if effective <= 2 then
		return
	end
	local flat = Vector3.new(impulseDir.X, 0, impulseDir.Z)
	if flat.Magnitude < 0.05 then
		return
	end
	local pushDist = math.clamp(effective * 0.22, 1.5, 16)
	local startPos = e.Root.Position
	local targetPos = startPos + flat.Unit * pushDist

	-- Raycast so knockback doesn't clip through perimeter walls (still allows pushing into pits/lava!)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local mapFolder = Workspace:FindFirstChild("RiftboundMap")
	if mapFolder then
		params.FilterDescendantsInstances = { mapFolder }
	end
	local hit = Workspace:Raycast(startPos, flat.Unit * pushDist, params)
	if hit then
		targetPos = hit.Position - flat.Unit * 2.0
	end

	e.Root.CFrame = CFrame.new(targetPos.X, e.Root.Position.Y, targetPos.Z) * (e.Root.CFrame - e.Root.CFrame.Position)
	syncRigParts(e, 0)
	e.LastDisplacerUserId = sourceUserId
	e.LastDisplaceTime = os.clock()
	StatusEffectService.ApplyStatus(e.Id, "Stagger", 0.35, 1, sourceUserId)
end

function EnemyService.DamageEnemy(
	enemyId: string,
	rawAmount: number,
	element: string,
	sourceUserId: number?,
	sourceType: string, -- "Weapon" | "TrapFloor" | "TrapWall" | "TrapCeiling" | "Hazard" | "Combo" | "DoT"
	weaponId: string?,
	isComboDamage: boolean?
): boolean
	local e = enemies[enemyId]
	if not e or not e.Alive or rawAmount <= 0 then
		return false
	end

	-- Apply resistances + Boss vulnerability window + AmpTotem aura
	local resist = (e.Def.DamageResist and e.Def.DamageResist[element]) or 0
	local mult = 1.0 - resist
	if os.clock() < e.VulnerableUntil then
		mult *= 1.45
	end
	if EnemyService.GetAmpMultiplierAt then
		mult *= EnemyService.GetAmpMultiplierAt(e.Root.Position)
	end

	local finalDmg = math.max(1, math.floor(rawAmount * mult))
	e.Hp = math.max(0, e.Hp - finalDmg)

	if sourceUserId then
		e.RecentDamagers[sourceUserId] = os.clock()
	end
	if EnemyService.OnEnemyDamaged then
		EnemyService.OnEnemyDamaged(e, finalDmg, sourceUserId, sourceType)
	end

	-- Update overhead HP bar
	if e.HpBarFill then
		e.HpBarFill.Size = UDim2.fromScale(math.clamp(e.Hp / math.max(1, e.MaxHp), 0, 1), 1)
	end

	if CombatFX then
		CombatFX:FireAllClients("HitConfirm", {
			Position = e.Root.Position + Vector3.new(0, 2, 0),
			Damage = finalDmg,
			Element = element,
			IsCrit = (os.clock() < e.VulnerableUntil),
		})
	end

	-- Check elemental combo (non-recursive)
	local comboBonus, comboId = StatusEffectService.CheckComboOnHit(e.Id, e.Root.Position, element, weaponId, sourceUserId, isComboDamage)
	if comboBonus > 0 and e.Alive then
		EnemyService.DamageEnemy(e.Id, comboBonus, element, sourceUserId, "Combo", weaponId, true)
		-- TarIgnite splash to nearby enemies
		if comboId == "TarIgnite" then
			for _, other in ipairs(enemyList) do
				if other.Alive and other.Id ~= e.Id and (other.Root.Position - e.Root.Position).Magnitude <= 11 then
					EnemyService.DamageEnemy(other.Id, math.floor(comboBonus * 0.75), "Fire", sourceUserId, "Combo", weaponId, true)
				end
			end
		end
	end

	if e.Hp <= 0 and e.Alive then
		EnemyService._KillEnemy(e, sourceUserId, sourceType)
		return true
	end
	return false
end

function EnemyService._KillEnemy(e: EnemyInstance, killerUserId: number?, sourceType: string)
	if not e.Alive then
		return
	end
	e.Alive = false
	StatusEffectService.ClearEnemy(e.Id)

	-- Collect recent assisters
	local now = os.clock()
	local assisters: { number } = {}
	for uid, t in pairs(e.RecentDamagers) do
		if uid ~= killerUserId and (now - t) <= GameConfig.TIMINGS.AssistWindowSeconds then
			table.insert(assisters, uid)
		end
	end

	-- Economy distribution (50% killer/assisters + 50% active team, scaled by Mutator gold mult)
	local goldMult = EnemyService.GetGoldMultiplier()
	EconomyService.DistributeKillBounty(math.floor(e.GoldReward * goldMult), killerUserId, assisters)

	-- Volatile Enemies Mutator: explode on death damaging nearby enemies!
	local volDmg, volRad = EnemyService.GetVolatileConfig()
	if volDmg > 0 and volRad > 0 and e.Root then
		for _, other in ipairs(enemyList) do
			if other.Alive and other.Id ~= e.Id and (other.Root.Position - e.Root.Position).Magnitude <= volRad then
				EnemyService.DamageEnemy(other.Id, volDmg, "Fire", killerUserId, "Combo", nil, true)
			end
		end
	end

	-- Stats & Achievements
	if killerUserId then
		local profile = PlayerDataService.GetProfile(killerUserId)
		if profile then
			profile.Stats.TotalKills += 1
			if sourceType == "TrapFloor" or sourceType == "TrapWall" or sourceType == "TrapCeiling" then
				profile.Stats.TrapKills += 1
				if sourceType == "TrapWall" then
					profile.Stats.WallTrapKills += 1
				end
			end
			PlayerDataService.MarkDirty(killerUserId)
			AchievementService.EvaluateProfileMilestones(killerUserId)
		end
		if sourceType == "Hazard" and (e.Def.IsBoss or e.TypeId == "Brute") then
			AchievementService.AddProgress(killerUserId, "boss_hazard_kill", 1)
		end
	end

	if EnemyService.OnEnemyKilled then
		EnemyService.OnEnemyKilled(e, killerUserId, sourceType)
	end

	if CombatFX then
		CombatFX:FireAllClients("EnemyDeath", {
			Position = e.Root.Position,
			Color = e.Def.AccentColor,
			IsBoss = e.Def.IsBoss,
		})
	end

	-- Death collapse + clean corpse removal
	local model = e.Model
	local root = e.Root
	task.spawn(function()
		if root and root.Parent then
			root.CFrame = root.CFrame * CFrame.new(0, -1.6 * e.Def.Scale, 0) * CFrame.Angles(math.rad(82), 0, 0)
			syncRigParts(e, 0)
		end
		task.wait(GameConfig.TIMINGS.CorpseLifetimeSeconds)
		if model and model.Parent then
			model:Destroy()
		end
	end)

	enemies[e.Id] = nil
end

function EnemyService._StepAll(dt: number, doDot: boolean, dotDt: number)
	if #enemyList == 0 then
		return
	end
	local corePos = NavigationService.GetCoreWorldPos()
	local hazards = MapService.GetHazardParts()
	local now = os.clock()

	-- Compact dead entries periodically
	local writeIdx = 1
	for i = 1, #enemyList do
		local e = enemyList[i]
		if e.Alive and e.Root and e.Root.Parent then
			enemyList[writeIdx] = e
			writeIdx += 1

			-- 1. Status DoT tick
			if doDot then
				local dotDmg, dotSrc = StatusEffectService.TickEnemy(e.Id, dotDt)
				if dotDmg > 0 then
					EnemyService.DamageEnemy(e.Id, dotDmg, "Fire", dotSrc, "DoT", nil, true)
					if not e.Alive then
						continue
					end
				end
			end

			-- 2. Hazard check (Pit / Lava) for ground enemies
			if not e.Def.IsFlying then
				for _, hz in ipairs(hazards) do
					local dx = math.abs(e.Root.Position.X - hz.Position.X)
					local dz = math.abs(e.Root.Position.Z - hz.Position.Z)
					if dx < hz.Size.X * 0.52 and dz < hz.Size.Z * 0.52 then
						local displacer = if (now - e.LastDisplaceTime <= 4.0) then e.LastDisplacerUserId else nil
						if displacer then
							StatusEffectService.NotifyCombo("DisplacementKill", e.Root.Position, displacer)
						end
						EnemyService._KillEnemy(e, displacer, "Hazard")
						break
					end
				end
				if not e.Alive then
					continue
				end
			end

			-- 3. Core arrival check (single deduction guarantee!)
			local distToCore = (Vector3.new(corePos.X, 0, corePos.Z) - Vector3.new(e.Root.Position.X, 0, e.Root.Position.Z)).Magnitude
			if distToCore <= 7.5 then
				if not e.HasEnteredCore then
					e.HasEnteredCore = true
					e.Alive = false
					StatusEffectService.ClearEnemy(e.Id)
					enemies[e.Id] = nil
					if EnemyService.OnCoreReached then
						EnemyService.OnCoreReached(e.Def.CoreDamage, e.Def.Name)
					end
					if e.Model then
						e.Model:Destroy()
					end
				end
				continue
			end

			-- 4. Special abilities (Shaman heal/haste, Boss 3-action cycle)
			if e.TypeId == "Shaman" and now >= e.SpecialCooldownUntil then
				e.SpecialCooldownUntil = now + 6.0
				for _, ally in ipairs(enemyList) do
					if ally.Alive and (ally.Root.Position - e.Root.Position).Magnitude <= 18 then
						ally.Hp = math.min(ally.MaxHp, ally.Hp + 35)
						if ally.HpBarFill then
							ally.HpBarFill.Size = UDim2.fromScale(math.clamp(ally.Hp / math.max(1, ally.MaxHp), 0, 1), 1)
						end
						StatusEffectService.ApplyStatus(ally.Id, "Haste", 3.5, 1, nil)
					end
				end
				if CombatFX then
					CombatFX:FireAllClients("EnemyAction", { Kind = "ShamanHeal", Position = e.Root.Position })
				end
			elseif e.Def.IsBoss and now >= e.SpecialCooldownUntil then
				e.SpecialCooldownUntil = now + 7.5
				local actionRoll = math.random(1, 3)
				if actionRoll == 1 then
					-- Telegraphed Frontal Cleave
					if CombatFX then
						CombatFX:FireAllClients("BossTelegraph", { Kind = "Cleave", Position = e.Root.Position, Forward = e.Root.CFrame.LookVector, Radius = 14, Delay = 1.1 })
					end
					task.delay(1.1, function()
						if not e.Alive then return end
						for _, p in ipairs(Players:GetPlayers()) do
							local char = p.Character
							local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
							if hrp and (hrp.Position - e.Root.Position).Magnitude <= 14 then
								if EnemyService.OnDamagePlayer then
									EnemyService.OnDamagePlayer(p, e.Damage, e.Root.Position)
								end
							end
						end
					end)
				elseif actionRoll == 2 then
					-- Telegraphed Radial Slam + Vulnerability Window!
					if CombatFX then
						CombatFX:FireAllClients("BossTelegraph", { Kind = "Slam", Position = e.Root.Position, Radius = 18, Delay = 1.35 })
					end
					task.delay(1.35, function()
						if not e.Alive then return end
						for _, p in ipairs(Players:GetPlayers()) do
							local char = p.Character
							local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
							if hrp and (hrp.Position - e.Root.Position).Magnitude <= 18 then
								if EnemyService.OnDamagePlayer then
									EnemyService.OnDamagePlayer(p, math.floor(e.Damage * 1.15), e.Root.Position)
								end
							end
						end
						-- Vulnerability window after heavy slam
						e.VulnerableUntil = os.clock() + 3.5
						StatusEffectService.ApplyStatus(e.Id, "Stagger", 1.2, 1, nil)
					end)
				else
					-- Summon limited reinforcements
					if CombatFX then
						CombatFX:FireAllClients("BossTelegraph", { Kind = "Summon", Position = e.Root.Position, Radius = 10, Delay = 0.9 })
					end
					task.delay(0.9, function()
						if e.Alive and EnemyService.OnBossSummon then
							EnemyService.OnBossSummon(e.Root.Position)
						end
					end)
				end
			end

			-- 5. Target priority: nearby Decoy/Barricade (Saboteur prioritizes traps) or nearby Player in melee range, otherwise Flow-Field to Core
			local moveMult = StatusEffectService.GetSpeedMultiplier(e.Id)
			if moveMult <= 0 then
				continue -- Frozen or staggered
			end

			local targetTrap: any = nil
			if EnemyService.GetDestructibleTraps and not e.Def.IsFlying then
				local traps = EnemyService.GetDestructibleTraps()
				local bestD = if e.TypeId == "Saboteur" then 22 else 14
				for _, tr in ipairs(traps) do
					if tr.Alive then
						local d = (tr.Position - e.Root.Position).Magnitude
						if (tr.TrapId == "Decoy" and d <= 16) or (e.TypeId == "Saboteur" and d <= bestD) or (tr.TrapId == "Barricade" and d <= 6.5) then
							bestD = d
							targetTrap = tr
						end
					end
				end
			end

			local targetPlayer: Player? = nil
			local targetPlayerPos: Vector3? = nil
			if not targetTrap then
				local bestPD = e.Def.AttackRange + 4.5
				for _, p in ipairs(Players:GetPlayers()) do
					local char = p.Character
					local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
					local hum = char and char:FindFirstChildOfClass("Humanoid")
					if hrp and hum and hum.Health > 0 and not p:GetAttribute("IsDowned") then
						local d = (hrp.Position - e.Root.Position).Magnitude
						if d <= bestPD then
							bestPD = d
							targetPlayer = p
							targetPlayerPos = hrp.Position
						end
					end
				end
			end

			-- Attack trap or player if in range; never chase players endlessly!
			if targetTrap then
				local d = (targetTrap.Position - e.Root.Position).Magnitude
				if d <= e.Def.AttackRange + 2.0 then
					if now >= e.AttackCooldownUntil then
						e.AttackCooldownUntil = now + e.Def.AttackCooldown
						if EnemyService.DamageTrap then
							EnemyService.DamageTrap(targetTrap.Id, e.Damage * (if e.TypeId == "Saboteur" then 1.8 else 1.0))
						end
					end
					continue
				end
			elseif targetPlayer and targetPlayerPos then
				local d = (targetPlayerPos - e.Root.Position).Magnitude
				if d <= e.Def.AttackRange then
					if now >= e.AttackCooldownUntil then
						e.AttackCooldownUntil = now + e.Def.AttackCooldown
						if EnemyService.OnDamagePlayer then
							EnemyService.OnDamagePlayer(targetPlayer, e.Damage, e.Root.Position)
						end
					end
					continue
				end
			end

			-- 6. Movement direction
			local dir: Vector3
			if targetTrap then
				local delta = targetTrap.Position - e.Root.Position
				dir = Vector3.new(delta.X, 0, delta.Z)
			elseif e.Def.IsFlying then
				local delta = corePos - e.Root.Position
				dir = Vector3.new(delta.X, 0, delta.Z)
			else
				dir = NavigationService.GetFlowDirection(e.Root.Position)
			end

			if dir.Magnitude > 0.05 then
				dir = dir.Unit
				local step = dir * (e.Speed * moveMult * dt)
				local newPos = e.Root.Position + step
				e.Root.CFrame = CFrame.lookAt(newPos, newPos + dir)
				e.WalkPhase += dt * (e.Speed * moveMult * 0.85)
				syncRigParts(e, math.sin(e.WalkPhase) * 0.55)
			end

			-- 7. Stuck failsafe (guarantees waves never softlock)
			if (e.Root.Position - e.LastPos).Magnitude < 0.25 then
				e.StuckTime += dt
				if e.StuckTime >= GameConfig.TIMINGS.StuckMaxTime then
					e.StuckTime = 0
					local nudge = NavigationService.GetFlowDirection(e.Root.Position) * 4.5
					e.Root.CFrame = e.Root.CFrame + nudge
					syncRigParts(e, 0)
				end
			else
				e.StuckTime = 0
				e.LastPos = e.Root.Position
			end
		end
	end

	for j = writeIdx, #enemyList do
		enemyList[j] = nil
	end
end

return EnemyService

--!strict
-- Riftbound: Server-Authoritative Combat, 8 Weapons, Dash, Downed/Revive & Solo Second Wind

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local WeaponsConfig = require(ReplicatedStorage.Riftbound.Config.WeaponsConfig)
local TrapGrid = require(ReplicatedStorage.Riftbound.Shared.TrapGrid)
local EnemyService = require(script.Parent.EnemyService)
local StatusEffectService = require(script.Parent.StatusEffectService)
local TrapService = require(script.Parent.TrapService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local AchievementService = require(script.Parent.AchievementService)

local CombatService = {}

type PlayerCombatState = {
	EquippedSlot: number, -- 1 or 2
	PrimaryCooldownUntil: number,
	SecondaryCooldownUntil: number,
	DashCooldownUntil: number,
	ComboStep: number,
	LastSwingTime: number,
	Ammo: { [string]: number },
	ReloadingUntil: number,
	IsDowned: boolean,
	DownedAt: number,
	IsSpectating: boolean,
	DownCountInMatch: number,
	SoloSecondWindCooldownUntil: number,
	RevivingTargetUserId: number?,
	ReviveStartedAt: number,
}

local states: { [number]: PlayerCombatState } = {}
local StateSync: RemoteEvent
local CombatFX: RemoteEvent

CombatService.OnAllPlayersDowned = nil :: (() -> ())?
CombatService.IsCombatAllowed = function(): boolean
	return true
end

function CombatService.Init()
	StateSync = ReplicatedStorage.Riftbound.Remotes:WaitForChild("StateSync") :: RemoteEvent
	CombatFX = ReplicatedStorage.Riftbound.Remotes:WaitForChild("CombatFX") :: RemoteEvent

	EnemyService.OnDamagePlayer = function(player: Player, amount: number, sourcePos: Vector3)
		CombatService.DamagePlayer(player, amount, sourcePos)
	end

	-- Downed / Revive / Bleedout tick
	task.spawn(function()
		while true do
			task.wait(0.25)
			CombatService._TickDownedAndRevive()
		end
	end)
end

function CombatService.ResetForMatch()
	for _, p in ipairs(Players:GetPlayers()) do
		CombatService.InitPlayer(p)
		p:SetAttribute("IsDowned", false)
		p:SetAttribute("IsSpectating", false)
	end
end

function CombatService.InitPlayer(player: Player)
	local ammo: { [string]: number } = {}
	for wid, def in pairs(WeaponsConfig.Items) do
		if def.ClipSize then
			ammo[wid] = def.ClipSize
		end
	end
	states[player.UserId] = {
		EquippedSlot = 1,
		PrimaryCooldownUntil = 0,
		SecondaryCooldownUntil = 0,
		DashCooldownUntil = 0,
		ComboStep = 0,
		LastSwingTime = 0,
		Ammo = ammo,
		ReloadingUntil = 0,
		IsDowned = false,
		DownedAt = 0,
		IsSpectating = false,
		DownCountInMatch = 0,
		SoloSecondWindCooldownUntil = 0,
		RevivingTargetUserId = nil,
		ReviveStartedAt = 0,
	}
end

function CombatService.GetState(userId: number): PlayerCombatState?
	return states[userId]
end

function CombatService.OnPlayerRemoving(player: Player)
	states[player.UserId] = nil
end

function CombatService.RespawnSpectators(spawnGetter: (number) -> Vector3)
	for i, p in ipairs(Players:GetPlayers()) do
		local st = states[p.UserId]
		if st and (st.IsDowned or st.IsSpectating) then
			st.IsDowned = false
			st.IsSpectating = false
			p:SetAttribute("IsDowned", false)
			p:SetAttribute("IsSpectating", false)
			local char = p.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hum then
				hum.MaxHealth = GameConfig.PLAYER.MaxHealth
				hum.Health = GameConfig.PLAYER.MaxHealth
				hum.WalkSpeed = GameConfig.PLAYER.WalkSpeed
			end
			if hrp then
				hrp.CFrame = CFrame.new(spawnGetter(i))
			end
		end
	end
end

function CombatService.EquipSlot(player: Player, slot: number)
	local st = states[player.UserId]
	if not st or (slot ~= 1 and slot ~= 2) then
		return
	end
	st.EquippedSlot = slot
	st.ReloadingUntil = 0
	player:SetAttribute("EquippedSlot", slot)
end

local function getEquippedWeaponDef(player: Player): any?
	local profile = PlayerDataService.GetProfile(player.UserId)
	local st = states[player.UserId]
	if not profile or not st then
		return nil
	end
	local wid = profile.EquippedWeapons[st.EquippedSlot] or profile.EquippedWeapons[1] or "Sword"
	return WeaponsConfig.Items[wid]
end

function CombatService.HandleReload(player: Player)
	local st = states[player.UserId]
	local def = getEquippedWeaponDef(player)
	if not st or not def or not def.ClipSize or st.IsDowned or st.IsSpectating then
		return
	end
	local now = os.clock()
	if now < st.ReloadingUntil then
		return
	end
	if (st.Ammo[def.Id] or 0) >= def.ClipSize then
		return
	end
	st.ReloadingUntil = now + (def.ReloadTime or 1.5)
	CombatFX:FireAllClients("WeaponReload", { UserId = player.UserId, WeaponId = def.Id, Duration = def.ReloadTime or 1.5 })
	task.delay(def.ReloadTime or 1.5, function()
		if states[player.UserId] then
			states[player.UserId].Ammo[def.Id] = def.ClipSize
			StateSync:FireClient(player, "AmmoUpdate", { WeaponId = def.Id, Ammo = def.ClipSize, MaxAmmo = def.ClipSize })
		end
	end)
end

-- Server-validated Dash (no wall clipping, no out-of-bounds, configurable i-frames = false)
function CombatService.HandleDash(player: Player, dir: Vector3)
	local st = states[player.UserId]
	if not st or st.IsDowned or st.IsSpectating then
		return
	end
	local now = os.clock()
	if now < st.DashCooldownUntil then
		return
	end
	if not TrapGrid.IsFiniteVector3(dir) then
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end

	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.05 then
		flat = hrp.CFrame.LookVector
		flat = Vector3.new(flat.X, 0, flat.Z)
	end
	flat = flat.Unit

	local dist = GameConfig.PLAYER.DashDistance
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local mapFolder = Workspace:FindFirstChild("RiftboundMap")
	local lobbyFolder = Workspace:FindFirstChild("RiftboundLobby")
	local filterList = {}
	if mapFolder then table.insert(filterList, mapFolder) end
	if lobbyFolder then table.insert(filterList, lobbyFolder) end
	params.FilterDescendantsInstances = filterList

	local hit = Workspace:Raycast(hrp.Position, flat * dist, params)
	local actualDist = if hit then math.max(0, hit.Distance - 2.2) else dist
	local dest = hrp.Position + flat * actualDist

	st.DashCooldownUntil = now + GameConfig.PLAYER.DashCooldown
	hrp.CFrame = CFrame.lookAt(dest, dest + flat)

	CombatFX:FireAllClients("PlayerDash", { UserId = player.UserId, From = hrp.Position, To = dest })
	StateSync:FireClient(player, "CooldownUpdate", { DashCD = GameConfig.PLAYER.DashCooldown })
end

-- Server-validated Primary & Secondary Attacks for all 8 weapons
function CombatService.HandleAttack(player: Player, isSecondary: boolean, aimOrigin: Vector3, aimDir: Vector3)
	if not CombatService.IsCombatAllowed() then
		return
	end
	local st = states[player.UserId]
	if not st or st.IsDowned or st.IsSpectating then
		return
	end
	local def = getEquippedWeaponDef(player)
	if not def then
		return
	end
	if not TrapGrid.IsFiniteVector3(aimOrigin) or not TrapGrid.IsFiniteVector3(aimDir) or aimDir.Magnitude < 0.01 then
		return
	end

	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return
	end

	-- Anti-spoof origin check
	local serverOrigin = hrp.Position + Vector3.new(0, 1.2, 0)
	if (aimOrigin - serverOrigin).Magnitude > 14 then
		aimOrigin = serverOrigin
	end
	local dir = aimDir.Unit
	local now = os.clock()

	if now < st.ReloadingUntil then
		return
	end

	if isSecondary then
		if now < st.SecondaryCooldownUntil then
			return
		end
		st.SecondaryCooldownUntil = now + def.SecondaryCooldown
		StateSync:FireClient(player, "CooldownUpdate", { SecondaryCD = def.SecondaryCooldown })
		CombatService._ExecuteSecondary(player, def, serverOrigin, dir)
		return
	end

	-- Primary attack rate check
	if now < st.PrimaryCooldownUntil then
		return
	end

	-- Clip ammo check
	if def.ClipSize then
		local curAmmo = st.Ammo[def.Id] or 0
		if curAmmo <= 0 then
			CombatService.HandleReload(player)
			return
		end
		st.Ammo[def.Id] = curAmmo - 1
		StateSync:FireClient(player, "AmmoUpdate", { WeaponId = def.Id, Ammo = st.Ammo[def.Id], MaxAmmo = def.ClipSize })
		if st.Ammo[def.Id] <= 0 then
			task.defer(function()
				CombatService.HandleReload(player)
			end)
		end
	end

	st.PrimaryCooldownUntil = now + (def.Cooldown * 0.92) -- slight latency tolerance

	-- Combo tracking for Sword
	local dmgMult = 1.0
	local comboStep = 1
	if def.ComboSteps and def.ComboMultipliers then
		if now - st.LastSwingTime <= 1.25 then
			st.ComboStep = (st.ComboStep % def.ComboSteps) + 1
		else
			st.ComboStep = 1
		end
		st.LastSwingTime = now
		comboStep = st.ComboStep
		dmgMult = def.ComboMultipliers[comboStep] or 1.0
	end

	CombatService._ExecutePrimary(player, def, serverOrigin, dir, dmgMult, comboStep)
end

function CombatService._ExecutePrimary(player: Player, def: any, origin: Vector3, dir: Vector3, dmgMult: number, comboStep: number)
	local dmg = math.floor(def.Damage * dmgMult)
	local element = def.Element or "Physical"
	local alive = EnemyService.GetAllAlive()

	if def.PrimaryType == "MeleeCombo" or def.PrimaryType == "MeleeHeavy" or def.PrimaryType == "MeleeLine" then
		-- Spatial arc/line check with strict per-swing deduplication
		local hitSet: { [string]: boolean } = {}
		local halfArcRad = math.rad((def.ArcDegrees or 100) * 0.5)
		local flatDir = Vector3.new(dir.X, 0, dir.Z)
		if flatDir.Magnitude < 0.05 then flatDir = Vector3.new(0, 0, -1) end
		flatDir = flatDir.Unit

		for _, e in ipairs(alive) do
			if not e.Alive or hitSet[e.Id] then continue end
			local delta = e.Root.Position - origin
			local flatDelta = Vector3.new(delta.X, 0, delta.Z)
			local dist = flatDelta.Magnitude
			if dist <= def.Range + (1.5 * e.Def.Scale) then
				local cosAng = if dist > 0.1 then flatDelta.Unit:Dot(flatDir) else 1
				if cosAng >= math.cos(halfArcRad) then
					hitSet[e.Id] = true
					EnemyService.DamageEnemy(e.Id, dmg, element, player.UserId, "Weapon", def.Id, false)
					if def.Knockback and e.Alive then
						EnemyService.ApplyKnockback(e.Id, flatDir, def.Knockback, player.UserId)
					end
				end
			end
		end

		CombatFX:FireAllClients("WeaponAttack", {
			UserId = player.UserId, WeaponId = def.Id, Kind = "Melee", Origin = origin, Dir = flatDir,
			Range = def.Range, Color = def.AccentColor, SFX = def.SFX, ComboStep = comboStep,
		})

	elseif def.PrimaryType == "Projectile" or def.PrimaryType == "ExplosiveProjectile" then
		-- Reliable stepped raycast sweep (never misses fast projectiles)
		local bestEnemy: any = nil
		local bestDist = def.Range
		local hitPos = origin + dir * def.Range

		-- Check wall hit first
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		local mapFolder = Workspace:FindFirstChild("RiftboundMap")
		if mapFolder then params.FilterDescendantsInstances = { mapFolder } end
		local wallHit = Workspace:Raycast(origin, dir * def.Range, params)
		if wallHit then
			bestDist = wallHit.Distance
			hitPos = wallHit.Position
		end

		for _, e in ipairs(alive) do
			if not e.Alive then continue end
			local toE = e.Root.Position - origin
			local proj = toE:Dot(dir)
			if proj > 0 and proj < bestDist then
				local closest = origin + dir * proj
				local perp = (e.Root.Position - closest).Magnitude
				if perp <= 2.4 * e.Def.Scale then
					bestDist = proj
					bestEnemy = e
					hitPos = closest
				end
			end
		end

		if def.PrimaryType == "ExplosiveProjectile" then
			local rad = def.SplashRadius or 9
			local hitCount = 0
			TrapService.IgniteNearbyTar(hitPos, rad + 3)
			for _, e in ipairs(alive) do
				if e.Alive and (e.Root.Position - hitPos).Magnitude <= rad then
					hitCount += 1
					StatusEffectService.ApplyStatus(e.Id, "Burn", 3.5, 10, player.UserId)
					EnemyService.DamageEnemy(e.Id, dmg, "Fire", player.UserId, "Weapon", def.Id, false)
				end
			end
			if hitCount >= 4 then
				StatusEffectService.NotifyCombo("AoECluster", hitPos, player.UserId)
			end
		elseif bestEnemy then
			EnemyService.DamageEnemy(bestEnemy.Id, dmg, element, player.UserId, "Weapon", def.Id, false)
			if def.Knockback and bestEnemy.Alive then
				EnemyService.ApplyKnockback(bestEnemy.Id, dir, def.Knockback, player.UserId)
			end
		end

		CombatFX:FireAllClients("WeaponAttack", {
			UserId = player.UserId, WeaponId = def.Id, Kind = def.PrimaryType, Origin = origin, Target = hitPos,
			Color = def.AccentColor, SFX = def.SFX, SplashRadius = def.SplashRadius,
		})

	elseif def.PrimaryType == "HitscanPellets" then
		local pellets = def.Pellets or 6
		local spreadRad = math.rad(def.SpreadDegrees or 11)
		local totalDamagePerEnemy: { [string]: number } = {}
		local endpoints: { Vector3 } = {}

		for _ = 1, pellets do
			local rx = (math.random() - 0.5) * 2 * spreadRad
			local ry = (math.random() - 0.5) * 2 * spreadRad
			local pDir = (CFrame.lookAt(Vector3.zero, dir) * CFrame.Angles(rx, ry, 0)).LookVector
			local bestE: any = nil
			local bestD = def.Range
			local endP = origin + pDir * def.Range

			for _, e in ipairs(alive) do
				if not e.Alive then continue end
				local toE = e.Root.Position - origin
				local proj = toE:Dot(pDir)
				if proj > 0 and proj < bestD then
					local closest = origin + pDir * proj
					if (e.Root.Position - closest).Magnitude <= 2.3 * e.Def.Scale then
						bestD = proj
						bestE = e
						endP = closest
					end
				end
			end
			table.insert(endpoints, endP)
			if bestE then
				totalDamagePerEnemy[bestE.Id] = (totalDamagePerEnemy[bestE.Id] or 0) + dmg
			end
		end

		for eid, totalD in pairs(totalDamagePerEnemy) do
			EnemyService.DamageEnemy(eid, totalD, element, player.UserId, "Weapon", def.Id, false)
			if def.Knockback then
				EnemyService.ApplyKnockback(eid, dir, def.Knockback, player.UserId)
			end
		end

		CombatFX:FireAllClients("WeaponAttack", {
			UserId = player.UserId, WeaponId = def.Id, Kind = "Pellets", Origin = origin, Endpoints = endpoints,
			Color = def.AccentColor, SFX = def.SFX,
		})

	elseif def.PrimaryType == "ChainLightning" then
		-- Find primary target along aim cone, then chain to nearby enemies (extended if Wet!)
		local first: any = nil
		local bestScore = math.huge
		for _, e in ipairs(alive) do
			if not e.Alive then continue end
			local toE = e.Root.Position - origin
			local dist = toE.Magnitude
			if dist <= def.Range and toE.Unit:Dot(dir) >= 0.72 then
				if dist < bestScore then
					bestScore = dist
					first = e
				end
			end
		end

		local chainPoints: { Vector3 } = { origin }
		if first then
			local visited: { [string]: boolean } = {}
			local cur = first
			local maxChains = def.ChainTargets or 3
			if StatusEffectService.HasStatus(first.Id, "Wet") then
				maxChains += 3
			end
			for _ = 1, maxChains do
				if not cur or not cur.Alive then break end
				visited[cur.Id] = true
				table.insert(chainPoints, cur.Root.Position)
				StatusEffectService.ApplyStatus(cur.Id, "Shock", 2.0, 1, player.UserId)
				EnemyService.DamageEnemy(cur.Id, dmg, "Electric", player.UserId, "Weapon", def.Id, false)

				-- Next closest unvisited enemy
				local nextE: any = nil
				local nextD = def.ChainRange or 14
				for _, cand in ipairs(alive) do
					if cand.Alive and not visited[cand.Id] then
						local d = (cand.Root.Position - cur.Root.Position).Magnitude
						if d < nextD then
							nextD = d
							nextE = cand
						end
					end
				end
				cur = nextE
			end
		else
			table.insert(chainPoints, origin + dir * def.Range)
		end

		CombatFX:FireAllClients("WeaponAttack", {
			UserId = player.UserId, WeaponId = def.Id, Kind = "Chain", Points = chainPoints,
			Color = def.AccentColor, SFX = def.SFX,
		})
	end
end

function CombatService._ExecuteSecondary(player: Player, def: any, origin: Vector3, dir: Vector3)
	local alive = EnemyService.GetAllAlive()
	local elem = def.SecondaryElement or "Physical"
	local dmg = def.SecondaryDamage

	if def.Id == "Sword" or def.Id == "Hammer" or def.Id == "LightningGauntlet" then
		-- Radial AoE Secondary (Spin Sweep, Seismic Slam, Storm Pulse)
		local rad = def.SecondaryRadius or 12
		local hitCount = 0
		for _, e in ipairs(alive) do
			if e.Alive and (e.Root.Position - origin).Magnitude <= rad then
				hitCount += 1
				if def.Id == "Hammer" then
					StatusEffectService.ApplyStatus(e.Id, "Stagger", 1.3, 1, player.UserId)
				elseif def.Id == "LightningGauntlet" then
					StatusEffectService.ApplyStatus(e.Id, "Shock", 3.0, 1, player.UserId)
				end
				EnemyService.DamageEnemy(e.Id, dmg, elem, player.UserId, "Weapon", def.Id, false)
				if def.SecondaryKnockback and e.Alive then
					EnemyService.ApplyKnockback(e.Id, e.Root.Position - origin, def.SecondaryKnockback, player.UserId)
				end
			end
		end
		if hitCount >= 4 then
			StatusEffectService.NotifyCombo("AoECluster", origin, player.UserId)
		end
		CombatFX:FireAllClients("WeaponSecondary", {
			UserId = player.UserId, WeaponId = def.Id, Kind = "Radial", Origin = origin, Radius = rad, Color = def.AccentColor, SFX = def.SFX,
		})

	elseif def.Id == "Bow" or def.Id == "Spear" then
		-- Piercing Line Secondary
		local range = def.SecondaryRange
		for _, e in ipairs(alive) do
			if not e.Alive then continue end
			local toE = e.Root.Position - origin
			local proj = toE:Dot(dir)
			if proj > 0 and proj <= range then
				local perp = (e.Root.Position - (origin + dir * proj)).Magnitude
				if perp <= 3.2 * e.Def.Scale then
					EnemyService.DamageEnemy(e.Id, dmg, elem, player.UserId, "Weapon", def.Id, false)
					if def.SecondaryKnockback and e.Alive then
						EnemyService.ApplyKnockback(e.Id, dir, def.SecondaryKnockback, player.UserId)
					end
				end
			end
		end
		CombatFX:FireAllClients("WeaponSecondary", {
			UserId = player.UserId, WeaponId = def.Id, Kind = "Beam", Origin = origin, Target = origin + dir * range, Color = def.AccentColor, SFX = def.SFX,
		})

	elseif def.Id == "FireStaff" then
		-- Temporary Burning Zone on ground (5s)
		local targetPos = origin + dir * math.min(def.SecondaryRange, 35)
		targetPos = Vector3.new(targetPos.X, 0.5, targetPos.Z)
		local rad = def.SecondaryRadius or 11
		TrapService.IgniteNearbyTar(targetPos, rad + 2)
		CombatFX:FireAllClients("WeaponSecondary", {
			UserId = player.UserId, WeaponId = def.Id, Kind = "FireZone", Origin = targetPos, Radius = rad, Duration = 5.0, Color = def.AccentColor, SFX = def.SFX,
		})
		task.spawn(function()
			for _ = 1, 5 do
				for _, e in ipairs(EnemyService.GetAllAlive()) do
					if e.Alive and (e.Root.Position - targetPos).Magnitude <= rad then
						StatusEffectService.ApplyStatus(e.Id, "Burn", 3.0, 12, player.UserId)
						EnemyService.DamageEnemy(e.Id, dmg, "Fire", player.UserId, "Weapon", def.Id, false)
					end
				end
				task.wait(1.0)
			end
		end)

	else
		-- Crossbow triple burst / ScrapShotgun concentrated shrapnel blast
		local rad = def.SecondaryRadius or 9
		local targetPos = origin + dir * 24
		for _, e in ipairs(alive) do
			if e.Alive then
				local toE = e.Root.Position - origin
				if toE.Magnitude <= def.SecondaryRange and toE.Unit:Dot(dir) >= 0.82 then
					EnemyService.DamageEnemy(e.Id, dmg, elem, player.UserId, "Weapon", def.Id, false)
					if def.SecondaryKnockback and e.Alive then
						EnemyService.ApplyKnockback(e.Id, dir, def.SecondaryKnockback, player.UserId)
					end
				end
			end
		end
		CombatFX:FireAllClients("WeaponSecondary", {
			UserId = player.UserId, WeaponId = def.Id, Kind = "Beam", Origin = origin, Target = targetPos, Radius = rad, Color = def.AccentColor, SFX = def.SFX,
		})
	end
end

function CombatService.DamagePlayer(player: Player, amount: number, _sourcePos: Vector3)
	local st = states[player.UserId]
	if not st or st.IsDowned or st.IsSpectating then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end

	-- Interrupt active revive if reviver takes damage
	if st.RevivingTargetUserId then
		st.RevivingTargetUserId = nil
	end

	local newHp = hum.Health - amount
	if newHp <= 1 then
		-- Enter Downed State instead of instant death!
		hum.Health = 1
		hum.WalkSpeed = 4
		st.IsDowned = true
		st.DownedAt = os.clock()
		st.DownCountInMatch += 1
		player:SetAttribute("IsDowned", true)
		StateSync:FireAllClients("PlayerDowned", { UserId = player.UserId, Bleedout = GameConfig.TIMINGS.DownedBleedoutSeconds })
	else
		hum.Health = newHp
	end
end

function CombatService.StartRevive(reviver: Player, targetUserId: number)
	local rSt = states[reviver.UserId]
	local tSt = states[targetUserId]
	if not rSt or not tSt or rSt.IsDowned or not tSt.IsDowned or reviver.UserId == targetUserId then
		return
	end
	rSt.RevivingTargetUserId = targetUserId
	rSt.ReviveStartedAt = os.clock()
end

function CombatService.CancelRevive(reviver: Player)
	local rSt = states[reviver.UserId]
	if rSt then
		rSt.RevivingTargetUserId = nil
	end
end

function CombatService._TickDownedAndRevive()
	local activePlayers = Players:GetPlayers()
	if #activePlayers == 0 then
		return
	end
	local now = os.clock()
	local standingCount = 0

	for _, p in ipairs(activePlayers) do
		local st = states[p.UserId]
		if not st then continue end

		-- Handle active teammate revive
		if st.RevivingTargetUserId then
			local targetP = Players:GetPlayerByUserId(st.RevivingTargetUserId)
			local tSt = states[st.RevivingTargetUserId]
			local rHrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local tHrp = targetP and targetP.Character and targetP.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not targetP or not tSt or not tSt.IsDowned or not rHrp or not tHrp or (rHrp.Position - tHrp.Position).Magnitude > GameConfig.TIMINGS.ReviveRange then
				st.RevivingTargetUserId = nil
			elseif now - st.ReviveStartedAt >= GameConfig.TIMINGS.ReviveDurationSeconds then
				-- Revive complete!
				st.RevivingTargetUserId = nil
				tSt.IsDowned = false
				targetP:SetAttribute("IsDowned", false)
				local tHum = targetP.Character and targetP.Character:FindFirstChildOfClass("Humanoid")
				if tHum then
					tHum.Health = math.floor(GameConfig.PLAYER.MaxHealth * 0.65)
					tHum.WalkSpeed = GameConfig.PLAYER.WalkSpeed
				end
				local profile = PlayerDataService.GetProfile(p.UserId)
				if profile then
					profile.Stats.Revives += 1
					PlayerDataService.MarkDirty(p.UserId)
					AchievementService.EvaluateProfileMilestones(p.UserId)
				end
				StateSync:FireAllClients("PlayerRevived", { UserId = targetP.UserId, ReviverId = p.UserId })
			end
		end

		-- Solo Second Wind balanced recovery (once per 60s)
		if st.IsDowned and #activePlayers == 1 then
			if now >= st.SoloSecondWindCooldownUntil and (now - st.DownedAt) >= GameConfig.TIMINGS.SoloSecondWindDelay then
				st.SoloSecondWindCooldownUntil = now + GameConfig.TIMINGS.SoloSecondWindCooldown
				st.IsDowned = false
				p:SetAttribute("IsDowned", false)
				local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.Health = math.floor(GameConfig.PLAYER.MaxHealth * 0.6)
					hum.WalkSpeed = GameConfig.PLAYER.WalkSpeed
				end
				StateSync:FireAllClients("PlayerRevived", { UserId = p.UserId, ReviverId = p.UserId, SecondWind = true })
			end
		end

		-- Bleedout -> Spectating until next Intermission
		if st.IsDowned and (now - st.DownedAt) >= GameConfig.TIMINGS.DownedBleedoutSeconds then
			st.IsDowned = false
			st.IsSpectating = true
			p:SetAttribute("IsDowned", false)
			p:SetAttribute("IsSpectating", true)
			local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.WalkSpeed = 0
			end
		end

		if not st.IsDowned and not st.IsSpectating then
			standingCount += 1
		end
	end

	-- Check if all players are spectating (no recovery left)
	if standingCount == 0 and #activePlayers > 0 then
		local anyDowned = false
		for _, p in ipairs(activePlayers) do
			local st = states[p.UserId]
			if st and st.IsDowned then
				anyDowned = true
			end
		end
		if not anyDowned and CombatService.OnAllPlayersDowned then
			CombatService.OnAllPlayersDowned()
		end
	end
end

return CombatService

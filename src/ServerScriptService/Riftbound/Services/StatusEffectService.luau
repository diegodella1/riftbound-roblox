--!strict
-- Riftbound: Status Effects & Explicit Elemental Combo Resolver (Anti-Recursion Protected)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombosConfig = require(ReplicatedStorage.Riftbound.Config.CombosConfig)
local AchievementService = require(script.Parent.AchievementService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local StatusEffectService = {}

local StateSync: RemoteEvent
local CombatFX: RemoteEvent

-- enemyId -> { [statusName] = { ExpiresAt, Power, SourceUserId } }
local activeStatuses: { [string]: { [string]: { ExpiresAt: number, Power: number, SourceUserId: number? } } } = {}
-- enemyId -> { [comboId] = lastTriggerTime } (prevents infinite recursion or spam)
local comboCooldowns: { [string]: { [string]: number } } = {}

function StatusEffectService.Init()
	StateSync = ReplicatedStorage.Riftbound.Remotes:WaitForChild("StateSync") :: RemoteEvent
	CombatFX = ReplicatedStorage.Riftbound.Remotes:WaitForChild("CombatFX") :: RemoteEvent
end

function StatusEffectService.ClearEnemy(enemyId: string)
	activeStatuses[enemyId] = nil
	comboCooldowns[enemyId] = nil
end

function StatusEffectService.ClearAll()
	activeStatuses = {}
	comboCooldowns = {}
end

function StatusEffectService.ApplyStatus(enemyId: string, statusName: string, duration: number, power: number, sourceUserId: number?)
	if duration <= 0 then
		return
	end
	local map = activeStatuses[enemyId]
	if not map then
		map = {}
		activeStatuses[enemyId] = map
	end
	local now = os.clock()
	local existing = map[statusName]
	if existing then
		existing.ExpiresAt = math.max(existing.ExpiresAt, now + duration)
		existing.Power = math.max(existing.Power, power)
		if sourceUserId then
			existing.SourceUserId = sourceUserId
		end
	else
		map[statusName] = {
			ExpiresAt = now + duration,
			Power = power,
			SourceUserId = sourceUserId,
		}
	end
end

function StatusEffectService.HasStatus(enemyId: string, statusName: string): boolean
	local map = activeStatuses[enemyId]
	if not map then
		return false
	end
	local st = map[statusName]
	if not st then
		return false
	end
	if os.clock() >= st.ExpiresAt then
		map[statusName] = nil
		return false
	end
	return true
end

function StatusEffectService.RemoveStatus(enemyId: string, statusName: string)
	local map = activeStatuses[enemyId]
	if map then
		map[statusName] = nil
	end
end

function StatusEffectService.GetSpeedMultiplier(enemyId: string): number
	local map = activeStatuses[enemyId]
	if not map then
		return 1.0
	end
	local now = os.clock()
	if map.Freeze and now < map.Freeze.ExpiresAt then
		return 0.0
	end
	if map.Stagger and now < map.Stagger.ExpiresAt then
		return 0.0
	end
	local mult = 1.0
	if map.Tar and now < map.Tar.ExpiresAt then
		mult *= (1.0 - math.clamp(map.Tar.Power, 0.25, 0.72))
	end
	if map.Shock and now < map.Shock.ExpiresAt then
		mult *= 0.85
	end
	if map.Haste and now < map.Haste.ExpiresAt then
		mult *= 1.28
	end
	return mult
end

-- Called periodically (~0.5s) to tick DoT (Burn) and convert expired Freeze -> Wet
function StatusEffectService.TickEnemy(enemyId: string, dt: number): (number, number?)
	local map = activeStatuses[enemyId]
	if not map then
		return 0, nil
	end
	local now = os.clock()
	local dotDamage = 0
	local dotSource: number? = nil

	for name, st in pairs(map) do
		if now >= st.ExpiresAt then
			map[name] = nil
			-- Thawing from Freeze leaves enemy Wet (enables Wet + Electric combo!)
			if name == "Freeze" then
				StatusEffectService.ApplyStatus(enemyId, "Wet", 5.0, 1, st.SourceUserId)
			end
		elseif name == "Burn" then
			dotDamage += st.Power * dt
			dotSource = st.SourceUserId
		end
	end

	return dotDamage, dotSource
end

local function canTriggerCombo(enemyId: string, comboId: string, cooldown: number): boolean
	local cdMap = comboCooldowns[enemyId]
	if not cdMap then
		cdMap = {}
		comboCooldowns[enemyId] = cdMap
	end
	local now = os.clock()
	local last = cdMap[comboId] or 0
	if now - last < cooldown then
		return false
	end
	cdMap[comboId] = now
	return true
end

function StatusEffectService.NotifyCombo(comboId: string, worldPos: Vector3, actorUserId: number?)
	local rule = CombosConfig.Rules[comboId]
	if not rule then
		return
	end
	if CombatFX then
		CombatFX:FireAllClients("ComboTrigger", {
			ComboId = comboId,
			DisplayName = rule.DisplayName,
			Position = worldPos,
			Color = rule.Color,
		})
	end
	if actorUserId then
		local profile = PlayerDataService.GetProfile(actorUserId)
		if profile then
			profile.Stats.CombosTriggered += 1
			PlayerDataService.MarkDirty(actorUserId)
		end
		if rule.AchievementId then
			AchievementService.AddProgress(actorUserId, rule.AchievementId, 1)
		end
	end
end

-- Check and resolve elemental combo on hit. Returns extraDamage, comboId?
-- Explicitly non-recursive (isComboDamage = true skips re-checking combos).
function StatusEffectService.CheckComboOnHit(
	enemyId: string,
	worldPos: Vector3,
	element: string,
	weaponId: string?,
	actorUserId: number?,
	isComboDamage: boolean?
): (number, string?)
	if isComboDamage then
		return 0, nil
	end

	-- 1. Tar + Fire => TarIgnite
	if element == "Fire" and StatusEffectService.HasStatus(enemyId, "Tar") then
		local rule = CombosConfig.Rules.TarIgnite
		if canTriggerCombo(enemyId, "TarIgnite", rule.CooldownPerEnemy) then
			StatusEffectService.RemoveStatus(enemyId, "Tar")
			StatusEffectService.ApplyStatus(enemyId, "Burn", 4.5, 18, actorUserId)
			StatusEffectService.NotifyCombo("TarIgnite", worldPos, actorUserId)
			return rule.BonusDamage, "TarIgnite"
		end
	end

	-- 2. Freeze + Hammer (or Heavy impact) => FrostShatter
	if (weaponId == "Hammer" or weaponId == "Crusher") and StatusEffectService.HasStatus(enemyId, "Freeze") then
		local rule = CombosConfig.Rules.FrostShatter
		if canTriggerCombo(enemyId, "FrostShatter", rule.CooldownPerEnemy) then
			StatusEffectService.RemoveStatus(enemyId, "Freeze")
			StatusEffectService.ApplyStatus(enemyId, "Wet", 4.0, 1, actorUserId)
			StatusEffectService.NotifyCombo("FrostShatter", worldPos, actorUserId)
			return rule.BonusDamage, "FrostShatter"
		end
	end

	-- 3. Wet + Electric => WetOverload
	if element == "Electric" and StatusEffectService.HasStatus(enemyId, "Wet") then
		local rule = CombosConfig.Rules.WetOverload
		if canTriggerCombo(enemyId, "WetOverload", rule.CooldownPerEnemy) then
			StatusEffectService.RemoveStatus(enemyId, "Wet")
			StatusEffectService.ApplyStatus(enemyId, "Shock", 3.0, 1, actorUserId)
			StatusEffectService.NotifyCombo("WetOverload", worldPos, actorUserId)
			return rule.BonusDamage, "WetOverload"
		end
	end

	return 0, nil
end

return StatusEffectService

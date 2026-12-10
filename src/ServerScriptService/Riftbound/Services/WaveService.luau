--!strict
-- Riftbound: Wave Service (Campaign Waves + Endless Threat-Budget Generator, Batch Spawning, Cap Enforcement)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local MapsConfig = require(ReplicatedStorage.Riftbound.Config.MapsConfig)
local EnemiesConfig = require(ReplicatedStorage.Riftbound.Config.EnemiesConfig)
local NavigationService = require(script.Parent.NavigationService)
local EnemyService = require(script.Parent.EnemyService)

local WaveService = {}

type SpawnTask = {
	Type: string,
	SpawnIndex: number,
	IsElite: boolean,
}

local pendingQueue: { SpawnTask } = {}
local activeRunToken = 0
local bossSummonCount = 0

function WaveService.Init()
	EnemyService.OnBossSummon = function(pos: Vector3)
		if bossSummonCount >= 8 then
			return
		end
		bossSummonCount += 2
		EnemyService.SpawnEnemy("Grunt", pos + Vector3.new(3, 0, 0), 1.0, 1.0, 1.0, false)
		EnemyService.SpawnEnemy("Runner", pos + Vector3.new(-3, 0, 0), 1.0, 1.0, 1.0, false)
	end
end

function WaveService.StopAll()
	activeRunToken += 1
	pendingQueue = {}
	bossSummonCount = 0
end

function WaveService.GetPendingCount(): number
	return #pendingQueue
end

function WaveService.IsWaveFinished(): boolean
	return #pendingQueue == 0 and EnemyService.GetAliveCount() == 0
end

-- Generate Endless wave using threat budget, elites, and boss every 10 waves
function WaveService.BuildEndlessWaveEntries(waveNum: number, spawnCount: number): { any }
	local budget = GameConfig.ENDLESS.BaseThreatBudget + (waveNum * GameConfig.ENDLESS.ThreatPerWave)
	local entries: { any } = {}
	local counts: { [string]: number } = {}

	if waveNum % GameConfig.ENDLESS.BossEveryNWaves == 0 then
		counts.Boss = 1
		budget = math.max(8, budget - 14)
	end

	local pool = { "Grunt", "Runner", "Armored", "Saboteur", "Shaman", "Brute", "Flyer" }
	local safety = 0
	while budget >= 1 and safety < 60 do
		safety += 1
		local pick = pool[math.random(1, #pool)]
		local def = EnemiesConfig.Items[pick]
		if def and def.ThreatCost <= budget then
			counts[pick] = (counts[pick] or 0) + 1
			budget -= def.ThreatCost
		else
			counts.Grunt = (counts.Grunt or 0) + 1
			budget -= 1
		end
	end

	local idx = 1
	for typeId, cnt in pairs(counts) do
		table.insert(entries, {
			Type = typeId,
			Count = cnt,
			SpawnIndex = ((idx - 1) % math.max(1, spawnCount)) + 1,
		})
		idx += 1
	end
	return entries
end

function WaveService.GetWavePreview(mapId: string, waveNum: number, isEndless: boolean): { { Type: string, Count: number } }
	local mapDef = MapsConfig.Items[mapId]
	if not mapDef then
		return {}
	end
	local entries = if isEndless
		then WaveService.BuildEndlessWaveEntries(waveNum, #mapDef.Spawns)
		else (mapDef.Waves[waveNum] or {})

	local totals: { [string]: number } = {}
	for _, entry in ipairs(entries) do
		totals[entry.Type] = (totals[entry.Type] or 0) + entry.Count
	end
	local out = {}
	for t, c in pairs(totals) do
		table.insert(out, { Type = t, Count = c })
	end
	return out
end

function WaveService.StartWave(
	mapId: string,
	waveNum: number,
	difficulty: string,
	isEndless: boolean,
	mutatorHpMult: number?,
	mutatorSpdMult: number?,
	extraDmgMult: number?,
	extraWardenElites: number?
)
	local mapDef = MapsConfig.Items[mapId]
	if not mapDef then
		return
	end
	WaveService.StopAll()
	local myToken = activeRunToken

	local diffCfg = GameConfig.DIFFICULTIES[difficulty] or GameConfig.DIFFICULTIES.Normal
	local pCount = math.clamp(#Players:GetPlayers(), 1, 4)
	local pScale = GameConfig.PLAYER_SCALING[pCount] or GameConfig.PLAYER_SCALING[1]

	local hpMult = diffCfg.HpMult * pScale.HpMult * (mutatorHpMult or 1.0)
	local dmgMult = diffCfg.DamageMult * (extraDmgMult or 1.0)
	local spdMult = diffCfg.SpeedMult * (mutatorSpdMult or 1.0)
	local countMult = diffCfg.CountMult * pScale.CountMult

	if isEndless then
		hpMult *= (1 + (waveNum - 1) * GameConfig.ENDLESS.HpScalePerWave)
		spdMult *= math.min(GameConfig.ENDLESS.MaxSpeedScale, 1 + (waveNum - 1) * GameConfig.ENDLESS.SpeedScalePerWave)
	end

	local entries = if isEndless
		then WaveService.BuildEndlessWaveEntries(waveNum, #mapDef.Spawns)
		else (mapDef.Waves[waveNum] or {})

	pendingQueue = {}
	for _, entry in ipairs(entries) do
		local rawCount = if entry.Type == "Boss" then entry.Count else math.max(1, math.floor(entry.Count * countMult + 0.5))
		for k = 1, rawCount do
			local elite = isEndless and waveNum >= 6 and (entry.Type ~= "Boss") and (math.random() < math.min(0.35, waveNum * 0.015))
			table.insert(pendingQueue, {
				Type = entry.Type,
				SpawnIndex = entry.SpawnIndex or 1,
				IsElite = elite,
			})
		end
	end

	local extraWardens = extraWardenElites or 0
	for w = 1, extraWardens do
		table.insert(pendingQueue, {
			Type = "Brute",
			SpawnIndex = ((w - 1) % math.max(1, #mapDef.Spawns)) + 1,
			IsElite = true,
		})
	end

	local spawnPositions = NavigationService.GetSpawnWorldPositions()

	-- Spawn in paced batches respecting simultaneous enemy cap
	task.spawn(function()
		while myToken == activeRunToken and #pendingQueue > 0 do
			if EnemyService.GetAliveCount() < GameConfig.ENDLESS.MaxSimultaneousEnemies then
				local batch = math.min(2, #pendingQueue)
				for _ = 1, batch do
					local item = table.remove(pendingQueue, 1)
					if item then
						local sp = spawnPositions[item.SpawnIndex] or spawnPositions[1] or Vector3.new(0, 3, -50)
						local jitter = Vector3.new((math.random() - 0.5) * 5, 0, (math.random() - 0.5) * 3)
						EnemyService.SpawnEnemy(item.Type, sp + jitter, hpMult, dmgMult, spdMult, item.IsElite)
					end
				end
				task.wait(0.85)
			else
				task.wait(0.5)
			end
		end
	end)
end

return WaveService

--!strict
-- Riftbound: Match Economy Service (50% Killer/Assisters + 50% Active Team, Exact Remainder Conservation)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)

local EconomyService = {}

local goldByUserId: { [number]: number } = {}
local StateSync: RemoteEvent

function EconomyService.Init()
	StateSync = ReplicatedStorage.Riftbound.Remotes:WaitForChild("StateSync") :: RemoteEvent
end

function EconomyService.ResetForMatch(difficulty: string)
	goldByUserId = {}
	local startGold = GameConfig.ECONOMY.StartingGoldByDifficulty[difficulty] or 800
	for _, player in ipairs(Players:GetPlayers()) do
		goldByUserId[player.UserId] = startGold
	end
	EconomyService.BroadcastGold()
end

function EconomyService.EnsurePlayer(userId: number, difficulty: string)
	if goldByUserId[userId] == nil then
		goldByUserId[userId] = GameConfig.ECONOMY.StartingGoldByDifficulty[difficulty] or 800
		EconomyService.BroadcastGold()
	end
end

function EconomyService.GetGold(userId: number): number
	return goldByUserId[userId] or 0
end

function EconomyService.AddGold(userId: number, amount: number)
	if amount <= 0 then
		return
	end
	goldByUserId[userId] = (goldByUserId[userId] or 0) + math.floor(amount)
	EconomyService.BroadcastGold()
end

function EconomyService.TrySpend(userId: number, cost: number): boolean
	cost = math.floor(cost)
	if cost < 0 then
		return false
	end
	local current = goldByUserId[userId] or 0
	if current < cost then
		return false
	end
	goldByUserId[userId] = current - cost
	EconomyService.BroadcastGold()
	return true
end

-- Distribute fixed bounty pool with exact integer conservation:
-- 50% to killer (split with recent assisters if any), 50% evenly to active players.
-- If no valid killer, 100% evenly to active players.
function EconomyService.DistributeKillBounty(bounty: number, killerUserId: number?, assisterUserIds: { number }?)
	bounty = math.floor(bounty)
	if bounty <= 0 then
		return
	end

	local activePlayers = Players:GetPlayers()
	local activeCount = #activePlayers
	if activeCount == 0 then
		return
	end

	local activeSet: { [number]: boolean } = {}
	for _, p in ipairs(activePlayers) do
		activeSet[p.UserId] = true
	end

	local killerValid = killerUserId ~= nil and activeSet[killerUserId] == true
	local allocated = 0

	if killerValid and killerUserId then
		local killerPool = math.floor(bounty * GameConfig.ECONOMY.KillerShare)
		local validAssisters: { number } = {}
		if assisterUserIds then
			for _, aid in ipairs(assisterUserIds) do
				if aid ~= killerUserId and activeSet[aid] then
					table.insert(validAssisters, aid)
				end
			end
		end

		if #validAssisters > 0 then
			local assistTotal = math.floor(killerPool * GameConfig.ECONOMY.AssistSplitOfKillerShare)
			local perAssist = math.floor(assistTotal / #validAssisters)
			local assistGiven = 0
			for _, aid in ipairs(validAssisters) do
				if perAssist > 0 then
					goldByUserId[aid] = (goldByUserId[aid] or 0) + perAssist
					assistGiven += perAssist
				end
			end
			local killerFinal = killerPool - assistGiven
			goldByUserId[killerUserId] = (goldByUserId[killerUserId] or 0) + killerFinal
			allocated += killerPool
		else
			goldByUserId[killerUserId] = (goldByUserId[killerUserId] or 0) + killerPool
			allocated += killerPool
		end
	end

	-- Remaining pool distributed evenly across all active players; remainder goes to killer or first active player
	local teamPool = bounty - allocated
	local perPlayer = math.floor(teamPool / activeCount)
	local remainder = teamPool - (perPlayer * activeCount)

	for _, p in ipairs(activePlayers) do
		goldByUserId[p.UserId] = (goldByUserId[p.UserId] or 0) + perPlayer
	end

	if remainder > 0 then
		local remTarget = (killerValid and killerUserId) or activePlayers[1].UserId
		goldByUserId[remTarget] = (goldByUserId[remTarget] or 0) + remainder
	end

	EconomyService.BroadcastGold()
end

function EconomyService.AwardWaveClearBonus(waveNumber: number)
	local bonus = GameConfig.ECONOMY.WaveClearBaseGold + (waveNumber * GameConfig.ECONOMY.WaveClearPerWaveGold)
	for _, p in ipairs(Players:GetPlayers()) do
		goldByUserId[p.UserId] = (goldByUserId[p.UserId] or 0) + bonus
	end
	EconomyService.BroadcastGold()
end

function EconomyService.BroadcastGold()
	if not StateSync then
		return
	end
	StateSync:FireAllClients("GoldUpdate", goldByUserId)
end

return EconomyService

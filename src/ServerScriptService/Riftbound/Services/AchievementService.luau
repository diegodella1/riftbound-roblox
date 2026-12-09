--!strict
-- Riftbound: Server-Authoritative Achievement Service (26 Achievements, One-Time Rewards)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AchievementsConfig = require(ReplicatedStorage.Riftbound.Config.AchievementsConfig)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)

local AchievementService = {}

local StateSync: RemoteEvent

function AchievementService.Init()
	StateSync = ReplicatedStorage.Riftbound.Remotes:WaitForChild("StateSync") :: RemoteEvent
end

local function ensureEntry(profile: { [string]: any }, achId: string)
	local entry = profile.Achievements[achId]
	if not entry then
		entry = { Progress = 0, Completed = false, Claimed = false }
		profile.Achievements[achId] = entry
	end
	return entry
end

function AchievementService.SetProgress(userId: number, achId: string, value: number)
	local def = AchievementsConfig.Items[achId]
	local profile = PlayerDataService.GetProfile(userId)
	if not def or not profile then
		return
	end
	local entry = ensureEntry(profile, achId)
	if entry.Completed then
		return
	end
	if value > entry.Progress then
		entry.Progress = math.min(value, def.Target)
		PlayerDataService.MarkDirty(userId)
	end
	if entry.Progress >= def.Target then
		AchievementService._Complete(userId, achId)
	end
end

function AchievementService.AddProgress(userId: number, achId: string, delta: number)
	if delta <= 0 then
		return
	end
	local def = AchievementsConfig.Items[achId]
	local profile = PlayerDataService.GetProfile(userId)
	if not def or not profile then
		return
	end
	local entry = ensureEntry(profile, achId)
	if entry.Completed then
		return
	end
	entry.Progress = math.min(entry.Progress + delta, def.Target)
	PlayerDataService.MarkDirty(userId)
	if entry.Progress >= def.Target then
		AchievementService._Complete(userId, achId)
	end
end

function AchievementService._Complete(userId: number, achId: string)
	local def = AchievementsConfig.Items[achId]
	local profile = PlayerDataService.GetProfile(userId)
	if not def or not profile then
		return
	end
	local entry = ensureEntry(profile, achId)
	if entry.Completed then
		return
	end
	entry.Completed = true
	entry.Progress = def.Target

	-- Grant reward exactly once via idempotent ledger
	if not entry.Claimed then
		entry.Claimed = true
		ProgressionService.AddCoins(userId, def.CoinReward, "ach_" .. achId .. "_" .. tostring(userId))
		if def.TitleReward then
			local hasTitle = false
			for _, t in ipairs(profile.Titles) do
				if t == def.TitleReward then
					hasTitle = true
					break
				end
			end
			if not hasTitle then
				table.insert(profile.Titles, def.TitleReward)
			end
		end
	end

	PlayerDataService.MarkDirty(userId)

	local player = Players:GetPlayerByUserId(userId)
	if player and StateSync then
		StateSync:FireClient(player, "AchievementUnlocked", {
			Id = def.Id,
			Name = def.Name,
			Description = def.Description,
			CoinReward = def.CoinReward,
			TitleReward = def.TitleReward,
		})
	end
end

function AchievementService.EvaluateProfileMilestones(userId: number)
	local profile = PlayerDataService.GetProfile(userId)
	if not profile then
		return
	end
	local completedMaps, totalStars = ProgressionService.CountCampaignProgress(profile)
	AchievementService.SetProgress(userId, "campaign_clear", completedMaps)
	AchievementService.SetProgress(userId, "all_stars", totalStars)
	AchievementService.SetProgress(userId, "unlock_all_weapons", ProgressionService.CountUnlocked(profile.UnlockedWeapons))
	AchievementService.SetProgress(userId, "trap_architect", ProgressionService.CountUnlocked(profile.UnlockedTraps))
	AchievementService.SetProgress(userId, "kills_100", profile.Stats.TotalKills)
	AchievementService.SetProgress(userId, "kills_1000", profile.Stats.TotalKills)
	AchievementService.SetProgress(userId, "trap_kills_100", profile.Stats.TrapKills)
	AchievementService.SetProgress(userId, "wall_trap_500", profile.Stats.WallTrapKills)
	AchievementService.SetProgress(userId, "revive_5", profile.Stats.Revives)
end

return AchievementService

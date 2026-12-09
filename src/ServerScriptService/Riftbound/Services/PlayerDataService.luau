--!strict
-- Riftbound: Safe Persistent Player Data Service (with automatic Studio in-memory fallback)

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)

local PlayerDataService = {}

local DATASTORE_NAME = "Riftbound_Profile_v1"
local store: DataStore? = nil
local dataStoreAvailable = false
local persistenceWarningLogged = false

local profiles: { [number]: any } = {}
local loadedFlags: { [number]: boolean } = {}
local dirtyFlags: { [number]: boolean } = {}
local savingFlags: { [number]: boolean } = {}

local function deepCopy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local out = {}
	for k, v in pairs(t) do
		out[k] = deepCopy(v)
	end
	return out
end

function PlayerDataService.CreateDefaultProfile(): { [string]: any }
	return {
		SchemaVersion = GameConfig.SCHEMA_VERSION,
		Coins = 120, -- small starter purse so first unlock is reachable quickly
		UnlockedWeapons = { Sword = true, Bow = true },
		UnlockedTraps = { Spikes = true, Tar = true, WallArrows = true, ShockCoil = true, Barricade = true },
		EquippedWeapons = { "Sword", "Bow" },
		EquippedTraps = { "Spikes", "Tar", "WallArrows", "ShockCoil", "Barricade" },
		CampaignProgress = {
			-- [mapId] = { Completed = bool, Stars = 0..3, Difficulties = { Normal = bool, Hard = bool, Nightmare = bool } }
		},
		EndlessUnlocked = false,
		Records = {
			-- [mapId.."_"..difficulty.."_"..groupBucket] = highestWave
		},
		Achievements = {
			-- [achId] = { Progress = number, Completed = bool, Claimed = bool }
		},
		Titles = { "Novato" },
		EquippedTitle = "Novato",
		LastDailyClaim = 0,
		DailyStreak = 0,
		Settings = deepCopy(GameConfig.DEFAULT_SETTINGS),
		Stats = {
			TotalKills = 0,
			TrapKills = 0,
			WallTrapKills = 0,
			Revives = 0,
			CombosTriggered = 0,
			MatchesPlayed = 0,
			MatchesWon = 0,
		},
		RewardLedger = {}, -- [transactionId] = true (idempotent rewards, capped to last 60)
	}
end

local function migrateProfile(data: any): { [string]: any }
	local def = PlayerDataService.CreateDefaultProfile()
	if type(data) ~= "table" then
		return def
	end
	for k, v in pairs(def) do
		if data[k] == nil then
			data[k] = deepCopy(v)
		elseif type(v) == "table" and type(data[k]) == "table" then
			for subK, subV in pairs(v) do
				if data[k][subK] == nil then
					data[k][subK] = deepCopy(subV)
				end
			end
		end
	end
	data.SchemaVersion = GameConfig.SCHEMA_VERSION
	return data
end

function PlayerDataService.Init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and result then
		store = result
		-- Probe read permission cleanly without modifying anything
		local probeOk, probeErr = pcall(function()
			(store :: DataStore):GetAsync("probe_health_0")
		end)
		if probeOk then
			dataStoreAvailable = true
		else
			dataStoreAvailable = false
			if not persistenceWarningLogged then
				persistenceWarningLogged = true
				warn("[Riftbound][PlayerDataService] DataStore unavailable (local/unpublished Studio place). Using in-memory fallback adapter. Reason:", tostring(probeErr))
			end
		end
	else
		dataStoreAvailable = false
		if not persistenceWarningLogged then
			persistenceWarningLogged = true
			warn("[Riftbound][PlayerDataService] DataStoreService unavailable. Using in-memory fallback adapter.")
		end
	end

	-- Staggered autosave loop
	task.spawn(function()
		while true do
			task.wait(60)
			for _, player in ipairs(Players:GetPlayers()) do
				if dirtyFlags[player.UserId] then
					PlayerDataService.SaveProfile(player.UserId)
					task.wait(1.5)
				end
			end
		end
	end)

	game:BindToClose(function()
		for _, player in ipairs(Players:GetPlayers()) do
			PlayerDataService.SaveProfile(player.UserId)
		end
	end)
end

function PlayerDataService.IsPersistenceValidated(): boolean
	return dataStoreAvailable
end

function PlayerDataService.LoadProfile(player: Player): { [string]: any }
	local uid = player.UserId
	if profiles[uid] then
		return profiles[uid]
	end

	local key = "player_" .. tostring(uid) -- UserId-based key for RTBF compliance
	local loadedData: any = nil
	local loadSucceeded = false

	if dataStoreAvailable and store then
		for attempt = 1, 3 do
			local ok, res = pcall(function()
				return (store :: DataStore):GetAsync(key)
			end)
			if ok then
				loadedData = res
				loadSucceeded = true
				break
			else
				task.wait(attempt * 0.5)
			end
		end
	else
		loadSucceeded = true
	end

	local profile = migrateProfile(loadedData)
	profiles[uid] = profile
	loadedFlags[uid] = loadSucceeded -- If load failed on real DataStore, NEVER overwrite on save!
	dirtyFlags[uid] = false
	return profile
end

function PlayerDataService.GetProfile(userId: number): { [string]: any }?
	return profiles[userId]
end

function PlayerDataService.MarkDirty(userId: number)
	if profiles[userId] then
		dirtyFlags[userId] = true
	end
end

function PlayerDataService.SaveProfile(userId: number): boolean
	local profile = profiles[userId]
	if not profile then
		return false
	end
	if not loadedFlags[userId] then
		-- Never overwrite existing cloud data if initial load failed
		return false
	end
	if savingFlags[userId] then
		return false
	end
	if not dataStoreAvailable or not store then
		dirtyFlags[userId] = false
		return true
	end

	savingFlags[userId] = true
	local key = "player_" .. tostring(userId)
	local snapshot = deepCopy(profile)
	local saved = false

	for attempt = 1, 3 do
		local ok, err = pcall(function()
			(store :: DataStore):UpdateAsync(key, function(_old)
				return snapshot
			end)
		end)
		if ok then
			saved = true
			dirtyFlags[userId] = false
			break
		else
			warn("[Riftbound][PlayerDataService] Save attempt failed:", tostring(err))
			task.wait(attempt * 0.6)
		end
	end

	savingFlags[userId] = false
	return saved
end

function PlayerDataService.RecordRewardIdempotent(userId: number, txId: string): boolean
	local profile = profiles[userId]
	if not profile then
		return false
	end
	if profile.RewardLedger[txId] then
		return false -- Already granted!
	end
	profile.RewardLedger[txId] = os.time()
	-- Keep ledger compact
	local count = 0
	for _ in pairs(profile.RewardLedger) do
		count += 1
	end
	if count > 80 then
		local oldestKey, oldestTime = nil, math.huge
		for k, t in pairs(profile.RewardLedger) do
			if type(t) == "number" and t < oldestTime then
				oldestTime = t
				oldestKey = k
			end
		end
		if oldestKey then
			profile.RewardLedger[oldestKey] = nil
		end
	end
	dirtyFlags[userId] = true
	return true
end

function PlayerDataService.OnPlayerRemoving(player: Player)
	local uid = player.UserId
	PlayerDataService.SaveProfile(uid)
	profiles[uid] = nil
	loadedFlags[uid] = nil
	dirtyFlags[uid] = nil
end

return PlayerDataService

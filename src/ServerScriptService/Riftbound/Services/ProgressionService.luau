--!strict
-- Riftbound: Progression, Unlocks, Loadouts, Stars, Records & Endless Unlock

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local WeaponsConfig = require(ReplicatedStorage.Riftbound.Config.WeaponsConfig)
local TrapsConfig = require(ReplicatedStorage.Riftbound.Config.TrapsConfig)
local MapsConfig = require(ReplicatedStorage.Riftbound.Config.MapsConfig)
local PlayerDataService = require(script.Parent.PlayerDataService)

local ProgressionService = {}

function ProgressionService.AddCoins(userId: number, amount: number, txId: string?): boolean
	if amount <= 0 then
		return false
	end
	local profile = PlayerDataService.GetProfile(userId)
	if not profile then
		return false
	end
	if txId then
		if not PlayerDataService.RecordRewardIdempotent(userId, txId) then
			return false
		end
	end
	profile.Coins += math.floor(amount)
	PlayerDataService.MarkDirty(userId)
	return true
end

function ProgressionService.UnlockWeapon(userId: number, weaponId: string): (boolean, string)
	local def = WeaponsConfig.Items[weaponId]
	if not def then
		return false, "Arma invalida"
	end
	local profile = PlayerDataService.GetProfile(userId)
	if not profile then
		return false, "Perfil no cargado"
	end
	if profile.UnlockedWeapons[weaponId] then
		return false, "Ya desbloqueada"
	end
	if profile.Coins < def.Price then
		return false, "Monedas insuficientes"
	end
	profile.Coins -= def.Price
	profile.UnlockedWeapons[weaponId] = true
	PlayerDataService.MarkDirty(userId)
	return true, "Desbloqueada: " .. def.Name
end

function ProgressionService.UnlockTrap(userId: number, trapId: string): (boolean, string)
	local def = TrapsConfig.Items[trapId]
	if not def then
		return false, "Trampa invalida"
	end
	local profile = PlayerDataService.GetProfile(userId)
	if not profile then
		return false, "Perfil no cargado"
	end
	if profile.UnlockedTraps[trapId] then
		return false, "Ya desbloqueada"
	end
	if profile.Coins < def.UnlockPrice then
		return false, "Monedas insuficientes"
	end
	profile.Coins -= def.UnlockPrice
	profile.UnlockedTraps[trapId] = true
	PlayerDataService.MarkDirty(userId)
	return true, "Desbloqueada: " .. def.Name
end

function ProgressionService.SetEquippedWeapons(userId: number, weaponIds: { string }): (boolean, string)
	local profile = PlayerDataService.GetProfile(userId)
	if not profile then
		return false, "Perfil no cargado"
	end
	if type(weaponIds) ~= "table" or #weaponIds ~= GameConfig.MAX_EQUIPPED_WEAPONS then
		return false, "Debes equipar exactamente 2 armas"
	end
	local seen = {}
	for _, wid in ipairs(weaponIds) do
		if type(wid) ~= "string" or not WeaponsConfig.Items[wid] or not profile.UnlockedWeapons[wid] then
			return false, "Arma no desbloqueada"
		end
		if seen[wid] then
			return false, "No puedes duplicar armas"
		end
		seen[wid] = true
	end
	profile.EquippedWeapons = { weaponIds[1], weaponIds[2] }
	PlayerDataService.MarkDirty(userId)
	return true, "Armas actualizadas"
end

function ProgressionService.SetEquippedTraps(userId: number, trapIds: { string }): (boolean, string)
	local profile = PlayerDataService.GetProfile(userId)
	if not profile then
		return false, "Perfil no cargado"
	end
	if type(trapIds) ~= "table" or #trapIds ~= GameConfig.MAX_EQUIPPED_TRAPS then
		return false, "Debes equipar exactamente 5 trampas"
	end
	local seen = {}
	local clean = {}
	for _, tid in ipairs(trapIds) do
		if type(tid) ~= "string" or not TrapsConfig.Items[tid] or not profile.UnlockedTraps[tid] then
			return false, "Trampa no desbloqueada"
		end
		if seen[tid] then
			return false, "No puedes duplicar trampas"
		end
		seen[tid] = true
		table.insert(clean, tid)
	end
	profile.EquippedTraps = clean
	PlayerDataService.MarkDirty(userId)
	return true, "Trampas actualizadas"
end

function ProgressionService.IsMapUnlocked(userId: number, mapId: string): boolean
	local mapDef = MapsConfig.Items[mapId]
	if not mapDef then
		return false
	end
	if not mapDef.UnlockRequires then
		return true
	end
	local profile = PlayerDataService.GetProfile(userId)
	if not profile then
		return false
	end
	local reqProgress = profile.CampaignProgress[mapDef.UnlockRequires]
	return reqProgress ~= nil and reqProgress.Completed == true
end

function ProgressionService.RecordCampaignVictory(userId: number, mapId: string, difficulty: string, coreRatio: number, matchId: string): (number, number, boolean)
	local profile = PlayerDataService.GetProfile(userId)
	local mapDef = MapsConfig.Items[mapId]
	if not profile or not mapDef then
		return 0, 0, false
	end

	local stars = 1
	if coreRatio >= GameConfig.STAR_THRESHOLDS.ThreeStars then
		stars = 3
	elseif coreRatio >= GameConfig.STAR_THRESHOLDS.TwoStars then
		stars = 2
	end

	local prog = profile.CampaignProgress[mapId]
	local isFirstClear = (prog == nil) or (not prog.Completed)
	if not prog then
		prog = { Completed = false, Stars = 0, Difficulties = {} }
		profile.CampaignProgress[mapId] = prog
	end

	-- Personal campaign unlock only advances if prerequisites are met
	if ProgressionService.IsMapUnlocked(userId, mapId) then
		prog.Completed = true
		if stars > (prog.Stars or 0) then
			prog.Stars = stars
		end
		prog.Difficulties[difficulty] = true
	end

	-- Check if all 5 campaign maps are completed -> unlock Endless
	local completedCount = 0
	local totalStars = 0
	for _, mid in ipairs(MapsConfig.Order) do
		local mp = profile.CampaignProgress[mid]
		if mp and mp.Completed then
			completedCount += 1
			totalStars += (mp.Stars or 0)
		end
	end
	if completedCount >= #MapsConfig.Order then
		profile.EndlessUnlocked = true
	end

	local diffCfg = GameConfig.DIFFICULTIES[difficulty] or GameConfig.DIFFICULTIES.Normal
	local coins = math.floor((mapDef.BaseCoinReward + (stars * 25)) * diffCfg.CoinMult)
	if isFirstClear then
		coins += mapDef.FirstClearBonus
	end

	local granted = ProgressionService.AddCoins(userId, coins, matchId .. "_win_" .. tostring(userId))
	profile.Stats.MatchesPlayed += 1
	profile.Stats.MatchesWon += 1
	PlayerDataService.MarkDirty(userId)

	return (granted and coins or 0), stars, profile.EndlessUnlocked
end

function ProgressionService.RecordDefeatReward(userId: number, mapId: string, difficulty: string, waveReached: number, matchId: string): number
	local profile = PlayerDataService.GetProfile(userId)
	local mapDef = MapsConfig.Items[mapId]
	if not profile or not mapDef then
		return 0
	end
	profile.Stats.MatchesPlayed += 1
	PlayerDataService.MarkDirty(userId)

	if waveReached < GameConfig.ECONOMY.DefeatPartialCoinMinWave then
		return 0 -- Anti-farm: instant defeat gives 0 coins
	end
	local ratio = math.clamp(waveReached / math.max(1, mapDef.WaveCount), 0, 0.8)
	local diffCfg = GameConfig.DIFFICULTIES[difficulty] or GameConfig.DIFFICULTIES.Normal
	local coins = math.floor(mapDef.BaseCoinReward * ratio * GameConfig.ECONOMY.DefeatPartialCoinRatio * diffCfg.CoinMult)
	local granted = ProgressionService.AddCoins(userId, coins, matchId .. "_defeat_" .. tostring(userId))
	return granted and coins or 0
end

function ProgressionService.RecordEndlessWave(userId: number, mapId: string, difficulty: string, maxGroupSize: number, wave: number)
	local profile = PlayerDataService.GetProfile(userId)
	if not profile then
		return
	end
	-- Conservative group bucket: maxGroupSize ever present during the match
	local bucket = maxGroupSize <= 1 and "Solo" or ("Coop" .. tostring(maxGroupSize))
	local key = string.format("%s_%s_%s", mapId, difficulty, bucket)
	local prev = profile.Records[key] or 0
	if wave > prev then
		profile.Records[key] = wave
		PlayerDataService.MarkDirty(userId)
	end
end

function ProgressionService.UpdateSettings(userId: number, settingsPatch: { [string]: any })
	local profile = PlayerDataService.GetProfile(userId)
	if not profile or type(settingsPatch) ~= "table" then
		return
	end
	if type(settingsPatch.ReduceMotion) == "boolean" then
		profile.Settings.ReduceMotion = settingsPatch.ReduceMotion
	end
	if type(settingsPatch.CameraShake) == "boolean" then
		profile.Settings.CameraShake = settingsPatch.CameraShake
	end
	if settingsPatch.VFXQuality == "Low" or settingsPatch.VFXQuality == "Medium" or settingsPatch.VFXQuality == "High" then
		profile.Settings.VFXQuality = settingsPatch.VFXQuality
	end
	if type(settingsPatch.MusicVolume) == "number" and settingsPatch.MusicVolume == settingsPatch.MusicVolume then
		profile.Settings.MusicVolume = math.clamp(settingsPatch.MusicVolume, 0, 1)
	end
	if type(settingsPatch.SFXVolume) == "number" and settingsPatch.SFXVolume == settingsPatch.SFXVolume then
		profile.Settings.SFXVolume = math.clamp(settingsPatch.SFXVolume, 0, 1)
	end
	PlayerDataService.MarkDirty(userId)
end

function ProgressionService.EquipTitle(userId: number, titleName: string): (boolean, string)
	local profile = PlayerDataService.GetProfile(userId)
	if not profile then
		return false, "Perfil no cargado"
	end
	for _, t in ipairs(profile.Titles or {}) do
		if t == titleName then
			profile.EquippedTitle = titleName
			PlayerDataService.MarkDirty(userId)
			return true, "Titulo equipado: " .. titleName
		end
	end
	return false, "Titulo no desbloqueado"
end

function ProgressionService.ClaimDailyReward(userId: number): (boolean, string, number)
	local profile = PlayerDataService.GetProfile(userId)
	if not profile then
		return false, "Perfil no cargado", 0
	end
	local now = os.time()
	local last = profile.LastDailyClaim or 0
	if now - last < 86400 then
		local hrs = math.ceil((86400 - (now - last)) / 3600)
		return false, "Ya reclamado. Vuelve en " .. tostring(hrs) .. "h", 0
	end
	local streak = if (last > 0 and (now - last) <= 172800) then math.min(7, (profile.DailyStreak or 0) + 1) else 1
	profile.DailyStreak = streak
	profile.LastDailyClaim = now
	local reward = 80 + (streak - 1) * 25
	profile.Coins += reward
	PlayerDataService.MarkDirty(userId)
	return true, string.format("Bono Diario (Dia %d): +%d Monedas!", streak, reward), reward
end

function ProgressionService.CountUnlocked(dict: { [string]: boolean }): number
	local n = 0
	for _, v in pairs(dict) do
		if v then n += 1 end
	end
	return n
end

function ProgressionService.CountCampaignProgress(profile: { [string]: any }): (number, number)
	local completed = 0
	local stars = 0
	for _, mid in ipairs(MapsConfig.Order) do
		local mp = profile.CampaignProgress[mid]
		if mp and mp.Completed then
			completed += 1
			stars += (mp.Stars or 0)
		end
	end
	return completed, stars
end

return ProgressionService

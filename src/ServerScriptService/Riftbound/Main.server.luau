--!strict
-- Riftbound: Server Entry Point (Bootstraps All Services, CollisionGroups, Remotes & Rate-Limited Action Router)

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Services = script.Parent:WaitForChild("Services")
local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local PlayerDataService = require(Services.PlayerDataService)
local ProgressionService = require(Services.ProgressionService)
local AchievementService = require(Services.AchievementService)
local EconomyService = require(Services.EconomyService)
local MapService = require(Services.MapService)
local StatusEffectService = require(Services.StatusEffectService)
local EnemyService = require(Services.EnemyService)
local TrapService = require(Services.TrapService)
local CombatService = require(Services.CombatService)
local WaveService = require(Services.WaveService)
local MatchService = require(Services.MatchService)

-- 1. Setup CollisionGroups cleanly
local function ensureGroup(name: string)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(name)
	end)
end
ensureGroup(GameConfig.COLLISION_GROUPS.Players)
ensureGroup(GameConfig.COLLISION_GROUPS.Enemies)
ensureGroup(GameConfig.COLLISION_GROUPS.Projectiles)
ensureGroup(GameConfig.COLLISION_GROUPS.Traps)
pcall(function()
	PhysicsService:CollisionGroupSetCollidable(GameConfig.COLLISION_GROUPS.Players, GameConfig.COLLISION_GROUPS.Players, false)
	PhysicsService:CollisionGroupSetCollidable(GameConfig.COLLISION_GROUPS.Enemies, GameConfig.COLLISION_GROUPS.Enemies, false)
end)

-- 2. Initialize all services in dependency order
PlayerDataService.Init()
AchievementService.Init()
EconomyService.Init()
MapService.Init()
StatusEffectService.Init()
EnemyService.Init()
TrapService.Init()
CombatService.Init()
WaveService.Init()
MatchService.Init()

local Remotes = ReplicatedStorage.Riftbound:WaitForChild("Remotes")
local RequestAction = Remotes:WaitForChild("RequestAction") :: RemoteEvent
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local GetProfile = Remotes:WaitForChild("GetProfile") :: RemoteFunction

-- 3. Per-player Remote Rate Limiter
local lastActionTime: { [number]: { [string]: number } } = {}
local function allowAction(userId: number, action: string, minInterval: number): boolean
	local tMap = lastActionTime[userId]
	if not tMap then
		tMap = {}
		lastActionTime[userId] = tMap
	end
	local now = os.clock()
	if now - (tMap[action] or 0) < minInterval then
		return false
	end
	tMap[action] = now
	return true
end

local function sendProfile(player: Player)
	local prof = PlayerDataService.GetProfile(player.UserId)
	if prof then
		StateSync:FireClient(player, "ProfileUpdate", prof)
	end
end

local function sendToast(player: Player, ok: boolean, msg: string)
	StateSync:FireClient(player, "Toast", { Ok = ok, Message = msg })
end

-- 4. Authoritative Remote Action Router
RequestAction.OnServerEvent:Connect(function(player: Player, action: any, payload: any)
	if type(action) ~= "string" then
		return
	end
	if type(payload) ~= "table" then
		payload = {}
	end
	local uid = player.UserId

	if action == "Attack" then
		if not allowAction(uid, "Attack", 0.12) then return end
		CombatService.HandleAttack(player, payload.Secondary == true, payload.Origin, payload.Dir)

	elseif action == "Reload" then
		if not allowAction(uid, "Reload", 0.3) then return end
		CombatService.HandleReload(player)

	elseif action == "Dash" then
		if not allowAction(uid, "Dash", 0.5) then return end
		CombatService.HandleDash(player, payload.Dir)

	elseif action == "EquipWeaponSlot" then
		if not allowAction(uid, "Equip", 0.15) then return end
		if type(payload.Slot) == "number" then
			CombatService.EquipSlot(player, math.floor(payload.Slot))
		end

	elseif action == "PlaceTrap" then
		if not allowAction(uid, "PlaceTrap", 0.15) then return end
		if type(payload.TrapId) == "string" then
			local ok, msg = TrapService.TryPlaceTrap(player, payload.TrapId, payload.Position, payload.Normal, tonumber(payload.Rotation) or 0)
			sendToast(player, ok, msg)
		end

	elseif action == "UpgradeTrap" then
		if not allowAction(uid, "UpgradeTrap", 0.2) then return end
		if type(payload.TrapInstanceId) == "string" then
			local ok, msg = TrapService.TryUpgradeTrap(player, payload.TrapInstanceId)
			sendToast(player, ok, msg)
		end

	elseif action == "SellTrap" then
		if not allowAction(uid, "SellTrap", 0.2) then return end
		if type(payload.TrapInstanceId) == "string" then
			local ok, msg = TrapService.TrySellTrap(player, payload.TrapInstanceId)
			sendToast(player, ok, msg)
		end

	elseif action == "SelectMap" then
		if not allowAction(uid, "Lobby", 0.2) then return end
		if type(payload.MapId) == "string" then
			local ok, msg = MatchService.SelectMap(player, payload.MapId)
			sendToast(player, ok, msg)
		end

	elseif action == "SelectDifficulty" then
		if not allowAction(uid, "Lobby", 0.2) then return end
		if type(payload.Difficulty) == "string" then
			local ok, msg = MatchService.SelectDifficulty(player, payload.Difficulty)
			sendToast(player, ok, msg)
		end

	elseif action == "SelectMutator" then
		if not allowAction(uid, "Lobby", 0.2) then return end
		if type(payload.MutatorId) == "string" then
			local ok, msg = MatchService.SelectMutator(player, payload.MutatorId)
			sendToast(player, ok, msg)
		end

	elseif action == "EquipTitle" then
		if not allowAction(uid, "Title", 0.3) then return end
		if type(payload.Title) == "string" then
			local ok, msg = ProgressionService.EquipTitle(uid, payload.Title)
			if ok then MatchService.ApplyOverheadTitle(player) end
			sendProfile(player)
			sendToast(player, ok, msg)
		end

	elseif action == "VictoryEmote" then
		if not allowAction(uid, "Emote", 2.5) then return end
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			local CombatFX = Remotes:FindFirstChild("CombatFX") :: RemoteEvent?
			if CombatFX then
				CombatFX:FireAllClients("ComboTrigger", {
					ComboId = "Emote",
					DisplayName = player.Name .. " CELEBRA LA VICTORIA!",
					Position = hrp.Position,
					Color = Color3.fromRGB(245, 198, 88),
				})
			end
		end

	elseif action == "SelectMode" then
		if not allowAction(uid, "Lobby", 0.2) then return end
		local ok, msg = MatchService.SelectMode(player, payload.IsEndless == true)
		sendToast(player, ok, msg)

	elseif action == "QuickSurvive" then
		if not allowAction(uid, "StartMatch", 1.0) then return end
		local ok, msg = MatchService.QuickSurvive(player)
		sendToast(player, ok, msg)

	elseif action == "StartMatch" or action == "RetryMatch" then
		if not allowAction(uid, "StartMatch", 1.0) then return end
		local ok, msg = MatchService.StartMatch(player)
		sendToast(player, ok, msg)

	elseif action == "ReturnLobby" then
		if not allowAction(uid, "ReturnLobby", 1.0) then return end
		MatchService.ReturnToLobby()

	elseif action == "ToggleReady" then
		if not allowAction(uid, "Ready", 0.3) then return end
		MatchService.ToggleReady(player)

	elseif action == "VoteExtract" then
		if not allowAction(uid, "Vote", 0.25) then return end
		MatchService.VoteExtract(player, payload.Extract == true)

	elseif action == "UnlockWeapon" then
		if not allowAction(uid, "Shop", 0.25) then return end
		if type(payload.WeaponId) == "string" then
			local ok, msg = ProgressionService.UnlockWeapon(uid, payload.WeaponId)
			if ok then AchievementService.EvaluateProfileMilestones(uid) end
			sendProfile(player)
			sendToast(player, ok, msg)
		end

	elseif action == "UnlockTrap" then
		if not allowAction(uid, "Shop", 0.25) then return end
		if type(payload.TrapId) == "string" then
			local ok, msg = ProgressionService.UnlockTrap(uid, payload.TrapId)
			if ok then AchievementService.EvaluateProfileMilestones(uid) end
			sendProfile(player)
			sendToast(player, ok, msg)
		end

	elseif action == "SetEquippedWeapons" then
		if not allowAction(uid, "Loadout", 0.2) then return end
		local ok, msg = ProgressionService.SetEquippedWeapons(uid, payload.Weapons)
		sendProfile(player)
		sendToast(player, ok, msg)

	elseif action == "SetEquippedTraps" then
		if not allowAction(uid, "Loadout", 0.2) then return end
		local ok, msg = ProgressionService.SetEquippedTraps(uid, payload.Traps)
		sendProfile(player)
		sendToast(player, ok, msg)

	elseif action == "ClaimDailyReward" then
		if not allowAction(uid, "Daily", 1.0) then return end
		local ok, msg = ProgressionService.ClaimDailyReward(uid)
		sendProfile(player)
		sendToast(player, ok, msg)

	elseif action == "UpdateSettings" then
		if not allowAction(uid, "Settings", 0.2) then return end
		ProgressionService.UpdateSettings(uid, payload.Settings)
		sendProfile(player)

	elseif action == "ReviveStart" then
		if type(payload.TargetUserId) == "number" then
			CombatService.StartRevive(player, math.floor(payload.TargetUserId))
		end

	elseif action == "ReviveCancel" then
		CombatService.CancelRevive(player)

	elseif action == "Ping" then
		if not allowAction(uid, "Ping", 1.2) then return end
		if typeof(payload.Position) == "Vector3" then
			local kind = if payload.Kind == "Help" then "Help" else "Danger"
			StateSync:FireAllClients("PingMarker", {
				UserId = uid,
				PlayerName = player.Name,
				Kind = kind,
				Position = payload.Position,
			})
		end
	end
end)

GetProfile.OnServerInvoke = function(player: Player)
	local prof = PlayerDataService.LoadProfile(player)
	return {
		Profile = prof,
		MatchState = MatchService.GetSnapshot(),
	}
end

-- 5. Player lifecycle
Players.PlayerAdded:Connect(function(player: Player)
	PlayerDataService.LoadProfile(player)
	CombatService.InitPlayer(player)
	MatchService.OnPlayerAdded(player)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	lastActionTime[player.UserId] = nil
	MatchService.OnPlayerRemoving(player)
	PlayerDataService.OnPlayerRemoving(player)
end)

-- Handle players already present (Studio Play Solo edge case)
for _, player in ipairs(Players:GetPlayers()) do
	PlayerDataService.LoadProfile(player)
	CombatService.InitPlayer(player)
	MatchService.OnPlayerAdded(player)
end

print("[Riftbound] Server initialized cleanly.")

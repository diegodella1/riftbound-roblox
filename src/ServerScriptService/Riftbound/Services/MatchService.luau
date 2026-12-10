--!strict
-- Riftbound: Match State Machine, Party Selection, Endless Extraction Vote & Results

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local MapsConfig = require(ReplicatedStorage.Riftbound.Config.MapsConfig)
local WeaponsConfig = require(ReplicatedStorage.Riftbound.Config.WeaponsConfig)
local MutatorsConfig = require(ReplicatedStorage.Riftbound.Config.MutatorsConfig)
local NightEventsConfig = require(ReplicatedStorage.Riftbound.Config.NightEventsConfig)

local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local AchievementService = require(script.Parent.AchievementService)
local EconomyService = require(script.Parent.EconomyService)
local MapService = require(script.Parent.MapService)
local StatusEffectService = require(script.Parent.StatusEffectService)
local TrapService = require(script.Parent.TrapService)
local EnemyService = require(script.Parent.EnemyService)
local CombatService = require(script.Parent.CombatService)
local WaveService = require(script.Parent.WaveService)

local MatchService = {}

local StateSync: RemoteEvent
local CombatFX: RemoteEvent

local matchState = GameConfig.STATES.Lobby
local selectedMapId = "TheGate"
local selectedDifficulty = "Normal"
local selectedEndless = true
local selectedMutatorId = "None"

local matchId = ""
local currentWave = 0
local totalWaves = 6
local nightsSurvived = 0
local timePhase = "Day" -- "Day" | "Night"
local activeNightEvent: NightEventsConfig.NightEventDef? = nil
local lastNightEventId: string? = nil
local coreHp = 20
local maxCoreHp = 20
local phaseEndsAt = 0
local maxGroupSizeInMatch = 1
local securedEndlessCoins: { [number]: number } = {}
local readyPlayers: { [number]: boolean } = {}
local extractVotes: { [number]: boolean } = {} -- true = extract, false = continue
local matchStatsByPlayer: { [number]: { Kills: number, TrapKills: number, Combos: number, Damage: number } } = {}
local killStreaks: { [number]: { Count: number, LastKill: number } } = {}
local loopToken = 0

function MatchService.ApplyOverheadTitle(player: Player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head") :: BasePart?
	if not head then return end
	local old = head:FindFirstChild("RiftTitleTag")
	if old then old:Destroy() end

	local prof = PlayerDataService.GetProfile(player.UserId)
	local titleStr = if prof and prof.EquippedTitle then prof.EquippedTitle else "Novato"

	local bb = Instance.new("BillboardGui")
	bb.Name = "RiftTitleTag"
	bb.Size = UDim2.new(0, 190, 0, 38)
	bb.StudsOffset = Vector3.new(0, 2.7, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 75
	bb.Adornee = head
	bb.Parent = head

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, 0, 0.5, 0)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.GothamBlack
	titleLbl.TextSize = 13
	titleLbl.TextColor3 = Color3.fromRGB(245, 198, 88)
	titleLbl.TextStrokeTransparency = 0.25
	titleLbl.Text = "[" .. string.upper(titleStr) .. "]"
	titleLbl.Parent = bb

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.new(1, 0, 0.5, 0)
	nameLbl.Position = UDim2.fromScale(0, 0.5)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextSize = 12
	nameLbl.TextColor3 = Color3.fromRGB(235, 240, 255)
	nameLbl.TextStrokeTransparency = 0.35
	nameLbl.Text = player.Name
	nameLbl.Parent = bb
end

local function getHostUserId(): number?
	local list = Players:GetPlayers()
	if #list > 0 then
		return list[1].UserId
	end
	return nil
end

function MatchService.Init()
	StateSync = ReplicatedStorage.Riftbound.Remotes:WaitForChild("StateSync") :: RemoteEvent
	CombatFX = ReplicatedStorage.Riftbound.Remotes:WaitForChild("CombatFX") :: RemoteEvent

	TrapService.IsWaveActive = function(): boolean
		return matchState == GameConfig.STATES.WaveActive
	end

	TrapService.IsBuildAllowed = function(): boolean
		return matchState == GameConfig.STATES.Preparation
			or matchState == GameConfig.STATES.WaveActive
			or matchState == GameConfig.STATES.Intermission
	end

	TrapService.GetCooldownMultiplier = function(): number
		local mut = MutatorsConfig.Items[selectedMutatorId]
		local mult = if mut and mut.TrapCooldownMult then mut.TrapCooldownMult else 1.0
		if activeNightEvent and activeNightEvent.TrapCooldownMult then
			mult *= activeNightEvent.TrapCooldownMult
		end
		return mult
	end

	EnemyService.GetGoldMultiplier = function(): number
		local mut = MutatorsConfig.Items[selectedMutatorId]
		local mult = if mut and mut.GoldMult then mut.GoldMult else 1.0
		if activeNightEvent and activeNightEvent.GoldMult then
			mult *= activeNightEvent.GoldMult
		end
		return mult
	end

	EnemyService.OnEnemySpawned = function(enemy: any)
		if activeNightEvent and activeNightEvent.ApplyWetOnSpawn and enemy and enemy.Id then
			StatusEffectService.ApplyStatus(enemy.Id, "Wet", 30, 1, nil)
		end
	end

	EnemyService.GetVolatileConfig = function(): (number, number)
		local mut = MutatorsConfig.Items[selectedMutatorId]
		if mut and mut.VolatileExplosionDamage and mut.VolatileExplosionRadius then
			return mut.VolatileExplosionDamage, mut.VolatileExplosionRadius
		end
		return 0, 0
	end

	EnemyService.OnEnemyDamaged = function(_enemy: any, amount: number, sourceUserId: number?, _sourceType: string)
		if sourceUserId then
			local st = matchStatsByPlayer[sourceUserId]
			if not st then
				st = { Kills = 0, TrapKills = 0, Combos = 0, Damage = 0 }
				matchStatsByPlayer[sourceUserId] = st
			end
			st.Damage += amount
		end
	end

	CombatService.IsCombatAllowed = function(): boolean
		return matchState == GameConfig.STATES.Preparation
			or matchState == GameConfig.STATES.WaveActive
			or matchState == GameConfig.STATES.Intermission
	end

	-- Gentle real-time Rift Core crystal levitation, rotation & Core Refuge healing aura
	task.spawn(function()
		local angle = 0
		local refugeAccum = 0
		while true do
			local dt = task.wait(1 / 20)
			angle += dt * 1.1
			refugeAccum += dt
			local coreModel = MapService.GetCoreModel()
			if coreModel and coreModel.PrimaryPart then
				local p = coreModel.PrimaryPart
				local basePos = p:GetAttribute("BasePos")
				if not basePos then
					basePos = p.Position
					p:SetAttribute("BasePos", basePos)
				end
				local bob = math.sin(angle * 2.0) * 0.55
				p.CFrame = CFrame.new((basePos :: Vector3) + Vector3.new(0, bob, 0)) * CFrame.Angles(0, angle, 0)

				-- Core Refuge Healing Aura (0.5s tick — campfire-style sanctuary around the Rift Core!)
				if refugeAccum >= 0.5 then
					local tickDt = refugeAccum
					refugeAccum = 0
					local inMatch = matchState == GameConfig.STATES.Preparation
						or matchState == GameConfig.STATES.WaveActive
						or matchState == GameConfig.STATES.Intermission
					local coreCenter = basePos :: Vector3
					for _, pl in ipairs(Players:GetPlayers()) do
						local char = pl.Character
						local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
						local hum = char and char:FindFirstChildOfClass("Humanoid")
						local nearCore = false
						if inMatch and hrp and hum and hum.Health > 0 and not pl:GetAttribute("IsDowned") then
							local flatDist = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(coreCenter.X, 0, coreCenter.Z)).Magnitude
							if flatDist <= GameConfig.CORE_REFUGE.Radius then
								nearCore = true
								if hum.Health < hum.MaxHealth then
									hum.Health = math.min(hum.MaxHealth, hum.Health + GameConfig.CORE_REFUGE.HealPerSecond * tickDt)
								end
							end
						end
						if pl:GetAttribute("InCoreRefuge") ~= nearCore then
							pl:SetAttribute("InCoreRefuge", nearCore)
						end
					end
				end
			else
				if refugeAccum >= 0.5 then
					refugeAccum = 0
					for _, pl in ipairs(Players:GetPlayers()) do
						if pl:GetAttribute("InCoreRefuge") then
							pl:SetAttribute("InCoreRefuge", false)
						end
					end
				end
			end
		end
	end)

	EnemyService.OnCoreReached = function(dmg: number, enemyName: string)
		if matchState ~= GameConfig.STATES.WaveActive then
			return
		end
		coreHp = math.max(0, coreHp - dmg)
		CombatFX:FireAllClients("CoreHit", { Damage = dmg, CoreHp = coreHp, MaxCoreHp = maxCoreHp, EnemyName = enemyName })
		MatchService.BroadcastState()
		if coreHp <= 0 then
			MatchService._EndMatch(false, "El Nucleo fue destruido")
		end
	end

	EnemyService.OnEnemyKilled = function(enemy: any, killerUserId: number?, sourceType: string)
		if killerUserId then
			local st = matchStatsByPlayer[killerUserId]
			if not st then
				st = { Kills = 0, TrapKills = 0, Combos = 0, Damage = 0 }
				matchStatsByPlayer[killerUserId] = st
			end
			st.Kills += 1
			if sourceType == "TrapFloor" or sourceType == "TrapWall" or sourceType == "TrapCeiling" then
				st.TrapKills += 1
			end

			-- Dynamic Rift Killstreak Hook (bonus gold + announcer banner!)
			local now = os.clock()
			local ks = killStreaks[killerUserId]
			if not ks or (now - ks.LastKill) > 5.5 then
				ks = { Count = 1, LastKill = now }
				killStreaks[killerUserId] = ks
			else
				ks.Count += 1
				ks.LastKill = now
			end
			if ks.Count == 3 or ks.Count == 5 or ks.Count == 8 or ks.Count == 12 then
				local bonusGold = ks.Count * 12
				EconomyService.AddGold(killerUserId, bonusGold)
				local label = if ks.Count >= 12 then "DIOS DE LA GRIETA! x12"
					elseif ks.Count >= 8 then "IMPARABLE! x8"
					elseif ks.Count >= 5 then "MASACRE RUNICA! x5"
					else "RACHA DE COMBATE! x3"
				CombatFX:FireAllClients("ComboTrigger", {
					ComboId = "Killstreak",
					DisplayName = label .. " (+" .. tostring(bonusGold) .. "g)",
					Position = enemy.Root and enemy.Root.Position or Vector3.zero,
					Color = Color3.fromRGB(255, 205, 75),
				})
			end
		end

		-- Spawn a Co-op Rift Supply Chest when a Brute or Boss is defeated!
		if enemy and (enemy.TypeId == "Brute" or enemy.TypeId == "Boss") and enemy.Root then
			MatchService._SpawnSupplyChest(enemy.Root.Position)
		end
	end

	CombatService.OnAllPlayersDowned = function()
		if matchState == GameConfig.STATES.WaveActive then
			MatchService._EndMatch(false, "Todo el equipo cayo en combate")
		end
	end
end

function MatchService._SpawnSupplyChest(pos: Vector3)
	local mapFolder = workspace:FindFirstChild("RiftboundMap")
	if not mapFolder then return end
	local chest: BasePart
	local chestModel: Instance
	local assets = ReplicatedStorage.Riftbound:FindFirstChild("Assets")
	local meshes = assets and assets:FindFirstChild("Meshes")
	local tpl = meshes and meshes:FindFirstChild("SupplyChest")
	if tpl then
		local clone = tpl:Clone()
		clone.Name = "RiftSupplyChest"
		local primary: BasePart? = nil
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				if not primary then primary = d end
			end
		end
		if clone:IsA("Model") and primary then
			clone.PrimaryPart = primary
			clone:PivotTo(CFrame.new(pos.X, 1.4, pos.Z))
			clone.Parent = mapFolder
			chest = primary
			chestModel = clone
		else
			clone:Destroy()
		end
	end
	if not chest then
		local p = Instance.new("Part")
		p.Name = "RiftSupplyChest"
		p.Size = Vector3.new(2.6, 2.0, 2.2)
		p.Color = Color3.fromRGB(245, 195, 72)
		p.Material = Enum.Material.Metal
		p.Anchored = true
		p.CanCollide = false
		p.CFrame = CFrame.new(pos.X, 1.4, pos.Z)
		p.Parent = mapFolder
		chest = p
		chestModel = p
	end

	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 215, 95)
	glow.Brightness = 2.4
	glow.Range = 22
	glow.Parent = chest

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 150, 0, 28)
	bb.StudsOffset = Vector3.new(0, 3, 0)
	bb.AlwaysOnTop = true
	bb.Parent = chest
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 0.25
	lbl.BackgroundColor3 = Color3.fromRGB(20, 18, 28)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextColor3 = Color3.fromRGB(255, 215, 95)
	lbl.TextScaled = true
	lbl.Text = "COFRE DE GRIETA (+120g)"
	lbl.Parent = bb

	local claimed = false
	task.spawn(function()
		local expires = os.clock() + 25
		while not claimed and chest.Parent and os.clock() < expires do
			for _, pl in ipairs(Players:GetPlayers()) do
				local hrp = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if hrp and (hrp.Position - chest.Position).Magnitude <= 5.5 then
					claimed = true
					for _, ally in ipairs(Players:GetPlayers()) do
						EconomyService.AddGold(ally.UserId, 120)
						local hum = ally.Character and ally.Character:FindFirstChildOfClass("Humanoid")
						if hum and hum.Health > 0 then
							hum.Health = math.min(hum.MaxHealth, hum.Health + 45)
							hum.WalkSpeed = GameConfig.PLAYER.WalkSpeed + 4
							task.delay(8, function()
								if hum and hum.Parent and not ally:GetAttribute("IsDowned") then
									hum.WalkSpeed = GameConfig.PLAYER.WalkSpeed
								end
							end)
						end
					end
					CombatFX:FireAllClients("ComboTrigger", {
						ComboId = "SupplyChest",
						DisplayName = "COFRE DE GRIETA! +120 ORO & FRENESI!",
						Position = chest.Position,
						Color = Color3.fromRGB(255, 215, 95),
					})
					chestModel:Destroy()
					break
				end
			end
			task.wait(0.2)
		end
		if chestModel and chestModel.Parent then
			chestModel:Destroy()
		end
	end)
end

function MatchService.GetState(): string
	return matchState
end

function MatchService.GetSnapshot(): { [string]: any }
	local party = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		table.insert(party, {
			UserId = p.UserId,
			Name = p.Name,
			Ready = readyPlayers[p.UserId] == true,
			Hp = if hum then math.floor(hum.Health) else 0,
			MaxHp = if hum then math.floor(hum.MaxHealth) else GameConfig.PLAYER.MaxHealth,
			IsDowned = p:GetAttribute("IsDowned") == true,
			IsSpectating = p:GetAttribute("IsSpectating") == true,
			InCoreRefuge = p:GetAttribute("InCoreRefuge") == true,
			Gold = EconomyService.GetGold(p.UserId),
		})
	end

	local nextWaveNum = if matchState == GameConfig.STATES.WaveActive then currentWave else (currentWave + 1)
	local preview = if matchState ~= GameConfig.STATES.Lobby
		then WaveService.GetWavePreview(selectedMapId, math.max(1, nextWaveNum), selectedEndless)
		else {}

	local eventPayload = if activeNightEvent then {
		Id = activeNightEvent.Id,
		Name = activeNightEvent.Name,
		ShortName = activeNightEvent.ShortName,
		Description = activeNightEvent.Description,
		AccentColor = activeNightEvent.AccentColor,
	} else nil

	return {
		State = matchState,
		MapId = selectedMapId,
		Difficulty = selectedDifficulty,
		IsEndless = selectedEndless,
		MutatorId = selectedMutatorId,
		HostUserId = getHostUserId(),
		Wave = currentWave,
		TotalWaves = if selectedEndless then GameConfig.ENDLESS.MaxNights else totalWaves,
		NightsSurvived = nightsSurvived,
		TimePhase = timePhase,
		ActiveNightEvent = eventPayload,
		CoreHp = coreHp,
		MaxCoreHp = maxCoreHp,
		EnemiesRemaining = EnemyService.GetAliveCount() + WaveService.GetPendingCount(),
		TimeRemaining = math.max(0, math.ceil(phaseEndsAt - os.clock())),
		NextWavePreview = preview,
		Party = party,
		PersistenceValidated = PlayerDataService.IsPersistenceValidated(),
	}
end

function MatchService.BroadcastState()
	if StateSync then
		StateSync:FireAllClients("MatchState", MatchService.GetSnapshot())
	end
end

function MatchService.SelectMap(player: Player, mapId: string): (boolean, string)
	if matchState ~= GameConfig.STATES.Lobby then
		return false, "Solo en el Lobby"
	end
	if player.UserId ~= getHostUserId() then
		return false, "Solo el anfitrion puede elegir mapa"
	end
	if not MapsConfig.Items[mapId] then
		return false, "Mapa invalido"
	end
	if not ProgressionService.IsMapUnlocked(player.UserId, mapId) then
		return false, "Debes completar el mapa anterior primero"
	end
	selectedMapId = mapId
	MatchService.BroadcastState()
	return true, "Mapa seleccionado: " .. MapsConfig.Items[mapId].Name
end

function MatchService.SelectDifficulty(player: Player, diff: string): (boolean, string)
	if matchState ~= GameConfig.STATES.Lobby then
		return false, "Solo en el Lobby"
	end
	if player.UserId ~= getHostUserId() then
		return false, "Solo el anfitrion puede cambiar dificultad"
	end
	if not GameConfig.DIFFICULTIES[diff] then
		return false, "Dificultad invalida"
	end
	selectedDifficulty = diff
	MatchService.BroadcastState()
	return true, "Dificultad: " .. GameConfig.DIFFICULTIES[diff].Name
end

function MatchService.SelectMutator(player: Player, mutatorId: string): (boolean, string)
	if matchState ~= GameConfig.STATES.Lobby then
		return false, "Solo en el Lobby"
	end
	if player.UserId ~= getHostUserId() then
		return false, "Solo el anfitrion puede cambiar el mutador"
	end
	local def = MutatorsConfig.Items[mutatorId]
	if not def then
		return false, "Mutador invalido"
	end
	selectedMutatorId = mutatorId
	MatchService.BroadcastState()
	return true, "Mutador: " .. def.Name
end

function MatchService.SelectMode(player: Player, isEndless: boolean): (boolean, string)
	if matchState ~= GameConfig.STATES.Lobby then
		return false, "Solo en el Lobby"
	end
	if player.UserId ~= getHostUserId() then
		return false, "Solo el anfitrion puede cambiar el modo"
	end
	selectedEndless = isEndless
	MatchService.BroadcastState()
	return true, if isEndless then "Modo 99 Noches activado" else "Modo Campana activado"
end

function MatchService.QuickSurvive(requester: Player): (boolean, string)
	if matchState ~= GameConfig.STATES.Lobby and matchState ~= GameConfig.STATES.Results then
		return false, "Partida ya en curso"
	end
	selectedEndless = true
	return MatchService.StartMatch(requester)
end

function MatchService.ToggleReady(player: Player)
	readyPlayers[player.UserId] = not (readyPlayers[player.UserId] == true)
	MatchService.BroadcastState()

	-- If in Preparation or Intermission and all players ready -> skip timer!
	if matchState == GameConfig.STATES.Preparation or matchState == GameConfig.STATES.Intermission then
		local allReady = true
		for _, p in ipairs(Players:GetPlayers()) do
			if not readyPlayers[p.UserId] then
				allReady = false
				break
			end
		end
		if allReady and #Players:GetPlayers() > 0 then
			phaseEndsAt = math.min(phaseEndsAt, os.clock() + GameConfig.TIMINGS.AllReadyCountdown)
			MatchService.BroadcastState()
		end
	end
end

function MatchService.VoteExtract(player: Player, wantsExtract: boolean)
	if matchState ~= GameConfig.STATES.ExtractVote then
		return
	end
	extractVotes[player.UserId] = wantsExtract
	StateSync:FireAllClients("ExtractVoteUpdate", extractVotes)
end

local function teleportPlayersToMatch()
	for i, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.MaxHealth = GameConfig.PLAYER.MaxHealth
			hum.Health = GameConfig.PLAYER.MaxHealth
			hum.WalkSpeed = GameConfig.PLAYER.WalkSpeed
		end
		if hrp then
			hrp.CFrame = CFrame.new(MapService.GetPlayerMatchSpawn(i))
		end
	end
end

local function teleportPlayersToLobby()
	local lobbySpawn = MapService.GetLobbySpawn()
	for i, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.MaxHealth = GameConfig.PLAYER.MaxHealth
			hum.Health = GameConfig.PLAYER.MaxHealth
			hum.WalkSpeed = GameConfig.PLAYER.WalkSpeed
		end
		if hrp then
			hrp.CFrame = CFrame.new(lobbySpawn + Vector3.new((i - 1) * 4 - 4, 0, 0))
		end
	end
end

function MatchService.StartMatch(_requester: Player): (boolean, string)
	if matchState ~= GameConfig.STATES.Lobby and matchState ~= GameConfig.STATES.Results then
		return false, "Partida ya en curso"
	end

	loopToken += 1
	local myToken = loopToken
	matchState = GameConfig.STATES.Loading
	MatchService.BroadcastState()

	-- Clean previous run completely
	WaveService.StopAll()
	EnemyService.ClearAll()
	TrapService.ClearAll()
	StatusEffectService.ClearAll()

	local mapDef = MapsConfig.Items[selectedMapId] or MapsConfig.Items.TheGate
	MapService.LoadMap(mapDef.Id)

	-- Apply Mutator world gravity
	local mut = MutatorsConfig.Items[selectedMutatorId] or MutatorsConfig.Items.None
	workspace.Gravity = mut.Gravity or 196.2

	local diffCfg = GameConfig.DIFFICULTIES[selectedDifficulty] or GameConfig.DIFFICULTIES.Normal
	matchId = string.format("%s_%d_%d", mapDef.Id, os.time(), math.random(1000, 9999))
	currentWave = 0
	nightsSurvived = 0
	timePhase = "Day"
	activeNightEvent = nil
	lastNightEventId = nil
	totalWaves = mapDef.WaveCount
	maxCoreHp = diffCfg.CoreHp
	coreHp = maxCoreHp
	maxGroupSizeInMatch = math.max(1, #Players:GetPlayers())
	securedEndlessCoins = {}
	matchStatsByPlayer = {}
	readyPlayers = {}

	EconomyService.ResetForMatch(selectedDifficulty)
	CombatService.ResetForMatch()
	teleportPlayersToMatch()

	-- Start main match state loop
	task.spawn(function()
		MatchService._RunMatchLoop(myToken)
	end)

	return true, "Iniciando " .. mapDef.Name
end

function MatchService._RunMatchLoop(myToken: number)
	-- 1. Initial Preparation (Warm Golden Dawn)
	matchState = GameConfig.STATES.Preparation
	timePhase = "Day"
	activeNightEvent = nil
	readyPlayers = {}
	MapService.TweenAtmosphere(NightEventsConfig.DAY_PRESET, 1.8)
	phaseEndsAt = os.clock() + GameConfig.TIMINGS.InitialPrepSeconds
	MatchService.BroadcastState()

	while myToken == loopToken and os.clock() < phaseEndsAt do
		task.wait(0.5)
		MatchService.BroadcastState()
	end
	if myToken ~= loopToken then return end

	-- 2. Night Survival Loop
	while myToken == loopToken do
		currentWave += 1
		readyPlayers = {}
		matchState = GameConfig.STATES.WaveActive
		timePhase = "Night"

		-- Pick dynamic Night Event (Night 2+ rolls one of 5 events; Night 1 is pure Midnight)
		local nEvent = NightEventsConfig.PickForNight(currentWave, lastNightEventId)
		activeNightEvent = nEvent
		if nEvent then
			lastNightEventId = nEvent.Id
			MapService.TweenAtmosphere(nEvent.Lighting, 2.2)
		else
			MapService.TweenAtmosphere(NightEventsConfig.NIGHT_PRESET, 2.2)
		end

		local mut = MutatorsConfig.Items[selectedMutatorId] or MutatorsConfig.Items.None
		local hpMult = (mut.EnemyHpMult or 1.0) * (if nEvent and nEvent.EnemyHpMult then nEvent.EnemyHpMult else 1.0)
		local spdMult = (mut.EnemySpeedMult or 1.0) * (if nEvent and nEvent.EnemySpeedMult then nEvent.EnemySpeedMult else 1.0)
		local dmgMult = if nEvent and nEvent.EnemyDamageMult then nEvent.EnemyDamageMult else 1.0
		local extraWardens = if nEvent and nEvent.ExtraWardenElites then nEvent.ExtraWardenElites else 0

		WaveService.StartWave(selectedMapId, currentWave, selectedDifficulty, selectedEndless, hpMult, spdMult, dmgMult, extraWardens)
		MatchService.BroadcastState()

		-- Night Event special world hooks: Rift Rain bonus chests & Lightning Storm flashes
		if nEvent and nEvent.BonusSupplyChests and nEvent.BonusSupplyChests > 0 then
			local chestCount = nEvent.BonusSupplyChests
			local nightWave = currentWave
			task.spawn(function()
				for c = 1, chestCount do
					task.wait(if c == 1 then 4 else 9)
					if myToken ~= loopToken or matchState ~= GameConfig.STATES.WaveActive or currentWave ~= nightWave then
						break
					end
					local mapDef = MapsConfig.Items[selectedMapId]
					local origin = if mapDef then mapDef.PlayerSpawn else Vector3.new(0, 2, 0)
					local offset = Vector3.new(math.random(-14, 14), 0, math.random(-18, -6))
					MatchService._SpawnSupplyChest(origin + offset)
				end
			end)
		end

		if nEvent and nEvent.Id == "LightningStorm" then
			local nightWave = currentWave
			task.spawn(function()
				while myToken == loopToken and matchState == GameConfig.STATES.WaveActive and currentWave == nightWave do
					task.wait(math.random(5, 9))
					if myToken ~= loopToken or matchState ~= GameConfig.STATES.WaveActive or currentWave ~= nightWave then
						break
					end
					local prevB = Lighting.Brightness
					Lighting.Brightness = 3.8
					task.wait(0.09)
					Lighting.Brightness = prevB
					task.wait(0.07)
					Lighting.Brightness = 3.2
					task.wait(0.08)
					Lighting.Brightness = prevB
				end
			end)
		end

		-- Wait until all pending enemies spawned and all alive enemies are cleared
		while myToken == loopToken and matchState == GameConfig.STATES.WaveActive do
			task.wait(0.5)
			MatchService.BroadcastState()
			if WaveService.IsWaveFinished() then
				break
			end
		end
		if myToken ~= loopToken or matchState ~= GameConfig.STATES.WaveActive then
			return
		end

		-- Night survived!
		nightsSurvived = currentWave
		EconomyService.AwardWaveClearBonus(currentWave)
		CombatService.RespawnSpectators(MapService.GetPlayerMatchSpawn)

		-- 99 Nights / Endless milestone & extraction vote every 5 nights
		if selectedEndless then
			for _, p in ipairs(Players:GetPlayers()) do
				ProgressionService.RecordEndlessWave(p.UserId, selectedMapId, selectedDifficulty, maxGroupSizeInMatch, currentWave)
				AchievementService.SetProgress(p.UserId, "endless_20", currentWave)
				AchievementService.SetProgress(p.UserId, "endless_40", currentWave)
				AchievementService.SetProgress(p.UserId, "endless_60", currentWave)
				AchievementService.SetProgress(p.UserId, "endless_100", currentWave)
			end

			if currentWave >= GameConfig.ENDLESS.MaxNights then
				MatchService._EndMatch(true, "¡SOBREVIVISTE LAS 99 NOCHES!")
				return
			end

			if currentWave % GameConfig.ENDLESS.ExtractEveryNWaves == 0 then
				-- Secure permanent milestone coins immediately (idempotent!)
				for _, p in ipairs(Players:GetPlayers()) do
					local txId = string.format("%s_endless_w%d_%d", matchId, currentWave, p.UserId)
					if ProgressionService.AddCoins(p.UserId, GameConfig.ENDLESS.MilestoneCoinsPer5Waves, txId) then
						securedEndlessCoins[p.UserId] = (securedEndlessCoins[p.UserId] or 0) + GameConfig.ENDLESS.MilestoneCoinsPer5Waves
					end
				end

				-- Extraction vote (majority required to extract; tie/timeout = continue)
				matchState = GameConfig.STATES.ExtractVote
				timePhase = "Day"
				activeNightEvent = nil
				MapService.TweenAtmosphere(NightEventsConfig.DAY_PRESET, 1.8)
				extractVotes = {}
				phaseEndsAt = os.clock() + GameConfig.TIMINGS.ExtractVoteSeconds
				MatchService.BroadcastState()

				while myToken == loopToken and os.clock() < phaseEndsAt do
					task.wait(0.5)
					MatchService.BroadcastState()
					-- Early resolution if everyone voted
					local activeCount = #Players:GetPlayers()
					local votedCount = 0
					for _, p in ipairs(Players:GetPlayers()) do
						if extractVotes[p.UserId] ~= nil then votedCount += 1 end
					end
					if activeCount > 0 and votedCount >= activeCount then
						break
					end
				end
				if myToken ~= loopToken then return end

				local yesVotes = 0
				local totalVoters = #Players:GetPlayers()
				for _, p in ipairs(Players:GetPlayers()) do
					if extractVotes[p.UserId] == true then
						yesVotes += 1
					end
				end
				-- Strict majority (> 50%) required; a single player in coop or tie continues!
				if totalVoters > 0 and yesVotes > (totalVoters / 2) then
					MatchService._EndMatch(true, "Retirada estrategica tras sobrevivir " .. tostring(currentWave) .. " Noches")
					return
				end
			end
		else
			-- Campaign victory check
			if currentWave >= totalWaves then
				MatchService._EndMatch(true, "Sobreviviste todas las noches y sellaste la Grieta!")
				return
			end
		end

		-- Dawn Intermission before next night
		matchState = GameConfig.STATES.Intermission
		timePhase = "Day"
		activeNightEvent = nil
		MapService.TweenAtmosphere(NightEventsConfig.DAY_PRESET, 2.0)
		readyPlayers = {}
		phaseEndsAt = os.clock() + GameConfig.TIMINGS.IntermissionSeconds
		MatchService.BroadcastState()

		while myToken == loopToken and os.clock() < phaseEndsAt do
			task.wait(0.5)
			MatchService.BroadcastState()
		end
	end
end

function MatchService._EndMatch(victory: boolean, reason: string)
	loopToken += 1
	WaveService.StopAll()
	EnemyService.ClearAll()

	matchState = if victory then GameConfig.STATES.Victory else GameConfig.STATES.Defeat
	MatchService.BroadcastState()

	local coreRatio = coreHp / math.max(1, maxCoreHp)
	local mut = MutatorsConfig.Items[selectedMutatorId] or MutatorsConfig.Items.None
	local resultsByPlayer: { [number]: any } = {}

	-- Compute Shareable MVP Awards across the squad!
	local topDmgName, topDmgVal = "-", 0
	local topTrapName, topTrapVal = "-", 0
	local topKillName, topKillVal = "-", 0
	for _, pl in ipairs(Players:GetPlayers()) do
		local st = matchStatsByPlayer[pl.UserId]
		if st then
			if st.Damage >= topDmgVal then topDmgVal = st.Damage; topDmgName = pl.Name end
			if st.TrapKills >= topTrapVal then topTrapVal = st.TrapKills; topTrapName = pl.Name end
			if st.Kills >= topKillVal then topKillVal = st.Kills; topKillName = pl.Name end
		end
	end
	local mvpCards = {
		{ Award = "DESTRUCTOR", Player = topDmgName, Value = tostring(topDmgVal) .. " Dano" },
		{ Award = "ARQUITECTO LETAL", Player = topTrapName, Value = tostring(topTrapVal) .. " Bajas Trampa" },
		{ Award = "SEGADOR", Player = topKillName, Value = tostring(topKillVal) .. " Bajas" },
	}

	for _, p in ipairs(Players:GetPlayers()) do
		local uid = p.UserId
		local coinsEarned = securedEndlessCoins[uid] or 0
		local stars = 0
		local endlessNowUnlocked = false

		if victory and not selectedEndless then
			local c, st, endUnl = ProgressionService.RecordCampaignVictory(uid, selectedMapId, selectedDifficulty, coreRatio, matchId)
			-- Mutator & Co-op Squad Bonus Coins
			local bonusRatio = ((mut.CoinBonusMult or 1.0) - 1.0) + (if maxGroupSizeInMatch >= 2 then 0.25 else 0)
			if bonusRatio > 0 and c > 0 then
				local extra = math.floor(c * bonusRatio)
				if ProgressionService.AddCoins(uid, extra, matchId .. "_bonus_" .. tostring(uid)) then
					c += extra
				end
			end
			coinsEarned += c
			stars = st
			endlessNowUnlocked = endUnl

			-- Campaign & Challenge Achievements
			AchievementService.AddProgress(uid, "first_victory", 1)
			if selectedDifficulty == "Hard" then AchievementService.AddProgress(uid, "hard_victor", 1) end
			if selectedDifficulty == "Nightmare" then AchievementService.AddProgress(uid, "nightmare_victor", 1) end
			local cState = CombatService.GetState(uid)
			if cState and cState.DownCountInMatch == 0 then
				AchievementService.AddProgress(uid, "no_downs_win", 1)
			end
			if not TrapService.WasBarricadeUsedInMatch() then
				AchievementService.AddProgress(uid, "no_barricade_win", 1)
			end
			local prof = PlayerDataService.GetProfile(uid)
			if prof then
				for _, wid in ipairs(prof.EquippedWeapons) do
					local wDef = WeaponsConfig.Items[wid]
					if wDef then
						if wDef.Family == "Melee" then AchievementService.AddProgress(uid, "melee_master", 1)
						elseif wDef.Family == "Ranged" then AchievementService.AddProgress(uid, "ranged_master", 1)
						elseif wDef.Family == "Arcane" then AchievementService.AddProgress(uid, "arcane_master", 1) end
					end
				end
			end
			AchievementService.EvaluateProfileMilestones(uid)
		elseif not victory and not selectedEndless then
			coinsEarned += ProgressionService.RecordDefeatReward(uid, selectedMapId, selectedDifficulty, currentWave, matchId)
		end

		local pStats = matchStatsByPlayer[uid] or { Kills = 0, TrapKills = 0, Combos = 0, Damage = 0 }
		resultsByPlayer[uid] = {
			Victory = victory,
			Reason = reason,
			MapId = selectedMapId,
			Difficulty = selectedDifficulty,
			MutatorId = selectedMutatorId,
			IsEndless = selectedEndless,
			WaveReached = currentWave,
			NightsSurvived = nightsSurvived,
			Stars = stars,
			CoinsEarned = coinsEarned,
			EndlessUnlocked = endlessNowUnlocked,
			Kills = pStats.Kills,
			TrapKills = pStats.TrapKills,
			Damage = pStats.Damage,
			MVPCards = mvpCards,
			Profile = PlayerDataService.GetProfile(uid),
		}
		StateSync:FireClient(p, "MatchResults", resultsByPlayer[uid])
	end

	matchState = GameConfig.STATES.Results
	MatchService.BroadcastState()
end

function MatchService.ReturnToLobby()
	loopToken += 1
	matchState = GameConfig.STATES.Returning
	MatchService.BroadcastState()

	WaveService.StopAll()
	EnemyService.ClearAll()
	TrapService.ClearAll()
	StatusEffectService.ClearAll()
	MapService.UnloadMap()
	workspace.Gravity = 196.2

	readyPlayers = {}
	timePhase = "Day"
	activeNightEvent = nil
	matchState = GameConfig.STATES.Lobby
	teleportPlayersToLobby()
	MatchService.BroadcastState()
end

function MatchService.OnPlayerAdded(player: Player)
	if matchState ~= GameConfig.STATES.Lobby then
		maxGroupSizeInMatch = math.max(maxGroupSizeInMatch, #Players:GetPlayers())
		EconomyService.EnsurePlayer(player.UserId, selectedDifficulty)
	end
	player.CharacterAdded:Connect(function(char)
		task.wait(0.1)
		local hrp = char:WaitForChild("HumanoidRootPart", 5) :: BasePart?
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.MaxHealth = GameConfig.PLAYER.MaxHealth
			hum.Health = GameConfig.PLAYER.MaxHealth
			hum.WalkSpeed = GameConfig.PLAYER.WalkSpeed
		end
		if hrp then
			if matchState == GameConfig.STATES.Lobby then
				hrp.CFrame = CFrame.new(MapService.GetLobbySpawn())
			else
				hrp.CFrame = CFrame.new(MapService.GetPlayerMatchSpawn(1))
			end
		end
		MatchService.ApplyOverheadTitle(player)
	end)
	MatchService.BroadcastState()
end

function MatchService.OnPlayerRemoving(player: Player)
	readyPlayers[player.UserId] = nil
	extractVotes[player.UserId] = nil
	TrapService.RemovePlayerTraps(player.UserId)
	CombatService.OnPlayerRemoving(player)
	-- Note: Live enemy HP is intentionally NOT reset on disconnect!
	MatchService.BroadcastState()
end

return MatchService

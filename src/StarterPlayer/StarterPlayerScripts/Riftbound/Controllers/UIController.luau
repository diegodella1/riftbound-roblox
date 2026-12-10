--!strict
-- Riftbound: Dark-Fantasy Commercial-Grade UI Controller (Lobby, Loadout, Achievements, Records, Settings, Combat HUD, Results, Touch)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local MapsConfig = require(ReplicatedStorage.Riftbound.Config.MapsConfig)
local WeaponsConfig = require(ReplicatedStorage.Riftbound.Config.WeaponsConfig)
local TrapsConfig = require(ReplicatedStorage.Riftbound.Config.TrapsConfig)
local AchievementsConfig = require(ReplicatedStorage.Riftbound.Config.AchievementsConfig)
local MutatorsConfig = require(ReplicatedStorage.Riftbound.Config.MutatorsConfig)
local AudioController = require(script.Parent.AudioController)

local UIController = {}

local localPlayer = Players.LocalPlayer
local RequestAction: RemoteEvent

local screenGui: ScreenGui
local lobbyRoot: Frame
local hudRoot: Frame
local resultsRoot: Frame
local extractRoot: Frame
local inspectRoot: Frame
local touchRoot: Frame
local toastLabel: TextLabel
local comboLabel: TextLabel
local achToastFrame: Frame

-- Cached state
local profile: any = nil
local matchState: any = nil
local activeLobbyTab = "Play"
local currentTrapInspect: any = nil
local activeBuildTrapId: string? = nil

-- Callbacks to ClientMain
UIController.OnSelectTrapSlot = nil :: ((slotIdx: number) -> ())?
UIController.OnSelectWeaponSlot = nil :: ((slotIdx: number) -> ())?
UIController.OnTouchAttack = nil :: ((secondary: boolean) -> ())?
UIController.OnTouchDash = nil :: (() -> ())?
UIController.OnSettingsChanged = nil :: ((settings: any) -> ())?

-- Palette (Dark Fantasy Obsidian + Runic Gold & Cyan)
local COL_BG = Color3.fromRGB(16, 15, 24)
local COL_PANEL = Color3.fromRGB(26, 24, 38)
local COL_CARD = Color3.fromRGB(36, 33, 52)
local COL_BORDER = Color3.fromRGB(88, 78, 118)
local COL_GOLD = Color3.fromRGB(245, 198, 88)
local COL_CYAN = Color3.fromRGB(95, 215, 255)
local COL_CRIMSON = Color3.fromRGB(225, 68, 82)
local COL_GREEN = Color3.fromRGB(85, 225, 145)
local COL_TEXT = Color3.fromRGB(244, 242, 252)
local COL_MUTED = Color3.fromRGB(168, 162, 188)

local function styleFrame(f: GuiObject, bg: Color3, cornerRadius: number?, strokeCol: Color3?)
	f.BackgroundColor3 = bg
	f.BorderSizePixel = 0
	if cornerRadius then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, cornerRadius)
		c.Parent = f
	end
	if strokeCol then
		local s = Instance.new("UIStroke")
		s.Color = strokeCol
		s.Thickness = 1.5
		s.Parent = f
	end
end

local function makeBtn(parent: Instance, text: string, size: UDim2, pos: UDim2, bg: Color3, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.Text = text
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = COL_TEXT
	b.AutoButtonColor = true
	styleFrame(b, bg, 8, COL_BORDER)
	b.Parent = parent
	b.MouseButton1Click:Connect(function()
		AudioController.PlaySFX("UIClick", 1.0, 0.5)
		onClick()
	end)
	return b
end

local function makeLabel(parent: Instance, text: string, size: UDim2, pos: UDim2, fontSize: number, col: Color3?, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = size
	l.Position = pos
	l.BackgroundTransparency = 1
	l.Text = text
	l.Font = Enum.Font.GothamBold
	l.TextSize = fontSize
	l.TextColor3 = col or COL_TEXT
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Parent = parent
	return l
end

-- HUD dynamic refs
local hudWaveLbl: TextLabel
local hudTimerLbl: TextLabel
local hudCoreFill: Frame
local hudCoreLbl: TextLabel
local hudEnemiesLbl: TextLabel
local hudGoldLbl: TextLabel
local hudHpFill: Frame
local hudHpLbl: TextLabel
local hudReadyBtn: TextButton
local hudNextWaveLbl: TextLabel
local hudWeaponBtns: { TextButton } = {}
local hudTrapBtns: { TextButton } = {}
local hudTeamContainer: Frame
local lobbyContent: ScrollingFrame
local lobbyCoinsLbl: TextLabel
local lobbyPersistenceLbl: TextLabel

function UIController.Init()
	RequestAction = ReplicatedStorage.Riftbound.Remotes:WaitForChild("RequestAction") :: RemoteEvent

	local pg = localPlayer:WaitForChild("PlayerGui")
	local existing = pg:FindFirstChild("RiftboundUI")
	if existing then existing:Destroy() end

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "RiftboundUI"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = pg

	UIController._BuildLobby()
	UIController._BuildHUD()
	UIController._BuildResults()
	UIController._BuildExtractModal()
	UIController._BuildInspectModal()
	UIController._BuildTouchControls()
	UIController._BuildOverlays()

	-- PreferredInput reactive check (PC / Gamepad / Touch)
	local function updatePreferredInput()
		local pref = UserInputService.PreferredInput
		touchRoot.Visible = (pref == Enum.PreferredInput.Touch) and hudRoot.Visible
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updatePreferredInput)
	updatePreferredInput()
end

function UIController._BuildOverlays()
	toastLabel = Instance.new("TextLabel")
	toastLabel.Size = UDim2.new(0, 460, 0, 36)
	toastLabel.Position = UDim2.new(0.5, -230, 0, 88)
	toastLabel.Font = Enum.Font.GothamBold
	toastLabel.TextSize = 14
	toastLabel.TextColor3 = COL_TEXT
	toastLabel.Visible = false
	styleFrame(toastLabel, COL_PANEL, 8, COL_GOLD)
	toastLabel.Parent = screenGui

	comboLabel = Instance.new("TextLabel")
	comboLabel.Size = UDim2.new(0, 420, 0, 42)
	comboLabel.Position = UDim2.new(0.5, -210, 0.24, 0)
	comboLabel.BackgroundTransparency = 1
	comboLabel.Font = Enum.Font.GothamBlack
	comboLabel.TextSize = 24
	comboLabel.TextStrokeTransparency = 0.2
	comboLabel.Visible = false
	comboLabel.Parent = screenGui

	achToastFrame = Instance.new("Frame")
	achToastFrame.Size = UDim2.new(0, 340, 0, 72)
	achToastFrame.Position = UDim2.new(1, -360, 0, 20)
	achToastFrame.Visible = false
	styleFrame(achToastFrame, COL_PANEL, 10, COL_GOLD)
	achToastFrame.Parent = screenGui
	makeLabel(achToastFrame, "LOGRO DESBLOQUEADO", UDim2.new(1, -20, 0, 20), UDim2.new(0, 12, 0, 6), 11, COL_GOLD)
	local title = makeLabel(achToastFrame, "", UDim2.new(1, -20, 0, 22), UDim2.new(0, 12, 0, 24), 15, COL_TEXT)
	title.Name = "AchName"
	local sub = makeLabel(achToastFrame, "", UDim2.new(1, -20, 0, 18), UDim2.new(0, 12, 0, 48), 12, COL_MUTED)
	sub.Name = "AchSub"
end

function UIController.ShowToast(ok: boolean, msg: string)
	toastLabel.Text = msg
	toastLabel.TextColor3 = if ok then COL_GREEN else COL_CRIMSON
	toastLabel.Visible = true
	task.delay(2.4, function()
		if toastLabel.Text == msg then
			toastLabel.Visible = false
		end
	end)
end

function UIController.ShowComboBanner(text: string, color: Color3)
	comboLabel.Text = text
	comboLabel.TextColor3 = color
	comboLabel.Visible = true
	task.delay(1.8, function()
		if comboLabel.Text == text then
			comboLabel.Visible = false
		end
	end)
end

function UIController.ShowAchievementToast(data: any)
	AudioController.PlaySFX("Achievement", 1.15, 0.8)
	local n = achToastFrame:FindFirstChild("AchName") :: TextLabel?
	local s = achToastFrame:FindFirstChild("AchSub") :: TextLabel?
	if n then n.Text = data.Name or "" end
	if s then s.Text = "+" .. tostring(data.CoinReward or 0) .. " Monedas" .. (if data.TitleReward then (" | Titulo: " .. data.TitleReward) else "") end
	achToastFrame.Visible = true
	task.delay(4.0, function()
		achToastFrame.Visible = false
	end)
end

function UIController._BuildLobby()
	lobbyRoot = Instance.new("Frame")
	lobbyRoot.Name = "LobbyRoot"
	lobbyRoot.Size = UDim2.new(0.92, 0, 0.86, 0)
	lobbyRoot.Position = UDim2.new(0.04, 0, 0.07, 0)
	styleFrame(lobbyRoot, COL_BG, 14, COL_BORDER)
	lobbyRoot.BackgroundTransparency = 0.05
	lobbyRoot.ClipsDescendants = true
	lobbyRoot.Parent = screenGui

	-- Top title & coins bar (responsive Scale layout)
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 52)
	styleFrame(header, COL_PANEL, 12, COL_BORDER)
	header.Parent = lobbyRoot

	local titleLbl = makeLabel(header, "RIFTBOUND", UDim2.new(0.45, 0, 0, 30), UDim2.new(0, 14, 0, 4), 22, COL_GOLD)
	titleLbl.TextScaled = true
	lobbyCoinsLbl = makeLabel(header, "Monedas: 0", UDim2.new(0.48, -14, 0, 24), UDim2.new(0.5, 0, 0, 4), 15, COL_GOLD, Enum.TextXAlignment.Right)
	lobbyCoinsLbl.TextScaled = true
	lobbyPersistenceLbl = makeLabel(header, "", UDim2.new(1, -28, 0, 16), UDim2.new(0, 14, 0, 33), 11, COL_MUTED, Enum.TextXAlignment.Left)

	-- Responsive Navigation Tabs Row (6 equal Scale columns, zero overlap at any width!)
	local tabBar = Instance.new("Frame")
	tabBar.Size = UDim2.new(1, -20, 0, 34)
	tabBar.Position = UDim2.new(0, 10, 0, 58)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = lobbyRoot

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0.01, 0)
	tabLayout.Parent = tabBar

	local tabs = {
		{ Id = "Play", Label = "JUGAR" },
		{ Id = "Weapons", Label = "ARMAS" },
		{ Id = "Traps", Label = "TRAMPAS" },
		{ Id = "Achievements", Label = "LOGROS" },
		{ Id = "Records", Label = "RECORDS" },
		{ Id = "Settings", Label = "AJUSTES" },
	}
	for _, t in ipairs(tabs) do
		local tb = makeBtn(tabBar, t.Label, UDim2.new(0.158, 0, 1, 0), UDim2.new(), COL_CARD, function()
			activeLobbyTab = t.Id
			UIController._RefreshLobbyContent()
		end)
		tb.TextScaled = true
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 4)
		pad.PaddingRight = UDim.new(0, 4)
		pad.PaddingTop = UDim.new(0, 4)
		pad.PaddingBottom = UDim.new(0, 4)
		pad.Parent = tb
	end

	lobbyContent = Instance.new("ScrollingFrame")
	lobbyContent.Size = UDim2.new(1, -24, 1, -104)
	lobbyContent.Position = UDim2.new(0, 12, 0, 98)
	lobbyContent.BackgroundTransparency = 1
	lobbyContent.BorderSizePixel = 0
	lobbyContent.AutomaticCanvasSize = Enum.AutomaticSize.Y
	lobbyContent.CanvasSize = UDim2.new(0, 0, 0, 0)
	lobbyContent.ScrollBarThickness = 6
	lobbyContent.Parent = lobbyRoot
end

function UIController._RefreshLobbyContent()
	lobbyContent:ClearAllChildren()
	if not profile or not matchState then return end

	lobbyCoinsLbl.Text = "Monedas: " .. tostring(profile.Coins or 0)
	lobbyPersistenceLbl.Text = if matchState.PersistenceValidated then "Guardado Cloud: Activo" else "Guardado: Memoria local (Studio)"

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.Parent = lobbyContent

	if activeLobbyTab == "Play" then
		-- Responsive 2-row control bar (Row 1: Mode + Start; Row 2: Difficulties)
		local ctrlBar = Instance.new("Frame")
		ctrlBar.Size = UDim2.new(1, -8, 0, 96)
		styleFrame(ctrlBar, COL_PANEL, 10, COL_BORDER)
		ctrlBar.Parent = lobbyContent

		local isEnd = matchState.IsEndless == true
		local modeBtn = makeBtn(ctrlBar, if isEnd then "MODO: INFINITO" else "MODO: CAMPANA", UDim2.new(0.46, 0, 0, 36), UDim2.new(0.02, 0, 0, 8), if isEnd then Color3.fromRGB(110, 55, 165) else COL_CARD, function()
			RequestAction:FireServer("SelectMode", { IsEndless = not isEnd })
		end)
		modeBtn.TextScaled = true

		local startBtn = makeBtn(ctrlBar, "INICIAR PARTIDA", UDim2.new(0.48, 0, 0, 36), UDim2.new(0.50, 0, 0, 8), Color3.fromRGB(52, 155, 92), function()
			RequestAction:FireServer("StartMatch", {})
		end)
		startBtn.TextScaled = true

		local diffs = { "Normal", "Hard", "Nightmare" }
		for i, dId in ipairs(diffs) do
			local active = matchState.Difficulty == dId
			local db = makeBtn(ctrlBar, GameConfig.DIFFICULTIES[dId].Name, UDim2.new(0.31, 0, 0, 34), UDim2.new(0.02 + (i - 1) * 0.325, 0, 0, 52), if active then Color3.fromRGB(68, 95, 145) else COL_CARD, function()
				RequestAction:FireServer("SelectDifficulty", { Difficulty = dId })
			end)
			db.TextScaled = true
		end

		-- Social & Retention Hooks Row: Daily Reward + Invite Friends (+25% Co-op Bonus!)
		local hookBar = Instance.new("Frame")
		hookBar.Size = UDim2.new(1, -8, 0, 42)
		styleFrame(hookBar, COL_PANEL, 10, COL_GOLD)
		hookBar.Parent = lobbyContent

		local dailyBtn = makeBtn(hookBar, "BONO DIARIO (+80+ M)", UDim2.new(0.47, 0, 0, 30), UDim2.new(0.02, 0, 0, 6), Color3.fromRGB(148, 106, 36), function()
			RequestAction:FireServer("ClaimDailyReward", {})
		end)
		dailyBtn.TextScaled = true

		local inviteBtn = makeBtn(hookBar, "INVITAR AMIGOS (+25% COOP)", UDim2.new(0.47, 0, 0, 30), UDim2.new(0.51, 0, 0, 6), Color3.fromRGB(64, 96, 165), function()
			pcall(function()
				SocialService:PromptGameInvite(localPlayer)
			end)
			UIController.ShowToast(true, "Invita amigos para ganar +25% Monedas en escuadron!")
		end)
		inviteBtn.TextScaled = true

		-- Tactical Wave Mutator Selector Row
		local curMutId = matchState.MutatorId or "None"
		local curMut = MutatorsConfig.Items[curMutId] or MutatorsConfig.Items.None
		local mutBar = Instance.new("Frame")
		mutBar.Size = UDim2.new(1, -8, 0, 52)
		styleFrame(mutBar, COL_PANEL, 10, curMut.AccentColor)
		mutBar.Parent = lobbyContent

		makeLabel(mutBar, "MUTADOR: " .. curMut.Name, UDim2.new(0.62, 0, 0, 20), UDim2.new(0, 10, 0, 4), 13, curMut.AccentColor)
		makeLabel(mutBar, curMut.Description, UDim2.new(0.64, 0, 0, 24), UDim2.new(0, 10, 0, 24), 10, COL_MUTED)
		local mutBtn = makeBtn(mutBar, "CAMBIAR MUTADOR", UDim2.new(0.32, 0, 0, 34), UDim2.new(0.66, 0, 0, 9), COL_CARD, function()
			local idx = table.find(MutatorsConfig.Order, curMutId) or 1
			local nextIdx = (idx % #MutatorsConfig.Order) + 1
			RequestAction:FireServer("SelectMutator", { MutatorId = MutatorsConfig.Order[nextIdx] })
		end)
		mutBtn.TextScaled = true

		-- 5 Maps Cards (responsive: text top, button bottom-right with zero overlap!)
		for _, mapId in ipairs(MapsConfig.Order) do
			local mDef = MapsConfig.Items[mapId]
			local prog = profile.CampaignProgress[mapId]
			local unlocked = (mDef.UnlockRequires == nil) or (profile.CampaignProgress[mDef.UnlockRequires] and profile.CampaignProgress[mDef.UnlockRequires].Completed)
			local isSel = matchState.MapId == mapId

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 114)
			styleFrame(card, if isSel then Color3.fromRGB(48, 44, 76) else COL_CARD, 10, if isSel then COL_GOLD else COL_BORDER)
			card.Parent = lobbyContent

			local stars = if prog then (prog.Stars or 0) else 0
			local starStr = string.rep("*", stars) .. string.rep("-", 3 - stars)
			makeLabel(card, string.format("%d. %s [%s] (%d Oleadas)", mDef.Index, mDef.Name, starStr, mDef.WaveCount), UDim2.new(1, -24, 0, 24), UDim2.new(0, 12, 0, 8), 15, if unlocked then COL_GOLD else COL_MUTED)
			makeLabel(card, mDef.Description, UDim2.new(1, -24, 0, 34), UDim2.new(0, 12, 0, 34), 12, COL_TEXT)

			local btnText = if not unlocked then "BLOQUEADO" elseif isSel then "SELECCIONADO" else "ELEGIR MAPA"
			makeBtn(card, btnText, UDim2.new(0.46, 0, 0, 32), UDim2.new(0.52, 0, 1, -40), if not unlocked then Color3.fromRGB(55, 42, 48) elseif isSel then Color3.fromRGB(55, 130, 95) else COL_PANEL, function()
				if unlocked then
					RequestAction:FireServer("SelectMap", { MapId = mapId })
				else
					UIController.ShowToast(false, "Completa el mapa anterior para desbloquearlo")
				end
			end)
		end

	elseif activeLobbyTab == "Weapons" then
		makeLabel(lobbyContent, "Equipa 2 armas. Desbloquea con Monedas Permanentes.", UDim2.new(1, -8, 0, 24), UDim2.new(), 13, COL_CYAN)
		for _, wid in ipairs(WeaponsConfig.Order) do
			local def = WeaponsConfig.Items[wid]
			local unlocked = profile.UnlockedWeapons[wid] == true
			local eqIdx = table.find(profile.EquippedWeapons, wid)

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 106)
			styleFrame(card, COL_CARD, 10, if eqIdx then COL_GOLD else COL_BORDER)
			card.Parent = lobbyContent

			makeLabel(card, string.format("[%s] %s (%s) — Dano: %d", def.IconText, def.Name, def.Family, def.Damage), UDim2.new(1, -24, 0, 22), UDim2.new(0, 12, 0, 8), 14, def.AccentColor)
			makeLabel(card, def.Description, UDim2.new(1, -24, 0, 32), UDim2.new(0, 12, 0, 32), 11, COL_TEXT)

			if not unlocked then
				makeBtn(card, "COMPRAR (" .. tostring(def.Price) .. ")", UDim2.new(0.46, 0, 0, 30), UDim2.new(0.52, 0, 1, -38), Color3.fromRGB(145, 105, 38), function()
					RequestAction:FireServer("UnlockWeapon", { WeaponId = wid })
				end)
			else
				makeBtn(card, if eqIdx then ("EQUIPADA #" .. tostring(eqIdx)) else "EQUIPAR", UDim2.new(0.46, 0, 0, 30), UDim2.new(0.52, 0, 1, -38), if eqIdx then Color3.fromRGB(52, 138, 88) else COL_PANEL, function()
					if not eqIdx then
						local newEq = { profile.EquippedWeapons[2] or "Sword", wid }
						RequestAction:FireServer("SetEquippedWeapons", { Weapons = newEq })
					end
				end)
			end
		end

	elseif activeLobbyTab == "Traps" then
		makeLabel(lobbyContent, "Equipa 5 trampas para llevar a partida.", UDim2.new(1, -8, 0, 24), UDim2.new(), 13, COL_CYAN)
		for _, tid in ipairs(TrapsConfig.Order) do
			local def = TrapsConfig.Items[tid]
			local unlocked = profile.UnlockedTraps[tid] == true
			local eqIdx = table.find(profile.EquippedTraps, tid)

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 100)
			styleFrame(card, COL_CARD, 10, if eqIdx then COL_GOLD else COL_BORDER)
			card.Parent = lobbyContent

			makeLabel(card, string.format("[%s] %s (%s) — Oro: %d", def.IconText, def.Name, def.Category, def.GoldCost), UDim2.new(1, -24, 0, 22), UDim2.new(0, 12, 0, 8), 14, def.AccentColor)
			makeLabel(card, def.Description, UDim2.new(1, -24, 0, 30), UDim2.new(0, 12, 0, 30), 11, COL_TEXT)

			if not unlocked then
				makeBtn(card, "COMPRAR (" .. tostring(def.UnlockPrice) .. ")", UDim2.new(0.46, 0, 0, 28), UDim2.new(0.52, 0, 1, -36), Color3.fromRGB(145, 105, 38), function()
					RequestAction:FireServer("UnlockTrap", { TrapId = tid })
				end)
			else
				makeBtn(card, if eqIdx then ("EQUIPADA #" .. tostring(eqIdx)) else "EQUIPAR", UDim2.new(0.46, 0, 0, 28), UDim2.new(0.52, 0, 1, -36), if eqIdx then Color3.fromRGB(52, 138, 88) else COL_PANEL, function()
					if not eqIdx then
						local nextList = {
							profile.EquippedTraps[2] or "Spikes",
							profile.EquippedTraps[3] or "Tar",
							profile.EquippedTraps[4] or "WallArrows",
							profile.EquippedTraps[5] or "Barricade",
							tid,
						}
						RequestAction:FireServer("SetEquippedTraps", { Traps = nextList })
					end
				end)
			end
		end

	elseif activeLobbyTab == "Achievements" then
		for _, achId in ipairs(AchievementsConfig.Order) do
			local def = AchievementsConfig.Items[achId]
			local st = profile.Achievements[achId] or { Progress = 0, Completed = false }
			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 64)
			styleFrame(card, COL_CARD, 8, if st.Completed then COL_GOLD else COL_BORDER)
			card.Parent = lobbyContent

			makeLabel(card, string.format("[%s] %s", def.Category, def.Name), UDim2.new(0.68, 0, 0, 22), UDim2.new(0, 12, 0, 6), 14, if st.Completed then COL_GOLD else COL_TEXT)
			makeLabel(card, def.Description, UDim2.new(0.68, 0, 0, 26), UDim2.new(0, 12, 0, 30), 12, COL_MUTED)
			makeLabel(card, string.format("%d / %d  (+%d M)", st.Progress, def.Target, def.CoinReward), UDim2.new(0.28, -12, 0, 30), UDim2.new(0.72, 0, 0, 17), 14, if st.Completed then COL_GREEN else COL_CYAN, Enum.TextXAlignment.Right)
		end

	elseif activeLobbyTab == "Records" then
		makeLabel(lobbyContent, string.format("Bajas: %d | Trampas: %d | Combos: %d | Reanimaciones: %d",
			profile.Stats.TotalKills or 0, profile.Stats.TrapKills or 0, profile.Stats.CombosTriggered or 0, profile.Stats.Revives or 0),
			UDim2.new(1, -8, 0, 28), UDim2.new(), 13, COL_GOLD)

		-- Overhead Title Picker
		local titleBox = Instance.new("Frame")
		titleBox.Size = UDim2.new(1, -8, 0, 68)
		styleFrame(titleBox, COL_PANEL, 10, COL_GOLD)
		titleBox.Parent = lobbyContent
		makeLabel(titleBox, "TITULO EQUIPADO: [" .. tostring(profile.EquippedTitle or "Novato") .. "]", UDim2.new(1, -20, 0, 22), UDim2.new(0, 10, 0, 6), 13, COL_GOLD)
		local tRow = Instance.new("Frame")
		tRow.Size = UDim2.new(1, -20, 0, 30)
		tRow.Position = UDim2.new(0, 10, 0, 32)
		tRow.BackgroundTransparency = 1
		tRow.Parent = titleBox
		local tLayout = Instance.new("UIListLayout")
		tLayout.FillDirection = Enum.FillDirection.Horizontal
		tLayout.Padding = UDim.new(0, 6)
		tLayout.Parent = tRow
		for _, titleName in ipairs(profile.Titles or { "Novato" }) do
			local active = profile.EquippedTitle == titleName
			local tb = makeBtn(tRow, titleName, UDim2.new(0, 105, 1, 0), UDim2.new(), if active then Color3.fromRGB(52, 138, 88) else COL_CARD, function()
				RequestAction:FireServer("EquipTitle", { Title = titleName })
			end)
			tb.TextScaled = true
		end

		local anyRec = false
		for k, v in pairs(profile.Records) do
			anyRec = true
			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 44)
			styleFrame(card, COL_CARD, 8, COL_BORDER)
			card.Parent = lobbyContent
			makeLabel(card, k .. "  ->  Oleada maxima: " .. tostring(v), UDim2.new(1, -24, 1, 0), UDim2.new(0, 12, 0, 0), 14, COL_TEXT)
		end
		if not anyRec then
			makeLabel(lobbyContent, "Aun no hay records de Modo Infinito. Completa los 5 mapas de campana para desbloquearlo!", UDim2.new(1, -8, 0, 32), UDim2.new(), 14, COL_MUTED)
		end

	elseif activeLobbyTab == "Settings" then
		local set = profile.Settings or GameConfig.DEFAULT_SETTINGS
		local function addToggle(labelText: string, key: string, val: boolean)
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 54)
			styleFrame(row, COL_CARD, 8, COL_BORDER)
			row.Parent = lobbyContent
			makeLabel(row, labelText, UDim2.new(0.65, 0, 1, 0), UDim2.new(0, 16, 0, 0), 15, COL_TEXT)
			makeBtn(row, if val then "ACTIVADO" else "DESACTIVADO", UDim2.new(0, 150, 0, 36), UDim2.new(1, -166, 0, 9), if val then Color3.fromRGB(52, 138, 88) else Color3.fromRGB(120, 48, 56), function()
				local patch = {}
				patch[key] = not val
				RequestAction:FireServer("UpdateSettings", { Settings = patch })
			end)
		end
		addToggle("Sacudida de Camara (Camera Shake)", "CameraShake", set.CameraShake ~= false)
		addToggle("Reducir Movimiento (Accesibilidad)", "ReduceMotion", set.ReduceMotion == true)

		local qRow = Instance.new("Frame")
		qRow.Size = UDim2.new(1, -8, 0, 54)
		styleFrame(qRow, COL_CARD, 8, COL_BORDER)
		qRow.Parent = lobbyContent
		makeLabel(qRow, "Calidad de VFX: " .. tostring(set.VFXQuality or "High"), UDim2.new(0.5, 0, 1, 0), UDim2.new(0, 16, 0, 0), 15, COL_TEXT)
		for i, q in ipairs({ "Low", "Medium", "High" }) do
			makeBtn(qRow, q, UDim2.new(0, 88, 0, 34), UDim2.new(1, -296 + (i - 1) * 96, 0, 10), if set.VFXQuality == q then COL_CYAN else COL_PANEL, function()
				RequestAction:FireServer("UpdateSettings", { Settings = { VFXQuality = q } })
			end)
		end
	end
end

function UIController._BuildHUD()
	hudRoot = Instance.new("Frame")
	hudRoot.Name = "CombatHUD"
	hudRoot.Size = UDim2.fromScale(1, 1)
	hudRoot.BackgroundTransparency = 1
	hudRoot.Visible = false
	hudRoot.Parent = screenGui

	-- Unified Responsive Top Bar (Wave | Enemies | Gold | Timer + Core HP Bar + Next Wave)
	local topBar = Instance.new("Frame")
	topBar.Size = UDim2.new(0.96, 0, 0, 62)
	topBar.Position = UDim2.new(0.02, 0, 0, 6)
	styleFrame(topBar, COL_BG, 10, COL_BORDER)
	topBar.BackgroundTransparency = 0.12
	topBar.Parent = hudRoot

	hudWaveLbl = makeLabel(topBar, "OLEADA 1/6", UDim2.new(0.28, 0, 0, 20), UDim2.new(0.02, 0, 0, 4), 13, COL_GOLD)
	hudWaveLbl.TextScaled = true
	hudEnemiesLbl = makeLabel(topBar, "Enem: 0", UDim2.new(0.22, 0, 0, 20), UDim2.new(0.31, 0, 0, 4), 13, COL_TEXT, Enum.TextXAlignment.Center)
	hudEnemiesLbl.TextScaled = true
	hudGoldLbl = makeLabel(topBar, "ORO: 800", UDim2.new(0.22, 0, 0, 20), UDim2.new(0.54, 0, 0, 4), 13, COL_GOLD, Enum.TextXAlignment.Center)
	hudGoldLbl.TextScaled = true
	hudTimerLbl = makeLabel(topBar, "PREP: 45s", UDim2.new(0.20, 0, 0, 20), UDim2.new(0.78, 0, 0, 4), 13, COL_CYAN, Enum.TextXAlignment.Right)
	hudTimerLbl.TextScaled = true

	local coreBg = Instance.new("Frame")
	coreBg.Size = UDim2.new(0.96, 0, 0, 16)
	coreBg.Position = UDim2.new(0.02, 0, 0, 27)
	styleFrame(coreBg, COL_CARD, 4)
	coreBg.Parent = topBar
	hudCoreFill = Instance.new("Frame")
	hudCoreFill.Size = UDim2.fromScale(1, 1)
	styleFrame(hudCoreFill, COL_CYAN, 4)
	hudCoreFill.Parent = coreBg
	hudCoreLbl = makeLabel(coreBg, "NUCLEO: 20 / 20", UDim2.fromScale(1, 1), UDim2.new(), 11, COL_BG, Enum.TextXAlignment.Center)

	hudNextWaveLbl = makeLabel(topBar, "", UDim2.new(0.96, 0, 0, 14), UDim2.new(0.02, 0, 0, 45), 11, COL_MUTED, Enum.TextXAlignment.Center)

	-- Slim Utility Action Row below Top Bar (Ready | Danger | Help | Lobby) — zero overlap!
	local utilRow = Instance.new("Frame")
	utilRow.Size = UDim2.new(0.96, 0, 0, 26)
	utilRow.Position = UDim2.new(0.02, 0, 0, 72)
	utilRow.BackgroundTransparency = 1
	utilRow.Parent = hudRoot

	local utilLayout = Instance.new("UIListLayout")
	utilLayout.FillDirection = Enum.FillDirection.Horizontal
	utilLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	utilLayout.Padding = UDim.new(0, 6)
	utilLayout.Parent = utilRow

	hudReadyBtn = makeBtn(utilRow, "LISTO [G]", UDim2.new(0.26, 0, 1, 0), UDim2.new(), Color3.fromRGB(52, 148, 88), function()
		RequestAction:FireServer("ToggleReady", {})
	end)
	hudReadyBtn.TextScaled = true
	hudReadyBtn.Visible = false

	local bDanger = makeBtn(utilRow, "PELIGRO [Z]", UDim2.new(0.22, 0, 1, 0), UDim2.new(), Color3.fromRGB(150, 48, 56), function()
		local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then RequestAction:FireServer("Ping", { Kind = "Danger", Position = hrp.Position }) end
	end)
	bDanger.TextScaled = true

	local bHelp = makeBtn(utilRow, "AYUDA [X]", UDim2.new(0.22, 0, 1, 0), UDim2.new(), Color3.fromRGB(48, 102, 148), function()
		local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then RequestAction:FireServer("Ping", { Kind = "Help", Position = hrp.Position }) end
	end)
	bHelp.TextScaled = true

	local bLobby = makeBtn(utilRow, "LOBBY", UDim2.new(0.20, 0, 1, 0), UDim2.new(), COL_CARD, function()
		RequestAction:FireServer("ReturnLobby", {})
	end)
	bLobby.TextScaled = true

	-- Compact Team Status strip (left side, unobtrusive)
	hudTeamContainer = Instance.new("Frame")
	hudTeamContainer.Size = UDim2.new(0, 180, 0, 64)
	hudTeamContainer.Position = UDim2.new(0.02, 0, 0, 104)
	hudTeamContainer.BackgroundTransparency = 1
	hudTeamContainer.Parent = hudRoot

	-- Unified Responsive Bottom Dock (Player HP + 2 Weapons + 5 Trap Slots)
	local bottomDock = Instance.new("Frame")
	bottomDock.Size = UDim2.new(0.96, 0, 0, 104)
	bottomDock.Position = UDim2.new(0.02, 0, 1, -110)
	styleFrame(bottomDock, COL_BG, 10, COL_BORDER)
	bottomDock.BackgroundTransparency = 0.14
	bottomDock.Parent = hudRoot

	local sizeCap = Instance.new("UISizeConstraint")
	sizeCap.MaxSize = Vector2.new(640, 104)
	sizeCap.Parent = bottomDock

	-- Row 1: Player HP + Weapon 1 & 2
	local hpBg = Instance.new("Frame")
	hpBg.Size = UDim2.new(0.36, 0, 0, 26)
	hpBg.Position = UDim2.new(0.02, 0, 0, 8)
	styleFrame(hpBg, COL_CARD, 5)
	hpBg.Parent = bottomDock
	hudHpFill = Instance.new("Frame")
	hudHpFill.Size = UDim2.fromScale(1, 1)
	styleFrame(hudHpFill, COL_GREEN, 5)
	hudHpFill.Parent = hpBg
	hudHpLbl = makeLabel(hpBg, "VIDA: 120/120", UDim2.fromScale(1, 1), UDim2.new(), 11, COL_BG, Enum.TextXAlignment.Center)
	hudHpLbl.TextScaled = true

	hudWeaponBtns = {}
	for i = 1, 2 do
		local wb = makeBtn(bottomDock, "ARMA " .. i, UDim2.new(0.28, 0, 0, 26), UDim2.new(0.40 + (i - 1) * 0.30, 0, 0, 8), COL_CARD, function()
			if UIController.OnSelectWeaponSlot then UIController.OnSelectWeaponSlot(i) end
		end)
		wb.TextScaled = true
		hudWeaponBtns[i] = wb
	end

	-- Row 2: 5 Equipped Traps Hotbar (5 equal responsive columns)
	local trapRow = Instance.new("Frame")
	trapRow.Size = UDim2.new(0.96, 0, 0, 56)
	trapRow.Position = UDim2.new(0.02, 0, 0, 40)
	trapRow.BackgroundTransparency = 1
	trapRow.Parent = bottomDock

	local trapLayout = Instance.new("UIListLayout")
	trapLayout.FillDirection = Enum.FillDirection.Horizontal
	trapLayout.Padding = UDim.new(0.015, 0)
	trapLayout.Parent = trapRow

	hudTrapBtns = {}
	for i = 1, 5 do
		local tb = makeBtn(trapRow, "[" .. i .. "]", UDim2.new(0.188, 0, 1, 0), UDim2.new(), COL_CARD, function()
			if UIController.OnSelectTrapSlot then UIController.OnSelectTrapSlot(i) end
		end)
		tb.TextSize = 11
		tb.TextWrapped = true
		hudTrapBtns[i] = tb
	end

	-- Center Crosshair dot
	local cross = Instance.new("Frame")
	cross.Size = UDim2.new(0, 6, 0, 6)
	cross.Position = UDim2.new(0.5, -3, 0.5, -3)
	styleFrame(cross, Color3.fromRGB(255, 255, 255), 3)
	cross.Parent = hudRoot
end

function UIController._BuildResults()
	resultsRoot = Instance.new("Frame")
	resultsRoot.Size = UDim2.new(0.92, 0, 0, 410)
	resultsRoot.Position = UDim2.new(0.04, 0, 0.5, -205)
	styleFrame(resultsRoot, COL_BG, 14, COL_GOLD)
	resultsRoot.Visible = false
	resultsRoot.Parent = screenGui
	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize = Vector2.new(540, 410)
	cap.Parent = resultsRoot
end

function UIController.ShowResults(data: any)
	resultsRoot:ClearAllChildren()
	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize = Vector2.new(540, 410)
	cap.Parent = resultsRoot

	local vic = data.Victory == true
	makeLabel(resultsRoot, if vic then "VICTORIA!" else "DERROTA", UDim2.new(1, 0, 0, 40), UDim2.new(0, 0, 0, 12), 28, if vic then COL_GOLD else COL_CRIMSON, Enum.TextXAlignment.Center)
	makeLabel(resultsRoot, data.Reason or "", UDim2.new(1, -24, 0, 22), UDim2.new(0, 12, 0, 52), 13, COL_MUTED, Enum.TextXAlignment.Center)

	local starText = if vic and not data.IsEndless then ("Estrellas: " .. string.rep("*", data.Stars or 0) .. string.rep("-", 3 - (data.Stars or 0))) else ("Oleada alcanzada: " .. tostring(data.WaveReached or 0))
	makeLabel(resultsRoot, starText .. "  |  +" .. tostring(data.CoinsEarned or 0) .. " Monedas", UDim2.new(1, -24, 0, 26), UDim2.new(0, 12, 0, 80), 15, COL_GOLD, Enum.TextXAlignment.Center)
	makeLabel(resultsRoot, string.format("Dano: %d  |  Bajas: %d  |  Trampas: %d", data.Damage or 0, data.Kills or 0, data.TrapKills or 0), UDim2.new(1, -24, 0, 22), UDim2.new(0, 12, 0, 110), 13, COL_TEXT, Enum.TextXAlignment.Center)

	-- Shareable MVP Cards Row!
	if type(data.MVPCards) == "table" and #data.MVPCards > 0 then
		makeLabel(resultsRoot, "TARJETAS MVP DEL ESCUADRON", UDim2.new(1, -24, 0, 20), UDim2.new(0, 12, 0, 142), 12, COL_CYAN, Enum.TextXAlignment.Center)
		local mvpRow = Instance.new("Frame")
		mvpRow.Size = UDim2.new(0.94, 0, 0, 92)
		mvpRow.Position = UDim2.new(0.03, 0, 0, 166)
		mvpRow.BackgroundTransparency = 1
		mvpRow.Parent = resultsRoot
		local mLayout = Instance.new("UIListLayout")
		mLayout.FillDirection = Enum.FillDirection.Horizontal
		mLayout.Padding = UDim.new(0.02, 0)
		mLayout.Parent = mvpRow

		for _, cardData in ipairs(data.MVPCards) do
			local mc = Instance.new("Frame")
			mc.Size = UDim2.new(0.32, 0, 1, 0)
			styleFrame(mc, COL_CARD, 8, COL_GOLD)
			mc.Parent = mvpRow
			local aLbl = makeLabel(mc, cardData.Award or "MVP", UDim2.new(1, -8, 0, 24), UDim2.new(0, 4, 0, 6), 11, COL_GOLD, Enum.TextXAlignment.Center)
			aLbl.TextScaled = true
			local pLbl = makeLabel(mc, cardData.Player or "-", UDim2.new(1, -8, 0, 26), UDim2.new(0, 4, 0, 32), 13, COL_TEXT, Enum.TextXAlignment.Center)
			pLbl.TextScaled = true
			local vLbl = makeLabel(mc, cardData.Value or "", UDim2.new(1, -8, 0, 22), UDim2.new(0, 4, 0, 62), 11, COL_CYAN, Enum.TextXAlignment.Center)
			vLbl.TextScaled = true
		end
	end

	if data.EndlessUnlocked then
		makeLabel(resultsRoot, "MODO INFINITO DESBLOQUEADO!", UDim2.new(1, -24, 0, 24), UDim2.new(0, 12, 0, 272), 14, COL_GREEN, Enum.TextXAlignment.Center)
	end

	makeBtn(resultsRoot, "REINTENTAR", UDim2.new(0.44, 0, 0, 42), UDim2.new(0.04, 0, 1, -56), Color3.fromRGB(52, 148, 88), function()
		resultsRoot.Visible = false
		RequestAction:FireServer("RetryMatch", {})
	end)
	makeBtn(resultsRoot, "VOLVER AL LOBBY", UDim2.new(0.44, 0, 0, 42), UDim2.new(0.52, 0, 1, -56), COL_CARD, function()
		resultsRoot.Visible = false
		RequestAction:FireServer("ReturnLobby", {})
	end)

	resultsRoot.Visible = true
end

function UIController._BuildExtractModal()
	extractRoot = Instance.new("Frame")
	extractRoot.Size = UDim2.new(0, 420, 0, 190)
	extractRoot.Position = UDim2.new(0.5, -210, 0.28, 0)
	styleFrame(extractRoot, COL_BG, 12, COL_GOLD)
	extractRoot.Visible = false
	extractRoot.Parent = screenGui

	makeLabel(extractRoot, "HITO INFINITO ALCANZADO!", UDim2.new(1, 0, 0, 32), UDim2.new(0, 0, 0, 12), 20, COL_GOLD, Enum.TextXAlignment.Center)
	makeLabel(extractRoot, "Monedas permanentes aseguradas. Quieres retirarte con el botin o continuar?", UDim2.new(1, -28, 0, 48), UDim2.new(0, 14, 0, 50), 13, COL_TEXT, Enum.TextXAlignment.Center)
	makeBtn(extractRoot, "CONTINUAR", UDim2.new(0, 170, 0, 42), UDim2.new(0, 26, 1, -62), Color3.fromRGB(52, 138, 88), function()
		RequestAction:FireServer("VoteExtract", { Extract = false })
		extractRoot.Visible = false
	end)
	makeBtn(extractRoot, "RETIRARSE", UDim2.new(0, 170, 0, 42), UDim2.new(1, -196, 1, -62), Color3.fromRGB(165, 65, 65), function()
		RequestAction:FireServer("VoteExtract", { Extract = true })
		extractRoot.Visible = false
	end)
end

function UIController._BuildInspectModal()
	inspectRoot = Instance.new("Frame")
	inspectRoot.Size = UDim2.new(0, 310, 0, 180)
	inspectRoot.Position = UDim2.new(0.5, -155, 0.52, 0)
	styleFrame(inspectRoot, COL_BG, 10, COL_CYAN)
	inspectRoot.Visible = false
	inspectRoot.Parent = screenGui
end

function UIController.ShowTrapInspect(info: any)
	currentTrapInspect = info
	inspectRoot:ClearAllChildren()
	local def = TrapsConfig.Items[info.TrapType]
	if not def then return end
	local tier = info.Tier or 1
	local isOwner = info.OwnerUserId == localPlayer.UserId

	makeLabel(inspectRoot, string.format("%s (Nivel %d / 3)", def.Name, tier), UDim2.new(1, -24, 0, 26), UDim2.new(0, 12, 0, 10), 15, def.AccentColor)
	makeLabel(inspectRoot, "Propietario: " .. tostring(info.OwnerName or "Jugador"), UDim2.new(1, -24, 0, 20), UDim2.new(0, 12, 0, 38), 12, COL_MUTED)
	local tCfg = def.Tiers[tier]
	makeLabel(inspectRoot, string.format("Dano: %d | Cooldown: %.1fs", tCfg.Damage or 0, tCfg.Cooldown or 1), UDim2.new(1, -24, 0, 22), UDim2.new(0, 12, 0, 62), 13, COL_TEXT)

	if isOwner then
		local nextTier = def.Tiers[tier + 1]
		if nextTier then
			makeBtn(inspectRoot, "MEJORAR (" .. tostring(nextTier.Cost) .. "g)", UDim2.new(0, 134, 0, 36), UDim2.new(0, 12, 1, -86), Color3.fromRGB(52, 138, 88), function()
				RequestAction:FireServer("UpgradeTrap", { TrapInstanceId = info.InstanceId })
				inspectRoot.Visible = false
			end)
		end
		makeBtn(inspectRoot, "VENDER", UDim2.new(0, 134, 0, 36), UDim2.new(1, -146, 1, -86), Color3.fromRGB(165, 62, 62), function()
			RequestAction:FireServer("SellTrap", { TrapInstanceId = info.InstanceId })
			inspectRoot.Visible = false
		end)
	end
	makeBtn(inspectRoot, "CERRAR", UDim2.new(1, -24, 0, 32), UDim2.new(0, 12, 1, -42), COL_CARD, function()
		inspectRoot.Visible = false
	end)
	inspectRoot.Visible = true
end

function UIController._BuildTouchControls()
	touchRoot = Instance.new("Frame")
	touchRoot.Size = UDim2.new(0, 180, 0, 180)
	touchRoot.Position = UDim2.new(1, -196, 1, -200)
	touchRoot.BackgroundTransparency = 1
	touchRoot.Visible = false
	touchRoot.Parent = screenGui

	makeBtn(touchRoot, "ATACAR", UDim2.new(0, 82, 0, 82), UDim2.new(1, -84, 1, -84), Color3.fromRGB(185, 65, 65), function()
		if UIController.OnTouchAttack then UIController.OnTouchAttack(false) end
	end)
	makeBtn(touchRoot, "HAB", UDim2.new(0, 68, 0, 68), UDim2.new(0, 10, 1, -74), Color3.fromRGB(72, 118, 185), function()
		if UIController.OnTouchAttack then UIController.OnTouchAttack(true) end
	end)
	makeBtn(touchRoot, "DASH", UDim2.new(0, 68, 0, 68), UDim2.new(1, -78, 0, 12), Color3.fromRGB(68, 155, 140), function()
		if UIController.OnTouchDash then UIController.OnTouchDash() end
	end)
end

function UIController.UpdateProfile(newProf: any)
	profile = newProf
	if profile and profile.Settings and UIController.OnSettingsChanged then
		UIController.OnSettingsChanged(profile.Settings)
	end
	UIController._RefreshHotbars()
	if lobbyRoot.Visible then
		UIController._RefreshLobbyContent()
	end
end

function UIController.SetActiveBuildTrap(trapId: string?)
	activeBuildTrapId = trapId
	UIController._RefreshHotbars()
end

function UIController._RefreshHotbars()
	if not profile then return end
	for i = 1, 2 do
		local wid = profile.EquippedWeapons[i]
		local def = wid and WeaponsConfig.Items[wid]
		if def and hudWeaponBtns[i] then
			hudWeaponBtns[i].Text = string.format("[%s] %s", if i == 1 then "Q" else "E/2", def.Name)
		end
	end
	for i = 1, 5 do
		local tid = profile.EquippedTraps[i]
		local def = tid and TrapsConfig.Items[tid]
		if def and hudTrapBtns[i] then
			hudTrapBtns[i].Text = string.format("[%d] %s\n%dg", i, def.IconText, def.GoldCost)
			hudTrapBtns[i].BackgroundColor3 = if activeBuildTrapId == tid then Color3.fromRGB(58, 138, 92) else COL_CARD
		end
	end
end

function UIController.UpdateMatchState(st: any)
	matchState = st
	local inLobby = (st.State == GameConfig.STATES.Lobby)
	lobbyRoot.Visible = inLobby
	hudRoot.Visible = not inLobby
	extractRoot.Visible = (st.State == GameConfig.STATES.ExtractVote)
	touchRoot.Visible = (not inLobby) and (UserInputService.PreferredInput == Enum.PreferredInput.Touch)

	if inLobby then
		resultsRoot.Visible = false
		inspectRoot.Visible = false
		UIController._RefreshLobbyContent()
		return
	end

	-- Update HUD
	hudWaveLbl.Text = if st.IsEndless
		then ("INFINITO — OLEADA " .. tostring(st.Wave))
		else string.format("OLEADA %d / %d", math.max(1, st.Wave), st.TotalWaves)
	hudEnemiesLbl.Text = "Enemigos: " .. tostring(st.EnemiesRemaining or 0)

	local isPrep = (st.State == GameConfig.STATES.Preparation or st.State == GameConfig.STATES.Intermission)
	hudTimerLbl.Text = if isPrep then ("PREP: " .. tostring(st.TimeRemaining) .. "s") else string.upper(st.State)
	hudReadyBtn.Visible = isPrep

	local ratio = math.clamp((st.CoreHp or 0) / math.max(1, st.MaxCoreHp or 20), 0, 1)
	hudCoreFill.Size = UDim2.fromScale(ratio, 1)
	hudCoreLbl.Text = string.format("NUCLEO: %d / %d", st.CoreHp or 0, st.MaxCoreHp or 20)

	-- Next wave preview
	if type(st.NextWavePreview) == "table" and #st.NextWavePreview > 0 then
		local parts = {}
		for _, item in ipairs(st.NextWavePreview) do
			table.insert(parts, tostring(item.Count) .. "x " .. tostring(item.Type))
		end
		hudNextWaveLbl.Text = "Siguiente: " .. table.concat(parts, " | ")
	else
		hudNextWaveLbl.Text = ""
	end

	-- Party & self HP/Gold
	hudTeamContainer:ClearAllChildren()
	local yOff = 0
	for _, member in ipairs(st.Party or {}) do
		if member.UserId == localPlayer.UserId then
			hudGoldLbl.Text = "ORO: " .. tostring(member.Gold or 0)
			local hpR = math.clamp((member.Hp or 0) / math.max(1, member.MaxHp or 120), 0, 1)
			hudHpFill.Size = UDim2.fromScale(hpR, 1)
			hudHpLbl.Text = if member.IsDowned then "DERRIBADO! Esperando reanimacion..." else string.format("VIDA: %d / %d", member.Hp or 0, member.MaxHp or 120)
		end
		local row = makeLabel(hudTeamContainer, string.format("%s: %d HP%s", member.Name, member.Hp or 0, if member.IsDowned then " [CAIDO]" else ""), UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 0, yOff), 11, if member.IsDowned then COL_CRIMSON else COL_MUTED)
		row.Parent = hudTeamContainer
		yOff += 14
	end
end

function UIController.UpdateGold(goldMap: { [number]: number })
	local myGold = goldMap[localPlayer.UserId]
	if myGold ~= nil then
		hudGoldLbl.Text = "ORO: " .. tostring(myGold)
	end
end

return UIController

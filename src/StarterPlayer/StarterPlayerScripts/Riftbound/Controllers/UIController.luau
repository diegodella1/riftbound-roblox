--!strict
-- Riftbound v1.4: Commercial-Grade Dark-Fantasy UI Controller
-- Crystal-clear hierarchy, zero CoreGui/Chat overlap, UIGradient polish, active tab highlight,
-- loadout summary strip, stat bars, contextual objective bar, animated wave banner & hitmarker.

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
local lobbyBackdrop: Frame
local lobbyRoot: Frame
local hudRoot: Frame
local resultsRoot: Frame
local extractRoot: Frame
local inspectRoot: Frame
local touchRoot: Frame
local toastLabel: TextLabel
local comboLabel: TextLabel
local waveBanner: TextLabel
local achToastFrame: Frame
local hitmarkerFrame: Frame
local controlsHintLbl: TextLabel

-- Cached state
local profile: any = nil
local matchState: any = nil
local activeLobbyTab = "Play"
local activeBuildTrapId: string? = nil
local activeWeaponSlot = 1
local lastAnnouncedWave = 0

-- Callbacks to ClientMain
UIController.OnSelectTrapSlot = nil :: ((slotIdx: number) -> ())?
UIController.OnSelectWeaponSlot = nil :: ((slotIdx: number) -> ())?
UIController.OnTouchAttack = nil :: ((secondary: boolean) -> ())?
UIController.OnTouchDash = nil :: (() -> ())?
UIController.OnSettingsChanged = nil :: ((settings: any) -> ())?

-- Palette (Dark Fantasy Obsidian + Runic Gold & Cyan)
local COL_BG = Color3.fromRGB(15, 14, 24)
local COL_PANEL = Color3.fromRGB(24, 22, 38)
local COL_CARD = Color3.fromRGB(34, 31, 52)
local COL_BORDER = Color3.fromRGB(84, 76, 118)
local COL_GOLD = Color3.fromRGB(248, 202, 88)
local COL_CYAN = Color3.fromRGB(95, 220, 255)
local COL_CRIMSON = Color3.fromRGB(230, 72, 86)
local COL_GREEN = Color3.fromRGB(72, 205, 130)
local COL_TEXT = Color3.fromRGB(246, 244, 255)
local COL_MUTED = Color3.fromRGB(168, 164, 192)

local function styleFrame(f: GuiObject, bg: Color3, cornerRadius: number?, strokeCol: Color3?, strokeThick: number?)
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
		s.Thickness = strokeThick or 1.5
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = f
	end
end

local function addGradient(parent: GuiObject, topCol: Color3, botCol: Color3, rotation: number?)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(topCol, botCol)
	g.Rotation = rotation or 90
	g.Parent = parent
end

local function addPadding(parent: GuiObject, px: number, py: number)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, px)
	p.PaddingRight = UDim.new(0, px)
	p.PaddingTop = UDim.new(0, py)
	p.PaddingBottom = UDim.new(0, py)
	p.Parent = parent
end

local function clampText(lbl: GuiObject, minSize: number, maxSize: number)
	local c = Instance.new("UITextSizeConstraint")
	c.MinTextSize = minSize
	c.MaxTextSize = maxSize
	c.Parent = lbl
end

local function makeBtn(parent: Instance, text: string, size: UDim2, pos: UDim2, bg: Color3, onClick: () -> (), maxFont: number?): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.Text = text
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.TextColor3 = COL_TEXT
	b.AutoButtonColor = true
	styleFrame(b, bg, 8, COL_BORDER, 1.4)
	addPadding(b, 8, 4)
	clampText(b, 10, maxFont or 15)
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

local function makePill(parent: Instance, text: string, pos: UDim2, bg: Color3, textCol: Color3?)
	local pill = Instance.new("TextLabel")
	pill.Size = UDim2.new(0, 74, 0, 18)
	pill.Position = pos
	pill.Font = Enum.Font.GothamBlack
	pill.TextSize = 10
	pill.Text = string.upper(text)
	pill.TextColor3 = textCol or COL_BG
	styleFrame(pill, bg, 5)
	pill.Parent = parent
	return pill
end

local function makeStatBar(parent: Instance, label: string, ratio: number, pos: UDim2, width: number, fillCol: Color3)
	makeLabel(parent, label, UDim2.new(0, width, 0, 13), pos, 10, COL_MUTED)
	local track = Instance.new("Frame")
	track.Size = UDim2.new(0, width, 0, 6)
	track.Position = pos + UDim2.new(0, 0, 0, 14)
	styleFrame(track, COL_BG, 3)
	track.Parent = parent
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(math.clamp(ratio, 0.05, 1), 1)
	styleFrame(fill, fillCol, 3)
	fill.Parent = track
end

-- Dynamic refs
local hudWaveLbl: TextLabel
local hudTimerLbl: TextLabel
local hudCoreFill: Frame
local hudCoreLbl: TextLabel
local hudEnemiesLbl: TextLabel
local hudGoldLbl: TextLabel
local hudHpFill: Frame
local hudHpLbl: TextLabel
local hudReadyBtn: TextButton
local hudObjectiveLbl: TextLabel
local hudWeaponBtns: { TextButton } = {}
local hudTrapBtns: { TextButton } = {}
local hudTeamContainer: Frame
local lobbyContent: ScrollingFrame
local lobbyCoinsLbl: TextLabel
local lobbyPersistenceLbl: TextLabel
local tabButtons: { [string]: TextButton } = {}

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

	local function updatePreferredInput()
		local pref = UserInputService.PreferredInput
		local isTouch = (pref == Enum.PreferredInput.Touch)
		touchRoot.Visible = isTouch and hudRoot.Visible
		controlsHintLbl.Visible = (not isTouch) and hudRoot.Visible
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updatePreferredInput)
	updatePreferredInput()
end

function UIController._BuildOverlays()
	toastLabel = Instance.new("TextLabel")
	toastLabel.AnchorPoint = Vector2.new(0.5, 0)
	toastLabel.Size = UDim2.new(0.86, 0, 0, 34)
	toastLabel.Position = UDim2.new(0.5, 0, 0, 108)
	toastLabel.Font = Enum.Font.GothamBold
	toastLabel.TextScaled = true
	toastLabel.TextColor3 = COL_TEXT
	toastLabel.Visible = false
	styleFrame(toastLabel, COL_PANEL, 8, COL_GOLD, 1.5)
	addPadding(toastLabel, 12, 4)
	clampText(toastLabel, 11, 14)
	local tCap = Instance.new("UISizeConstraint")
	tCap.MaxSize = Vector2.new(440, 34)
	tCap.Parent = toastLabel
	toastLabel.Parent = screenGui

	comboLabel = Instance.new("TextLabel")
	comboLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	comboLabel.Size = UDim2.new(0.85, 0, 0, 42)
	comboLabel.Position = UDim2.new(0.5, 0, 0.25, 0)
	comboLabel.BackgroundTransparency = 1
	comboLabel.Font = Enum.Font.GothamBlack
	comboLabel.TextScaled = true
	comboLabel.TextStrokeTransparency = 0.15
	comboLabel.Visible = false
	clampText(comboLabel, 16, 28)
	comboLabel.Parent = screenGui

	waveBanner = Instance.new("TextLabel")
	waveBanner.AnchorPoint = Vector2.new(0.5, 0.5)
	waveBanner.Size = UDim2.new(0.80, 0, 0, 52)
	waveBanner.Position = UDim2.new(0.5, 0, 0.34, 0)
	waveBanner.Font = Enum.Font.GothamBlack
	waveBanner.TextScaled = true
	waveBanner.TextColor3 = COL_GOLD
	waveBanner.TextStrokeTransparency = 0.15
	waveBanner.Visible = false
	styleFrame(waveBanner, COL_BG, 10, COL_GOLD, 2)
	waveBanner.BackgroundTransparency = 0.18
	addPadding(waveBanner, 16, 6)
	clampText(waveBanner, 16, 26)
	local wCap = Instance.new("UISizeConstraint")
	wCap.MaxSize = Vector2.new(520, 52)
	wCap.Parent = waveBanner
	waveBanner.Parent = screenGui

	achToastFrame = Instance.new("Frame")
	achToastFrame.AnchorPoint = Vector2.new(1, 0)
	achToastFrame.Size = UDim2.new(0, 300, 0, 68)
	achToastFrame.Position = UDim2.new(1, -14, 0, 14)
	achToastFrame.Visible = false
	styleFrame(achToastFrame, COL_PANEL, 10, COL_GOLD, 2)
	achToastFrame.Parent = screenGui
	makeLabel(achToastFrame, "LOGRO DESBLOQUEADO", UDim2.new(1, -20, 0, 18), UDim2.new(0, 12, 0, 6), 10, COL_GOLD)
	local title = makeLabel(achToastFrame, "", UDim2.new(1, -20, 0, 20), UDim2.new(0, 12, 0, 24), 14, COL_TEXT)
	title.Name = "AchName"
	local sub = makeLabel(achToastFrame, "", UDim2.new(1, -20, 0, 16), UDim2.new(0, 12, 0, 46), 11, COL_MUTED)
	sub.Name = "AchSub"
end

function UIController.ShowToast(ok: boolean, msg: string)
	toastLabel.Text = msg
	toastLabel.TextColor3 = if ok then COL_GREEN else COL_CRIMSON
	toastLabel.Visible = true
	task.delay(2.5, function()
		if toastLabel.Text == msg then
			toastLabel.Visible = false
		end
	end)
end

function UIController.ShowComboBanner(text: string, color: Color3)
	comboLabel.Text = text
	comboLabel.TextColor3 = color
	comboLabel.Visible = true
	task.delay(1.9, function()
		if comboLabel.Text == text then
			comboLabel.Visible = false
		end
	end)
end

function UIController.ShowWaveBanner(text: string, color: Color3?)
	waveBanner.Text = text
	waveBanner.TextColor3 = color or COL_GOLD
	waveBanner.Visible = true
	waveBanner.Position = UDim2.new(0.5, 0, 0.30, 0)
	TweenService:Create(waveBanner, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0.34, 0) }):Play()
	task.delay(2.4, function()
		if waveBanner.Text == text then
			waveBanner.Visible = false
		end
	end)
end

function UIController.FlashHitmarker(isCrit: boolean)
	if not hitmarkerFrame then return end
	local col = if isCrit then COL_GOLD else Color3.fromRGB(255, 255, 255)
	for _, ch in ipairs(hitmarkerFrame:GetChildren()) do
		if ch:IsA("Frame") then
			ch.BackgroundColor3 = col
		end
	end
	hitmarkerFrame.Visible = true
	task.delay(0.11, function()
		if hitmarkerFrame then
			hitmarkerFrame.Visible = false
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
	lobbyBackdrop = Instance.new("Frame")
	lobbyBackdrop.Name = "LobbyBackdrop"
	lobbyBackdrop.Size = UDim2.fromScale(1, 1)
	lobbyBackdrop.BackgroundColor3 = Color3.fromRGB(8, 7, 14)
	lobbyBackdrop.BackgroundTransparency = 0.55
	lobbyBackdrop.BorderSizePixel = 0
	lobbyBackdrop.Parent = screenGui

	-- Centered Lobby war-room card positioned safely below Roblox's top CoreGui/Chat area!
	lobbyRoot = Instance.new("Frame")
	lobbyRoot.Name = "LobbyRoot"
	lobbyRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	lobbyRoot.Size = UDim2.new(0.92, 0, 0.78, 0)
	lobbyRoot.Position = UDim2.new(0.5, 0, 0.54, 0)
	styleFrame(lobbyRoot, COL_BG, 14, COL_BORDER, 1.8)
	lobbyRoot.BackgroundTransparency = 0.04
	lobbyRoot.ClipsDescendants = true
	lobbyRoot.Parent = lobbyBackdrop

	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize = Vector2.new(880, 560)
	cap.Parent = lobbyRoot

	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 52)
	styleFrame(header, COL_PANEL, 12, COL_BORDER, 1)
	addGradient(header, Color3.fromRGB(36, 30, 58), Color3.fromRGB(20, 18, 32), 90)
	header.Parent = lobbyRoot

	local titleLbl = makeLabel(header, "RIFTBOUND · 99 NOCHES", UDim2.new(0.55, 0, 0, 28), UDim2.new(0, 14, 0, 4), 22, COL_GOLD)
	titleLbl.Font = Enum.Font.GothamBlack
	titleLbl.TextScaled = true
	clampText(titleLbl, 14, 24)

	lobbyCoinsLbl = makeLabel(header, "Monedas: 0", UDim2.new(0.48, -14, 0, 24), UDim2.new(0.5, 0, 0, 4), 15, COL_GOLD, Enum.TextXAlignment.Right)
	lobbyCoinsLbl.TextScaled = true
	clampText(lobbyCoinsLbl, 12, 17)

	lobbyPersistenceLbl = makeLabel(header, "", UDim2.new(1, -28, 0, 15), UDim2.new(0, 14, 0, 33), 10, COL_MUTED, Enum.TextXAlignment.Left)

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
	tabButtons = {}
	for _, t in ipairs(tabs) do
		local tb = makeBtn(tabBar, t.Label, UDim2.new(0.158, 0, 1, 0), UDim2.new(), COL_CARD, function()
			activeLobbyTab = t.Id
			UIController._RefreshLobbyContent()
		end, 13)
		tabButtons[t.Id] = tb
	end

	lobbyContent = Instance.new("ScrollingFrame")
	lobbyContent.Size = UDim2.new(1, -24, 1, -104)
	lobbyContent.Position = UDim2.new(0, 12, 0, 98)
	lobbyContent.BackgroundTransparency = 1
	lobbyContent.BorderSizePixel = 0
	lobbyContent.AutomaticCanvasSize = Enum.AutomaticSize.Y
	lobbyContent.CanvasSize = UDim2.new(0, 0, 0, 0)
	lobbyContent.ScrollBarThickness = 5
	lobbyContent.ScrollBarImageColor3 = COL_GOLD
	lobbyContent.Parent = lobbyRoot
end

function UIController._RefreshLobbyContent()
	lobbyContent:ClearAllChildren()
	if not profile or not matchState then return end

	for tid, btn in pairs(tabButtons) do
		local active = (tid == activeLobbyTab)
		btn.BackgroundColor3 = if active then Color3.fromRGB(58, 50, 92) else COL_CARD
		btn.TextColor3 = if active then COL_GOLD else COL_TEXT
		local st = btn:FindFirstChildOfClass("UIStroke")
		if st then
			st.Color = if active then COL_GOLD else COL_BORDER
		end
	end

	lobbyCoinsLbl.Text = "Monedas: " .. tostring(profile.Coins or 0)
	lobbyPersistenceLbl.Text = if matchState.PersistenceValidated then "Guardado Cloud: Activo" else "Modo local (Studio) — Activa API Services al publicar"

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = lobbyContent

	if activeLobbyTab == "Play" then
		-- Zero-friction 1-Click Hero CTA (enters 99 Nights Survival immediately!)
		local heroBtn = makeBtn(lobbyContent, "▶  SOBREVIVIR AHORA  (99 NOCHES)", UDim2.new(1, -8, 0, 46), UDim2.new(), Color3.fromRGB(38, 162, 92), function()
			RequestAction:FireServer("QuickSurvive", {})
		end, 18)
		heroBtn.LayoutOrder = 1
		local hStroke = heroBtn:FindFirstChildOfClass("UIStroke")
		if hStroke then
			hStroke.Color = COL_GOLD
			hStroke.Thickness = 2
		end

		local ctrlBar = Instance.new("Frame")
		ctrlBar.LayoutOrder = 2
		ctrlBar.Size = UDim2.new(1, -8, 0, 96)
		styleFrame(ctrlBar, COL_PANEL, 10, COL_BORDER)
		ctrlBar.Parent = lobbyContent

		local isEnd = matchState.IsEndless == true
		makeBtn(ctrlBar, if isEnd then "MODO: 99 NOCHES" else "MODO: CAMPANA", UDim2.new(0.46, 0, 0, 36), UDim2.new(0.02, 0, 0, 8), if isEnd then Color3.fromRGB(110, 55, 165) else COL_CARD, function()
			RequestAction:FireServer("SelectMode", { IsEndless = not isEnd })
		end, 14)

		local startBtn = makeBtn(ctrlBar, if isEnd then "▶  INICIAR 99 NOCHES" else "▶  INICIAR CAMPANA", UDim2.new(0.48, 0, 0, 36), UDim2.new(0.50, 0, 0, 8), Color3.fromRGB(46, 140, 165), function()
			RequestAction:FireServer("StartMatch", {})
		end, 14)
		local sStroke = startBtn:FindFirstChildOfClass("UIStroke")
		if sStroke then sStroke.Color = COL_CYAN end

		local diffs = { "Normal", "Hard", "Nightmare" }
		for i, dId in ipairs(diffs) do
			local active = matchState.Difficulty == dId
			local db = makeBtn(ctrlBar, GameConfig.DIFFICULTIES[dId].Name, UDim2.new(0.31, 0, 0, 34), UDim2.new(0.02 + (i - 1) * 0.325, 0, 0, 52), if active then Color3.fromRGB(58, 96, 155) else COL_CARD, function()
				RequestAction:FireServer("SelectDifficulty", { Difficulty = dId })
			end, 14)
			local st = db:FindFirstChildOfClass("UIStroke")
			if st and active then st.Color = COL_CYAN end
		end

		-- Current Loadout Clarity Strip
		local loadBar = Instance.new("Frame")
		loadBar.LayoutOrder = 3
		loadBar.Size = UDim2.new(1, -8, 0, 48)
		styleFrame(loadBar, COL_PANEL, 10, COL_CYAN, 1.2)
		loadBar.Parent = lobbyContent

		local wNames = {}
		for _, wid in ipairs(profile.EquippedWeapons or {}) do
			local wd = WeaponsConfig.Items[wid]
			table.insert(wNames, if wd then wd.Name else wid)
		end
		local tIcons = {}
		for _, tid in ipairs(profile.EquippedTraps or {}) do
			local td = TrapsConfig.Items[tid]
			table.insert(tIcons, if td then td.IconText else tid)
		end
		makeLabel(loadBar, "EQUIPO: " .. table.concat(wNames, " + "), UDim2.new(0.72, 0, 0, 20), UDim2.new(0, 10, 0, 4), 12, COL_TEXT)
		makeLabel(loadBar, "TRAMPAS: " .. table.concat(tIcons, " · "), UDim2.new(0.72, 0, 0, 18), UDim2.new(0, 10, 0, 24), 11, COL_CYAN)
		makeBtn(loadBar, "EDITAR", UDim2.new(0.24, 0, 0, 32), UDim2.new(0.74, 0, 0, 8), COL_CARD, function()
			activeLobbyTab = "Weapons"
			UIController._RefreshLobbyContent()
		end, 12)

		-- Daily Reward + Invite Friends
		local hookBar = Instance.new("Frame")
		hookBar.LayoutOrder = 4
		hookBar.Size = UDim2.new(1, -8, 0, 44)
		styleFrame(hookBar, COL_PANEL, 10, COL_GOLD, 1.4)
		hookBar.Parent = lobbyContent

		makeBtn(hookBar, "BONO DIARIO (+80+ M)", UDim2.new(0.47, 0, 0, 32), UDim2.new(0.02, 0, 0, 6), Color3.fromRGB(168, 118, 34), function()
			RequestAction:FireServer("ClaimDailyReward", {})
		end, 13)

		makeBtn(hookBar, "INVITAR AMIGOS (+25%)", UDim2.new(0.47, 0, 0, 32), UDim2.new(0.51, 0, 0, 6), Color3.fromRGB(58, 102, 182), function()
			pcall(function()
				SocialService:PromptGameInvite(localPlayer)
			end)
			UIController.ShowToast(true, "Invita amigos para ganar +25% Monedas en escuadron!")
		end, 13)

		-- Wave Mutator Selector
		local curMutId = matchState.MutatorId or "None"
		local curMut = MutatorsConfig.Items[curMutId] or MutatorsConfig.Items.None
		local mutBar = Instance.new("Frame")
		mutBar.LayoutOrder = 5
		mutBar.Size = UDim2.new(1, -8, 0, 52)
		styleFrame(mutBar, COL_PANEL, 10, curMut.AccentColor, 1.3)
		mutBar.Parent = lobbyContent

		makeLabel(mutBar, "MUTADOR: " .. curMut.Name, UDim2.new(0.62, 0, 0, 20), UDim2.new(0, 10, 0, 4), 13, curMut.AccentColor)
		makeLabel(mutBar, curMut.Description, UDim2.new(0.64, 0, 0, 24), UDim2.new(0, 10, 0, 24), 10, COL_MUTED)
		makeBtn(mutBar, "CAMBIAR", UDim2.new(0.30, 0, 0, 32), UDim2.new(0.68, 0, 0, 10), COL_CARD, function()
			local idx = table.find(MutatorsConfig.Order, curMutId) or 1
			local nextIdx = (idx % #MutatorsConfig.Order) + 1
			RequestAction:FireServer("SelectMutator", { MutatorId = MutatorsConfig.Order[nextIdx] })
		end, 13)

		local mapHdr = makeLabel(lobbyContent, "SELECCIONAR MAPA DE CAMPANA (5 NIVELES)", UDim2.new(1, -8, 0, 20), UDim2.new(), 12, COL_MUTED)
		mapHdr.LayoutOrder = 6
		for mapIdx, mapId in ipairs(MapsConfig.Order) do
			local mDef = MapsConfig.Items[mapId]
			local prog = profile.CampaignProgress[mapId]
			local unlocked = (mDef.UnlockRequires == nil) or (profile.CampaignProgress[mDef.UnlockRequires] and profile.CampaignProgress[mDef.UnlockRequires].Completed)
			local isSel = matchState.MapId == mapId

			local card = Instance.new("Frame")
			card.LayoutOrder = 6 + mapIdx
			card.Size = UDim2.new(1, -8, 0, 106)
			styleFrame(card, if isSel then Color3.fromRGB(46, 42, 74) else COL_CARD, 10, if isSel then COL_GOLD else COL_BORDER, if isSel then 2 else 1.2)
			card.Parent = lobbyContent

			local accent = Instance.new("Frame")
			accent.Size = UDim2.new(0, 5, 1, -16)
			accent.Position = UDim2.new(0, 6, 0, 8)
			styleFrame(accent, if isSel then COL_GOLD elseif unlocked then COL_CYAN else COL_MUTED, 3)
			accent.Parent = card

			local stars = if prog then (prog.Stars or 0) else 0
			local starStr = string.rep("★", stars) .. string.rep("☆", 3 - stars)
			makeLabel(card, string.format("%d. %s   %s   (%d Oleadas)", mDef.Index, mDef.Name, starStr, mDef.WaveCount), UDim2.new(1, -28, 0, 22), UDim2.new(0, 18, 0, 8), 14, if unlocked then COL_GOLD else COL_MUTED)
			makeLabel(card, mDef.Description, UDim2.new(1, -28, 0, 32), UDim2.new(0, 18, 0, 32), 11, COL_TEXT)

			local btnText = if not unlocked then "BLOQUEADO" elseif isSel then "✓ SELECCIONADO" else "ELEGIR MAPA"
			makeBtn(card, btnText, UDim2.new(0.44, 0, 0, 30), UDim2.new(0.54, 0, 1, -36), if not unlocked then Color3.fromRGB(58, 42, 48) elseif isSel then Color3.fromRGB(46, 145, 92) else COL_PANEL, function()
				if unlocked then
					RequestAction:FireServer("SelectMap", { MapId = mapId })
				else
					UIController.ShowToast(false, "Completa el mapa anterior para desbloquearlo")
				end
			end, 13)
		end

	elseif activeLobbyTab == "Weapons" then
		makeLabel(lobbyContent, "ARSENAL (8 ARMAS) — Equipa 2 armas para tu escuadron.", UDim2.new(1, -8, 0, 22), UDim2.new(), 13, COL_CYAN)
		for _, wid in ipairs(WeaponsConfig.Order) do
			local def = WeaponsConfig.Items[wid]
			local unlocked = profile.UnlockedWeapons[wid] == true
			local eqIdx = table.find(profile.EquippedWeapons, wid)

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 114)
			styleFrame(card, COL_CARD, 10, if eqIdx then COL_GOLD else COL_BORDER, if eqIdx then 2 else 1.2)
			card.Parent = lobbyContent

			makePill(card, def.Family, UDim2.new(0, 12, 0, 8), def.AccentColor)
			makeLabel(card, def.Name, UDim2.new(0.68, 0, 0, 22), UDim2.new(0, 94, 0, 6), 15, COL_TEXT)
			makeLabel(card, def.Description, UDim2.new(1, -24, 0, 30), UDim2.new(0, 12, 0, 30), 11, COL_MUTED)

			makeStatBar(card, "DANO: " .. tostring(def.Damage), def.Damage / 70, UDim2.new(0, 12, 0, 66), 105, def.AccentColor)
			makeStatBar(card, "ALCANCE: " .. tostring(def.Range), def.Range / 120, UDim2.new(0, 128, 0, 66), 105, COL_CYAN)

			if not unlocked then
				makeBtn(card, "COMPRAR (" .. tostring(def.Price) .. " M)", UDim2.new(0.42, 0, 0, 30), UDim2.new(0.56, 0, 1, -38), Color3.fromRGB(152, 108, 34), function()
					RequestAction:FireServer("UnlockWeapon", { WeaponId = wid })
				end, 13)
			else
				makeBtn(card, if eqIdx then ("✓ EQUIPADA #" .. tostring(eqIdx)) else "EQUIPAR", UDim2.new(0.42, 0, 0, 30), UDim2.new(0.56, 0, 1, -38), if eqIdx then Color3.fromRGB(46, 145, 92) else COL_PANEL, function()
					if not eqIdx then
						local newEq = { profile.EquippedWeapons[2] or "Sword", wid }
						RequestAction:FireServer("SetEquippedWeapons", { Weapons = newEq })
					end
				end, 13)
			end
		end

	elseif activeLobbyTab == "Traps" then
		makeLabel(lobbyContent, "DEFENSAS (15 TRAMPAS) — Equipa 5 trampas para llevar a partida.", UDim2.new(1, -8, 0, 22), UDim2.new(), 13, COL_CYAN)
		for _, tid in ipairs(TrapsConfig.Order) do
			local def = TrapsConfig.Items[tid]
			local unlocked = profile.UnlockedTraps[tid] == true
			local eqIdx = table.find(profile.EquippedTraps, tid)

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 106)
			styleFrame(card, COL_CARD, 10, if eqIdx then COL_GOLD else COL_BORDER, if eqIdx then 2 else 1.2)
			card.Parent = lobbyContent

			makePill(card, def.Category, UDim2.new(0, 12, 0, 8), def.AccentColor)
			makeLabel(card, string.format("%s  (%dg)", def.Name, def.GoldCost), UDim2.new(0.68, 0, 0, 22), UDim2.new(0, 94, 0, 6), 14, COL_TEXT)
			makeLabel(card, def.Description, UDim2.new(1, -24, 0, 30), UDim2.new(0, 12, 0, 30), 11, COL_MUTED)

			local t1 = def.Tiers[1]
			makeStatBar(card, "DANO N1: " .. tostring(t1.Damage or 0), (t1.Damage or 0) / 120, UDim2.new(0, 12, 0, 64), 105, def.AccentColor)

			if not unlocked then
				makeBtn(card, "COMPRAR (" .. tostring(def.UnlockPrice) .. " M)", UDim2.new(0.42, 0, 0, 28), UDim2.new(0.56, 0, 1, -36), Color3.fromRGB(152, 108, 34), function()
					RequestAction:FireServer("UnlockTrap", { TrapId = tid })
				end, 13)
			else
				makeBtn(card, if eqIdx then ("✓ EQUIPADA #" .. tostring(eqIdx)) else "EQUIPAR", UDim2.new(0.42, 0, 0, 28), UDim2.new(0.56, 0, 1, -36), if eqIdx then Color3.fromRGB(46, 145, 92) else COL_PANEL, function()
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
				end, 13)
			end
		end

	elseif activeLobbyTab == "Achievements" then
		for _, achId in ipairs(AchievementsConfig.Order) do
			local def = AchievementsConfig.Items[achId]
			local st = profile.Achievements[achId] or { Progress = 0, Completed = false }
			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 68)
			styleFrame(card, COL_CARD, 8, if st.Completed then COL_GOLD else COL_BORDER)
			card.Parent = lobbyContent

			makeLabel(card, string.format("[%s] %s", def.Category, def.Name), UDim2.new(0.68, 0, 0, 20), UDim2.new(0, 12, 0, 6), 13, if st.Completed then COL_GOLD else COL_TEXT)
			makeLabel(card, def.Description, UDim2.new(0.68, 0, 0, 28), UDim2.new(0, 12, 0, 28), 11, COL_MUTED)
			makeLabel(card, string.format("%d/%d (+%dM)", st.Progress, def.Target, def.CoinReward), UDim2.new(0.28, -12, 0, 28), UDim2.new(0.72, 0, 0, 18), 12, if st.Completed then COL_GREEN else COL_CYAN, Enum.TextXAlignment.Right)
		end

	elseif activeLobbyTab == "Records" then
		makeLabel(lobbyContent, string.format("Bajas: %d  ·  Trampas: %d  ·  Combos: %d  ·  Reanimaciones: %d",
			profile.Stats.TotalKills or 0, profile.Stats.TrapKills or 0, profile.Stats.CombosTriggered or 0, profile.Stats.Revives or 0),
			UDim2.new(1, -8, 0, 26), UDim2.new(), 13, COL_GOLD)

		local titleBox = Instance.new("Frame")
		titleBox.Size = UDim2.new(1, -8, 0, 68)
		styleFrame(titleBox, COL_PANEL, 10, COL_GOLD)
		titleBox.Parent = lobbyContent
		makeLabel(titleBox, "TITULO EQUIPADO: [" .. tostring(profile.EquippedTitle or "Novato") .. "]", UDim2.new(1, -20, 0, 20), UDim2.new(0, 10, 0, 6), 13, COL_GOLD)
		local tRow = Instance.new("Frame")
		tRow.Size = UDim2.new(1, -20, 0, 30)
		tRow.Position = UDim2.new(0, 10, 0, 30)
		tRow.BackgroundTransparency = 1
		tRow.Parent = titleBox
		local tLayout = Instance.new("UIListLayout")
		tLayout.FillDirection = Enum.FillDirection.Horizontal
		tLayout.Padding = UDim.new(0, 6)
		tLayout.Parent = tRow
		for _, titleName in ipairs(profile.Titles or { "Novato" }) do
			local active = profile.EquippedTitle == titleName
			makeBtn(tRow, titleName, UDim2.new(0, 105, 1, 0), UDim2.new(), if active then Color3.fromRGB(46, 145, 92) else COL_CARD, function()
				RequestAction:FireServer("EquipTitle", { Title = titleName })
			end, 12)
		end

		local anyRec = false
		for k, v in pairs(profile.Records) do
			anyRec = true
			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 40)
			styleFrame(card, COL_CARD, 8, COL_BORDER)
			card.Parent = lobbyContent
			makeLabel(card, k .. "  →  Oleada maxima: " .. tostring(v), UDim2.new(1, -24, 1, 0), UDim2.new(0, 12, 0, 0), 13, COL_TEXT)
		end
		if not anyRec then
			makeLabel(lobbyContent, "Completa los 5 mapas de campana para desbloquear el Modo Infinito y registrar records.", UDim2.new(1, -8, 0, 30), UDim2.new(), 12, COL_MUTED)
		end

	elseif activeLobbyTab == "Settings" then
		local set = profile.Settings or GameConfig.DEFAULT_SETTINGS
		local function addToggle(labelText: string, key: string, val: boolean)
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 50)
			styleFrame(row, COL_CARD, 8, COL_BORDER)
			row.Parent = lobbyContent
			makeLabel(row, labelText, UDim2.new(0.62, 0, 1, 0), UDim2.new(0, 14, 0, 0), 13, COL_TEXT)
			makeBtn(row, if val then "ACTIVADO" else "DESACTIVADO", UDim2.new(0.32, 0, 0, 32), UDim2.new(0.66, 0, 0, 9), if val then Color3.fromRGB(46, 145, 92) else Color3.fromRGB(130, 48, 56), function()
				local patch = {}
				patch[key] = not val
				RequestAction:FireServer("UpdateSettings", { Settings = patch })
			end, 12)
		end
		addToggle("Sacudida de Camara (Camera Shake)", "CameraShake", set.CameraShake ~= false)
		addToggle("Reducir Movimiento (Accesibilidad)", "ReduceMotion", set.ReduceMotion == true)

		local qRow = Instance.new("Frame")
		qRow.Size = UDim2.new(1, -8, 0, 50)
		styleFrame(qRow, COL_CARD, 8, COL_BORDER)
		qRow.Parent = lobbyContent
		makeLabel(qRow, "Calidad VFX: " .. tostring(set.VFXQuality or "High"), UDim2.new(0.42, 0, 1, 0), UDim2.new(0, 14, 0, 0), 13, COL_TEXT)
		for i, q in ipairs({ "Low", "Medium", "High" }) do
			makeBtn(qRow, q, UDim2.new(0.17, 0, 0, 32), UDim2.new(0.45 + (i - 1) * 0.18, 0, 0, 9), if set.VFXQuality == q then Color3.fromRGB(58, 118, 165) else COL_PANEL, function()
				RequestAction:FireServer("UpdateSettings", { Settings = { VFXQuality = q } })
			end, 12)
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

	-- Centered Top Status Bar (positioned cleanly below CoreGui/Chat top area!)
	local topBar = Instance.new("Frame")
	topBar.AnchorPoint = Vector2.new(0.5, 0)
	topBar.Size = UDim2.new(0.94, 0, 0, 64)
	topBar.Position = UDim2.new(0.5, 0, 0, 8)
	styleFrame(topBar, COL_BG, 10, COL_BORDER, 1.5)
	topBar.BackgroundTransparency = 0.1
	topBar.Parent = hudRoot
	local topCap = Instance.new("UISizeConstraint")
	topCap.MaxSize = Vector2.new(600, 64)
	topCap.Parent = topBar

	hudWaveLbl = makeLabel(topBar, "OLEADA 1/6", UDim2.new(0.27, 0, 0, 20), UDim2.new(0.02, 0, 0, 4), 13, COL_GOLD)
	hudWaveLbl.TextScaled = true; clampText(hudWaveLbl, 10, 14)
	hudEnemiesLbl = makeLabel(topBar, "Enem: 0", UDim2.new(0.22, 0, 0, 20), UDim2.new(0.30, 0, 0, 4), 13, COL_TEXT, Enum.TextXAlignment.Center)
	hudEnemiesLbl.TextScaled = true; clampText(hudEnemiesLbl, 10, 14)
	hudGoldLbl = makeLabel(topBar, "ORO: 800", UDim2.new(0.22, 0, 0, 20), UDim2.new(0.53, 0, 0, 4), 13, COL_GOLD, Enum.TextXAlignment.Center)
	hudGoldLbl.TextScaled = true; clampText(hudGoldLbl, 10, 14)
	hudTimerLbl = makeLabel(topBar, "PREP: 45s", UDim2.new(0.22, 0, 0, 20), UDim2.new(0.76, 0, 0, 4), 13, COL_CYAN, Enum.TextXAlignment.Right)
	hudTimerLbl.TextScaled = true; clampText(hudTimerLbl, 10, 14)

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

	hudObjectiveLbl = makeLabel(topBar, "PREPARA DEFENSAS: [1-5] Trampas | [G] Listo", UDim2.new(0.96, 0, 0, 15), UDim2.new(0.02, 0, 0, 46), 11, COL_MUTED, Enum.TextXAlignment.Center)
	hudObjectiveLbl.TextScaled = true; clampText(hudObjectiveLbl, 9, 12)

	-- Slim Centered Utility Row
	local utilRow = Instance.new("Frame")
	utilRow.AnchorPoint = Vector2.new(0.5, 0)
	utilRow.Size = UDim2.new(0.94, 0, 0, 26)
	utilRow.Position = UDim2.new(0.5, 0, 0, 76)
	utilRow.BackgroundTransparency = 1
	utilRow.Parent = hudRoot
	local uCap = Instance.new("UISizeConstraint")
	uCap.MaxSize = Vector2.new(540, 26)
	uCap.Parent = utilRow

	local utilLayout = Instance.new("UIListLayout")
	utilLayout.FillDirection = Enum.FillDirection.Horizontal
	utilLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	utilLayout.Padding = UDim.new(0, 6)
	utilLayout.Parent = utilRow

	hudReadyBtn = makeBtn(utilRow, "▶ LISTO [G]", UDim2.new(0.27, 0, 1, 0), UDim2.new(), Color3.fromRGB(46, 155, 92), function()
		RequestAction:FireServer("ToggleReady", {})
	end, 12)
	hudReadyBtn.Visible = false

	makeBtn(utilRow, "PELIGRO [Z]", UDim2.new(0.22, 0, 1, 0), UDim2.new(), Color3.fromRGB(152, 48, 56), function()
		local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then RequestAction:FireServer("Ping", { Kind = "Danger", Position = hrp.Position }) end
	end, 11)

	makeBtn(utilRow, "AYUDA [X]", UDim2.new(0.22, 0, 1, 0), UDim2.new(), Color3.fromRGB(48, 102, 152), function()
		local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then RequestAction:FireServer("Ping", { Kind = "Help", Position = hrp.Position }) end
	end, 11)

	makeBtn(utilRow, "LOBBY", UDim2.new(0.20, 0, 1, 0), UDim2.new(), COL_CARD, function()
		RequestAction:FireServer("ReturnLobby", {})
	end, 11)

	hudTeamContainer = Instance.new("Frame")
	hudTeamContainer.Size = UDim2.new(0, 180, 0, 60)
	hudTeamContainer.Position = UDim2.new(0.02, 0, 0, 108)
	hudTeamContainer.BackgroundTransparency = 1
	hudTeamContainer.Parent = hudRoot

	controlsHintLbl = makeLabel(hudRoot, "[Click] Atacar · [Click Der] Habilidad · [Q] Arma · [1-5] Trampas · [F] Mejorar · [C] Dash · [V] Emote",
		UDim2.new(0.94, 0, 0, 16), UDim2.new(0.5, 0, 1, -128), 11, COL_MUTED, Enum.TextXAlignment.Center)
	controlsHintLbl.AnchorPoint = Vector2.new(0.5, 0)
	controlsHintLbl.TextScaled = true; clampText(controlsHintLbl, 9, 12)

	-- Centered Responsive Bottom Dock
	local bottomDock = Instance.new("Frame")
	bottomDock.AnchorPoint = Vector2.new(0.5, 1)
	bottomDock.Size = UDim2.new(0.94, 0, 0, 104)
	bottomDock.Position = UDim2.new(0.5, 0, 1, -6)
	styleFrame(bottomDock, COL_BG, 10, COL_BORDER, 1.5)
	bottomDock.BackgroundTransparency = 0.1
	bottomDock.Parent = hudRoot
	local bCap = Instance.new("UISizeConstraint")
	bCap.MaxSize = Vector2.new(600, 104)
	bCap.Parent = bottomDock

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
	hudHpLbl.TextScaled = true; clampText(hudHpLbl, 10, 13)

	hudWeaponBtns = {}
	for i = 1, 2 do
		local wb = makeBtn(bottomDock, "ARMA " .. i, UDim2.new(0.28, 0, 0, 26), UDim2.new(0.40 + (i - 1) * 0.30, 0, 0, 8), COL_CARD, function()
			if UIController.OnSelectWeaponSlot then UIController.OnSelectWeaponSlot(i) end
		end, 12)
		hudWeaponBtns[i] = wb
	end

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
		end, 12)
		tb.TextWrapped = true
		hudTrapBtns[i] = tb
	end

	local cross = Instance.new("Frame")
	cross.AnchorPoint = Vector2.new(0.5, 0.5)
	cross.Size = UDim2.new(0, 6, 0, 6)
	cross.Position = UDim2.fromScale(0.5, 0.5)
	styleFrame(cross, Color3.fromRGB(255, 255, 255), 3, COL_BG, 1)
	cross.Parent = hudRoot

	hitmarkerFrame = Instance.new("Frame")
	hitmarkerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	hitmarkerFrame.Size = UDim2.new(0, 22, 0, 22)
	hitmarkerFrame.Position = UDim2.fromScale(0.5, 0.5)
	hitmarkerFrame.BackgroundTransparency = 1
	hitmarkerFrame.Visible = false
	hitmarkerFrame.Parent = hudRoot
	for _, rot in ipairs({ 45, -45 }) do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Size = UDim2.new(0, 18, 0, 2)
		bar.Position = UDim2.fromScale(0.5, 0.5)
		bar.Rotation = rot
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		bar.Parent = hitmarkerFrame
	end
end

function UIController._BuildResults()
	resultsRoot = Instance.new("Frame")
	resultsRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	resultsRoot.Size = UDim2.new(0.92, 0, 0, 410)
	resultsRoot.Position = UDim2.fromScale(0.5, 0.5)
	styleFrame(resultsRoot, COL_BG, 14, COL_GOLD, 2)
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

	local starText = if vic and not data.IsEndless
		then (string.rep("★", data.Stars or 0) .. string.rep("☆", 3 - (data.Stars or 0)) .. "  ·  " .. tostring(data.NightsSurvived or data.WaveReached or 0) .. " Noches")
		else ("Noches Sobrevividas: " .. tostring(data.NightsSurvived or 0) .. " (Noche " .. tostring(data.WaveReached or 0) .. ")")
	makeLabel(resultsRoot, starText .. "  ·  +" .. tostring(data.CoinsEarned or 0) .. " Monedas", UDim2.new(1, -24, 0, 26), UDim2.new(0, 12, 0, 80), 16, COL_GOLD, Enum.TextXAlignment.Center)
	makeLabel(resultsRoot, string.format("Dano: %d  ·  Bajas: %d  ·  Trampas: %d", data.Damage or 0, data.Kills or 0, data.TrapKills or 0), UDim2.new(1, -24, 0, 22), UDim2.new(0, 12, 0, 110), 13, COL_TEXT, Enum.TextXAlignment.Center)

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
			local aLbl = makeLabel(mc, cardData.Award or "MVP", UDim2.new(1, -8, 0, 22), UDim2.new(0, 4, 0, 6), 11, COL_GOLD, Enum.TextXAlignment.Center)
			aLbl.TextScaled = true; clampText(aLbl, 9, 12)
			local pLbl = makeLabel(mc, cardData.Player or "-", UDim2.new(1, -8, 0, 24), UDim2.new(0, 4, 0, 32), 13, COL_TEXT, Enum.TextXAlignment.Center)
			pLbl.TextScaled = true; clampText(pLbl, 10, 14)
			local vLbl = makeLabel(mc, cardData.Value or "", UDim2.new(1, -8, 0, 20), UDim2.new(0, 4, 0, 62), 11, COL_CYAN, Enum.TextXAlignment.Center)
			vLbl.TextScaled = true; clampText(vLbl, 9, 12)
		end
	end

	if data.EndlessUnlocked then
		makeLabel(resultsRoot, "MODO INFINITO DESBLOQUEADO!", UDim2.new(1, -24, 0, 24), UDim2.new(0, 12, 0, 272), 14, COL_GREEN, Enum.TextXAlignment.Center)
	end

	makeBtn(resultsRoot, "REINTENTAR", UDim2.new(0.44, 0, 0, 42), UDim2.new(0.04, 0, 1, -56), Color3.fromRGB(46, 155, 92), function()
		resultsRoot.Visible = false
		RequestAction:FireServer("RetryMatch", {})
	end, 14)
	makeBtn(resultsRoot, "VOLVER AL LOBBY", UDim2.new(0.44, 0, 0, 42), UDim2.new(0.52, 0, 1, -56), COL_CARD, function()
		resultsRoot.Visible = false
		RequestAction:FireServer("ReturnLobby", {})
	end, 14)

	resultsRoot.Visible = true
end

function UIController._BuildExtractModal()
	extractRoot = Instance.new("Frame")
	extractRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	extractRoot.Size = UDim2.new(0.88, 0, 0, 190)
	extractRoot.Position = UDim2.fromScale(0.5, 0.42)
	styleFrame(extractRoot, COL_BG, 12, COL_GOLD, 2)
	extractRoot.Visible = false
	extractRoot.Parent = screenGui
	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize = Vector2.new(420, 190)
	cap.Parent = extractRoot

	makeLabel(extractRoot, "HITO DE 99 NOCHES ALCANZADO!", UDim2.new(1, 0, 0, 30), UDim2.new(0, 0, 0, 12), 18, COL_GOLD, Enum.TextXAlignment.Center)
	makeLabel(extractRoot, "Monedas permanentes aseguradas. Quieres retirarte con el botin o enfrentar la siguiente noche?", UDim2.new(1, -28, 0, 46), UDim2.new(0, 14, 0, 48), 13, COL_TEXT, Enum.TextXAlignment.Center)
	makeBtn(extractRoot, "CONTINUAR", UDim2.new(0.44, 0, 0, 40), UDim2.new(0.04, 0, 1, -54), Color3.fromRGB(46, 155, 92), function()
		RequestAction:FireServer("VoteExtract", { Extract = false })
		extractRoot.Visible = false
	end, 14)
	makeBtn(extractRoot, "RETIRARSE", UDim2.new(0.44, 0, 0, 40), UDim2.new(0.52, 0, 1, -54), Color3.fromRGB(165, 62, 62), function()
		RequestAction:FireServer("VoteExtract", { Extract = true })
		extractRoot.Visible = false
	end, 14)
end

function UIController._BuildInspectModal()
	inspectRoot = Instance.new("Frame")
	inspectRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	inspectRoot.Size = UDim2.new(0.85, 0, 0, 180)
	inspectRoot.Position = UDim2.fromScale(0.5, 0.56)
	styleFrame(inspectRoot, COL_BG, 10, COL_CYAN, 1.8)
	inspectRoot.Visible = false
	inspectRoot.Parent = screenGui
	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize = Vector2.new(320, 180)
	cap.Parent = inspectRoot
end

function UIController.ShowTrapInspect(info: any)
	inspectRoot:ClearAllChildren()
	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize = Vector2.new(320, 180)
	cap.Parent = inspectRoot

	local def = TrapsConfig.Items[info.TrapType]
	if not def then return end
	local tier = info.Tier or 1
	local isOwner = info.OwnerUserId == localPlayer.UserId

	makeLabel(inspectRoot, string.format("%s (Nivel %d / 3)", def.Name, tier), UDim2.new(1, -24, 0, 24), UDim2.new(0, 12, 0, 10), 15, def.AccentColor)
	makeLabel(inspectRoot, "Propietario: " .. tostring(info.OwnerName or "Jugador"), UDim2.new(1, -24, 0, 18), UDim2.new(0, 12, 0, 36), 11, COL_MUTED)
	local tCfg = def.Tiers[tier]
	makeLabel(inspectRoot, string.format("Dano: %d  ·  Cooldown: %.1fs", tCfg.Damage or 0, tCfg.Cooldown or 1), UDim2.new(1, -24, 0, 20), UDim2.new(0, 12, 0, 58), 13, COL_TEXT)

	if isOwner then
		local nextTier = def.Tiers[tier + 1]
		if nextTier then
			makeBtn(inspectRoot, "MEJORAR (" .. tostring(nextTier.Cost) .. "g)", UDim2.new(0.45, 0, 0, 34), UDim2.new(0.04, 0, 1, -84), Color3.fromRGB(46, 155, 92), function()
				RequestAction:FireServer("UpgradeTrap", { TrapInstanceId = info.InstanceId })
				inspectRoot.Visible = false
			end, 12)
		end
		makeBtn(inspectRoot, "VENDER", UDim2.new(0.45, 0, 0, 34), UDim2.new(0.51, 0, 1, -84), Color3.fromRGB(165, 62, 62), function()
			RequestAction:FireServer("SellTrap", { TrapInstanceId = info.InstanceId })
			inspectRoot.Visible = false
		end, 12)
	end
	makeBtn(inspectRoot, "CERRAR", UDim2.new(0.92, 0, 0, 30), UDim2.new(0.04, 0, 1, -40), COL_CARD, function()
		inspectRoot.Visible = false
	end, 12)
	inspectRoot.Visible = true
end

function UIController._BuildTouchControls()
	touchRoot = Instance.new("Frame")
	touchRoot.Size = UDim2.new(0, 180, 0, 180)
	touchRoot.Position = UDim2.new(1, -192, 1, -300)
	touchRoot.BackgroundTransparency = 1
	touchRoot.Visible = false
	touchRoot.Parent = screenGui

	makeBtn(touchRoot, "ATACAR", UDim2.new(0, 80, 0, 80), UDim2.new(1, -82, 1, -82), Color3.fromRGB(185, 62, 62), function()
		if UIController.OnTouchAttack then UIController.OnTouchAttack(false) end
	end, 13)
	makeBtn(touchRoot, "HAB", UDim2.new(0, 66, 0, 66), UDim2.new(0, 10, 1, -72), Color3.fromRGB(64, 114, 185), function()
		if UIController.OnTouchAttack then UIController.OnTouchAttack(true) end
	end, 12)
	makeBtn(touchRoot, "DASH", UDim2.new(0, 66, 0, 66), UDim2.new(1, -76, 0, 12), Color3.fromRGB(58, 152, 138), function()
		if UIController.OnTouchDash then UIController.OnTouchDash() end
	end, 12)
end

function UIController.UpdateProfile(newProf: any)
	profile = newProf
	if profile and profile.Settings and UIController.OnSettingsChanged then
		UIController.OnSettingsChanged(profile.Settings)
	end
	UIController._RefreshHotbars()
	if lobbyBackdrop.Visible then
		UIController._RefreshLobbyContent()
	end
end

function UIController.SetActiveBuildTrap(trapId: string?)
	activeBuildTrapId = trapId
	UIController._RefreshHotbars()
end

function UIController.SetActiveWeaponSlot(slot: number)
	activeWeaponSlot = slot
	UIController._RefreshHotbars()
end

function UIController._RefreshHotbars()
	if not profile then return end
	for i = 1, 2 do
		local wid = profile.EquippedWeapons[i]
		local def = wid and WeaponsConfig.Items[wid]
		if def and hudWeaponBtns[i] then
			hudWeaponBtns[i].Text = string.format("[%s] %s", if i == 1 then "Q" else "2", def.Name)
			local isAct = (i == activeWeaponSlot)
			hudWeaponBtns[i].BackgroundColor3 = if isAct then Color3.fromRGB(54, 48, 86) else COL_CARD
			local st = hudWeaponBtns[i]:FindFirstChildOfClass("UIStroke")
			if st then st.Color = if isAct then COL_GOLD else COL_BORDER end
		end
	end
	for i = 1, 5 do
		local tid = profile.EquippedTraps[i]
		local def = tid and TrapsConfig.Items[tid]
		if def and hudTrapBtns[i] then
			hudTrapBtns[i].Text = string.format("[%d] %s\n%dg", i, def.IconText, def.GoldCost)
			local isAct = (activeBuildTrapId == tid)
			hudTrapBtns[i].BackgroundColor3 = if isAct then Color3.fromRGB(46, 145, 92) else COL_CARD
			local st = hudTrapBtns[i]:FindFirstChildOfClass("UIStroke")
			if st then st.Color = if isAct then COL_GOLD else COL_BORDER end
		end
	end
end

function UIController.UpdateMatchState(st: any)
	matchState = st
	local inLobby = (st.State == GameConfig.STATES.Lobby)
	lobbyBackdrop.Visible = inLobby
	hudRoot.Visible = not inLobby
	extractRoot.Visible = (st.State == GameConfig.STATES.ExtractVote)
	local isTouch = (UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	touchRoot.Visible = (not inLobby) and isTouch
	controlsHintLbl.Visible = (not inLobby) and (not isTouch)

	if inLobby then
		lastAnnouncedWave = 0
		resultsRoot.Visible = false
		inspectRoot.Visible = false
		UIController._RefreshLobbyContent()
		return
	end

	local nEv = st.ActiveNightEvent
	if st.State == GameConfig.STATES.WaveActive and st.Wave > lastAnnouncedWave then
		lastAnnouncedWave = st.Wave
		if nEv then
			UIController.ShowWaveBanner("NOCHE " .. tostring(st.Wave) .. " — " .. string.upper(nEv.Name) .. "!", nEv.AccentColor or COL_CRIMSON)
		else
			UIController.ShowWaveBanner("NOCHE " .. tostring(st.Wave) .. " — ¡SOBREVIVE HASTA EL AMANECER!", COL_GOLD)
		end
	end

	local survived = st.NightsSurvived or 0
	hudWaveLbl.Text = if st.IsEndless
		then string.format("NOCHE %d/%d", math.max(1, st.Wave), st.TotalWaves or 99)
		else string.format("NOCHE %d/%d", math.max(1, st.Wave), st.TotalWaves or 6)
	hudEnemiesLbl.Text = string.format("Enem: %d · Sobr: %d", st.EnemiesRemaining or 0, survived)

	local isPrep = (st.State == GameConfig.STATES.Preparation or st.State == GameConfig.STATES.Intermission)
	if isPrep then
		hudTimerLbl.Text = "AMANECER: " .. tostring(st.TimeRemaining) .. "s"
		hudTimerLbl.TextColor3 = COL_GOLD
	elseif nEv then
		hudTimerLbl.Text = nEv.ShortName
		hudTimerLbl.TextColor3 = nEv.AccentColor or COL_CRIMSON
	else
		hudTimerLbl.Text = "NOCHE ACTIVA"
		hudTimerLbl.TextColor3 = COL_CYAN
	end
	hudReadyBtn.Visible = isPrep

	if st.State == GameConfig.STATES.Preparation then
		hudObjectiveLbl.Text = "AMANECER: Prepara trampas [1-5] · Acercate al Nucleo para curarte · [G] Iniciar Noche"
		hudObjectiveLbl.TextColor3 = COL_CYAN
	elseif st.State == GameConfig.STATES.Intermission then
		hudObjectiveLbl.Text = "SOBREVIVISTE! Mejora trampas [F] o curarte en el Nucleo Refugio antes de la noche"
		hudObjectiveLbl.TextColor3 = COL_GOLD
	elseif nEv then
		hudObjectiveLbl.Text = "EVENTO: " .. tostring(nEv.Name) .. " — " .. tostring(nEv.Description)
		hudObjectiveLbl.TextColor3 = nEv.AccentColor or COL_CRIMSON
	else
		local nextStr = ""
		if type(st.NextWavePreview) == "table" and #st.NextWavePreview > 0 then
			local parts = {}
			for _, item in ipairs(st.NextWavePreview) do
				table.insert(parts, tostring(item.Count) .. "x " .. tostring(item.Type))
			end
			nextStr = "Horda Nocturna: " .. table.concat(parts, " · ")
		else
			nextStr = "NOCHE ACTIVA — Protege el Nucleo Refugio!"
		end
		hudObjectiveLbl.Text = nextStr
		hudObjectiveLbl.TextColor3 = COL_MUTED
	end

	local ratio = math.clamp((st.CoreHp or 0) / math.max(1, st.MaxCoreHp or 20), 0, 1)
	hudCoreFill.Size = UDim2.fromScale(ratio, 1)
	hudCoreLbl.Text = string.format("NUCLEO REFUGIO: %d / %d", st.CoreHp or 0, st.MaxCoreHp or 20)

	hudTeamContainer:ClearAllChildren()
	local yOff = 0
	for _, member in ipairs(st.Party or {}) do
		if member.UserId == localPlayer.UserId then
			hudGoldLbl.Text = "ORO: " .. tostring(member.Gold or 0)
			local hpR = math.clamp((member.Hp or 0) / math.max(1, member.MaxHp or 120), 0, 1)
			hudHpFill.Size = UDim2.fromScale(hpR, 1)
			hudHpFill.BackgroundColor3 = if member.InCoreRefuge then Color3.fromRGB(78, 228, 175) else COL_GREEN
			hudHpLbl.Text = if member.IsDowned
				then "DERRIBADO! Esperando..."
				elseif member.InCoreRefuge then string.format("VIDA: %d/%d · REFUGIO +HP", member.Hp or 0, member.MaxHp or 120)
				else string.format("VIDA: %d/%d", member.Hp or 0, member.MaxHp or 120)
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

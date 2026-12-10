--!strict
-- Riftbound: Client Main Bootstrapper (Wires Input, Camera, Combat, Build, VFX, Audio & UI)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Controllers = script.Parent:WaitForChild("Controllers")
local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local AudioController = require(Controllers.AudioController)
local VFXController = require(Controllers.VFXController)
local CameraController = require(Controllers.CameraController)
local CombatController = require(Controllers.CombatController)
local BuildController = require(Controllers.BuildController)
local UIController = require(Controllers.UIController)

local localPlayer = Players.LocalPlayer
local Remotes = ReplicatedStorage.Riftbound:WaitForChild("Remotes")
local RequestAction = Remotes:WaitForChild("RequestAction") :: RemoteEvent
local StateSync = Remotes:WaitForChild("StateSync") :: RemoteEvent
local GetProfile = Remotes:WaitForChild("GetProfile") :: RemoteFunction

-- 1. Initialize controllers
AudioController.Init()
VFXController.Init()
CameraController.Init()
CombatController.Init()
BuildController.Init()
UIController.Init()

local profile: any = nil
local currentMatchState: any = nil
local currentGold = 0
local activeWeaponSlot = 1

-- 2. Wire cross-controller callbacks
VFXController.OnComboBanner = function(text: string, color: Color3)
	UIController.ShowComboBanner(text, color)
end
VFXController.OnCameraShake = function(intensity: number)
	CameraController.AddShake(intensity)
end
VFXController.OnHitMarker = function(isCrit: boolean)
	UIController.FlashHitmarker(isCrit)
end
BuildController.OnInspectTrap = function(info: any)
	UIController.ShowTrapInspect(info)
end
BuildController.OnBuildModeChanged = function(trapId: string?)
	UIController.SetActiveBuildTrap(trapId)
end

UIController.OnSelectTrapSlot = function(slotIdx: number)
	if not profile then return end
	local tid = profile.EquippedTraps[slotIdx]
	if tid then
		BuildController.SelectTrap(tid)
	end
end

UIController.OnSelectWeaponSlot = function(slotIdx: number)
	if not profile then return end
	BuildController.Cancel()
	activeWeaponSlot = slotIdx
	local wid = profile.EquippedWeapons[slotIdx] or "Sword"
	CombatController.SetEquippedWeapon(slotIdx, wid)
	UIController.SetActiveWeaponSlot(slotIdx)
end

UIController.OnTouchAttack = function(secondary: boolean)
	CombatController.FireAttack(secondary)
end

UIController.OnTouchDash = function()
	CombatController.Dash()
end

UIController.OnSettingsChanged = function(settings: any)
	CameraController.SetSettings(settings.CameraShake ~= false, settings.ReduceMotion == true)
	VFXController.SetQuality(settings.VFXQuality or "High")
	AudioController.SetVolumes(settings.MusicVolume or 0.45, settings.SFXVolume or 0.75)
end

-- 3. Server StateSync listener
StateSync.OnClientEvent:Connect(function(kind: string, payload: any)
	if kind == "ProfileUpdate" then
		profile = payload
		UIController.UpdateProfile(profile)
	elseif kind == "MatchState" then
		currentMatchState = payload
		UIController.UpdateMatchState(payload)
		local inLobby = (payload.State == GameConfig.STATES.Lobby)
		CameraController.SetCombatMode(not inLobby)
		if inLobby then
			BuildController.Cancel()
			AudioController.SetMusicState("Lobby")
		elseif payload.State == GameConfig.STATES.Preparation or payload.State == GameConfig.STATES.Intermission then
			AudioController.SetMusicState("Preparation")
		elseif payload.State == GameConfig.STATES.WaveActive then
			AudioController.SetMusicState("Combat")
		elseif payload.State == GameConfig.STATES.Victory then
			AudioController.SetMusicState("Victory")
		elseif payload.State == GameConfig.STATES.Defeat then
			AudioController.SetMusicState("Defeat")
		end
		BuildController.SetContext(payload.MapId or "TheGate", currentGold)
	elseif kind == "GoldUpdate" then
		currentGold = payload[localPlayer.UserId] or currentGold
		UIController.UpdateGold(payload)
		if currentMatchState then
			BuildController.SetContext(currentMatchState.MapId or "TheGate", currentGold)
		end
	elseif kind == "Toast" then
		UIController.ShowToast(payload.Ok == true, payload.Message or "")
	elseif kind == "AchievementUnlocked" then
		UIController.ShowAchievementToast(payload)
	elseif kind == "MatchResults" then
		BuildController.Cancel()
		if payload.Profile then
			profile = payload.Profile
			UIController.UpdateProfile(profile)
		end
		UIController.ShowResults(payload)
	elseif kind == "PingMarker" then
		VFXController.SpawnPing(payload.Position, payload.Kind, payload.PlayerName)
	end
end)

-- 4. Centralized Input Bindings (PC Keyboard/Mouse + Gamepad; respects UI focus)
local TRAP_KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
}

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then return end
	if not currentMatchState or currentMatchState.State == GameConfig.STATES.Lobby then
		return
	end

	-- Primary Attack / Confirm Trap Placement
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
		if BuildController.IsBuilding() then
			BuildController.TryConfirmPlacement()
		else
			CombatController.FireAttack(false)
		end
	-- Secondary Attack / Cancel Build
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or input.KeyCode == Enum.KeyCode.ButtonL2 then
		if BuildController.IsBuilding() then
			BuildController.Cancel()
		else
			CombatController.FireAttack(true)
		end
	-- Dash (Shift or Gamepad B)
	elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.ButtonB then
		CombatController.Dash()
	-- Sprint
	elseif input.KeyCode == Enum.KeyCode.LeftShift then
		CombatController.SetSprinting(true)
	-- Reload / Rotate Trap
	elseif input.KeyCode == Enum.KeyCode.R or input.KeyCode == Enum.KeyCode.ButtonX then
		if BuildController.IsBuilding() then
			BuildController.Rotate()
		else
			CombatController.Reload()
		end
	-- Swap Weapon (Q)
	elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonY then
		local nextSlot = if activeWeaponSlot == 1 then 2 else 1
		if UIController.OnSelectWeaponSlot then
			UIController.OnSelectWeaponSlot(nextSlot)
		end
	-- Inspect placed trap (F)
	elseif input.KeyCode == Enum.KeyCode.F then
		BuildController.InspectNearestTrap()
	-- Ready up (G)
	elseif input.KeyCode == Enum.KeyCode.G then
		RequestAction:FireServer("ToggleReady", {})
	-- Victory Emote (V)
	elseif input.KeyCode == Enum.KeyCode.V then
		RequestAction:FireServer("VictoryEmote", {})
	-- Ping Danger (Z) / Help (X)
	elseif input.KeyCode == Enum.KeyCode.Z or input.KeyCode == Enum.KeyCode.X then
		local hrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			RequestAction:FireServer("Ping", {
				Kind = if input.KeyCode == Enum.KeyCode.Z then "Danger" else "Help",
				Position = hrp.Position,
			})
		end
	-- Cancel Build (Escape)
	elseif input.KeyCode == Enum.KeyCode.Escape then
		BuildController.Cancel()
	-- Trap hotbar slots 1-5
	elseif TRAP_KEYS[input.KeyCode] then
		if UIController.OnSelectTrapSlot then
			UIController.OnSelectTrapSlot(TRAP_KEYS[input.KeyCode])
		end
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.LeftShift then
		CombatController.SetSprinting(false)
	end
end)

-- 5. Initial profile & state bootstrap
local ok, initial = pcall(function()
	return GetProfile:InvokeServer()
end)
if ok and type(initial) == "table" then
	profile = initial.Profile
	currentMatchState = initial.MatchState
	UIController.UpdateProfile(profile)
	UIController.UpdateMatchState(currentMatchState)
	if profile and profile.EquippedWeapons then
		CombatController.SetEquippedWeapon(1, profile.EquippedWeapons[1] or "Sword")
	end
	AudioController.SetMusicState("Lobby")
end

print("[Riftbound] Client initialized cleanly.")

--!strict
-- Riftbound: Modern Audio API Controller (AudioPlayer + AudioDeviceOutput + Wire, Voice Limit & Smooth Music Transitions)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local AudioConfig = require(ReplicatedStorage.Riftbound.Config.AudioConfig)

local AudioController = {}

local musicVolume = 0.45
local sfxVolume = 0.75
local currentMusicState = ""
local activeMusicPlayer: AudioPlayer? = nil
local audioRoot: Folder
local mainOutput: AudioDeviceOutput
local activeSFXCount = 0
local MAX_SFX_VOICES = 14

function AudioController.Init()
	audioRoot = Instance.new("Folder")
	audioRoot.Name = "RiftboundAudio"
	audioRoot.Parent = SoundService

	mainOutput = Instance.new("AudioDeviceOutput")
	mainOutput.Name = "MainOutput"
	mainOutput.Parent = audioRoot
end

function AudioController.SetVolumes(musicVol: number, sfxVol: number)
	musicVolume = math.clamp(musicVol, 0, 1)
	sfxVolume = math.clamp(sfxVol, 0, 1)
	if activeMusicPlayer then
		activeMusicPlayer.Volume = musicVolume
	end
end

function AudioController.SetMusicState(stateName: string)
	if stateName == currentMusicState then
		return
	end
	local asset = AudioConfig.Music[stateName]
	if not asset or asset == "" then
		return
	end
	currentMusicState = stateName

	local oldPlayer = activeMusicPlayer
	if oldPlayer then
		TweenService:Create(oldPlayer, TweenInfo.new(0.8), { Volume = 0 }):Play()
		task.delay(0.85, function()
			if oldPlayer and oldPlayer.Parent then
				oldPlayer:Destroy()
			end
		end)
	end

	local player = Instance.new("AudioPlayer")
	player.Name = "Music_" .. stateName
	player.Asset = asset
	player.Looping = true
	player.Volume = 0
	player.Parent = audioRoot

	local wire = Instance.new("Wire")
	wire.SourceInstance = player
	wire.TargetInstance = mainOutput
	wire.Parent = player

	activeMusicPlayer = player
	pcall(function()
		player:Play()
	end)
	TweenService:Create(player, TweenInfo.new(1.0), { Volume = musicVolume }):Play()
end

function AudioController.PlaySFX(sfxKey: string, pitchMult: number?, volumeMult: number?)
	if sfxVolume <= 0.01 or activeSFXCount >= MAX_SFX_VOICES then
		return
	end
	local asset = AudioConfig.SFX[sfxKey]
	if not asset or asset == "" then
		return
	end
	activeSFXCount += 1

	local player = Instance.new("AudioPlayer")
	player.Name = "SFX_" .. sfxKey
	player.Asset = asset
	player.Looping = false
	player.Volume = sfxVolume * (volumeMult or 0.75)
	player.PlaybackSpeed = (pitchMult or 1.0) * (0.94 + math.random() * 0.12)
	player.Parent = audioRoot

	local wire = Instance.new("Wire")
	wire.SourceInstance = player
	wire.TargetInstance = mainOutput
	wire.Parent = player

	pcall(function()
		player:Play()
	end)

	task.delay(1.8, function()
		activeSFXCount = math.max(0, activeSFXCount - 1)
		if player and player.Parent then
			player:Destroy()
		end
	end)
end

return AudioController

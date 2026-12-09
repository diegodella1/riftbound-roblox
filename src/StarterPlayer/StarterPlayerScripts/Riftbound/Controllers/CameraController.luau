--!strict
-- Riftbound: Third-Person Combat Camera Controller (Smooth Shoulder Offset, Moderate Shake Toggle, Clean Restore)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CameraController = {}

local localPlayer = Players.LocalPlayer
local shakeIntensity = 0
local shakeEnabled = true
local reduceMotion = false
local inCombat = false

function CameraController.Init()
	RunService.RenderStepped:Connect(function(dt: number)
		local cam = Workspace.CurrentCamera
		local char = localPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not cam or not hum then
			return
		end

		-- Smooth over-the-shoulder offset during combat; centered in Lobby
		local targetOffset = if inCombat then Vector3.new(1.8, 1.1, 0) else Vector3.new(0, 0.6, 0)
		local shakeVec = Vector3.zero
		if shakeIntensity > 0.01 then
			if shakeEnabled and not reduceMotion then
				shakeVec = Vector3.new(
					(math.random() - 0.5) * shakeIntensity,
					(math.random() - 0.5) * shakeIntensity,
					0
				)
			end
			shakeIntensity = math.max(0, shakeIntensity - dt * 2.8)
		end

		hum.CameraOffset = hum.CameraOffset:Lerp(targetOffset + shakeVec, math.clamp(dt * 12, 0, 1))
	end)
end

function CameraController.SetCombatMode(active: boolean)
	inCombat = active
	if not active then
		shakeIntensity = 0
	end
end

function CameraController.SetSettings(allowShake: boolean, reduceMot: boolean)
	shakeEnabled = allowShake
	reduceMotion = reduceMot
end

function CameraController.AddShake(amount: number)
	if not shakeEnabled or reduceMotion then
		return
	end
	shakeIntensity = math.clamp(shakeIntensity + amount, 0, 0.85)
end

return CameraController

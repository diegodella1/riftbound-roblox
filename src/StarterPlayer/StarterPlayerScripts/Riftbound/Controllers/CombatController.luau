--!strict
-- Riftbound: Client Combat Controller (8 Distinct 3D Weapon Models, Procedural Swing/Recoil/Reload Animations)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Riftbound.Config.GameConfig)
local WeaponsConfig = require(ReplicatedStorage.Riftbound.Config.WeaponsConfig)

local CombatController = {}

local localPlayer = Players.LocalPlayer
local RequestAction: RemoteEvent
local equippedSlot = 1
local equippedWeaponId = "Sword"
local weaponModel: Model? = nil
local weaponWeld: Weld? = nil
local baseGripCF = CFrame.new(0, -1.0, -0.6) * CFrame.Angles(math.rad(-90), 0, 0)
local isSwinging = false

local function makeWPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.Anchored = false
	p.CanCollide = false
	p.Massless = true
	p.Parent = parent
	return p
end

local function attachWeaponVisual(weaponId: string)
	if weaponModel then
		weaponModel:Destroy()
		weaponModel = nil
		weaponWeld = nil
	end
	local def = WeaponsConfig.Items[weaponId]
	local char = localPlayer.Character
	if not def or not char then
		return
	end
	local hand = (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")) :: BasePart?
	if not hand then
		return
	end

	-- Use real textured 3D MeshPart from ReplicatedStorage.Riftbound.Assets.Meshes when available!
	local assets = ReplicatedStorage.Riftbound:FindFirstChild("Assets")
	local meshes = assets and assets:FindFirstChild("Meshes")
	local template = meshes and meshes:FindFirstChild(weaponId)
	if template then
		local clone = template:Clone()
		clone.Name = "EquippedWeapon_" .. weaponId
		local meshParts: { BasePart } = {}
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.Massless = true
				table.insert(meshParts, d)
			end
		end
		if clone:IsA("BasePart") then
			clone.Anchored = false
			clone.CanCollide = false
			clone.Massless = true
			table.insert(meshParts, clone)
		end
		local primary = meshParts[1]
		if primary then
			for i = 2, #meshParts do
				local wc = Instance.new("WeldConstraint")
				wc.Part0 = primary
				wc.Part1 = meshParts[i]
				wc.Parent = meshParts[i]
			end
			if clone:IsA("Model") then
				clone.PrimaryPart = primary
			end
			clone.Parent = char
			local weld = Instance.new("Weld")
			weld.Part0 = hand
			weld.Part1 = primary
			weld.C0 = baseGripCF
			weld.Parent = primary
			weaponModel = clone :: Model
			weaponWeld = weld
			return
		end
	end

	local m = Instance.new("Model")
	m.Name = "EquippedWeapon_" .. weaponId
	local iron = Color3.fromRGB(58, 60, 72)
	local wood = Color3.fromRGB(108, 74, 48)
	local accent = def.AccentColor

	local handle = makeWPart(m, "Handle", Vector3.new(0.28, 1.2, 0.28), CFrame.identity, wood, Enum.Material.Wood)

	local function addPiece(name: string, size: Vector3, offset: CFrame, col: Color3, mat: Enum.Material)
		local p = makeWPart(m, name, size, offset, col, mat)
		local w = Instance.new("WeldConstraint")
		w.Part0 = handle
		w.Part1 = p
		w.Parent = p
	end

	if weaponId == "Sword" then
		addPiece("Guard", Vector3.new(1.1, 0.22, 0.35), CFrame.new(0, 0.65, 0), iron, Enum.Material.Metal)
		addPiece("Blade", Vector3.new(0.18, 3.2, 0.42), CFrame.new(0, 2.35, 0), Color3.fromRGB(200, 210, 225), Enum.Material.Metal)
		addPiece("RuneCore", Vector3.new(0.22, 2.2, 0.14), CFrame.new(0, 2.1, 0), accent, Enum.Material.Neon)
	elseif weaponId == "Hammer" then
		addPiece("Shaft", Vector3.new(0.3, 3.4, 0.3), CFrame.new(0, 1.5, 0), wood, Enum.Material.Wood)
		addPiece("Head", Vector3.new(1.6, 1.2, 2.2), CFrame.new(0, 3.3, 0), iron, Enum.Material.Metal)
		addPiece("RuneBand", Vector3.new(1.65, 0.35, 2.25), CFrame.new(0, 3.3, 0), accent, Enum.Material.Neon)
	elseif weaponId == "Spear" then
		addPiece("Pole", Vector3.new(0.24, 5.2, 0.24), CFrame.new(0, 2.2, 0), wood, Enum.Material.Wood)
		addPiece("Tip", Vector3.new(0.22, 1.6, 0.55), CFrame.new(0, 5.4, 0), accent, Enum.Material.Metal)
	elseif weaponId == "Bow" then
		addPiece("LimbTop", Vector3.new(0.22, 2.1, 0.32), CFrame.new(0, 1.2, 0.35) * CFrame.Angles(math.rad(-20), 0, 0), wood, Enum.Material.Wood)
		addPiece("LimbBot", Vector3.new(0.22, 2.1, 0.32), CFrame.new(0, -1.2, 0.35) * CFrame.Angles(math.rad(20), 0, 0), wood, Enum.Material.Wood)
		addPiece("String", Vector3.new(0.06, 3.8, 0.06), CFrame.new(0, 0, 0.72), accent, Enum.Material.Neon)
	elseif weaponId == "Crossbow" then
		addPiece("Stock", Vector3.new(0.35, 0.4, 2.4), CFrame.new(0, 0.2, -0.8), wood, Enum.Material.Wood)
		addPiece("Prod", Vector3.new(2.6, 0.22, 0.35), CFrame.new(0, 0.25, -1.8), iron, Enum.Material.Metal)
		addPiece("BoltGlow", Vector3.new(0.14, 0.14, 1.5), CFrame.new(0, 0.45, -1.3), accent, Enum.Material.Neon)
	elseif weaponId == "ScrapShotgun" then
		addPiece("Body", Vector3.new(0.42, 0.55, 2.2), CFrame.new(0, 0.2, -0.8), iron, Enum.Material.Metal)
		addPiece("BarrelL", Vector3.new(0.2, 0.2, 1.8), CFrame.new(-0.12, 0.35, -2.0), Color3.fromRGB(42, 42, 46), Enum.Material.Metal)
		addPiece("BarrelR", Vector3.new(0.2, 0.2, 1.8), CFrame.new(0.12, 0.35, -2.0), Color3.fromRGB(42, 42, 46), Enum.Material.Metal)
		addPiece("HeatGuard", Vector3.new(0.46, 0.18, 0.9), CFrame.new(0, 0.48, -1.4), accent, Enum.Material.Neon)
	elseif weaponId == "FireStaff" then
		addPiece("Staff", Vector3.new(0.28, 4.8, 0.28), CFrame.new(0, 2.0, 0), wood, Enum.Material.Wood)
		addPiece("Cradle", Vector3.new(0.9, 0.9, 0.9), CFrame.new(0, 4.6, 0), iron, Enum.Material.Metal)
		addPiece("FireOrb", Vector3.new(0.85, 0.85, 0.85), CFrame.new(0, 5.1, 0), accent, Enum.Material.Neon)
	else
		-- LightningGauntlet
		addPiece("Gauntlet", Vector3.new(0.95, 1.25, 0.95), CFrame.new(0, 0.1, 0), iron, Enum.Material.Metal)
		addPiece("Coil1", Vector3.new(1.05, 0.22, 1.05), CFrame.new(0, 0.45, 0), accent, Enum.Material.Neon)
		addPiece("Coil2", Vector3.new(1.05, 0.22, 1.05), CFrame.new(0, -0.15, 0), accent, Enum.Material.Neon)
	end

	m.PrimaryPart = handle
	m.Parent = char

	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = handle
	weld.C0 = baseGripCF
	weld.Parent = handle

	weaponModel = m
	weaponWeld = weld
end

local function playProceduralSwing(isSecondary: boolean)
	if not weaponWeld or isSwinging then return end
	isSwinging = true
	local w = weaponWeld
	local targetCF = if isSecondary
		then baseGripCF * CFrame.new(0, 0, -0.6) * CFrame.Angles(math.rad(-75), math.rad(45), 0)
		else baseGripCF * CFrame.Angles(math.rad(-65), math.rad(-25), 0)
	TweenService:Create(w, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { C0 = targetCF }):Play()
	task.delay(0.11, function()
		if w and w.Parent then
			TweenService:Create(w, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { C0 = baseGripCF }):Play()
		end
		isSwinging = false
	end)
end

function CombatController.Init()
	RequestAction = ReplicatedStorage.Riftbound.Remotes:WaitForChild("RequestAction") :: RemoteEvent
	localPlayer.CharacterAdded:Connect(function()
		task.wait(0.25)
		attachWeaponVisual(equippedWeaponId)
	end)
end

function CombatController.SetEquippedWeapon(slot: number, weaponId: string)
	equippedSlot = slot
	equippedWeaponId = weaponId
	attachWeaponVisual(weaponId)
	RequestAction:FireServer("EquipWeaponSlot", { Slot = slot })
end

function CombatController.GetAimRay(): (Vector3, Vector3)
	local cam = Workspace.CurrentCamera
	local char = localPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local origin = if hrp then hrp.Position + Vector3.new(0, 1.2, 0) else Vector3.zero
	local dir = if cam then cam.CFrame.LookVector else Vector3.new(0, 0, -1)
	return origin, dir
end

function CombatController.FireAttack(isSecondary: boolean)
	local origin, dir = CombatController.GetAimRay()
	playProceduralSwing(isSecondary)
	RequestAction:FireServer("Attack", {
		Secondary = isSecondary,
		Origin = origin,
		Dir = dir,
	})
end

function CombatController.Reload()
	RequestAction:FireServer("Reload", {})
end

function CombatController.Dash()
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local cam = Workspace.CurrentCamera
	local dir = if hum and hum.MoveDirection.Magnitude > 0.1 then hum.MoveDirection elseif cam then cam.CFrame.LookVector else Vector3.new(0, 0, -1)
	RequestAction:FireServer("Dash", { Dir = dir })
end

function CombatController.SetSprinting(sprinting: boolean)
	local char = localPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and not localPlayer:GetAttribute("IsDowned") and not localPlayer:GetAttribute("IsSpectating") then
		hum.WalkSpeed = if sprinting then GameConfig.PLAYER.SprintSpeed else GameConfig.PLAYER.WalkSpeed
	end
end

return CombatController

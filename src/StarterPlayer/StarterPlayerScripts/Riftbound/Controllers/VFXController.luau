--!strict
-- Riftbound: Client VFX Controller (Slashes, Projectiles, Chain Lightning, Boss Telegraphs, Damage Numbers, LOD)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local AudioController = require(script.Parent.AudioController)

local VFXController = {}

local vfxFolder: Folder
local quality = "High"
local localPlayer = Players.LocalPlayer

VFXController.OnComboBanner = nil :: ((text: string, color: Color3) -> ())?
VFXController.OnCameraShake = nil :: ((intensity: number) -> ())?
VFXController.OnHitMarker = nil :: ((isCrit: boolean) -> ())?

function VFXController.Init()
	vfxFolder = Workspace:WaitForChild("RiftboundVFX") :: Folder
	local CombatFX = ReplicatedStorage.Riftbound.Remotes:WaitForChild("CombatFX") :: RemoteEvent
	CombatFX.OnClientEvent:Connect(function(kind: string, data: any)
		VFXController.HandleEvent(kind, data)
	end)
end

function VFXController.SetQuality(q: string)
	quality = q
end

local function isTooFar(pos: Vector3): boolean
	local cam = Workspace.CurrentCamera
	if not cam then return false end
	local maxD = if quality == "Low" then 75 elseif quality == "Medium" then 115 else 170
	return (cam.CFrame.Position - pos).Magnitude > maxD
end

local function spawnBeam(fromPos: Vector3, toPos: Vector3, color: Color3, thickness: number, duration: number)
	local dist = (toPos - fromPos).Magnitude
	if dist < 0.2 then return end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Size = Vector3.new(thickness, thickness, dist)
	p.CFrame = CFrame.lookAt(fromPos, toPos) * CFrame.new(0, 0, -dist / 2)
	p.Parent = vfxFolder
	TweenService:Create(p, TweenInfo.new(duration), { Transparency = 1, Size = Vector3.new(0.05, 0.05, dist) }):Play()
	Debris:AddItem(p, duration + 0.05)
end

local function spawnRing(pos: Vector3, radius: number, color: Color3, duration: number, filled: boolean?)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Anchored = true
	p.CanCollide = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = if filled then 0.55 else 0.3
	p.Size = Vector3.new(0.25, radius * 2, radius * 2)
	p.CFrame = CFrame.new(pos.X, math.max(0.2, pos.Y), pos.Z) * CFrame.Angles(0, 0, math.rad(90))
	p.Parent = vfxFolder
	TweenService:Create(p, TweenInfo.new(duration), { Transparency = 1 }):Play()
	Debris:AddItem(p, duration + 0.05)
end

local function spawnDamageNumber(pos: Vector3, dmg: number, element: string, isCrit: boolean)
	if quality == "Low" then return end
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(pos + Vector3.new((math.random() - 0.5) * 1.5, 1.5, (math.random() - 0.5) * 1.5))
	anchor.Parent = vfxFolder

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 80, 0, 32)
	bb.AlwaysOnTop = true
	bb.Adornee = anchor
	bb.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.Text = tostring(dmg) .. (if isCrit then "!" else "")
	lbl.TextScaled = true
	lbl.TextStrokeTransparency = 0.2
	lbl.TextColor3 = if element == "Fire" then Color3.fromRGB(255, 125, 55)
		elseif element == "Electric" then Color3.fromRGB(95, 225, 255)
		elseif element == "Ice" then Color3.fromRGB(165, 240, 255)
		elseif isCrit then Color3.fromRGB(255, 220, 85)
		else Color3.fromRGB(255, 255, 255)
	lbl.Parent = bb

	TweenService:Create(anchor, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = anchor.CFrame + Vector3.new(0, 3.2, 0) }):Play()
	TweenService:Create(lbl, TweenInfo.new(0.65), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(anchor, 0.7)
end

function VFXController.SpawnPing(pos: Vector3, kind: string, playerName: string)
	local col = if kind == "Help" then Color3.fromRGB(95, 225, 255) else Color3.fromRGB(255, 85, 75)
	local beam = Instance.new("Part")
	beam.Anchored = true
	beam.CanCollide = false
	beam.Material = Enum.Material.Neon
	beam.Color = col
	beam.Transparency = 0.35
	beam.Size = Vector3.new(0.6, 22, 0.6)
	beam.CFrame = CFrame.new(pos + Vector3.new(0, 11, 0))
	beam.Parent = vfxFolder

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.new(0, 140, 0, 34)
	bb.StudsOffset = Vector3.new(0, 12, 0)
	bb.AlwaysOnTop = true
	bb.Parent = beam
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 0.25
	lbl.BackgroundColor3 = Color3.fromRGB(20, 18, 28)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextColor3 = col
	lbl.TextScaled = true
	lbl.Text = (if kind == "Help" then "AYUDA: " else "PELIGRO: ") .. playerName
	lbl.Parent = bb

	AudioController.PlaySFX("CoinDing", if kind == "Help" then 1.2 else 0.75, 0.6)
	Debris:AddItem(beam, 4.0)
end

function VFXController.HandleEvent(kind: string, data: any)
	if type(data) ~= "table" then return end
	local pos = data.Position or data.Origin
	if typeof(pos) == "Vector3" and isTooFar(pos) and kind ~= "CoreHit" and kind ~= "ComboTrigger" then
		return
	end

	if kind == "HitConfirm" then
		spawnDamageNumber(data.Position, data.Damage or 0, data.Element or "Physical", data.IsCrit == true)
		if VFXController.OnHitMarker then
			VFXController.OnHitMarker(data.IsCrit == true)
		end

	elseif kind == "ComboTrigger" then
		spawnRing(data.Position, 9, data.Color or Color3.fromRGB(255, 190, 75), 0.55, true)
		AudioController.PlaySFX("Explosion", 1.25, 0.75)
		if VFXController.OnComboBanner then
			VFXController.OnComboBanner(data.DisplayName or "COMBO!", data.Color or Color3.fromRGB(255, 190, 75))
		end
		if VFXController.OnCameraShake then
			VFXController.OnCameraShake(0.45)
		end

	elseif kind == "WeaponAttack" then
		if data.SFX then
			AudioController.PlaySFX(data.SFX, 1.0, if data.UserId == localPlayer.UserId then 0.85 else 0.45)
		end
		local col = data.Color or Color3.fromRGB(160, 220, 255)
		if data.Kind == "Melee" then
			local arc = Instance.new("Part")
			arc.Anchored = true
			arc.CanCollide = false
			arc.Material = Enum.Material.Neon
			arc.Color = col
			arc.Transparency = 0.35
			arc.Size = Vector3.new(data.Range * 0.9, 0.25, data.Range * 0.55)
			arc.CFrame = CFrame.lookAt(data.Origin, data.Origin + data.Dir) * CFrame.new(0, 0, -data.Range * 0.48)
			arc.Parent = vfxFolder
			TweenService:Create(arc, TweenInfo.new(0.18), { Transparency = 1 }):Play()
			Debris:AddItem(arc, 0.2)
		elseif data.Kind == "Projectile" or data.Kind == "ExplosiveProjectile" then
			spawnBeam(data.Origin, data.Target, col, if data.Kind == "ExplosiveProjectile" then 0.55 else 0.22, 0.16)
			if data.SplashRadius then
				spawnRing(data.Target, data.SplashRadius, col, 0.38, true)
			end
		elseif data.Kind == "Pellets" and type(data.Endpoints) == "table" then
			for _, ep in ipairs(data.Endpoints) do
				spawnBeam(data.Origin, ep, col, 0.14, 0.12)
			end
		elseif data.Kind == "Chain" and type(data.Points) == "table" then
			for i = 1, #data.Points - 1 do
				spawnBeam(data.Points[i], data.Points[i + 1], col, 0.32, 0.22)
			end
		end
		if data.UserId == localPlayer.UserId and VFXController.OnCameraShake then
			VFXController.OnCameraShake(0.18)
		end

	elseif kind == "WeaponSecondary" then
		if data.SFX then
			AudioController.PlaySFX(data.SFX, 0.85, 0.9)
		end
		local col = data.Color or Color3.fromRGB(255, 195, 85)
		if data.Kind == "Radial" then
			spawnRing(data.Origin, data.Radius or 12, col, 0.45, true)
		elseif data.Kind == "Beam" then
			spawnBeam(data.Origin, data.Target, col, 0.65, 0.28)
		elseif data.Kind == "FireZone" then
			spawnRing(data.Origin, data.Radius or 11, col, data.Duration or 5.0, true)
		end
		if data.UserId == localPlayer.UserId and VFXController.OnCameraShake then
			VFXController.OnCameraShake(0.35)
		end

	elseif kind == "TrapActivate" then
		if data.SFX then
			AudioController.PlaySFX(data.SFX, 1.0, 0.6)
		end
		local col = data.Color or Color3.fromRGB(255, 175, 85)
		if data.Forward and (data.TrapId == "WallArrows" or data.TrapId == "FlameJet" or data.TrapId == "Sawblades") then
			spawnBeam(data.Position, data.Position + data.Forward * (data.Range or 22), col, if data.TrapId == "FlameJet" then 1.4 else 0.4, 0.28)
		else
			spawnRing(data.Position + Vector3.new(0, 0.4, 0), math.min(data.Range or 6, 12), col, 0.35, false)
		end

	elseif kind == "TrapPlaced" or kind == "TrapUpgraded" then
		AudioController.PlaySFX("CoinDing", if kind == "TrapUpgraded" then 1.3 else 1.0, 0.65)
		spawnRing(data.Position + Vector3.new(0, 0.4, 0), 4.2, data.Color or Color3.fromRGB(115, 255, 180), 0.4, false)

	elseif kind == "BossTelegraph" then
		AudioController.PlaySFX("EnergyCast", 0.7, 0.9)
		spawnRing(data.Position, data.Radius or 14, Color3.fromRGB(255, 55, 95), data.Delay or 1.1, true)

	elseif kind == "EnemyDeath" then
		spawnRing(data.Position, if data.IsBoss then 12 else 3.2, data.Color or Color3.fromRGB(255, 95, 75), 0.35, true)
		if data.IsBoss then
			AudioController.PlaySFX("Explosion", 0.75, 1.0)
			if VFXController.OnCameraShake then VFXController.OnCameraShake(0.75) end
		end

	elseif kind == "PlayerDash" then
		spawnBeam(data.From, data.To, Color3.fromRGB(115, 215, 255), 0.45, 0.22)
		AudioController.PlaySFX("MeleeSwing", 1.35, 0.55)

	elseif kind == "CoreHit" then
		AudioController.PlaySFX("CoreHit", 0.85, 0.95)
		if VFXController.OnCameraShake then VFXController.OnCameraShake(0.55) end
	end
end

return VFXController

--!strict
-- Riftbound: Procedural Dark-Fantasy Architecture Builder (Lobby Sanctuary + All 5 Campaign Maps)
-- Builds recognizable silhouettes, focal points, runic path guides, trap-ready Floor/Wall/Ceiling surfaces,
-- braziers, arches, hazards (pits/lava), and Rift Core pedestal. Zero Baseplate visible.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TrapGrid = require(ReplicatedStorage.Riftbound.Shared.TrapGrid)
local MapsConfig = require(ReplicatedStorage.Riftbound.Config.MapsConfig)

local MapBuilderService = {}

local CELL = TrapGrid.CELL_SIZE -- 6 studs

local PALETTES = {
	Gate = {
		Stone = Color3.fromRGB(64, 62, 74),
		StoneDark = Color3.fromRGB(42, 40, 50),
		Trim = Color3.fromRGB(108, 98, 86),
		Iron = Color3.fromRGB(52, 54, 62),
		Rune = Color3.fromRGB(95, 205, 255),
		Flame = Color3.fromRGB(255, 138, 52),
		FloorGuide = Color3.fromRGB(82, 78, 96),
	},
	Bridge = {
		Stone = Color3.fromRGB(58, 66, 78),
		StoneDark = Color3.fromRGB(36, 44, 56),
		Trim = Color3.fromRGB(92, 106, 122),
		Iron = Color3.fromRGB(48, 56, 68),
		Rune = Color3.fromRGB(105, 225, 255),
		Flame = Color3.fromRGB(110, 195, 255),
		FloorGuide = Color3.fromRGB(72, 86, 104),
	},
	Foundry = {
		Stone = Color3.fromRGB(56, 48, 48),
		StoneDark = Color3.fromRGB(38, 32, 32),
		Trim = Color3.fromRGB(122, 78, 52),
		Iron = Color3.fromRGB(44, 40, 42),
		Rune = Color3.fromRGB(255, 135, 50),
		Flame = Color3.fromRGB(255, 92, 32),
		FloorGuide = Color3.fromRGB(78, 58, 52),
	},
	Catacombs = {
		Stone = Color3.fromRGB(50, 60, 58),
		StoneDark = Color3.fromRGB(32, 40, 38),
		Trim = Color3.fromRGB(82, 98, 92),
		Iron = Color3.fromRGB(42, 50, 48),
		Rune = Color3.fromRGB(95, 245, 185),
		Flame = Color3.fromRGB(95, 235, 175),
		FloorGuide = Color3.fromRGB(64, 78, 74),
	},
	Bastion = {
		Stone = Color3.fromRGB(60, 50, 72),
		StoneDark = Color3.fromRGB(38, 30, 48),
		Trim = Color3.fromRGB(132, 108, 152),
		Iron = Color3.fromRGB(48, 42, 58),
		Rune = Color3.fromRGB(190, 120, 255),
		Flame = Color3.fromRGB(215, 110, 255),
		FloorGuide = Color3.fromRGB(78, 64, 96),
	},
}

local function makePart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, canCollide: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = if canCollide == nil then true else canCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function cloneTexturedMesh(meshName: string, parent: Instance, targetCF: CFrame, canCollide: boolean?): BasePart?
	local assets = ReplicatedStorage.Riftbound:FindFirstChild("Assets")
	local meshes = assets and assets:FindFirstChild("Meshes")
	local tpl = meshes and meshes:FindFirstChild(meshName)
	if not tpl then return nil end
	local clone = tpl:Clone()
	local primary: BasePart? = nil
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = if canCollide == nil then false else canCollide
			if not primary then primary = d end
		end
	end
	if clone:IsA("BasePart") then
		clone.Anchored = true
		clone.CanCollide = if canCollide == nil then false else canCollide
		primary = clone
	end
	if clone:IsA("Model") and primary then
		clone.PrimaryPart = primary
		clone:PivotTo(targetCF)
	elseif primary then
		primary.CFrame = targetCF
	end
	clone.Parent = parent
	return primary
end

local function makeBrazier(parent: Instance, pos: Vector3, flameColor: Color3, ironColor: Color3)
	local m = Instance.new("Model")
	m.Name = "Brazier"
	local meshPart = cloneTexturedMesh("Brazier", m, CFrame.new(pos + Vector3.new(0, 2.4, 0)), true)
	local embers: Part
	if meshPart then
		embers = makePart(m, "Embers", Vector3.new(1.5, 0.4, 1.5), CFrame.new(pos + Vector3.new(0, 4.3, 0)), flameColor, Enum.Material.Neon, false)
		embers.Transparency = 0.25
	else
		makePart(m, "Pedestal", Vector3.new(2.6, 1.4, 2.6), CFrame.new(pos + Vector3.new(0, 0.7, 0)), ironColor, Enum.Material.Metal)
		makePart(m, "Stem", Vector3.new(1.4, 2.2, 1.4), CFrame.new(pos + Vector3.new(0, 2.5, 0)), ironColor, Enum.Material.Metal)
		makePart(m, "Bowl", Vector3.new(3.2, 1.1, 3.2), CFrame.new(pos + Vector3.new(0, 4.0, 0)), ironColor, Enum.Material.Metal)
		embers = makePart(m, "Embers", Vector3.new(2.2, 0.5, 2.2), CFrame.new(pos + Vector3.new(0, 4.55, 0)), flameColor, Enum.Material.Neon, false)
	end

	local fire = Instance.new("ParticleEmitter")
	fire.Color = ColorSequence.new(flameColor, Color3.fromRGB(255, 230, 140))
	fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0.1) })
	fire.Lifetime = NumberRange.new(0.6, 1.1)
	fire.Rate = 18
	fire.Speed = NumberRange.new(3, 6)
	fire.SpreadAngle = Vector2.new(14, 14)
	fire.LightEmission = 0.8
	fire.Parent = embers

	local light = Instance.new("PointLight")
	light.Color = flameColor
	light.Brightness = 1.8
	light.Range = 26
	light.Shadows = false
	light.Parent = embers

	m.Parent = parent
end

local function makeRiftCore(parent: Instance, pos: Vector3, runeColor: Color3, stoneDark: Color3, trimColor: Color3): Model
	local m = Instance.new("Model")
	m.Name = "RiftCore"

	-- Stepped obsidian dais
	makePart(m, "Base1", Vector3.new(14, 1.0, 14), CFrame.new(pos + Vector3.new(0, 0.5, 0)), stoneDark, Enum.Material.Slate)
	makePart(m, "Base2", Vector3.new(10, 1.2, 10), CFrame.new(pos + Vector3.new(0, 1.6, 0)), trimColor, Enum.Material.Cobblestone)
	makePart(m, "Ring", Vector3.new(7, 0.4, 7), CFrame.new(pos + Vector3.new(0, 2.3, 0)), runeColor, Enum.Material.Neon, false)

	-- Four corner obelisks framing the Core
	for _, offset in ipairs({ Vector3.new(4.5, 0, 4.5), Vector3.new(-4.5, 0, 4.5), Vector3.new(4.5, 0, -4.5), Vector3.new(-4.5, 0, -4.5) }) do
		makePart(m, "Obelisk", Vector3.new(1.5, 8.5, 1.5), CFrame.new(pos + offset + Vector3.new(0, 4.25, 0)), stoneDark, Enum.Material.Slate)
		makePart(m, "ObeliskCap", Vector3.new(1.1, 1.1, 1.1), CFrame.new(pos + offset + Vector3.new(0, 8.9, 0)), runeColor, Enum.Material.Neon, false)
	end

	-- Floating textured 3D Rift Core Crystal (falls back to stylized crystal part if unavailable)
	local crystal = cloneTexturedMesh("RiftCoreCrystal", m, CFrame.new(pos + Vector3.new(0, 6.2, 0)), false)
		or makePart(m, "CoreCrystal", Vector3.new(3.2, 6.2, 3.2), CFrame.new(pos + Vector3.new(0, 6.8, 0)) * CFrame.Angles(0, math.rad(45), 0), runeColor, Enum.Material.Neon, false)
	local light = Instance.new("PointLight")
	light.Color = runeColor
	light.Brightness = 3.2
	light.Range = 42
	light.Shadows = true
	light.Parent = crystal

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(runeColor, Color3.fromRGB(255, 255, 255))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	pe.Lifetime = NumberRange.new(1.0, 2.0)
	pe.Rate = 22
	pe.Speed = NumberRange.new(2, 5)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.LightEmission = 1
	pe.Parent = crystal

	m.PrimaryPart = crystal
	m.Parent = parent
	return m
end

local function makeSpawnPortal(parent: Instance, pos: Vector3, index: number, stoneDark: Color3, ironColor: Color3)
	local m = Instance.new("Model")
	m.Name = "SpawnPortal_" .. tostring(index)

	-- Monumental archway frame
	makePart(m, "LeftPillar", Vector3.new(3.2, 15, 3.6), CFrame.new(pos + Vector3.new(-6.2, 7.5, -2.5)), stoneDark, Enum.Material.Slate)
	makePart(m, "RightPillar", Vector3.new(3.2, 15, 3.6), CFrame.new(pos + Vector3.new(6.2, 7.5, -2.5)), stoneDark, Enum.Material.Slate)
	makePart(m, "Lintel", Vector3.new(16, 3.2, 4.2), CFrame.new(pos + Vector3.new(0, 15.6, -2.5)), ironColor, Enum.Material.Metal)
	makePart(m, "Crest", Vector3.new(5, 3.2, 2.2), CFrame.new(pos + Vector3.new(0, 18.2, -2.5)), Color3.fromRGB(185, 55, 65), Enum.Material.Neon, false)

	local vortex = makePart(m, "Vortex", Vector3.new(9.5, 13, 0.8), CFrame.new(pos + Vector3.new(0, 7.0, -2.5)), Color3.fromRGB(165, 38, 72), Enum.Material.Neon, false)
	vortex.Transparency = 0.25

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 65, 95)
	light.Brightness = 2.6
	light.Range = 34
	light.Parent = vortex

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 75, 110), Color3.fromRGB(80, 20, 45))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 0.2) })
	pe.Lifetime = NumberRange.new(0.8, 1.5)
	pe.Rate = 25
	pe.Speed = NumberRange.new(4, 8)
	pe.EmissionDirection = Enum.NormalId.Front
	pe.LightEmission = 0.9
	pe.Parent = vortex

	m.Parent = parent
end

local function makeArchway(parent: Instance, zPos: number, spanWidth: number, height: number, pal: any)
	local half = spanWidth / 2
	-- Left & right buttress columns
	makePart(parent, "ButtressL", Vector3.new(3.5, height, 3.5), CFrame.new(-half - 1.2, height / 2, zPos), pal.StoneDark, Enum.Material.Slate)
	makePart(parent, "ButtressR", Vector3.new(3.5, height, 3.5), CFrame.new(half + 1.2, height / 2, zPos), pal.StoneDark, Enum.Material.Slate)
	-- Overhead ceiling beam (tagged as Ceiling for Ceiling traps!)
	local beam = makePart(parent, "CeilingBeam", Vector3.new(spanWidth + 4, 2.8, 6.0), CFrame.new(0, height - 1.0, zPos), pal.Stone, Enum.Material.Slate)
	beam:SetAttribute("RiftSurface", "Ceiling")
	-- Iron rib detail
	makePart(parent, "BeamTrim", Vector3.new(spanWidth + 2, 0.8, 6.4), CFrame.new(0, height - 2.3, zPos), pal.Iron, Enum.Material.Metal, false)
end

-- Build the atmospheric Lobby Sanctuary (offset far away at Y = 200 so it never collides with combat maps)
function MapBuilderService.BuildLobby(lobbyFolder: Folder): Vector3
	lobbyFolder:ClearAllChildren()
	local origin = Vector3.new(0, 200, 0)
	local pal = PALETTES.Gate

	-- Octagonal-feel sanctuary courtyard
	makePart(lobbyFolder, "SanctuaryFloor", Vector3.new(84, 2, 84), CFrame.new(origin + Vector3.new(0, -1, 0)), pal.Stone, Enum.Material.Cobblestone)
	makePart(lobbyFolder, "InnerPlaza", Vector3.new(44, 0.4, 44), CFrame.new(origin + Vector3.new(0, 0.2, 0)), pal.StoneDark, Enum.Material.Slate)
	makePart(lobbyFolder, "RuneCircle", Vector3.new(22, 0.2, 22), CFrame.new(origin + Vector3.new(0, 0.45, 0)), pal.Rune, Enum.Material.Neon, false).Transparency = 0.45

	-- Perimeter sanctuary walls & columns
	for i = 0, 7 do
		local ang = (i / 8) * math.pi * 2
		local px = math.cos(ang) * 34
		local pz = math.sin(ang) * 34
		makePart(lobbyFolder, "SanctuaryPillar_" .. i, Vector3.new(4, 22, 4), CFrame.new(origin + Vector3.new(px, 11, pz)), pal.StoneDark, Enum.Material.Slate)
		makePart(lobbyFolder, "PillarCap_" .. i, Vector3.new(5, 1.6, 5), CFrame.new(origin + Vector3.new(px, 22.5, pz)), pal.Trim, Enum.Material.Metal)
		if i % 2 == 0 then
			makeBrazier(lobbyFolder, origin + Vector3.new(math.cos(ang) * 24, 0, math.sin(ang) * 24), pal.Flame, pal.Iron)
		end
	end

	-- Central Rift Monument focal point
	makeRiftCore(lobbyFolder, origin + Vector3.new(0, 0.4, -18), pal.Rune, pal.StoneDark, pal.Trim)

	-- Low perimeter parapet so players don't fall off
	makePart(lobbyFolder, "ParapetN", Vector3.new(84, 5, 2), CFrame.new(origin + Vector3.new(0, 2.5, -41)), pal.StoneDark, Enum.Material.Slate)
	makePart(lobbyFolder, "ParapetS", Vector3.new(84, 5, 2), CFrame.new(origin + Vector3.new(0, 2.5, 41)), pal.StoneDark, Enum.Material.Slate)
	makePart(lobbyFolder, "ParapetW", Vector3.new(2, 5, 84), CFrame.new(origin + Vector3.new(-41, 2.5, 0)), pal.StoneDark, Enum.Material.Slate)
	makePart(lobbyFolder, "ParapetE", Vector3.new(2, 5, 84), CFrame.new(origin + Vector3.new(41, 2.5, 0)), pal.StoneDark, Enum.Material.Slate)

	return origin + Vector3.new(0, 4, 14)
end

-- Build any of the 5 campaign maps and return blockedCells + hazardZones
function MapBuilderService.BuildMap(mapFolder: Folder, mapId: string): ({ [string]: boolean }, { BasePart }, Model)
	mapFolder:ClearAllChildren()
	local mapDef = MapsConfig.Items[mapId] or MapsConfig.Items.TheGate
	local pal = PALETTES[mapDef.Theme] or PALETTES.Gate

	local w = mapDef.GridWidth
	local d = mapDef.GridDepth
	local totalW = w * CELL
	local totalD = d * CELL
	local origin = mapDef.Origin

	local blockedCells: { [string]: boolean } = {}
	local hazardParts: { BasePart } = {}

	local function blockCell(gx: number, gz: number)
		blockedCells[tostring(gx) .. "_" .. tostring(gz)] = true
	end

	-- Determine map-specific layout features (pits, lava, pillars, corridors)
	local pitCells: { [string]: string } = {} -- key -> "Pit" | "Lava"
	local pillarCells: { [string]: boolean } = {}

	if mapId == "TheGate" then
		-- Classic monumental corridor with central chokepoint pillars to create flanking lanes
		for _, cell in ipairs({ { 3, 9 }, { 9, 9 }, { 3, 14 }, { 9, 14 } }) do
			pillarCells[cell[1] .. "_" .. cell[2]] = true
			blockCell(cell[1], cell[2])
		end
	elseif mapId == "BrokenBridge" then
		-- Two flanks with abyssal side pits along the middle bridge section!
		for gz = 7, 15 do
			for _, gx in ipairs({ 1, 2, 14, 15 }) do
				pitCells[gx .. "_" .. gz] = "Pit"
				blockCell(gx, gz)
			end
		end
		-- Central abyssal split near spawn
		for gz = 5, 8 do
			for gx = 7, 9 do
				pitCells[gx .. "_" .. gz] = "Pit"
				blockCell(gx, gz)
			end
		end
	elseif mapId == "IronFoundry" then
		-- Molten lava channels with forged bridges crossing over them
		for gz = 8, 15 do
			for _, gx in ipairs({ 6, 10 }) do
				if gz ~= 11 and gz ~= 12 then
					pitCells[gx .. "_" .. gz] = "Lava"
					blockCell(gx, gz)
				end
			end
		end
		for _, cell in ipairs({ { 4, 6 }, { 12, 6 }, { 4, 17 }, { 12, 17 } }) do
			pillarCells[cell[1] .. "_" .. cell[2]] = true
			blockCell(cell[1], cell[2])
		end
	elseif mapId == "HollowCatacombs" then
		-- Crypt dividing walls creating tight corridors & intersections (great for wall traps)
		for gz = 6, 10 do
			pillarCells["8_" .. gz] = true
			blockCell(8, gz)
		end
		for gz = 13, 16 do
			pillarCells["5_" .. gz] = true
			blockCell(5, gz)
			pillarCells["11_" .. gz] = true
			blockCell(11, gz)
		end
	elseif mapId == "TheLastBastion" then
		-- Three converging lanes separated by grand fortress piers & central lava moat
		for gz = 6, 12 do
			pillarCells["6_" .. gz] = true
			blockCell(6, gz)
			pillarCells["14_" .. gz] = true
			blockCell(14, gz)
		end
		for gz = 14, 16 do
			for _, gx in ipairs({ 1, 2, 18, 19 }) do
				pitCells[gx .. "_" .. gz] = "Lava"
				blockCell(gx, gz)
			end
		end
	end

	-- 1. Build playable floor tiles (chunked cleanly for crisp stone aesthetic & exact floor trap placement)
	local floorModel = Instance.new("Model")
	floorModel.Name = "FloorTiles"
	for gx = 1, w do
		for gz = 1, d do
			local key = gx .. "_" .. gz
			local pos = TrapGrid.CellToWorld(origin, w, d, gx, gz, 0)
			local hazardKind = pitCells[key]

			if hazardKind == "Pit" then
				-- Abyssal drop hazard trigger below
				local killVol = makePart(floorModel, "PitHazard_" .. key, Vector3.new(CELL - 0.2, 2, CELL - 0.2), CFrame.new(pos + Vector3.new(0, -14, 0)), Color3.fromRGB(12, 14, 22), Enum.Material.SmoothPlastic, false)
				killVol.Transparency = 0.85
				killVol:SetAttribute("HazardType", "Pit")
				table.insert(hazardParts, killVol)
			elseif hazardKind == "Lava" then
				-- Glowing molten lava channel below floor level
				local lava = makePart(floorModel, "LavaHazard_" .. key, Vector3.new(CELL, 2, CELL), CFrame.new(pos + Vector3.new(0, -3.2, 0)), Color3.fromRGB(255, 88, 24), Enum.Material.Neon, false)
				lava:SetAttribute("HazardType", "Lava")
				table.insert(hazardParts, lava)
			else
				-- Walkable carved stone tile
				local isCenterLane = (math.abs(gx - mapDef.CoreCell.X) <= 1)
				local checker = ((gx + gz) % 2 == 0)
				local col = if isCenterLane then pal.FloorGuide elseif checker then pal.Stone else pal.StoneDark
				local tile = makePart(floorModel, "Tile_" .. key, Vector3.new(CELL - 0.12, 2.2, CELL - 0.12), CFrame.new(pos + Vector3.new(0, -1.1, 0)), col, Enum.Material.Cobblestone)
				tile:SetAttribute("RiftSurface", "Floor")
				tile:SetAttribute("GridX", gx)
				tile:SetAttribute("GridZ", gz)

				-- Subtle runic border inlay along main path so routes read naturally without floating arrows
				if isCenterLane and gz % 2 == 0 and gz > 2 and gz < d - 2 then
					local inlay = makePart(floorModel, "RuneInlay_" .. key, Vector3.new(CELL * 0.65, 0.08, 0.35), CFrame.new(pos + Vector3.new(0, 0.04, 0)), pal.Rune, Enum.Material.Neon, false)
					inlay.Transparency = 0.55
				end
			end

			-- Interior architectural pillars (also valid Wall trap surfaces!)
			if pillarCells[key] then
				local pHeight = 16
				local pillar = makePart(floorModel, "Pillar_" .. key, Vector3.new(CELL - 0.4, pHeight, CELL - 0.4), CFrame.new(pos + Vector3.new(0, pHeight / 2, 0)), pal.StoneDark, Enum.Material.Slate)
				pillar:SetAttribute("RiftSurface", "Wall")
				makePart(floorModel, "PillarTrim_" .. key, Vector3.new(CELL, 1.4, CELL), CFrame.new(pos + Vector3.new(0, 0.7, 0)), pal.Trim, Enum.Material.Metal)
				makePart(floorModel, "PillarCrown_" .. key, Vector3.new(CELL, 1.4, CELL), CFrame.new(pos + Vector3.new(0, pHeight - 0.7, 0)), pal.Trim, Enum.Material.Metal)
			end
		end
	end
	floorModel.Parent = mapFolder

	-- 2. Perimeter Fortress Walls (tagged as Wall for Wall Traps!)
	local wallH = 18
	local halfW = totalW / 2
	local halfD = totalD / 2

	local leftWall = makePart(mapFolder, "WallWest", Vector3.new(4, wallH, totalD + 8), CFrame.new(origin + Vector3.new(-halfW - 2, wallH / 2, 0)), pal.Stone, Enum.Material.Slate)
	leftWall:SetAttribute("RiftSurface", "Wall")
	local rightWall = makePart(mapFolder, "WallEast", Vector3.new(4, wallH, totalD + 8), CFrame.new(origin + Vector3.new(halfW + 2, wallH / 2, 0)), pal.Stone, Enum.Material.Slate)
	rightWall:SetAttribute("RiftSurface", "Wall")
	local northWall = makePart(mapFolder, "WallNorth", Vector3.new(totalW + 8, wallH + 6, 4), CFrame.new(origin + Vector3.new(0, (wallH + 6) / 2, -halfD - 2)), pal.StoneDark, Enum.Material.Slate)
	northWall:SetAttribute("RiftSurface", "Wall")
	local southWall = makePart(mapFolder, "WallSouth", Vector3.new(totalW + 8, wallH + 4, 4), CFrame.new(origin + Vector3.new(0, (wallH + 4) / 2, halfD + 2)), pal.StoneDark, Enum.Material.Slate)
	southWall:SetAttribute("RiftSurface", "Wall")

	-- Battlement crenellations along top of side walls for unmistakable dark-fantasy silhouette
	for z = -halfD + 4, halfD - 4, 12 do
		makePart(mapFolder, "MerlonW", Vector3.new(4.4, 3.2, 5.5), CFrame.new(origin + Vector3.new(-halfW - 2, wallH + 1.6, z)), pal.StoneDark, Enum.Material.Slate)
		makePart(mapFolder, "MerlonE", Vector3.new(4.4, 3.2, 5.5), CFrame.new(origin + Vector3.new(halfW + 2, wallH + 1.6, z)), pal.StoneDark, Enum.Material.Slate)
	end

	-- 3. Overhead Monumental Archways & Ceiling Beams (valid Ceiling trap surfaces!)
	for gz = 5, d - 4, 4 do
		local zPos = TrapGrid.CellToWorld(origin, w, d, 1, gz, 0).Z
		makeArchway(mapFolder, zPos, totalW, 17, pal)
		-- Warm flanking braziers for lighting composition and depth
		makeBrazier(mapFolder, Vector3.new(-halfW + 2.5, 0, zPos), pal.Flame, pal.Iron)
		makeBrazier(mapFolder, Vector3.new(halfW - 2.5, 0, zPos), pal.Flame, pal.Iron)
	end

	-- 4. Elevated Side Catwalk on TheLastBastion (verticality!)
	if mapId == "TheLastBastion" then
		local catwalk = makePart(mapFolder, "BastionCatwalk", Vector3.new(totalW - 6, 1.5, 6), CFrame.new(origin + Vector3.new(0, 9.5, TrapGrid.CellToWorld(origin, w, d, 1, 17, 0).Z)), pal.Trim, Enum.Material.Metal)
		catwalk:SetAttribute("RiftSurface", "Ceiling")
		-- Ramps up to catwalk on both sides
		makePart(mapFolder, "RampW", Vector3.new(5, 1, 16), CFrame.new(origin + Vector3.new(-halfW + 5, 4.75, TrapGrid.CellToWorld(origin, w, d, 1, 19, 0).Z)) * CFrame.Angles(math.rad(-32), 0, 0), pal.Stone, Enum.Material.Cobblestone)
		makePart(mapFolder, "RampE", Vector3.new(5, 1, 16), CFrame.new(origin + Vector3.new(halfW - 5, 4.75, TrapGrid.CellToWorld(origin, w, d, 1, 19, 0).Z)) * CFrame.Angles(math.rad(-32), 0, 0), pal.Stone, Enum.Material.Cobblestone)
	end

	-- 5. Background Fortress Spires outside playable bounds (foreground / combat space / background depth!)
	for i, offset in ipairs({
		Vector3.new(-halfW - 28, 18, -halfD - 22),
		Vector3.new(halfW + 28, 22, -halfD - 24),
		Vector3.new(0, 26, -halfD - 36),
		Vector3.new(-halfW - 34, 14, 10),
		Vector3.new(halfW + 34, 16, 12),
	}) do
		makePart(mapFolder, "BgTower_" .. i, Vector3.new(16, 56 + i * 6, 16), CFrame.new(origin + offset), pal.StoneDark, Enum.Material.Slate, false)
		makePart(mapFolder, "BgSpireLight_" .. i, Vector3.new(3, 10, 3), CFrame.new(origin + offset + Vector3.new(0, 20, 0)), pal.Rune, Enum.Material.Neon, false).Transparency = 0.35
	end

	-- 6. Rift Core Monument (Focal Point)
	local coreWorld = TrapGrid.CellToWorld(origin, w, d, mapDef.CoreCell.X, mapDef.CoreCell.Y, 0)
	local coreModel = makeRiftCore(mapFolder, coreWorld, pal.Rune, pal.StoneDark, pal.Trim)

	-- 7. Active Enemy Spawn Portals
	for idx, spCell in ipairs(mapDef.Spawns) do
		local spWorld = TrapGrid.CellToWorld(origin, w, d, spCell.X, spCell.Y, 0)
		makeSpawnPortal(mapFolder, spWorld, idx, pal.StoneDark, pal.Iron)
	end

	-- 8. Safety floor catch below map so fallen players recover cleanly
	local safetyFloor = makePart(mapFolder, "AbyssCatch", Vector3.new(totalW + 80, 2, totalD + 80), CFrame.new(origin + Vector3.new(0, -32, 0)), Color3.fromRGB(10, 10, 14), Enum.Material.SmoothPlastic, false)
	safetyFloor.Transparency = 1

	return blockedCells, hazardParts, coreModel
end

return MapBuilderService

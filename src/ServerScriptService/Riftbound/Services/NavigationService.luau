--!strict
-- Riftbound: Grid Flow-Field Navigation Service (Instant Barricade Path Validation + O(1) Enemy Steering)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TrapGrid = require(ReplicatedStorage.Riftbound.Shared.TrapGrid)

local NavigationService = {}

local gridWidth = 11
local gridDepth = 22
local mapOrigin = Vector3.new(0, 0, 0)
local coreCell = Vector2.new(6, 20)
local spawnCells: { Vector2 } = {}

-- Cell states: 0 = walkable, 1 = static obstacle/pit/wall, 2 = barricade
local grid: { [number]: { [number]: number } } = {}
local distField: { [number]: { [number]: number } } = {}
local flowField: { [number]: { [number]: Vector3 } } = {}

local DIRS = {
	{ 1, 0 },
	{ -1, 0 },
	{ 0, 1 },
	{ 0, -1 },
}

local function inBounds(gx: number, gz: number): boolean
	return gx >= 1 and gx <= gridWidth and gz >= 1 and gz <= gridDepth
end

function NavigationService.InitGrid(origin: Vector3, w: number, d: number, core: Vector2, spawns: { Vector2 }, blockedCells: { [string]: boolean })
	mapOrigin = origin
	gridWidth = w
	gridDepth = d
	coreCell = core
	spawnCells = spawns

	grid = {}
	for gx = 1, w do
		grid[gx] = {}
		for gz = 1, d do
			local key = tostring(gx) .. "_" .. tostring(gz)
			if blockedCells[key] then
				grid[gx][gz] = 1
			else
				grid[gx][gz] = 0
			end
		end
	end

	-- Ensure core and spawns are always walkable
	if inBounds(core.X, core.Y) then
		grid[core.X][core.Y] = 0
	end
	for _, s in ipairs(spawns) do
		if inBounds(s.X, s.Y) then
			grid[s.X][s.Y] = 0
		end
	end

	NavigationService.RebuildFlowField()
end

function NavigationService.IsWalkable(gx: number, gz: number): boolean
	if not inBounds(gx, gz) then
		return false
	end
	return grid[gx][gz] == 0
end

function NavigationService.IsCoreOrSpawnCell(gx: number, gz: number): boolean
	if math.abs(gx - coreCell.X) <= 1 and math.abs(gz - coreCell.Y) <= 1 then
		return true
	end
	for _, s in ipairs(spawnCells) do
		if math.abs(gx - s.X) <= 1 and math.abs(gz - s.Y) <= 1 then
			return true
		end
	end
	return false
end

local function runBFS(tempBlockedX: number?, tempBlockedZ: number?): { [number]: { [number]: number } }
	local dist: { [number]: { [number]: number } } = {}
	for gx = 1, gridWidth do
		dist[gx] = {}
		for gz = 1, gridDepth do
			dist[gx][gz] = 999999
		end
	end

	local queueX: { number } = {}
	local queueZ: { number } = {}
	local head = 1
	local tail = 1

	dist[coreCell.X][coreCell.Y] = 0
	queueX[1] = coreCell.X
	queueZ[1] = coreCell.Y

	while head <= tail do
		local cx = queueX[head]
		local cz = queueZ[head]
		head += 1
		local nextD = dist[cx][cz] + 1

		for _, dir in ipairs(DIRS) do
			local nx = cx + dir[1]
			local nz = cz + dir[2]
			if inBounds(nx, nz) and dist[nx][nz] > nextD then
				local blocked = (grid[nx][nz] ~= 0) or (tempBlockedX == nx and tempBlockedZ == nz)
				if not blocked then
					dist[nx][nz] = nextD
					tail += 1
					queueX[tail] = nx
					queueZ[tail] = nz
				end
			end
		end
	end

	return dist
end

function NavigationService.CanPlaceBarricade(gx: number, gz: number): boolean
	if not inBounds(gx, gz) then
		return false
	end
	if grid[gx][gz] ~= 0 then
		return false
	end
	if NavigationService.IsCoreOrSpawnCell(gx, gz) then
		return false
	end

	local testDist = runBFS(gx, gz)
	for _, sp in ipairs(spawnCells) do
		if not inBounds(sp.X, sp.Y) or testDist[sp.X][sp.Y] >= 999999 then
			return false
		end
	end
	return true
end

function NavigationService.SetBarricade(gx: number, gz: number, placed: boolean)
	if not inBounds(gx, gz) then
		return
	end
	if placed then
		grid[gx][gz] = 2
	else
		if grid[gx][gz] == 2 then
			grid[gx][gz] = 0
		end
	end
	NavigationService.RebuildFlowField()
end

function NavigationService.RebuildFlowField()
	distField = runBFS(nil, nil)
	flowField = {}

	for gx = 1, gridWidth do
		flowField[gx] = {}
		for gz = 1, gridDepth do
			local bestX, bestZ = gx, gz
			local bestD = distField[gx][gz]
			for _, dir in ipairs(DIRS) do
				local nx, nz = gx + dir[1], gz + dir[2]
				if inBounds(nx, nz) and distField[nx][nz] < bestD then
					bestD = distField[nx][nz]
					bestX, bestZ = nx, nz
				end
			end
			if bestX == gx and bestZ == gz then
				-- Fallback toward core world pos
				local curW = TrapGrid.CellToWorld(mapOrigin, gridWidth, gridDepth, gx, gz, 0)
				local coreW = TrapGrid.CellToWorld(mapOrigin, gridWidth, gridDepth, coreCell.X, coreCell.Y, 0)
				local delta = coreW - curW
				flowField[gx][gz] = if delta.Magnitude > 0.1 then delta.Unit else Vector3.new(0, 0, 1)
			else
				local curW = TrapGrid.CellToWorld(mapOrigin, gridWidth, gridDepth, gx, gz, 0)
				local nextW = TrapGrid.CellToWorld(mapOrigin, gridWidth, gridDepth, bestX, bestZ, 0)
				flowField[gx][gz] = (nextW - curW).Unit
			end
		end
	end
end

function NavigationService.GetFlowDirection(worldPos: Vector3): Vector3
	local gx, gz = TrapGrid.WorldToCell(mapOrigin, gridWidth, gridDepth, worldPos)
	gx = math.clamp(gx, 1, gridWidth)
	gz = math.clamp(gz, 1, gridDepth)
	local col = flowField[gx]
	if col and col[gz] then
		return col[gz]
	end
	local coreW = TrapGrid.CellToWorld(mapOrigin, gridWidth, gridDepth, coreCell.X, coreCell.Y, 0)
	local delta = Vector3.new(coreW.X - worldPos.X, 0, coreW.Z - worldPos.Z)
	return if delta.Magnitude > 0.1 then delta.Unit else Vector3.new(0, 0, 1)
end

function NavigationService.GetCoreWorldPos(): Vector3
	return TrapGrid.CellToWorld(mapOrigin, gridWidth, gridDepth, coreCell.X, coreCell.Y, mapOrigin.Y + 3)
end

function NavigationService.GetSpawnWorldPositions(): { Vector3 }
	local out = {}
	for _, sp in ipairs(spawnCells) do
		table.insert(out, TrapGrid.CellToWorld(mapOrigin, gridWidth, gridDepth, sp.X, sp.Y, mapOrigin.Y + 3))
	end
	return out
end

return NavigationService

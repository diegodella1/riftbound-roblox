--!strict
-- Riftbound: Shared Grid & Surface Placement Helpers

local GameConfig = require(script.Parent.Parent.Config.GameConfig)

local TrapGrid = {}

TrapGrid.CELL_SIZE = GameConfig.PLAYER.GridSize -- 6 studs

function TrapGrid.CellToWorld(mapOrigin: Vector3, gridWidth: number, gridDepth: number, gx: number, gz: number, y: number?): Vector3
	local halfW = (gridWidth * TrapGrid.CELL_SIZE) / 2
	local halfD = (gridDepth * TrapGrid.CELL_SIZE) / 2
	local wx = mapOrigin.X - halfW + (gx - 0.5) * TrapGrid.CELL_SIZE
	local wz = mapOrigin.Z - halfD + (gz - 0.5) * TrapGrid.CELL_SIZE
	return Vector3.new(wx, y or mapOrigin.Y, wz)
end

function TrapGrid.WorldToCell(mapOrigin: Vector3, gridWidth: number, gridDepth: number, worldPos: Vector3): (number, number)
	local halfW = (gridWidth * TrapGrid.CELL_SIZE) / 2
	local halfD = (gridDepth * TrapGrid.CELL_SIZE) / 2
	local gx = math.floor((worldPos.X - (mapOrigin.X - halfW)) / TrapGrid.CELL_SIZE) + 1
	local gz = math.floor((worldPos.Z - (mapOrigin.Z - halfD)) / TrapGrid.CELL_SIZE) + 1
	return gx, gz
end

function TrapGrid.CellKey(gx: number, gz: number, surface: string): string
	return string.format("%s_%d_%d", surface, gx, gz)
end

function TrapGrid.ClassifySurface(normal: Vector3): string
	if normal.Y > 0.65 then
		return "Floor"
	elseif normal.Y < -0.65 then
		return "Ceiling"
	else
		return "Wall"
	end
end

function TrapGrid.SnapWallPosition(hitPos: Vector3, normal: Vector3): (Vector3, CFrame)
	local cs = TrapGrid.CELL_SIZE
	local snappedX = math.floor(hitPos.X / cs + 0.5) * cs
	local snappedZ = math.floor(hitPos.Z / cs + 0.5) * cs
	local snappedY = math.clamp(math.floor(hitPos.Y / cs + 0.5) * cs, 4.5, 11.5)
	local pos: Vector3
	if math.abs(normal.X) > math.abs(normal.Z) then
		pos = Vector3.new(hitPos.X + normal.X * 0.35, snappedY, snappedZ)
	else
		pos = Vector3.new(snappedX, snappedY, hitPos.Z + normal.Z * 0.35)
	end
	local cf = CFrame.lookAt(pos, pos + normal)
	return pos, cf
end

function TrapGrid.IsFiniteVector3(v: any): boolean
	if typeof(v) ~= "Vector3" then
		return false
	end
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z
		and math.abs(v.X) < 1e6 and math.abs(v.Y) < 1e6 and math.abs(v.Z) < 1e6
end

return TrapGrid

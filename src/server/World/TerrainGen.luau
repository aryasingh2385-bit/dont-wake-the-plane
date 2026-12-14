--!strict
-- Procedural terrain for the sleeping planet's surface.
-- A single analytic height function drives the voxels, so props can query the
-- exact ground height anywhere (HeightAt) without raycasting.

local World = require(game:GetService("ReplicatedStorage").Shared.Config.World)

local TerrainGen = {}

local SEED = 7.31
local R = World.PLANET_RADIUS
local HALF = World.HALF_SIZE

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function falloff(d: number, r: number): number
	return smooth(1 - d / r)
end
local function dist2(x: number, z: number, cx: number, cz: number): number
	return math.sqrt((x - cx) ^ 2 + (z - cz) ^ 2)
end

TerrainGen.WATER_LEVEL = -2
TerrainGen.LAKE = Vector3.new(170, 0, 250)
TerrainGen.LAKE_R = 60

-- Ground height at world (x, z).
function TerrainGen.HeightAt(x: number, z: number): number
	local n1 = math.noise(x / 190, z / 190, SEED)
	local n2 = math.noise(x / 55, z / 55, SEED + 3.3)
	local h = 4 + n1 * 14 + n2 * 3.5
	-- planet curvature: the horizon visibly falls away
	h -= (x * x + z * z) / (2 * R)

	-- Lullaby Camp plateau (the Great Pillow sits on it)
	local dc = dist2(x, z, 0, 0)
	h = h + (8 - h) * falloff(dc - 70, 50)

	-- Snoring Hills over the Glowing Caves
	local dh = dist2(x, z, 330, -140)
	h += 78 * falloff(dh, 150) ^ 0.75

	-- Snore Crater (a nostril): raised rim and a deep bowl
	local dn = dist2(x, z, -390, 170)
	h += 30 * math.exp(-((dn - 72) / 24) ^ 2)
	h -= 46 * falloff(dn, 62)

	-- Nightmare Hollow: an elongated ravine
	local dx, dz = x - 340, (z - 300) * 1.6
	local dr = math.sqrt(dx * dx + dz * dz)
	h -= 40 * falloff(dr, 110)

	-- The Brow behind the Eyelid
	local db = dist2(x, z, 0, -580)
	h += 55 * falloff(db, 230)

	-- Drool Lake
	local dl = dist2(x, z, TerrainGen.LAKE.X, TerrainGen.LAKE.Z)
	h -= 16 * falloff(dl, TerrainGen.LAKE_R)

	-- soft raised rim at the world's edge so players feel the boundary
	local edge = math.max(math.abs(x), math.abs(z))
	h += 60 * smooth((edge - (HALF - 70)) / 70)
	return h
end

-- Which zone material set applies at (x, z, h).
function TerrainGen.MaterialAt(x: number, z: number, h: number, depth: number): Enum.Material
	if depth > 12 then
		return Enum.Material.Rock
	end
	local dh = dist2(x, z, 330, -140)
	if dh < 150 then
		return if depth > 3 then Enum.Material.Slate else (if h > 40 then Enum.Material.Rock else Enum.Material.Grass)
	end
	local dn = dist2(x, z, -390, 170)
	if dn < 100 then
		return if dn < 60 then Enum.Material.Salt else Enum.Material.Sand
	end
	local dx, dz = x - 340, (z - 300) * 1.6
	if math.sqrt(dx * dx + dz * dz) < 120 then
		return if h < -20 then Enum.Material.CrackedLava else Enum.Material.Basalt
	end
	if dist2(x, z, 0, -560) < 220 then
		return if depth > 2 then Enum.Material.Mud else Enum.Material.Ground
	end
	if dist2(x, z, -270, -170) < 160 then
		return Enum.Material.LeafyGrass
	end
	if dist2(x, z, TerrainGen.LAKE.X, TerrainGen.LAKE.Z) < TerrainGen.LAKE_R then
		return Enum.Material.Sand
	end
	if dist2(x, z, -200, 390) < 120 then
		return Enum.Material.Pavement
	end
	return if depth > 2 then Enum.Material.Ground else Enum.Material.Grass
end

function TerrainGen.SetColors(terrain: Terrain)
	local M = Enum.Material
	terrain:SetMaterialColor(M.Grass, Color3.fromRGB(190, 162, 236))
	terrain:SetMaterialColor(M.LeafyGrass, Color3.fromRGB(122, 196, 200))
	terrain:SetMaterialColor(M.Rock, Color3.fromRGB(150, 138, 196))
	terrain:SetMaterialColor(M.Slate, Color3.fromRGB(92, 96, 150))
	terrain:SetMaterialColor(M.Basalt, Color3.fromRGB(58, 38, 82))
	terrain:SetMaterialColor(M.CrackedLava, Color3.fromRGB(196, 80, 255))
	terrain:SetMaterialColor(M.Sand, Color3.fromRGB(246, 214, 228))
	terrain:SetMaterialColor(M.Salt, Color3.fromRGB(222, 226, 255))
	terrain:SetMaterialColor(M.Ground, Color3.fromRGB(232, 172, 176))
	terrain:SetMaterialColor(M.Mud, Color3.fromRGB(150, 104, 140))
	terrain:SetMaterialColor(M.Pavement, Color3.fromRGB(200, 150, 140))
	terrain.WaterColor = Color3.fromRGB(150, 120, 255)
	terrain.WaterTransparency = 0.35
	terrain.WaterReflectance = 0.6
	terrain.WaterWaveSize = 0.12
	terrain.WaterWaveSpeed = 6
	terrain.Decoration = true
	pcall(function()
		(terrain :: any).GrassLength = 0.9
	end)
end

-- Writes all voxels. Yields periodically to keep the server responsive.
function TerrainGen.Generate(terrain: Terrain)
	TerrainGen.SetColors(terrain)
	local RES = 4
	local CHUNK = 64
	local YMIN, YMAX = -72, 140
	local ny = (YMAX - YMIN) // RES
	local lake = TerrainGen.LAKE
	local count = 0
	for cx = -HALF, HALF - 1, CHUNK do
		for cz = -HALF, HALF - 1, CHUNK do
			local mats, occ = {}, {}
			local nx = CHUNK // RES
			for ix = 1, nx do
				local mx, ox = table.create(ny), table.create(ny)
				mats[ix], occ[ix] = mx, ox
				for iy = 1, ny do
					mx[iy], ox[iy] = table.create(nx), table.create(nx)
				end
				local x = cx + (ix - 0.5) * RES
				for iz = 1, nx do
					local z = cz + (iz - 0.5) * RES
					local h = TerrainGen.HeightAt(x, z)
					local inLake = (x - lake.X) ^ 2 + (z - lake.Z) ^ 2 < (TerrainGen.LAKE_R - 4) ^ 2
					for iy = 1, ny do
						local y0 = YMIN + (iy - 1) * RES
						local fill = math.clamp((h - y0) / RES, 0, 1)
						if fill > 0 then
							mx[iy][iz] = TerrainGen.MaterialAt(x, z, h, h - y0)
							ox[iy][iz] = fill
						elseif inLake and y0 < TerrainGen.WATER_LEVEL then
							mx[iy][iz] = Enum.Material.Water
							ox[iy][iz] = 1
						else
							mx[iy][iz] = Enum.Material.Air
							ox[iy][iz] = 0
						end
					end
				end
			end
			local region = Region3.new(Vector3.new(cx, YMIN, cz), Vector3.new(cx + CHUNK, YMIN + ny * RES, cz + CHUNK))
			terrain:WriteVoxels(region, RES, mats, occ)
			count += 1
			if count % 6 == 0 then
				task.wait()
			end
		end
	end
end

-- Carves a tunnel of air spheres between points.
function TerrainGen.CarveTunnel(terrain: Terrain, points: { Vector3 }, radius: number)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local steps = math.max(1, math.ceil((b - a).Magnitude / (radius * 0.5)))
		for s = 0, steps do
			terrain:FillBall(a:Lerp(b, s / steps), radius, Enum.Material.Air)
		end
	end
end

return TerrainGen

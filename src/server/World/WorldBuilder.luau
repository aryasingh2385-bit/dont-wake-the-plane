--!strict
-- Builds the whole sleeping planet at server start: terrain, biomes, landmarks,
-- resource nodes, Dream Pores, portals, discoveries, hazards and secret areas.
-- Deterministic (seeded) so every server gets the same map.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local World = require(Shared.Config.World)
local Build = require(script.Parent.Build)
local TerrainGen = require(script.Parent.TerrainGen)
local NodeFactory = require(script.Parent.NodeFactory)

local WorldBuilder = {}

local rng = Random.new(1337)
local H = TerrainGen.HeightAt
local root: Folder
local nodes: Folder

local function ground(x: number, z: number): Vector3
	return Vector3.new(x, H(x, z), z)
end

local function scatter(center: Vector3, radius: number, count: number, minGap: number, avoid: { Vector3 }?): { Vector3 }
	local out = {}
	local tries = 0
	while #out < count and tries < count * 40 do
		tries += 1
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber()) * radius
		local p = Vector3.new(center.X + math.cos(a) * r, 0, center.Z + math.sin(a) * r)
		local ok = true
		for _, q in out do
			if (Vector3.new(q.X, 0, q.Z) - p).Magnitude < minGap then
				ok = false
				break
			end
		end
		if ok and avoid then
			for _, q in avoid do
				if (Vector3.new(q.X, 0, q.Z) - p).Magnitude < minGap * 1.5 then
					ok = false
					break
				end
			end
		end
		if ok and p.Magnitude > 95 then -- keep the camp clear
			table.insert(out, ground(p.X, p.Z))
		end
	end
	return out
end

-------------------------------------------------------------------------------
-- Lighting & atmosphere (clients animate these further per planet state)
-------------------------------------------------------------------------------
local function setupLighting()
	Lighting.Ambient = Color3.fromRGB(110, 100, 160)
	Lighting.OutdoorAmbient = Color3.fromRGB(150, 130, 190)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 220, 240)
	Lighting.ClockTime = 17.6
	Lighting.GeographicLatitude = 20
	Lighting.ExposureCompensation = 0.15
	for _, c in Lighting:GetChildren() do
		if c:IsA("PostEffect") or c:IsA("Atmosphere") or c:IsA("Sky") then
			c:Destroy()
		end
	end
	local atm = Instance.new("Atmosphere")
	atm.Density = 0.28
	atm.Offset = 0.15
	atm.Color = Color3.fromRGB(230, 190, 255)
	atm.Decay = Color3.fromRGB(150, 110, 200)
	atm.Glare = 0.4
	atm.Haze = 1.6
	atm.Parent = Lighting
	local sky = Instance.new("Sky")
	sky.StarCount = 6000
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 14
	sky.MoonAngularSize = 22
	sky.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.7
	bloom.Size = 30
	bloom.Threshold = 1.6
	bloom.Parent = Lighting
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "Mood"
	cc.Saturation = 0.15
	cc.Contrast = 0.05
	cc.TintColor = Color3.fromRGB(255, 245, 255)
	cc.Parent = Lighting
	local rays = Instance.new("SunRaysEffect")
	rays.Intensity = 0.06
	rays.Spread = 0.6
	rays.Parent = Lighting
	local dof = Instance.new("DepthOfFieldEffect")
	dof.FarIntensity = 0.12
	dof.FocusDistance = 120
	dof.InFocusRadius = 80
	dof.NearIntensity = 0
	dof.Parent = Lighting
end

-------------------------------------------------------------------------------
-- Lullaby Camp: the Great Pillow, Sleep-o-Meter, workbench, leaderboard
-------------------------------------------------------------------------------
local function buildCamp()
	local camp = Build.Folder("Camp", root)
	local base = 8
	-- The Great Pillow
	local pillowColor = Color3.fromRGB(255, 246, 236)
	local pillow = Build.Part({ Name = "GreatPillow", Size = Vector3.new(110, 8, 84), CFrame = CFrame.new(0, base + 4, 0),
		Color = pillowColor, Material = Enum.Material.Fabric, Parent = camp })
	Build.Tag(pillow, "Breathing")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local corner = Build.Ellipsoid(Vector3.new(22, 12, 22), CFrame.new(sx * 52, base + 5, sz * 39), pillowColor, Enum.Material.Fabric, camp, false)
			corner.Name = "PillowCorner"
			local tassel = Build.Ball(3, Vector3.new(sx * 60, base + 6, sz * 46), Color3.fromRGB(255, 200, 120), Enum.Material.Neon, camp, false)
			Build.Light(tassel, Color3.fromRGB(255, 210, 150), 16, 0.8)
		end
	end
	-- seam piping
	for _, z in { -42, 42 } do
		Build.Part({ Name = "Piping", Size = Vector3.new(104, 1.2, 1.2), CFrame = CFrame.new(0, base + 8.2, z), Color = Color3.fromRGB(255, 190, 210), Material = Enum.Material.Fabric, Parent = camp })
	end
	-- step cushions so you can climb on
	for _, z in { -50, 50 } do
		Build.Part({ Name = "StepCushion", Size = Vector3.new(26, 4, 12), CFrame = CFrame.new(0, base + 2, z), Color = Color3.fromRGB(255, 210, 230), Material = Enum.Material.Fabric, Parent = camp })
	end
	for _, x in { -61, 61 } do
		Build.Part({ Name = "StepCushion", Size = Vector3.new(12, 4, 26), CFrame = CFrame.new(x, base + 2, 0), Color = Color3.fromRGB(210, 230, 255), Material = Enum.Material.Fabric, Parent = camp })
	end
	local top = base + 8

	-- Spawn
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.CFrame = CFrame.new(0, top + 0.5, 26)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = camp
	for _, d in spawn:GetChildren() do
		d:Destroy()
	end
	Build.Ring(CFrame.new(0, top + 0.3, 26) * CFrame.Angles(math.rad(90), 0, 0), 7, 0.5, 20, Color3.fromRGB(255, 220, 255), Enum.Material.Neon, camp)

	-- Pillow Heart: the lullaby focal point (prompt enabled while AWAKE)
	local pedestal = Build.Cylinder(3, 10, CFrame.new(0, top + 1.5, 0), Color3.fromRGB(230, 210, 255), Enum.Material.Marble, camp, true)
	pedestal.Name = "HeartPedestal"
	local heart = Build.Ball(7, Vector3.new(0, top + 7, 0), Color3.fromRGB(255, 160, 220), Enum.Material.Neon, camp, false)
	heart.Name = "PillowHeart"
	heart.CanQuery = true
	Build.Light(heart, Color3.fromRGB(255, 170, 230), 30, 1.5)
	Build.Sparkles(heart, Color3.fromRGB(255, 200, 255), 6, 0.5, 2)
	Build.Tag(heart, "Heartbeat")

	-- Lullaby Stones
	for i = 1, 5 do
		local a = (i / 5) * math.pi * 2 + 0.3
		local p = Vector3.new(math.cos(a) * 22, top, math.sin(a) * 17)
		local stone = Build.Part({ Name = "LullabyStone", Size = Vector3.new(3, 9, 2), CFrame = CFrame.lookAt(p + Vector3.new(0, 4.5, 0), Vector3.new(0, top + 4.5, 0)),
			Color = Color3.fromRGB(180, 170, 230), Material = Enum.Material.Slate, Parent = camp })
		local rune = Build.Part({ Name = "Rune", Size = Vector3.new(1.6, 1.6, 0.3), CFrame = stone.CFrame * CFrame.new(0, 1.5, -1.05),
			Color = Color3.fromRGB(170, 200, 255), Material = Enum.Material.Neon, CanCollide = false, Parent = camp })
		Build.Tag(rune, "LullabyRune")
	end

	-- Sleep-o-Meter: a giant glass tube whose fill is the server's wakefulness
	local mx, mz = -38, -26
	Build.Cylinder(2, 12, CFrame.new(mx, top + 1, mz), Color3.fromRGB(120, 100, 170), Enum.Material.Metal, camp, true)
	local tube = Build.Cylinder(40, 7, CFrame.new(mx, top + 22, mz), Color3.fromRGB(230, 230, 255), Enum.Material.Glass, camp, true)
	tube.Name = "MeterTube"
	tube.Transparency = 0.6
	local fill = Build.Cylinder(1, 5.6, CFrame.new(mx, top + 2.5, mz), Color3.fromRGB(120, 140, 255), Enum.Material.Neon, camp, false)
	fill.Name = "MeterFill"
	fill:SetAttribute("BaseY", top + 2)
	fill:SetAttribute("MaxHeight", 39)
	Build.Ball(8, Vector3.new(mx, top + 43, mz), Color3.fromRGB(255, 240, 150), Enum.Material.Neon, camp, false).Name = "MeterBulb"
	local sign = Build.Part({ Name = "MeterSign", Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(mx, top + 48, mz), Transparency = 1, CanCollide = false, Parent = camp })
	Build.Label(sign, "SLEEP-O-METER", Color3.fromRGB(255, 240, 180), 0, 200, 30)

	-- Dream Workbench
	local bench = Build.Part({ Name = "Workbench", Size = Vector3.new(12, 3.5, 6), CFrame = CFrame.new(32, top + 1.75, -20) * CFrame.Angles(0, math.rad(-30), 0),
		Color = Color3.fromRGB(240, 200, 170), Material = Enum.Material.Wood, Parent = camp })
	Build.Tag(bench, "Workbench")
	local gizmo = Build.Ball(2.5, bench.Position + Vector3.new(0, 3.5, 0), Color3.fromRGB(130, 255, 200), Enum.Material.Neon, camp, false)
	Build.Sparkles(gizmo, Color3.fromRGB(130, 255, 200), 4)
	Build.Light(gizmo, Color3.fromRGB(130, 255, 200), 14, 1)
	Build.Label(bench, "Dream Workbench", Color3.fromRGB(180, 255, 220), 6, 80)

	-- Leaderboard board
	local board = Build.Part({ Name = "LeaderboardBoard", Size = Vector3.new(18, 14, 1), CFrame = CFrame.new(38, top + 9, 18) * CFrame.Angles(0, math.rad(-120), 0),
		Color = Color3.fromRGB(60, 40, 100), Material = Enum.Material.SmoothPlastic, Parent = camp })
	for _, sx in { -1, 1 } do
		Build.Cylinder(16, 1.2, board.CFrame * CFrame.new(sx * 9.5, -1, 0), Color3.fromRGB(240, 220, 200), Enum.Material.Wood, camp, true)
	end

	-- Tents and lanterns around the plateau
	local tentColors = { Color3.fromRGB(255, 180, 200), Color3.fromRGB(180, 220, 255), Color3.fromRGB(255, 230, 170), Color3.fromRGB(200, 255, 210) }
	for i = 1, 6 do
		local a = (i / 6) * math.pi * 2 + 0.5
		local p = Vector3.new(math.cos(a) * 92, 0, math.sin(a) * 92)
		p = Vector3.new(p.X, H(p.X, p.Z), p.Z)
		local cf = CFrame.lookAt(p, Vector3.new(0, p.Y, 0))
		local col = tentColors[(i % #tentColors) + 1]
		for side = -1, 1, 2 do
			local wedge = Instance.new("WedgePart")
			wedge.Anchored = true
			wedge.Size = Vector3.new(10, 7, 5)
			wedge.CFrame = cf * CFrame.new(0, 3.5, side * 2.5) * (if side > 0 then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
			wedge.Color = col
			wedge.Material = Enum.Material.Fabric
			wedge.Name = "Tent"
			wedge.Parent = camp
		end
		local lamp = Build.Ball(1.6, p + Vector3.new(5, 7, 0), Color3.fromRGB(255, 230, 170), Enum.Material.Neon, camp, false)
		Build.Light(lamp, Color3.fromRGB(255, 210, 160), 20, 1)
		Build.Segment(p + Vector3.new(5, 0, 0), lamp.Position, 0.4, Color3.fromRGB(110, 90, 140), Enum.Material.Metal, camp, true)
	end

	-- Directional signposts
	for _, z in World.Zones do
		if not z.hidden and z.id ~= "Camp" then
			local dir = Vector3.new(z.center.X, 0, z.center.Z).Unit
			local p = dir * 104
			p = Vector3.new(p.X, H(p.X, p.Z), p.Z)
			local post = Build.Segment(p, p + Vector3.new(0, 7, 0), 0.6, Color3.fromRGB(240, 220, 200), Enum.Material.Wood, camp, true)
			local plank = Build.Part({ Name = "SignPlank", Size = Vector3.new(0.4, 1.6, 6), CFrame = CFrame.lookAt(p + Vector3.new(0, 6.2, 0), p + Vector3.new(0, 6.2, 0) + dir) * CFrame.new(0, 0, -2.5),
				Color = z.color, Material = Enum.Material.Wood, Parent = camp })
			Build.Label(plank, z.name, z.color, 2, 70, 18)
			local _ = post
		end
	end
	return top
end

-------------------------------------------------------------------------------
-- Biomes
-------------------------------------------------------------------------------
local function buildMeadow()
	local meadow = Build.Folder("Meadow", root)
	local center = World.ZoneById.Meadow.center
	-- Dream Dust puffs: many in the meadow, a ring around camp, some everywhere
	for _, p in scatter(center, 150, 34, 12) do
		NodeFactory.DreamDust(p, nodes)
	end
	for _, p in scatter(Vector3.zero, 160, 18, 14) do
		NodeFactory.DreamDust(p, nodes)
	end
	-- Snorecap mushrooms: big bouncy decor
	for _, p in scatter(center, 170, 14, 22) do
		local h = rng:NextNumber(5, 12)
		Build.Cylinder(h, 1.6, CFrame.new(p + Vector3.new(0, h / 2, 0)), Color3.fromRGB(250, 240, 230), Enum.Material.SmoothPlastic, meadow, true)
		local cap = Build.Ellipsoid(Vector3.new(h * 1.2, h * 0.45, h * 1.2), CFrame.new(p + Vector3.new(0, h, 0)), Color3.fromRGB(255, 140, 190), Enum.Material.SmoothPlastic, meadow, false)
		for _ = 1, 4 do
			Build.Ball(h * 0.12, cap.Position + Vector3.new(rng:NextNumber(-h * 0.4, h * 0.4), h * 0.18, rng:NextNumber(-h * 0.4, h * 0.4)), Color3.fromRGB(255, 250, 230), Enum.Material.Neon, meadow, false)
		end
		-- the cap is a bounce pad
		local pad = Build.Part({ Name = "CapPad", Size = Vector3.new(h, 1, h), CFrame = CFrame.new(p + Vector3.new(0, h + h * 0.18, 0)), Transparency = 1, Parent = meadow })
		pad:SetAttribute("Power", 90 + h * 3)
		Build.Tag(pad, "BouncePad")
	end
	-- Snoozler Nest
	local nest = ground(150, 190)
	for i = 1, 10 do
		local a = i / 10 * math.pi * 2
		Build.Ellipsoid(Vector3.new(8, 3, 4), CFrame.new(nest + Vector3.new(math.cos(a) * 7, 1, math.sin(a) * 7)) * CFrame.Angles(0, -a, 0),
			Color3.fromRGB(240, 220, 190), Enum.Material.Fabric, meadow, false)
	end
	WorldBuilder.Discovery("SnoozlerNest", nest + Vector3.new(0, 3, 0), 12)
	WorldBuilder.SnoozlerHome = nest
	-- Sunset Bench overlooking Drool Lake
	local bp = ground(120, 300)
	local benchSeat = Build.Part({ Name = "Bench", Size = Vector3.new(8, 0.6, 2.4), CFrame = CFrame.lookAt(bp + Vector3.new(0, 2, 0), ground(170, 250) + Vector3.new(0, 2, 0)),
		Color = Color3.fromRGB(230, 200, 170), Material = Enum.Material.Wood, Parent = meadow })
	Build.Part({ Name = "BenchBack", Size = Vector3.new(8, 2.4, 0.5), CFrame = benchSeat.CFrame * CFrame.new(0, 1.4, 1.1), Color = benchSeat.Color, Material = Enum.Material.Wood, Parent = meadow })
	WorldBuilder.Discovery("BenchView", bp + Vector3.new(0, 3, 0), 9)
	-- Lily-pillows on the lake
	for _ = 1, 8 do
		local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(10, 45)
		local lp = TerrainGen.LAKE + Vector3.new(math.cos(a) * r, TerrainGen.WATER_LEVEL + 0.3, math.sin(a) * r)
		Build.Cylinder(0.6, rng:NextNumber(5, 9), CFrame.new(lp), Color3.fromRGB(190, 255, 210), Enum.Material.SmoothPlastic, meadow, true)
		Build.Ball(1.2, lp + Vector3.new(0, 1, 0), Color3.fromRGB(255, 200, 240), Enum.Material.Neon, meadow, false)
	end
	-- Grumble geysers (active when Irritated)
	for _, gp in { ground(40, 200), ground(200, 80), ground(-120, 120) } do
		WorldBuilder.Geyser(gp, meadow)
	end
end

local function buildForest()
	local forest = Build.Folder("Forest", root)
	local center = World.ZoneById.Forest.center
	for _, p in scatter(center, 140, 42, 17) do
		NodeFactory.PillowTree(p, rng:NextNumber(0.8, 1.3), nodes, true)
	end
	-- decorative trees elsewhere (not harvestable)
	for _, p in scatter(Vector3.new(-120, 0, 60), 120, 14, 25) do
		NodeFactory.PillowTree(p, rng:NextNumber(0.9, 1.4), forest, false)
	end
	-- The Elder Pillow Tree
	local ep = ground(center.X - 20, center.Z - 30)
	NodeFactory.PillowTree(ep, 3.2, forest, false)
	WorldBuilder.Discovery("ElderTree", ep + Vector3.new(0, 6, 0), 16)
	-- fireflies
	for _, p in scatter(center, 120, 10, 30) do
		local f = Build.Part({ Name = "Fireflies", Size = Vector3.one, CFrame = CFrame.new(p + Vector3.new(0, 6, 0)), Transparency = 1, CanCollide = false, Parent = forest })
		Build.Sparkles(f, Color3.fromRGB(255, 255, 170), 3, 0.25, 1.5)
	end
end

local function buildCaves()
	local caves = Build.Folder("Caves", root)
	local terrain = workspace.Terrain
	local entrance = ground(205, -105)
	local y = entrance.Y + 5
	local path = {
		Vector3.new(190, y, -100),
		Vector3.new(250, y, -118),
		Vector3.new(300, y + 2, -136),
		Vector3.new(335, y + 4, -145),
	}
	TerrainGen.CarveTunnel(terrain, path, 11)
	terrain:FillBall(Vector3.new(335, y + 8, -145), 28, Enum.Material.Air) -- Crystal Choir grotto
	local deep = { Vector3.new(345, y + 2, -160), Vector3.new(360, y - 10, -180), Vector3.new(372, y - 24, -196) }
	TerrainGen.CarveTunnel(terrain, deep, 8)
	terrain:FillBall(Vector3.new(375, y - 26, -200), 18, Enum.Material.Air) -- Hollow of Echoes
	-- flat floors so walking is smooth
	local floorPath = { path[1], path[2], path[3], path[4] }
	for i = 1, #floorPath - 1 do
		local a, b = floorPath[i], floorPath[i + 1]
		local mid = (a + b) / 2 - Vector3.new(0, 9, 0)
		terrain:FillBlock(CFrame.lookAt(mid, b - Vector3.new(0, 9, 0)), Vector3.new(16, 4, (b - a).Magnitude + 6), Enum.Material.Slate)
	end
	terrain:FillBlock(CFrame.new(335, y - 12, -145), Vector3.new(40, 4, 40), Enum.Material.Slate)
	terrain:FillBlock(CFrame.new(375, y - 37, -200), Vector3.new(24, 4, 24), Enum.Material.Slate)
	local floorY = y - 10
	-- crystals along the tunnel and grotto
	for i = 1, #path - 1 do
		for s = 0.2, 0.8, 0.3 do
			local p = path[i]:Lerp(path[i + 1], s)
			local side = (if math.floor(s * 10) % 2 == 0 then 1 else -1) * 5
			NodeFactory.SleepCrystal(Vector3.new(p.X + side * 0.3, floorY, p.Z + side), nodes)
		end
	end
	for i = 1, 9 do
		local a = i / 9 * math.pi * 2
		NodeFactory.SleepCrystal(Vector3.new(335 + math.cos(a) * 15, floorY, -145 + math.sin(a) * 15), nodes)
	end
	-- giant choir crystal
	local choir = Build.Part({ Name = "ChoirCrystal", Size = Vector3.new(5, 22, 5), CFrame = CFrame.new(335, floorY + 11, -145) * CFrame.Angles(0, math.rad(45), math.rad(8)),
		Color = Color3.fromRGB(150, 220, 255), Material = Enum.Material.Neon, Transparency = 0.1, Parent = caves })
	Build.Light(choir, Color3.fromRGB(140, 210, 255), 40, 2, true)
	Build.Tag(choir, "Heartbeat")
	WorldBuilder.Discovery("CrystalHeart", Vector3.new(335, floorY + 4, -145), 14)
	-- Hollow of Echoes
	local echoFloor = y - 35
	for i = 1, 5 do
		local a = i / 5 * math.pi * 2
		NodeFactory.SleepCrystal(Vector3.new(375 + math.cos(a) * 9, echoFloor, -200 + math.sin(a) * 9), nodes)
	end
	local echo = Build.Ball(3, Vector3.new(375, echoFloor + 6, -200), Color3.fromRGB(200, 240, 255), Enum.Material.Neon, caves, false)
	Build.Light(echo, Color3.fromRGB(180, 230, 255), 30, 1.2)
	WorldBuilder.Discovery("EchoHollow", Vector3.new(375, echoFloor + 4, -200), 12)
	WorldBuilder.EchoFloor = Vector3.new(375, echoFloor + 0.5, -192)
	-- cave mouth arch
	for i = 0, 6 do
		local a = math.rad(-90 + i * 30)
		local p = Vector3.new(190, y, -100) + CFrame.Angles(0, math.rad(-75), 0):VectorToWorldSpace(Vector3.new(math.sin(a) * 12, math.cos(a) * 12, 0))
		local glow = Build.Ball(2.2, p, Color3.fromRGB(120, 200, 255), Enum.Material.Neon, caves, false)
		if i % 3 == 0 then
			Build.Light(glow, Color3.fromRGB(120, 200, 255), 14, 1)
		end
	end
	WorldBuilder.CaveMouth = Vector3.new(180, entrance.Y, -95)
	WorldBuilder.CaveFloorY = floorY
end

local function buildIslands()
	local isl = Build.Folder("Islands", root)
	local defs = {
		{ Vector3.new(30, 90, 300), 46 },
		{ Vector3.new(-30, 120, 360), 38 },
		{ Vector3.new(70, 150, 410), 50 },
		{ Vector3.new(130, 125, 340), 34 },
		{ Vector3.new(-10, 175, 450), 40 },
		{ Vector3.new(110, 200, 470), 30 },
	}
	local tops = {}
	for i, d in defs do
		local c, dia = d[1], d[2]
		local m = Build.Model("Island" .. i, isl)
		local topDisc = Build.Cylinder(4, dia, CFrame.new(c), Color3.fromRGB(176, 240, 196), Enum.Material.Grass, m, true)
		topDisc.Name = "Top"
		Build.Cylinder(3, dia - 2, CFrame.new(c - Vector3.new(0, 3, 0)), Color3.fromRGB(230, 180, 200), Enum.Material.Rock, m, true)
		for k = 1, 4 do
			local s = dia * (1 - k * 0.2)
			Build.Ellipsoid(Vector3.new(s, s * 0.7, s), CFrame.new(c - Vector3.new(rng:NextNumber(-2, 2), 4 + k * s * 0.22, rng:NextNumber(-2, 2))),
				Color3.fromRGB(200, 150, 200):Lerp(Color3.fromRGB(120, 90, 170), k / 4), Enum.Material.Rock, m, false)
		end
		local crystal = Build.Part({ Name = "Hang", Size = Vector3.new(2, 8, 2), CFrame = CFrame.new(c - Vector3.new(0, dia * 0.7, 0)), Color = Color3.fromRGB(120, 255, 190), Material = Enum.Material.Neon, CanCollide = false, Parent = m })
		Build.Light(crystal, Color3.fromRGB(120, 255, 190), 30, 1.5)
		m.PrimaryPart = topDisc
		m:SetAttribute("Home", c)
		Build.Tag(m, "FloatingIsland")
		local surf = c + Vector3.new(0, 2, 0)
		for _ = 1, (if i == 6 then 1 else 3) do
			local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(4, dia / 2 - 5)
			NodeFactory.CosmicGoo(surf + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r), m)
		end
		if i <= 4 then
			NodeFactory.PillowTree(surf + Vector3.new(dia / 4, 0, -dia / 5), 0.7, m, false)
		end
		tops[i] = surf
	end
	-- bounce pads: ground -> island chain
	local groundPad = ground(30, 250)
	WorldBuilder.BouncePad(groundPad, tops[1] + Vector3.new(-8, 0, -8), isl)
	WorldBuilder.BouncePad(tops[1] + Vector3.new(10, 0, 8), tops[2] + Vector3.new(4, 0, -6), isl)
	WorldBuilder.BouncePad(tops[2] + Vector3.new(6, 0, 8), tops[3] + Vector3.new(-10, 0, -8), isl)
	WorldBuilder.BouncePad(tops[3] + Vector3.new(12, 0, -6), tops[4] + Vector3.new(-2, 0, 4), isl)
	WorldBuilder.BouncePad(tops[3] + Vector3.new(-6, 0, 12), tops[5] + Vector3.new(0, 0, -6), isl)
	WorldBuilder.BouncePad(tops[5] + Vector3.new(8, 0, 6), tops[6] + Vector3.new(-4, 0, -4), isl)
	WorldBuilder.BouncePad(tops[1] + Vector3.new(-14, 0, 4), groundPad + Vector3.new(-25, 0, -30), isl) -- way back down
	WorldBuilder.IslandTops = tops
	-- The Drifter: an island that only appears during Island Migration
	local drifter = Build.Model("Drifter", isl)
	local dtop = Build.Cylinder(3, 24, CFrame.new(0, -500, 0), Color3.fromRGB(140, 255, 210), Enum.Material.Grass, drifter, true)
	dtop.Name = "Top"
	Build.Ellipsoid(Vector3.new(22, 16, 22), CFrame.new(0, -508, 0), Color3.fromRGB(110, 90, 170), Enum.Material.Rock, drifter, false)
	local cache = Build.Ball(5, Vector3.new(0, -495, 0), Color3.fromRGB(120, 255, 190), Enum.Material.Neon, drifter, false)
	cache.Name = "GooCache"
	cache.CanQuery = true
	Build.Light(cache, Color3.fromRGB(120, 255, 190), 30, 2)
	drifter.PrimaryPart = dtop
	WorldBuilder.Drifter = drifter
end

local function buildEyelid()
	local eyeF = Build.Folder("Eyelid", root)
	local c = World.ZoneById.Eyelid.center
	local gy = H(c.X, c.Z)
	local E = Vector3.new(c.X, gy + 10, c.Z)
	WorldBuilder.EyeCenter = E
	-- the eyeball (hidden under the lid until AWAKE)
	local eye = Build.Model("Eye", eyeF)
	local ball = Build.Ball(150, E, Color3.fromRGB(250, 246, 240), Enum.Material.SmoothPlastic, eye, true)
	ball.Name = "Eyeball"
	local facing = CFrame.lookAt(E, Vector3.new(0, E.Y + 20, 0))
	WorldBuilder.EyeFacing = facing
	local iris = Build.Part({ Name = "Iris", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 70, 70), CFrame = facing * CFrame.new(0, 0, -74) * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(255, 200, 60), Material = Enum.Material.Neon, CanCollide = false, Parent = eye })
	Build.Part({ Name = "Pupil", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.4, 30, 30), CFrame = iris.CFrame * CFrame.new(0.3, 0, 0),
		Color = Color3.fromRGB(20, 10, 30), Material = Enum.Material.SmoothPlastic, CanCollide = false, Parent = eye })
	Build.Light(iris, Color3.fromRGB(255, 220, 120), 60, 0)
	eye.PrimaryPart = ball
	-- the upper lid (a true sphere so its collision matches its look)
	local lid = Build.Model("Lid", eyeF)
	local skin = Color3.fromRGB(236, 170, 176)
	local lidBall = Build.Ball(164, E + Vector3.new(0, 1, 0), skin, Enum.Material.Ground, lid, true)
	lidBall.Name = "LidBall"
	-- crack seam (glows as the planet gets close to waking)
	local seam = {}
	for i = -6, 6 do
		local a = math.rad(i * 9)
		local dir = facing:VectorToWorldSpace(Vector3.new(math.sin(a), 0, -math.cos(a)))
		local p = E + dir * 82.4 + Vector3.new(0, 4, 0)
		table.insert(seam, p)
	end
	for i = 1, #seam - 1 do
		local s = Build.Segment(seam[i], seam[i + 1], 1.4, Color3.fromRGB(255, 230, 120), Enum.Material.Neon, lid, false)
		s.Name = "Crack"
		s.Transparency = 1
		Build.Tag(s, "EyeCrack")
	end
	-- the Lash Grove
	for i = 1, #seam, 1 do
		local p = seam[i]
		local out = (p - E).Unit
		local tip = p + out * 40 + Vector3.new(0, 55, 0)
		local midp = p + out * 30 + Vector3.new(0, 20, 0)
		Build.Segment(p, midp, 3, Color3.fromRGB(60, 40, 70), Enum.Material.SmoothPlastic, lid, true)
		Build.Segment(midp, tip, 2.2, Color3.fromRGB(60, 40, 70), Enum.Material.SmoothPlastic, lid, true)
	end
	lid.PrimaryPart = lidBall
	WorldBuilder.Lid = lid
	WorldBuilder.Eye = eye
	WorldBuilder.Discovery("Eyelash", seam[4] + (seam[4] - E).Unit * 18 + Vector3.new(0, 4, 0), 14)
	-- "Behind the Eye": a ledge only reachable while the lid is lifted
	local ledgePos = E + facing.LookVector * 30 + Vector3.new(0, 74, 0)
	local ledge = Build.Part({ Name = "SocketLedge", Size = Vector3.new(30, 2, 16), CFrame = CFrame.new(ledgePos), Color = Color3.fromRGB(200, 120, 140), Material = Enum.Material.Ground, Parent = eyeF })
	WorldBuilder.Discovery("EyeSocket", ledgePos + Vector3.new(0, 4, 0), 10)
	WorldBuilder.EyeLedge = ledge
	-- Star Yawn spawn points on the brow
	local starSpots = {}
	for i = 1, 8 do
		local a = math.rad(-81 + i * 18)
		table.insert(starSpots, ground(E.X + math.sin(a) * 118, E.Z + math.cos(a) * 118))
	end
	WorldBuilder.StarSpots = starSpots
	-- bounce pad up to the ledge (only useful once the lid lifts)
	WorldBuilder.BouncePad(ground(E.X - 50, E.Z + 95), ledgePos + Vector3.new(0, 2, 0), eyeF)
end

local function buildCrater()
	local cr = Build.Folder("Crater", root)
	local c = World.ZoneById.Crater.center
	local bottom = ground(c.X, c.Z)
	WorldBuilder.CraterCenter = bottom
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		local p = ground(c.X + math.cos(a) * 30, c.Z + math.sin(a) * 30)
		local vent = Build.Cylinder(3, 6, CFrame.new(p + Vector3.new(0, 1, 0)), Color3.fromRGB(200, 200, 240), Enum.Material.Salt, cr, true)
		vent.Name = "Vent"
		Build.Mist(vent, Color3.fromRGB(230, 230, 255), 2, 10)
		Build.Tag(vent, "SnoreVent")
	end
	-- the nostril pit and chamber
	local terrain = workspace.Terrain
	TerrainGen.CarveTunnel(terrain, { bottom + Vector3.new(0, 4, 0), bottom - Vector3.new(0, 20, 0), bottom + Vector3.new(20, -36, 10) }, 9)
	terrain:FillBall(bottom + Vector3.new(24, -40, 12), 16, Enum.Material.Air)
	terrain:FillBlock(CFrame.new(bottom + Vector3.new(24, -54, 12)), Vector3.new(24, 4, 24), Enum.Material.Salt)
	local glow = Build.Ball(4, bottom + Vector3.new(24, -44, 12), Color3.fromRGB(200, 230, 255), Enum.Material.Neon, cr, false)
	Build.Light(glow, Color3.fromRGB(200, 230, 255), 30, 1)
	WorldBuilder.Discovery("Nostril", bottom + Vector3.new(24, -48, 12), 12)
	-- the Highest Island floats above the crater (reached on the Great Snore)
	local hi = Vector3.new(c.X + 50, 250, c.Z - 20)
	Build.Cylinder(4, 30, CFrame.new(hi), Color3.fromRGB(200, 255, 230), Enum.Material.Grass, cr, true)
	Build.Ellipsoid(Vector3.new(28, 22, 28), CFrame.new(hi - Vector3.new(0, 12, 0)), Color3.fromRGB(150, 120, 190), Enum.Material.Rock, cr, false)
	Build.Part({ Name = "TinyBench", Size = Vector3.new(4, 0.5, 1.5), CFrame = CFrame.new(hi + Vector3.new(0, 3, 0)), Color = Color3.fromRGB(230, 200, 170), Material = Enum.Material.Wood, Parent = cr })
	NodeFactory.CosmicGoo(hi + Vector3.new(6, 2, 4), nodes)
	NodeFactory.CosmicGoo(hi + Vector3.new(-6, 2, -4), nodes)
	WorldBuilder.Discovery("HighIsland", hi + Vector3.new(0, 5, 0), 12)
	WorldBuilder.HighIsland = hi
	-- crater has dream puffs on its rim
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		NodeFactory.DreamDust(ground(c.X + math.cos(a) * 85, c.Z + math.sin(a) * 85), nodes)
	end
	WorldBuilder.Geyser(ground(c.X + 40, c.Z - 40), cr)
end

local function buildHollow()
	local hol = Build.Folder("Hollow", root)
	local c = World.ZoneById.Hollow.center
	for _, p in scatter(c, 85, 12, 14) do
		local n = NodeFactory.NightmareFragment(p, nodes)
		n:SetAttribute("MinState", 4)
	end
	for _, p in scatter(c, 110, 18, 16) do
		local h = rng:NextNumber(14, 34)
		local sp = Build.Part({ Name = "Spire", Size = Vector3.new(3, h, 3), CFrame = CFrame.new(p + Vector3.new(0, h / 2 - 2, 0)) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), rng:NextNumber(0, 6), rng:NextNumber(-0.2, 0.2)),
			Color = Color3.fromRGB(40, 20, 60), Material = Enum.Material.Basalt, Parent = hol })
		local tip = Build.Ball(1.6, (sp.CFrame * CFrame.new(0, h / 2, 0)).Position, Color3.fromRGB(190, 80, 255), Enum.Material.Neon, hol, false)
		if rng:NextNumber() < 0.4 then
			Build.Light(tip, Color3.fromRGB(170, 60, 255), 18, 1.2)
		end
	end
	local altarP = ground(c.X + 10, c.Z + 10)
	Build.Cylinder(3, 14, CFrame.new(altarP + Vector3.new(0, 1.5, 0)), Color3.fromRGB(50, 30, 70), Enum.Material.Basalt, hol, true)
	local orb = Build.Ball(4, altarP + Vector3.new(0, 7, 0), Color3.fromRGB(160, 40, 255), Enum.Material.Neon, hol, false)
	Build.Light(orb, Color3.fromRGB(160, 40, 255), 40, 2)
	Build.Mist(orb, Color3.fromRGB(60, 10, 90), 4, 14)
	Build.Tag(orb, "Heartbeat")
	WorldBuilder.Discovery("HollowAltar", altarP + Vector3.new(0, 4, 0), 12)
	-- Dream Thorn barrier (Level 8). Collides for everyone on the server;
	-- each client disables it locally once the local player is level 8+.
	local segs = 36
	for i = 1, segs do
		local a1, a2 = (i - 1) / segs * math.pi * 2, i / segs * math.pi * 2
		local p1 = Vector3.new(c.X + math.cos(a1) * 122, 0, c.Z + math.sin(a1) * 76)
		local p2 = Vector3.new(c.X + math.cos(a2) * 122, 0, c.Z + math.sin(a2) * 76)
		local mid = (p1 + p2) / 2
		local gy = H(mid.X, mid.Z)
		local wall = Build.Part({ Name = "ThornWall", Size = Vector3.new(1.5, 60, (p2 - p1).Magnitude + 1), CFrame = CFrame.lookAt(Vector3.new(mid.X, gy + 25, mid.Z), Vector3.new(p2.X, gy + 25, p2.Z)),
			Color = Color3.fromRGB(170, 60, 255), Material = Enum.Material.ForceField, Transparency = 0.2, CastShadow = false, Parent = hol })
		wall:SetAttribute("ReqLevel", 8)
		Build.Tag(wall, "LevelGate")
		if i % 9 == 0 then
			Build.Label(wall, "Dream Thorns - Level 8", Color3.fromRGB(220, 160, 255), 0, 120, 24)
		end
	end
	WorldBuilder.Geyser(ground(c.X - 30, c.Z), hol)
	WorldBuilder.Geyser(ground(c.X + 40, c.Z - 20), hol)
	WorldBuilder.HollowCenter = ground(c.X, c.Z)
end

local function buildRidges()
	local rid = Build.Folder("Ridges", root)
	local c = World.ZoneById.Ridges.center
	local i = 0
	for _, p in scatter(c, 90, 10, 26) do
		i += 1
		local h = rng:NextNumber(10, 26)
		local plate = Build.Part({ Name = "RestlessPlate", Size = Vector3.new(rng:NextNumber(18, 28), h, rng:NextNumber(22, 34)),
			CFrame = CFrame.new(p + Vector3.new(0, h / 2 - 4, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), rng:NextNumber(-0.12, 0.12)),
			Color = Color3.fromRGB(210, 150, 140):Lerp(Color3.fromRGB(160, 120, 170), rng:NextNumber()), Material = Enum.Material.Slate, Parent = rid })
		plate:SetAttribute("Phase", i)
		Build.Tag(plate, "RestlessPlate")
	end
	-- the fixed spire with a view
	local sp = ground(c.X - 30, c.Z + 30)
	Build.Part({ Name = "RidgeSpire", Size = Vector3.new(16, 60, 16), CFrame = CFrame.new(sp + Vector3.new(0, 26, 0)), Color = Color3.fromRGB(200, 140, 140), Material = Enum.Material.Slate, Parent = rid })
	-- spiral steps up the spire
	for k = 0, 13 do
		local a = k * 0.75
		Build.Part({ Name = "Step", Size = Vector3.new(7, 1.4, 5), CFrame = CFrame.new(sp + Vector3.new(math.cos(a) * 11, 3 + k * 4, math.sin(a) * 11)) * CFrame.Angles(0, -a, 0),
			Color = Color3.fromRGB(240, 200, 180), Material = Enum.Material.Slate, Parent = rid })
	end
	WorldBuilder.Discovery("RidgeTop", sp + Vector3.new(0, 60, 0), 10)
	-- The First Camp (abandoned)
	local lc = ground(c.X + 70, c.Z + 40)
	local tent = Instance.new("WedgePart")
	tent.Anchored = true
	tent.Size = Vector3.new(8, 5, 6)
	tent.CFrame = CFrame.new(lc + Vector3.new(0, 2.5, 0)) * CFrame.Angles(0, 0.4, math.rad(12))
	tent.Color = Color3.fromRGB(150, 130, 120)
	tent.Material = Enum.Material.Fabric
	tent.Parent = rid
	local note = Build.Part({ Name = "Note", Size = Vector3.new(2, 2.6, 0.2), CFrame = CFrame.new(lc + Vector3.new(5, 2, 0)) * CFrame.Angles(math.rad(-20), 0, 0), Color = Color3.fromRGB(255, 250, 230), Material = Enum.Material.SmoothPlastic, Parent = rid })
	local fireBase = Build.Cylinder(0.6, 4, CFrame.new(lc + Vector3.new(-4, 0.3, 3)), Color3.fromRGB(80, 70, 70), Enum.Material.Slate, rid, true)
	Build.Mist(fireBase, Color3.fromRGB(180, 180, 190), 1, 4)
	WorldBuilder.Discovery("LostCamp", lc + Vector3.new(0, 3, 0), 12)
	local _ = note
	for _, p in scatter(c, 100, 6, 20) do
		NodeFactory.DreamDust(p, nodes)
	end
end

-------------------------------------------------------------------------------
-- Secret areas
-------------------------------------------------------------------------------
local function buildDreamRealm()
	local dr = Build.Folder("DreamRealm", root)
	local c = World.ZoneById.DreamRealm.center
	Build.Cylinder(4, 90, CFrame.new(c), Color3.fromRGB(255, 200, 240), Enum.Material.SmoothPlastic, dr, true)
	Build.Cylinder(1, 92, CFrame.new(c + Vector3.new(0, 2.2, 0)), Color3.fromRGB(255, 240, 255), Enum.Material.Neon, dr, false).Transparency = 0.6
	-- upside-down trees hanging from floating "ceilings"
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		local p = c + Vector3.new(math.cos(a) * 30, 46, math.sin(a) * 30)
		Build.Cylinder(2, 18, CFrame.new(p + Vector3.new(0, 2, 0)), Color3.fromRGB(200, 230, 255), Enum.Material.SmoothPlastic, dr, true)
		local t = NodeFactory.PillowTree(p, 0.9, dr, false)
		t:PivotTo(CFrame.new(p) * CFrame.Angles(math.pi, 0, 0))
	end
	-- floating stepping clouds rising to the Dreamer's Desk (needs Dream Walk)
	local last = c
	for k = 1, 5 do
		local a = k * 1.1
		last = c + Vector3.new(math.cos(a) * 32, 8 + k * 7, math.sin(a) * 32)
		Build.Ellipsoid(Vector3.new(12, 3, 10), CFrame.new(last), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, dr, false)
		Build.Part({ Name = "CloudTop", Size = Vector3.new(10, 1, 8), CFrame = CFrame.new(last), Transparency = 1, Parent = dr })
	end
	-- the desk sits 26 studs above the last cloud: only a double jump reaches it
	local deskP = last + Vector3.new(-14, 26, 0)
	Build.Part({ Name = "DeskPlatform", Size = Vector3.new(12, 1.5, 10), CFrame = CFrame.new(deskP), Color = Color3.fromRGB(255, 230, 200), Material = Enum.Material.Wood, Parent = dr })
	Build.Part({ Name = "Desk", Size = Vector3.new(6, 3, 3), CFrame = CFrame.new(deskP + Vector3.new(0, 2.2, 0)), Color = Color3.fromRGB(210, 160, 120), Material = Enum.Material.Wood, Parent = dr })
	local paper = Build.Part({ Name = "Drawing", Size = Vector3.new(2, 0.1, 2.6), CFrame = CFrame.new(deskP + Vector3.new(0, 3.8, 0)), Color = Color3.fromRGB(255, 255, 240), Parent = dr })
	Build.Light(paper, Color3.fromRGB(255, 240, 200), 16, 1)
	WorldBuilder.Discovery("DreamSecret", deskP + Vector3.new(0, 3, 0), 8)
	WorldBuilder.Discovery("DreamRealm", c + Vector3.new(0, 5, 0), 30)
	for _ = 1, 6 do
		local a, r = rng:NextNumber(0, 6.28), rng:NextNumber(8, 38)
		NodeFactory.CosmicGoo(c + Vector3.new(math.cos(a) * r, 2, math.sin(a) * r), nodes)
	end
	WorldBuilder.DreamRealmFloor = c + Vector3.new(0, 3, 0)
end

local function buildInnerDream()
	local inner = Build.Folder("InnerDream", root)
	local c = World.ZoneById.InnerDream.center
	Build.Cylinder(4, 80, CFrame.new(c), Color3.fromRGB(80, 40, 90), Enum.Material.Marble, inner, true)
	local heart = Build.Ball(28, c + Vector3.new(0, 26, 0), Color3.fromRGB(255, 90, 150), Enum.Material.Neon, inner, false)
	heart.Name = "SleepingHeart"
	Build.Light(heart, Color3.fromRGB(255, 120, 170), 60, 3)
	Build.Sparkles(heart, Color3.fromRGB(255, 180, 210), 12, 0.8, 4)
	Build.Tag(heart, "Heartbeat")
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		local p = c + Vector3.new(math.cos(a) * 32, 0, math.sin(a) * 32)
		Build.Segment(p, c + Vector3.new(0, 26, 0) + (p - c).Unit * 14, 2, Color3.fromRGB(255, 160, 200), Enum.Material.Neon, inner, false)
		Build.Part({ Name = "Arch", Size = Vector3.new(4, 26, 4), CFrame = CFrame.new(p + Vector3.new(0, 13, 0)), Color = Color3.fromRGB(120, 70, 140), Material = Enum.Material.Marble, Parent = inner })
	end
	for i = 1, 4 do
		local a = i / 4 * math.pi * 2 + 0.4
		NodeFactory.StarYawn(c + Vector3.new(math.cos(a) * 22, 2, math.sin(a) * 22), nodes):SetAttribute("Respawn", 600)
	end
	WorldBuilder.Discovery("InnerHeart", c + Vector3.new(0, 4, 0), 24)
	WorldBuilder.InnerFloor = c + Vector3.new(0, 3, 0)
end

-------------------------------------------------------------------------------
-- Generic placeables
-------------------------------------------------------------------------------
local discFolder: Folder
function WorldBuilder.Discovery(id: string, pos: Vector3, radius: number)
	local p = Build.Part({ Name = id, Shape = Enum.PartType.Ball, Size = Vector3.one * radius * 2, CFrame = CFrame.new(pos), Transparency = 1, CanCollide = false, CastShadow = false, Parent = discFolder })
	p.CanTouch = true
	p.CanQuery = false
	p:SetAttribute("DiscoveryId", id)
	Build.Tag(p, "Discovery")
end

function WorldBuilder.BouncePad(from: Vector3, target: Vector3, parent: Instance)
	local pad = Build.Cylinder(1, 9, CFrame.new(from + Vector3.new(0, 0.5, 0)), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, parent, true)
	pad.Name = "CloudPad"
	pad:SetAttribute("Target", target)
	Build.Tag(pad, "BouncePad")
	for k = 1, 5 do
		local a = k / 5 * math.pi * 2
		Build.Ball(4, from + Vector3.new(math.cos(a) * 4, 1, math.sin(a) * 4), Color3.fromRGB(255, 250, 255), Enum.Material.SmoothPlastic, parent, false)
	end
	local arrow = Build.Ball(2, from + Vector3.new(0, 3, 0), Color3.fromRGB(180, 230, 255), Enum.Material.Neon, parent, false)
	Build.Sparkles(arrow, Color3.fromRGB(200, 240, 255), 5, 0.3, 4)
end

function WorldBuilder.Geyser(pos: Vector3, parent: Instance)
	local g = Build.Cylinder(1.5, 7, CFrame.new(pos + Vector3.new(0, 0.6, 0)), Color3.fromRGB(120, 60, 120), Enum.Material.Basalt, parent, true)
	g.Name = "Geyser"
	Build.Tag(g, "Geyser")
	local hole = Build.Cylinder(0.2, 4, CFrame.new(pos + Vector3.new(0, 1.4, 0)), Color3.fromRGB(255, 120, 200), Enum.Material.Neon, parent, false)
	hole.Name = "GeyserGlow"
end

local function buildPores()
	local pf = Build.Folder("DreamPores", root)
	local spots: { Vector3 } = {}
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2 + 0.1
		table.insert(spots, ground(math.cos(a) * 92, math.sin(a) * 92))
	end
	local adds = {
		{ 120, 90 }, { 60, 170 }, { 190, 150 }, { -60, 150 }, -- meadow
		{ -230, -120 }, { -300, -220 }, { -200, -230 }, -- forest
		{ 165, -80 }, { 215, -60 }, -- caves mouth
		{ -320, 120 }, { -440, 230 }, -- crater rim
		{ 290, 260 }, { 380, 330 }, -- hollow
		{ -160, 340 }, { -250, 430 }, -- ridges
		{ 60, -360 }, { -70, -360 }, -- eyelid foot
	}
	for _, a in adds do
		table.insert(spots, ground(a[1], a[2]))
	end
	local tops = WorldBuilder.IslandTops
	table.insert(spots, tops[1] + Vector3.new(0, -2, 10))
	table.insert(spots, tops[3] + Vector3.new(8, -2, 8))
	table.insert(spots, Vector3.new(335, WorldBuilder.CaveFloorY, -128))
	for i, p in spots do
		local m = Build.Model("Pore" .. i, pf)
		local base = Build.Cylinder(1, 12, CFrame.new(p + Vector3.new(0, 0.3, 0)), Color3.fromRGB(120, 90, 160), Enum.Material.Slate, m, true)
		base.Name = "Base"
		Build.Ring(CFrame.new(p + Vector3.new(0, 1, 0)) * CFrame.Angles(math.rad(90), 0, 0), 5.5, 0.6, 16, Color3.fromRGB(200, 160, 255), Enum.Material.Neon, m)
		local glow = Build.Cylinder(0.3, 7, CFrame.new(p + Vector3.new(0, 0.9, 0)), Color3.fromRGB(255, 200, 255), Enum.Material.Neon, m, false)
		glow.Name = "Glow"
		Build.Mist(glow, Color3.fromRGB(230, 200, 255), 1.5, 6)
		m.PrimaryPart = base
		m:SetAttribute("SocketId", "P" .. i)
		Build.Tag(m, "MachineSocket")
	end
end

local function buildPortals(campTop: number)
	local pf = Build.Folder("Portals", root)
	local function portal(id: string, dest: string, cf: CFrame, color: Color3, reqLevel: number, reqLucid: number, label: string)
		local m = Build.Model("Portal_" .. id, pf)
		Build.Ring(cf * CFrame.new(0, 7, 0), 6.5, 1.1, 18, color, Enum.Material.Neon, m)
		local disc = Build.Part({ Name = "Field", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 12, 12), CFrame = cf * CFrame.new(0, 7, 0) * CFrame.Angles(0, math.rad(90), 0),
			Color = color, Material = Enum.Material.ForceField, Transparency = 0.1, CanCollide = false, CastShadow = false, Parent = m })
		disc.CanTouch = true
		Build.Sparkles(disc, color, 10, 0.4, 3)
		Build.Light(disc, color, 18, 1.4)
		Build.Cylinder(1, 14, cf * CFrame.new(0, 0.5, 0), Color3.fromRGB(110, 90, 150), Enum.Material.Slate, m, true)
		Build.Label(disc, label .. (if reqLucid > 0 then "  (Lucid " .. reqLucid .. ")" elseif reqLevel > 1 then "  (Lv " .. reqLevel .. ")" else ""), color, 9, 80, 22)
		m.PrimaryPart = disc
		m:SetAttribute("PortalId", id)
		m:SetAttribute("Dest", dest)
		m:SetAttribute("ReqLevel", reqLevel)
		m:SetAttribute("ReqLucid", reqLucid)
		m:SetAttribute("Exit", (cf * CFrame.new(0, 3, -10)).Position)
		Build.Tag(m, "DreamPortal")
	end
	local function campPortal(id: string, dest: string, angleDeg: number, color: Color3, lvl: number, lucid: number, label: string)
		local a = math.rad(angleDeg)
		local p = Vector3.new(math.cos(a) * 72, 0, math.sin(a) * 62)
		p = Vector3.new(p.X, H(p.X, p.Z), p.Z)
		portal(id, dest, CFrame.lookAt(p, Vector3.new(0, p.Y, 0)), color, lvl, lucid, label)
	end
	campPortal("CampForest", "ForestCamp", 215, Color3.fromRGB(255, 200, 170), 1, 0, "Pillow Forest")
	campPortal("CampCaves", "CavesCamp", 330, Color3.fromRGB(120, 200, 255), 3, 0, "Glowing Caves")
	campPortal("CampIslands", "IslandsCamp", 75, Color3.fromRGB(130, 255, 200), 4, 0, "Floating Islands")
	campPortal("CampEyelid", "EyelidCamp", 270, Color3.fromRGB(255, 240, 120), 6, 0, "The Eyelid")
	campPortal("CampCrater", "CraterCamp", 160, Color3.fromRGB(200, 220, 255), 2, 0, "Snore Crater")
	local fc = World.ZoneById.Forest.center
	portal("ForestCamp", "CampForest", CFrame.lookAt(ground(fc.X + 70, fc.Z + 60), Vector3.zero), Color3.fromRGB(255, 200, 170), 1, 0, "Lullaby Camp")
	portal("CavesCamp", "CampCaves", CFrame.lookAt(WorldBuilder.CaveMouth + Vector3.new(-20, 0, 15), Vector3.zero), Color3.fromRGB(120, 200, 255), 1, 0, "Lullaby Camp")
	portal("IslandsCamp", "CampIslands", CFrame.lookAt(WorldBuilder.IslandTops[1] + Vector3.new(0, -2, -14), Vector3.new(0, 90, 0)), Color3.fromRGB(130, 255, 200), 1, 0, "Lullaby Camp")
	local E = WorldBuilder.EyeCenter
	portal("EyelidCamp", "CampEyelid", CFrame.lookAt(ground(E.X + 40, E.Z + 110), Vector3.zero), Color3.fromRGB(255, 240, 120), 1, 0, "Lullaby Camp")
	local cc = WorldBuilder.CraterCenter
	portal("CraterCamp", "CampCrater", CFrame.lookAt(ground(cc.X + 95, cc.Z - 20), Vector3.zero), Color3.fromRGB(200, 220, 255), 1, 0, "Lullaby Camp")
	-- Dream Realm portal floats above camp; hidden Dream Platforms lead to it.
	local dpPos = Vector3.new(0, campTop + 62, -10)
	portal("CampDream", "DreamCamp", CFrame.new(dpPos) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(255, 150, 255), 10, 1, "The Dream Realm")
	Build.Cylinder(2, 30, CFrame.new(dpPos - Vector3.new(0, 1, 0)), Color3.fromRGB(255, 190, 255), Enum.Material.Glass, pf, true).Transparency = 0.3
	local steps = 9
	for k = 1, steps do
		local a = k * 0.8
		local p = Vector3.new(math.cos(a) * 30, campTop + k * 6.4, -10 + math.sin(a) * 30)
		local plat = Build.Part({ Name = "DreamPlatform", Size = Vector3.new(8, 1, 8), CFrame = CFrame.new(p), Color = Color3.fromRGB(255, 180, 255),
			Material = Enum.Material.ForceField, Transparency = 1, CanCollide = false, CastShadow = false, Parent = pf })
		plat.CanCollide = false
		Build.Tag(plat, "DreamPlatform")
	end
	portal("DreamCamp", "CampDream", CFrame.new(WorldBuilder.DreamRealmFloor - Vector3.new(0, 3, 30)), Color3.fromRGB(255, 150, 255), 1, 0, "Lullaby Camp")
	-- Inner Dream: from the Hollow of Echoes (Lucid 3)
	portal("EchoHeart", "HeartEcho", CFrame.new(WorldBuilder.EchoFloor), Color3.fromRGB(255, 120, 170), 15, 3, "The Inner Dream")
	portal("HeartEcho", "EchoHeart", CFrame.new(WorldBuilder.InnerFloor + Vector3.new(0, -3, 34)) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(120, 200, 255), 1, 0, "Glowing Caves")
end

-------------------------------------------------------------------------------
function WorldBuilder.Build()
	local t0 = os.clock()
	root = Build.Folder("Planet", workspace)
	nodes = Build.Folder("ResourceNodes", root)
	discFolder = Build.Folder("Discoveries", root)
	setupLighting()
	TerrainGen.Generate(workspace.Terrain)
	local campTop = buildCamp()
	buildMeadow()
	buildForest()
	buildCaves()
	buildIslands()
	buildEyelid()
	buildCrater()
	buildHollow()
	buildRidges()
	buildDreamRealm()
	buildInnerDream()
	buildPores()
	buildPortals(campTop)
	WorldBuilder.Discovery("GreatPillow", Vector3.new(0, campTop + 3, 0), 22)
	WorldBuilder.CampTop = campTop
	WorldBuilder.Root = root
	WorldBuilder.Nodes = nodes
	workspace:SetAttribute("WorldReady", true)
	print(string.format("[World] built in %.2fs", os.clock() - t0))
end

return WorldBuilder

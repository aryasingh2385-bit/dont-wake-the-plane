--!strict
-- Snoozlers: small sleepy blob creatures that wander the meadow. Petting one
-- gives Dream Dust and CALMS the planet slightly, so a server of petters is a
-- genuine counterweight to a server of harvesters. They get grumpy (red, fast)
-- when the planet is Irritated or worse.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local CreatureService = {}
local S: any
local Build

type Snoozler = { model: Model, root: BasePart, home: Vector3, body: BasePart, cap: BasePart, color: Color3 }
local list: { Snoozler } = {}

local COLORS = {
	Color3.fromRGB(255, 200, 230), Color3.fromRGB(200, 230, 255), Color3.fromRGB(220, 255, 210),
	Color3.fromRGB(255, 235, 190), Color3.fromRGB(230, 205, 255),
}

function CreatureService.Init(services)
	S = services
	Build = require(script.Parent.Parent.World.Build)
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0, w.Part1 = a, b
	w.Parent = a
	b.Anchored = false
	b.Massless = true
	b.CanCollide = false
end

local function makeSnoozler(pos: Vector3, parent: Instance): Snoozler
	local m = Build.Model("Snoozler", parent)
	local color = COLORS[math.random(1, #COLORS)]
	local root = Build.Part({ Name = "Root", Size = Vector3.new(3, 3, 3), CFrame = CFrame.new(pos + Vector3.new(0, 1.6, 0)), Transparency = 1, CanCollide = false, Parent = m })
	root.CanQuery = true
	local body = Build.Ellipsoid(Vector3.new(4, 3, 3.6), root.CFrame, color, Enum.Material.SmoothPlastic, m, false)
	body.Name = "Body"
	weld(root, body)
	-- closed sleepy eyes
	for _, x in { -0.8, 0.8 } do
		local eye = Build.Part({ Name = "Eye", Size = Vector3.new(0.7, 0.12, 0.12), CFrame = root.CFrame * CFrame.new(x, 0.3, -1.75), Color = Color3.fromRGB(40, 30, 60), Parent = m })
		weld(root, eye)
	end
	local cheek = Build.Ellipsoid(Vector3.new(0.6, 0.35, 0.2), root.CFrame * CFrame.new(-1.2, -0.1, -1.6), Color3.fromRGB(255, 140, 170), Enum.Material.SmoothPlastic, m, false)
	weld(root, cheek)
	local cheek2 = cheek:Clone()
	cheek2.CFrame = root.CFrame * CFrame.new(1.2, -0.1, -1.6)
	cheek2.Parent = m
	weld(root, cheek2)
	-- nightcap
	local cap = Build.Ellipsoid(Vector3.new(2.4, 2.6, 2.4), root.CFrame * CFrame.new(0.3, 1.7, 0.2) * CFrame.Angles(0, 0, math.rad(-25)), Color3.fromRGB(120, 140, 255), Enum.Material.Fabric, m, false)
	cap.Name = "Cap"
	weld(root, cap)
	local pom = Build.Ball(0.8, (cap.CFrame * CFrame.new(0, 1.4, 0)).Position, Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, m, false)
	weld(root, pom)
	local zzz = Build.Sparkles(root, Color3.fromRGB(220, 230, 255), 0.8, 0.5, 1)
	zzz.Name = "Zzz"
	m.PrimaryPart = root
	local prompt = Build.Prompt(root, "Pet", "Snoozler", 0.4, 10)
	local s: Snoozler = { model = m, root = root, home = pos, body = body, cap = cap, color = color }
	prompt.Triggered:Connect(function(player)
		CreatureService.Pet(player, s)
	end)
	return s
end

function CreatureService.Pet(player: Player, s: Snoozler)
	if not S.Net.Cooldown(player, "pet:" .. s.model:GetDebugId(), 25) then
		S.Net.Send(player, "Notify", "This Snoozler wants a little space. Try another!", Color3.fromRGB(220, 220, 255))
		return
	end
	S.Inventory.Give(player, "DreamDust", 3, "pet")
	S.Progression.AddXp(player, 10, nil)
	S.Progression.Stat(player, "pets", 1)
	S.Missions.Track(player, "pet", nil, 1)
	S.Wake.Add(-1.5) -- a happy Snoozler calms the planet
	S.Net.SendAll("Fx", "Pet", s.root.Position)
	-- happy hop
	local cf = s.root.CFrame
	local up = TweenService:Create(s.root, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), { CFrame = cf + Vector3.new(0, 2.5, 0) })
	up:Play()
end

local function wander(s: Snoozler)
	while s.model.Parent do
		local state = S.Wake.StateIndex()
		local grumpy = state >= 4
		s.body.Color = if grumpy then Color3.fromRGB(255, 120, 130) else s.color
		local range = if grumpy then 60 else 35
		local a = math.random() * math.pi * 2
		local tx = s.home.X + math.cos(a) * math.random() * range
		local tz = s.home.Z + math.sin(a) * math.random() * range
		local ty = S.Terrain.HeightAt(tx, tz) + 1.6
		local target = Vector3.new(tx, ty, tz)
		local from = s.root.Position
		local dist = (target - from).Magnitude
		local speed = if grumpy then 10 else 4
		local look = CFrame.lookAt(from, Vector3.new(tx, from.Y, tz))
		s.root.CFrame = look
		local tw = TweenService:Create(s.root, TweenInfo.new(dist / speed, Enum.EasingStyle.Linear), { CFrame = CFrame.lookAt(target, target + look.LookVector) })
		tw:Play()
		tw.Completed:Wait()
		-- grumpy Snoozlers bump nearby players
		if grumpy then
			for _, p in Players:GetPlayers() do
				local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if hrp and (hrp.Position - s.root.Position).Magnitude < 7 then
					S.Net.Send(p, "Fx", "Bump", s.root.Position)
				end
			end
		end
		task.wait(math.random(2, 6) * (if grumpy then 0.4 else 1))
	end
end

function CreatureService.Start()
	local folder = Build.Folder("Creatures", workspace)
	local home = S.World.SnoozlerHome :: Vector3
	local spots = { home, Vector3.new(60, 0, 60), Vector3.new(-60, 0, 120), Vector3.new(-220, 0, -120), Vector3.new(200, 0, 260) }
	local n = 0
	for _, spot in spots do
		for _ = 1, (if spot == home then 4 else 2) do
			n += 1
			local x, z = spot.X + math.random(-15, 15), spot.Z + math.random(-15, 15)
			local s = makeSnoozler(Vector3.new(x, S.Terrain.HeightAt(x, z), z), folder)
			s.home = Vector3.new(x, 0, z)
			table.insert(list, s)
			task.spawn(wander, s)
		end
	end
end

return CreatureService

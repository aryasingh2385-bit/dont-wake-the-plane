--!strict
-- Builds resource-node models. Every node is a Model tagged "ResourceNode" with
-- a "Core" PrimaryPart and a ResourceId attribute. ResourceService adds the
-- prompts and handles harvesting/regrowth.

local Build = require(script.Parent.Build)
local Resources = require(game:GetService("ReplicatedStorage").Shared.Config.Resources)

local NodeFactory = {}

local rng = Random.new(91)

local function finish(model: Model, core: BasePart, resId: string): Model
	model.PrimaryPart = core
	model:SetAttribute("ResourceId", resId)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d:SetAttribute("BaseT", d.Transparency)
		end
	end
	Build.Tag(model, "ResourceNode")
	return model
end

function NodeFactory.DreamDust(pos: Vector3, parent: Instance): Model
	local m = Build.Model("DreamPuff", parent)
	local h = rng:NextNumber(2.5, 4.5)
	Build.Segment(pos, pos + Vector3.new(0, h, 0), 0.35, Color3.fromRGB(170, 230, 190), Enum.Material.SmoothPlastic, m, false)
	local core = Build.Ball(2.4, pos + Vector3.new(0, h + 0.8, 0), Color3.fromRGB(255, 200, 250), Enum.Material.Neon, m, false)
	core.Name = "Core"
	core.Transparency = 0.15
	core.CanQuery = true
	local halo = Build.Ball(3.6, core.Position, Color3.fromRGB(255, 220, 255), Enum.Material.ForceField, m, false)
	halo.Transparency = 0.3
	Build.Sparkles(core, Resources.Defs.DreamDust.color, 3, 0.35, 0.6)
	Build.Light(core, Color3.fromRGB(255, 170, 240), 9, 0.8)
	return finish(m, core, "DreamDust")
end

function NodeFactory.SleepCrystal(pos: Vector3, parent: Instance): Model
	local m = Build.Model("SleepCrystal", parent)
	local color = Color3.fromRGB(120, 200, 255)
	local core
	for i = 1, rng:NextInteger(3, 5) do
		local h = rng:NextNumber(3, 7) * (if i == 1 then 1.3 else 1)
		local w = h * 0.32
		local tilt = CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6.28), rng:NextNumber(-0.5, 0.5))
		local base = CFrame.new(pos + Vector3.new(rng:NextNumber(-1.2, 1.2), 0, rng:NextNumber(-1.2, 1.2))) * tilt
		local p = Build.Part({
			Name = if i == 1 then "Core" else "Shard", Size = Vector3.new(w, h, w),
			CFrame = base * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, math.rad(45), 0),
			Color = color, Material = Enum.Material.Glass, Transparency = 0.15, CanCollide = false, Parent = m,
		})
		if i == 1 then
			core = p
			p.Material = Enum.Material.Neon
			p.Transparency = 0.1
			p.CanQuery = true
		end
	end
	Build.Light(core, color, 14, 1.6)
	Build.Sparkles(core, color, 2, 0.3, 0.4)
	return finish(m, core, "SleepCrystal")
end

function NodeFactory.CosmicGoo(pos: Vector3, parent: Instance): Model
	local m = Build.Model("GooBlob", parent)
	local color = Color3.fromRGB(110, 255, 190)
	local core = Build.Ellipsoid(Vector3.new(4.5, 3, 4.5), CFrame.new(pos + Vector3.new(0, 1.3, 0)), color, Enum.Material.Glass, m, false)
	core.Name = "Core"
	core.Transparency = 0.2
	core.CanQuery = true
	local inner = Build.Ball(1.6, pos + Vector3.new(0, 1.6, 0), Color3.fromRGB(220, 255, 240), Enum.Material.Neon, m, false)
	inner.Name = "Nucleus"
	for _ = 1, 3 do
		Build.Ellipsoid(Vector3.new(1, 1.6, 1), CFrame.new(pos + Vector3.new(rng:NextNumber(-2, 2), 0.4, rng:NextNumber(-2, 2))), color, Enum.Material.Glass, m, false)
	end
	Build.Light(core, color, 12, 1.4)
	return finish(m, core, "CosmicGoo")
end

function NodeFactory.NightmareFragment(pos: Vector3, parent: Instance): Model
	local m = Build.Model("NightmareShard", parent)
	local color = Color3.fromRGB(150, 40, 230)
	local core
	for i = 1, 4 do
		local h = rng:NextNumber(3, 6)
		local p = Build.Part({
			Name = if i == 1 then "Core" else "Spike", Size = Vector3.new(0.9, h, 0.9),
			CFrame = CFrame.new(pos) * CFrame.Angles(rng:NextNumber(-0.8, 0.8), rng:NextNumber(0, 6.28), rng:NextNumber(-0.8, 0.8)) * CFrame.new(0, h / 2, 0),
			Color = if i == 1 then Color3.fromRGB(210, 90, 255) else Color3.fromRGB(40, 15, 60),
			Material = if i == 1 then Enum.Material.Neon else Enum.Material.Basalt, CanCollide = false, Parent = m,
		})
		if i == 1 then
			core = p
			p.CanQuery = true
		end
	end
	Build.Light(core, color, 12, 2)
	Build.Mist(core, Color3.fromRGB(80, 20, 120), 2, 5)
	return finish(m, core, "NightmareFragment")
end

function NodeFactory.StarYawn(pos: Vector3, parent: Instance): Model
	local m = Build.Model("StarYawn", parent)
	local color = Color3.fromRGB(255, 240, 120)
	local core = Build.Ball(3, pos + Vector3.new(0, 3, 0), color, Enum.Material.Neon, m, false)
	core.Name = "Core"
	core.CanQuery = true
	for i = 1, 5 do
		local a = i / 5 * math.pi * 2
		local tip = core.Position + Vector3.new(math.cos(a) * 3, math.sin(a) * 3, 0)
		Build.Segment(core.Position, tip, 0.6, color, Enum.Material.Neon, m, false)
	end
	Build.Light(core, color, 22, 3)
	Build.Sparkles(core, color, 10, 0.6, 2)
	return finish(m, core, "StarYawn")
end

-- Pillow trees double as Pillow Wood nodes (the trunk is the Core).
local CANOPY = {
	Color3.fromRGB(255, 196, 222), Color3.fromRGB(255, 226, 196), Color3.fromRGB(196, 240, 220),
	Color3.fromRGB(212, 196, 255), Color3.fromRGB(255, 244, 214),
}
function NodeFactory.PillowTree(pos: Vector3, scale: number, parent: Instance, harvestable: boolean): Model
	local m = Build.Model("PillowTree", parent)
	local trunkColor = Color3.fromRGB(246, 222, 200)
	local lean = Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3)) * scale
	local mid = pos + Vector3.new(0, 9 * scale, 0) + lean * 0.4
	local top = pos + Vector3.new(0, 18 * scale, 0) + lean
	local t1 = Build.Segment(pos - Vector3.new(0, 1, 0), mid, 2.4 * scale, trunkColor, Enum.Material.Wood, m, true)
	t1.Name = "Core"
	t1.CanQuery = true
	Build.Segment(mid, top, 1.9 * scale, trunkColor, Enum.Material.Wood, m, true)
	local c = CANOPY[rng:NextInteger(1, #CANOPY)]
	Build.Ellipsoid(Vector3.new(16, 9, 16) * scale, CFrame.new(top + Vector3.new(0, 2 * scale, 0)), c, Enum.Material.Fabric, m, false)
	Build.Ellipsoid(Vector3.new(11, 7, 11) * scale, CFrame.new(top + Vector3.new(3 * scale, 6 * scale, 1 * scale)), c:Lerp(Color3.new(1, 1, 1), 0.25), Enum.Material.Fabric, m, false)
	Build.Ellipsoid(Vector3.new(9, 6, 9) * scale, CFrame.new(top + Vector3.new(-4 * scale, 5 * scale, -2 * scale)), c:Lerp(Color3.new(1, 1, 1), 0.1), Enum.Material.Fabric, m, false)
	-- tassels
	for i = 1, 3 do
		local a = rng:NextNumber(0, math.pi * 2)
		local tp = top + Vector3.new(math.cos(a) * 7 * scale, -1 * scale, math.sin(a) * 7 * scale)
		Build.Segment(tp, tp - Vector3.new(0, 3 * scale, 0), 0.25, c:Lerp(Color3.new(0, 0, 0), 0.2), Enum.Material.Fabric, m, false)
		local b = Build.Ball(1.1 * scale, tp - Vector3.new(0, 3.4 * scale, 0), Color3.fromRGB(255, 250, 220), Enum.Material.Neon, m, false)
		if i == 1 then
			Build.Light(b, Color3.fromRGB(255, 230, 200), 10, 0.6)
		end
	end
	m.PrimaryPart = t1
	-- when harvested only the canopy disappears; the trunk stays as a stump
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and d.Material ~= Enum.Material.Wood then
			d:SetAttribute("Regrow", true)
		end
	end
	if harvestable then
		return finish(m, t1, "PillowWood")
	end
	return m
end

function NodeFactory.Make(resId: string, pos: Vector3, parent: Instance): Model
	if resId == "DreamDust" then
		return NodeFactory.DreamDust(pos, parent)
	elseif resId == "SleepCrystal" then
		return NodeFactory.SleepCrystal(pos, parent)
	elseif resId == "CosmicGoo" then
		return NodeFactory.CosmicGoo(pos, parent)
	elseif resId == "NightmareFragment" then
		return NodeFactory.NightmareFragment(pos, parent)
	elseif resId == "StarYawn" then
		return NodeFactory.StarYawn(pos, parent)
	else
		return NodeFactory.PillowTree(pos, 1, parent, true)
	end
end

return NodeFactory

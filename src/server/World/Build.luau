--!strict
-- Small helpers for procedural geometry. Every prop in the world is built from
-- these, so the whole map is code: no external meshes or image assets.

local CollectionService = game:GetService("CollectionService")

local Build = {}

export type PartProps = {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3?,
	Material: Enum.Material?,
	Shape: Enum.PartType?,
	CanCollide: boolean?,
	Transparency: number?,
	CastShadow: boolean?,
	Reflectance: number?,
	Parent: Instance?,
}

function Build.Part(p: PartProps): Part
	local part = Instance.new("Part")
	part.Name = p.Name or "Part"
	part.Anchored = true
	if p.Shape then
		part.Shape = p.Shape
	end
	part.Size = p.Size
	part.CFrame = p.CFrame
	part.Color = p.Color or Color3.new(1, 1, 1)
	part.Material = p.Material or Enum.Material.SmoothPlastic
	part.CanCollide = if p.CanCollide == nil then true else p.CanCollide
	part.Transparency = p.Transparency or 0
	part.CastShadow = if p.CastShadow == nil then true else p.CastShadow
	part.Reflectance = p.Reflectance or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if not part.CanCollide then
		part.CanQuery = false
		part.CanTouch = false
	end
	part.Parent = p.Parent
	return part
end

-- Ellipsoid: a block whose render mesh is a stretched sphere.
function Build.Ellipsoid(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, parent: Instance?, collide: boolean?): Part
	local part = Build.Part({
		Name = "Blob", Size = size, CFrame = cf, Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		CanCollide = collide == true, Parent = parent,
	})
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part
end

function Build.Ball(diameter: number, pos: Vector3, color: Color3, material: Enum.Material?, parent: Instance?, collide: boolean?): Part
	return Build.Part({
		Name = "Ball", Shape = Enum.PartType.Ball, Size = Vector3.one * diameter, CFrame = CFrame.new(pos),
		Color = color, Material = material or Enum.Material.SmoothPlastic, CanCollide = collide == true, Parent = parent,
	})
end

-- Cylinder standing upright (Roblox cylinders run along X, so rotate).
function Build.Cylinder(height: number, diameter: number, cf: CFrame, color: Color3, material: Enum.Material?, parent: Instance?, collide: boolean?): Part
	return Build.Part({
		Name = "Cylinder", Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, diameter, diameter),
		CFrame = cf * CFrame.Angles(0, 0, math.rad(90)), Color = color,
		Material = material or Enum.Material.SmoothPlastic, CanCollide = if collide == nil then true else collide, Parent = parent,
	})
end

-- A beam-like segment between two points.
function Build.Segment(a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?, parent: Instance?, collide: boolean?): Part
	local len = (b - a).Magnitude
	return Build.Part({
		Name = "Segment", Size = Vector3.new(thickness, thickness, len),
		CFrame = CFrame.lookAt((a + b) / 2, b), Color = color,
		Material = material or Enum.Material.SmoothPlastic, CanCollide = collide == true, Parent = parent,
	})
end

function Build.Light(parent: BasePart, color: Color3, range: number, brightness: number?, shadows: boolean?): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness or 1.5
	l.Shadows = shadows == true
	l.Parent = parent
	return l
end

function Build.Sparkles(parent: BasePart, color: Color3, rate: number?, size: number?, speed: number?): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Rate = rate or 4
	e.Lifetime = NumberRange.new(1.5, 3)
	e.Speed = NumberRange.new(speed or 1, (speed or 1) * 2)
	e.SpreadAngle = Vector2.new(180, 180)
	local s = size or 0.4
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, s), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new(0.2)
	e.Acceleration = Vector3.new(0, 1.5, 0)
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Parent = parent
	return e
end

function Build.Mist(parent: BasePart, color: Color3, rate: number?, size: number?): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.3
	e.Rate = rate or 3
	e.Lifetime = NumberRange.new(4, 7)
	e.Speed = NumberRange.new(0.5, 2)
	e.SpreadAngle = Vector2.new(60, 60)
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-20, 20)
	local s = size or 8
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, s * 0.4), NumberSequenceKeypoint.new(1, s) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.6), NumberSequenceKeypoint.new(1, 1) })
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Parent = parent
	return e
end

function Build.Prompt(parent: Instance, action: string, objectText: string, hold: number?, dist: number?): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = objectText
	p.HoldDuration = hold or 0
	p.MaxActivationDistance = dist or 12
	p.RequiresLineOfSight = false
	p.Style = Enum.ProximityPromptStyle.Default
	p.Parent = parent
	return p
end

function Build.Label(adornee: BasePart, text: string, color: Color3?, offsetY: number?, maxDist: number?, size: number?): (BillboardGui, TextLabel)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(240, 50)
	bb.StudsOffsetWorldSpace = Vector3.new(0, offsetY or 4, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = maxDist or 90
	bb.LightInfluence = 0
	bb.Adornee = adornee
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.4
	t.TextStrokeColor3 = Color3.fromRGB(40, 20, 70)
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = size or 26
	c.Parent = t
	t.Parent = bb
	bb.Parent = adornee
	return bb, t
end

function Build.Tag(inst: Instance, tag: string)
	CollectionService:AddTag(inst, tag)
end

function Build.Folder(name: string, parent: Instance): Folder
	local f = parent:FindFirstChild(name)
	if f and f:IsA("Folder") then
		return f
	end
	local nf = Instance.new("Folder")
	nf.Name = name
	nf.Parent = parent
	return nf
end

function Build.Model(name: string, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Torus ring made of segments (used for Dream Portals and Pores).
function Build.Ring(center: CFrame, radius: number, thickness: number, segments: number, color: Color3, material: Enum.Material?, parent: Instance?): { Part }
	local parts = {}
	for i = 0, segments - 1 do
		local a1 = (i / segments) * math.pi * 2
		local a2 = ((i + 1) / segments) * math.pi * 2
		local p1 = (center * CFrame.new(math.cos(a1) * radius, math.sin(a1) * radius, 0)).Position
		local p2 = (center * CFrame.new(math.cos(a2) * radius, math.sin(a2) * radius, 0)).Position
		local seg = Build.Segment(p1, p2, thickness, color, material or Enum.Material.Neon, parent, false)
		seg.Size += Vector3.new(0, 0, thickness * 0.6)
		table.insert(parts, seg)
	end
	return parts
end

return Build

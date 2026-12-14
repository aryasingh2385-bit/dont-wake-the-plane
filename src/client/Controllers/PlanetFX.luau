--!strict
-- Everything that makes the planet feel alive, run locally on each client:
--  * mood lighting / fog / colour grading per planet state
--  * the planet's BREATHING: fog, light and the Great Pillow rise and fall
--  * dream bubbles, sky whales, heartbeat pulses, spinning machine parts
--  * event visuals (rain tint, storm darkness, snore wind) and camera shake

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Planet = require(Shared.Config.Planet)
local Resources = require(Shared.Config.Resources)
local Kit = require(script.Parent.UI.Kit)
local ClientNet = require(script.Parent.ClientNet)

local PlanetFX = {}
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local settings = { shake = true, effects = true }
function PlanetFX.ApplySettings(s: any)
	settings.shake = s.shake ~= false
	settings.effects = s.effects ~= false
	Kit.SfxVolume = s.sfx or 0.7
end

local fxFolder = Instance.new("Folder")
fxFolder.Name = "LocalFX"

-------------------------------------------------------------------------------
-- Camera shake
-------------------------------------------------------------------------------
local shakeAmp = 0
function PlanetFX.Shake(amount: number)
	if settings.shake then
		shakeAmp = math.max(shakeAmp, amount)
	end
end

-------------------------------------------------------------------------------
-- Mood lighting
-------------------------------------------------------------------------------
local function mood(): (Planet.StateDef)
	local idx = ReplicatedStorage:GetAttribute("PlanetState") or 1
	return Planet.States[idx] or Planet.States[1]
end

local eventTint: Color3? = nil
local function applyMood(instant: boolean?)
	local def = mood()
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local cc = Lighting:FindFirstChild("Mood") :: ColorCorrectionEffect?
	local info = TweenInfo.new(if instant then 0 else 4, Enum.EasingStyle.Sine)
	TweenService:Create(Lighting, info, { Ambient = def.ambient, OutdoorAmbient = def.ambient:Lerp(Color3.new(1, 1, 1), 0.25) }):Play()
	if atm then
		TweenService:Create(atm, info, { Color = eventTint or def.fogColor, Density = def.fogDensity }):Play()
	end
	if cc then
		TweenService:Create(cc, info, { TintColor = def.tint, Saturation = 0.1 + def.index * 0.04 }):Play()
	end
end

-------------------------------------------------------------------------------
-- Breathing
-------------------------------------------------------------------------------
local breathingParts: { [BasePart]: CFrame } = {}
local heartParts: { [BasePart]: Vector3 } = {}
local spinners: { BasePart } = {}
local orbiters: { [BasePart]: CFrame } = {}
local bobbers: { [BasePart]: CFrame } = {}

local function track(tag: string, fn: (Instance) -> ())
	for _, i in CollectionService:GetTagged(tag) do
		fn(i)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(fn)
end

local lastBreathSound = 0
local function breathe(t: number)
	local def = mood()
	local phase = (t % def.breathRate) / def.breathRate
	local b = math.sin(phase * math.pi * 2) -- -1..1 (inhale -> exhale)
	-- the Great Pillow rises and falls with the planet's breath
	for part, base in breathingParts do
		if part.Parent then
			part.CFrame = base + Vector3.new(0, b * 0.35 * def.breathDepth, 0)
		end
	end
	-- fog and exposure swell gently
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm and settings.effects then
		atm.Offset = 0.15 + b * 0.04 * def.breathDepth
	end
	Lighting.ExposureCompensation = 0.15 + b * 0.05 * def.breathDepth
	-- a deep breath sound at the top of each inhale
	if phase < 0.05 and t - lastBreathSound > def.breathRate * 0.5 then
		lastBreathSound = t
		Kit.Sound("breath", 1 + (def.index - 1) * 0.08, 0.6 + def.index * 0.1)
		if def.index >= 4 then
			PlanetFX.Shake(0.08 * def.index)
		end
	end
end

-------------------------------------------------------------------------------
-- Ambient life: dream bubbles and sky whales
-------------------------------------------------------------------------------
local bubbles: { { part: BasePart, vel: Vector3, life: number } } = {}
local function spawnBubble()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp or #bubbles > 40 then
		return
	end
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	local s = math.random(8, 22) / 10
	p.Size = Vector3.one * s
	p.Material = Enum.Material.ForceField
	p.Color = Color3.fromHSV(math.random(), 0.35, 1)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Position = hrp.Position + Vector3.new(math.random(-60, 60), math.random(-8, 2), math.random(-60, 60))
	p.Parent = fxFolder
	table.insert(bubbles, { part = p, vel = Vector3.new(math.random(-10, 10) / 10, math.random(15, 35) / 10, math.random(-10, 10) / 10), life = math.random(8, 14) })
end

type Whale = { model: Model, radius: number, height: number, speed: number, angle: number, center: Vector3 }
local whales: { Whale } = {}
local function makeWhale(center: Vector3, radius: number, height: number, speed: number, color: Color3)
	local m = Instance.new("Model")
	m.Name = "SkyWhale"
	local function blob(size: Vector3, offset: CFrame, c: Color3, mat: Enum.Material?)
		local p = Instance.new("Part")
		p.Size = size
		p.Color = c
		p.Material = mat or Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		p:SetAttribute("Offset", offset)
		p.Parent = m
		return p
	end
	blob(Vector3.new(26, 18, 60), CFrame.new(), color)
	blob(Vector3.new(22, 10, 40), CFrame.new(0, -5, 6), color:Lerp(Color3.new(1, 1, 1), 0.5))
	blob(Vector3.new(36, 2, 12), CFrame.new(0, 0, 32) * CFrame.Angles(0, 0, 0), color)
	blob(Vector3.new(22, 2, 8), CFrame.new(14, -4, -6) * CFrame.Angles(0, 0, math.rad(-25)), color)
	blob(Vector3.new(22, 2, 8), CFrame.new(-14, -4, -6) * CFrame.Angles(0, 0, math.rad(25)), color)
	local eye = blob(Vector3.new(1.4, 0.4, 2.6), CFrame.new(10.5, 2, -18), Color3.fromRGB(40, 30, 60))
	local eye2 = blob(Vector3.new(1.4, 0.4, 2.6), CFrame.new(-10.5, 2, -18), Color3.fromRGB(40, 30, 60))
	local _ = eye, eye2
	local glow = blob(Vector3.new(4, 4, 4), CFrame.new(0, 10, -22), Color3.fromRGB(255, 250, 200), Enum.Material.Neon)
	local l = Instance.new("PointLight")
	l.Range = 40
	l.Color = Color3.fromRGB(255, 240, 200)
	l.Parent = glow
	m.Parent = fxFolder
	table.insert(whales, { model = m, radius = radius, height = height, speed = speed, angle = math.random() * math.pi * 2, center = center })
end

local function updateWhales(dt: number, t: number)
	for _, w in whales do
		w.angle += dt * w.speed
		local pos = w.center + Vector3.new(math.cos(w.angle) * w.radius, w.height + math.sin(t * 0.4 + w.angle) * 8, math.sin(w.angle) * w.radius)
		local ahead = w.center + Vector3.new(math.cos(w.angle + 0.05) * w.radius, w.height, math.sin(w.angle + 0.05) * w.radius)
		local cf = CFrame.lookAt(pos, ahead) * CFrame.Angles(0, 0, math.sin(t * 0.7) * 0.08)
		for _, p in w.model:GetChildren() do
			if p:IsA("BasePart") then
				local off = p:GetAttribute("Offset") :: CFrame
				-- tail and fins flap gently
				if off.Position.Z > 20 then
					off = off * CFrame.Angles(math.sin(t * 2) * 0.25, 0, 0)
				end
				p.CFrame = cf * off
			end
		end
	end
end

-------------------------------------------------------------------------------
-- Event visuals
-------------------------------------------------------------------------------
local stormCC: ColorCorrectionEffect
local function setEventLook(id: string)
	local targetBright, targetSat, targetTint = 0, 0, Color3.new(1, 1, 1)
	eventTint = nil
	if id == "NightmareStorm" then
		targetBright, targetSat, targetTint = -0.15, -0.3, Color3.fromRGB(200, 170, 255)
		eventTint = Color3.fromRGB(80, 40, 120)
	elseif id == "DreamRain" then
		targetTint = Color3.fromRGB(255, 230, 255)
		eventTint = Color3.fromRGB(255, 180, 255)
	elseif id == "GravityReversal" then
		targetSat, targetTint = 0.2, Color3.fromRGB(255, 230, 210)
	elseif id == "EyeOpens" then
		targetBright, targetSat, targetTint = 0.05, 0.3, Color3.fromRGB(255, 245, 210)
		eventTint = Color3.fromRGB(255, 210, 140)
	end
	TweenService:Create(stormCC, TweenInfo.new(3), { Brightness = targetBright, Saturation = targetSat, TintColor = targetTint }):Play()
	applyMood()
end

local function burst(pos: Vector3, color: Color3, count: number, speed: number)
	if not settings.effects then
		return
	end
	local a = Instance.new("Part")
	a.Anchored, a.CanCollide, a.CanQuery, a.CanTouch, a.Transparency = true, false, false, false, 1
	a.Size = Vector3.one
	a.Position = pos
	a.Parent = fxFolder
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Lifetime = NumberRange.new(0.5, 1.2)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Rate = 0
	e.Parent = a
	e:Emit(count)
	task.delay(2, function()
		a:Destroy()
	end)
end
PlanetFX.Burst = burst

-------------------------------------------------------------------------------
function PlanetFX.Start()
	fxFolder.Parent = workspace
	stormCC = Instance.new("ColorCorrectionEffect")
	stormCC.Name = "EventGrade"
	stormCC.Parent = Lighting

	track("Breathing", function(i)
		if i:IsA("BasePart") then
			breathingParts[i] = i.CFrame
		end
	end)
	track("Heartbeat", function(i)
		if i:IsA("BasePart") then
			heartParts[i] = i.Size
		end
	end)
	track("Spinner", function(i)
		if i:IsA("BasePart") then
			table.insert(spinners, i)
		end
	end)
	track("OrbitSpinner", function(i)
		if i:IsA("BasePart") then
			orbiters[i] = i.CFrame
		end
	end)
	track("Bobber", function(i)
		if i:IsA("BasePart") then
			bobbers[i] = i.CFrame
		end
	end)

	-- sky whales drift over the world
	makeWhale(Vector3.new(0, 0, 0), 320, 210, 0.035, Color3.fromRGB(170, 190, 255))
	makeWhale(Vector3.new(-150, 0, 100), 220, 260, -0.05, Color3.fromRGB(255, 190, 230))
	makeWhale(Vector3.new(200, 0, -200), 260, 300, 0.03, Color3.fromRGB(190, 255, 225))

	applyMood(true)
	ReplicatedStorage:GetAttributeChangedSignal("PlanetState"):Connect(function()
		applyMood()
	end)
	ReplicatedStorage:GetAttributeChangedSignal("Gravity"):Connect(function()
		-- server sets gravity too; mirror it locally so physics never lags behind
		local g = ReplicatedStorage:GetAttribute("Gravity")
		if type(g) == "number" and not PlanetFX.GravityLocked then
			workspace.Gravity = g
		end
	end)
	ReplicatedStorage:GetAttributeChangedSignal("ActiveEvent"):Connect(function()
		setEventLook(ReplicatedStorage:GetAttribute("ActiveEvent") or "")
	end)
	setEventLook(ReplicatedStorage:GetAttribute("ActiveEvent") or "")

	ClientNet.On("Fx", function(kind: string, a: any, b: any)
		if kind == "Tremor" then
			PlanetFX.Shake(a or 1)
			Kit.Sound("boom", 1, 0.8)
		elseif kind == "Harvest" then
			local def = Resources.Defs[b]
			burst(a, def and def.color or Color3.new(1, 1, 1), 14, 12)
		elseif kind == "Pet" then
			burst(a + Vector3.new(0, 2, 0), Color3.fromRGB(255, 150, 200), 10, 6)
		elseif kind == "Lullaby" then
			burst(a, Color3.fromRGB(180, 200, 255), 24, 18)
		elseif kind == "Portal" then
			Kit.Sound("open", 0.7)
		elseif kind == "Geyser" then
			burst(a, Color3.fromRGB(255, 120, 220), 30, 30)
		elseif kind == "SnoreExhale" then
			PlanetFX.Shake(2)
			Kit.Sound("boom", 0.8, 1.2)
		elseif kind == "SnoreInhale" then
			Kit.Sound("breath", 0.7, 1.5)
		end
	end)
	ClientNet.On("Awake", function(isAwake: boolean)
		if isAwake then
			PlanetFX.Shake(3)
			Kit.Sound("boom", 0.6, 1.5)
		end
	end)

	local bubbleAcc = 0
	RunService.RenderStepped:Connect(function(dt)
		local t = os.clock()
		breathe(t)
		updateWhales(dt, t)
		-- heartbeat pulses (Pillow Heart, choir crystal, altar orb, Sleeping Heart)
		local beat = (math.sin(t * 3) + 1) / 2
		beat = beat ^ 4
		for part, base in heartParts do
			if part.Parent then
				part.Size = base * (1 + beat * 0.12)
			else
				heartParts[part] = nil
			end
		end
		for i = #spinners, 1, -1 do
			local p = spinners[i]
			if p.Parent then
				p.CFrame *= CFrame.Angles(0, dt * ((p:GetAttribute("Spin") :: number?) or 1), 0)
			else
				table.remove(spinners, i)
			end
		end
		for p, base in orbiters do
			if p.Parent then
				local pivot = p:GetAttribute("Pivot") :: Vector3
				local spin = (p:GetAttribute("Spin") :: number?) or 1
				local rot = CFrame.new(pivot) * CFrame.Angles(t * spin * 0.7, t * spin, 0) * CFrame.new(pivot):Inverse()
				p.CFrame = rot * base
			else
				orbiters[p] = nil
			end
		end
		for p, base in bobbers do
			if p.Parent then
				p.CFrame = base + Vector3.new(0, math.sin(t * 4 + base.Position.X) * ((p:GetAttribute("Bob") :: number?) or 1), 0)
			else
				bobbers[p] = nil
			end
		end
		-- dream bubbles when the planet dreams
		local state = mood().index
		if settings.effects and state >= 2 then
			bubbleAcc += dt * (if state >= 5 then 6 else 3)
			while bubbleAcc > 1 do
				bubbleAcc -= 1
				spawnBubble()
			end
		end
		for i = #bubbles, 1, -1 do
			local bub = bubbles[i]
			bub.life -= dt
			if bub.life <= 0 then
				bub.part:Destroy()
				table.remove(bubbles, i)
			else
				bub.part.Position += bub.vel * dt
				bub.part.Transparency = math.clamp(1 - bub.life / 3, 0, 1)
			end
		end
	end)
	-- camera shake runs right after the default camera script each frame
	RunService:BindToRenderStep("PlanetShake", Enum.RenderPriority.Camera.Value + 1, function()
		if shakeAmp > 0.01 then
			local a = shakeAmp
			camera.CFrame *= CFrame.Angles((math.random() - 0.5) * 0.02 * a, (math.random() - 0.5) * 0.02 * a, 0) + Vector3.new((math.random() - 0.5) * 0.3 * a, (math.random() - 0.5) * 0.3 * a, 0)
			shakeAmp *= 0.9
		end
	end)
end

PlanetFX.GravityLocked = false
return PlanetFX

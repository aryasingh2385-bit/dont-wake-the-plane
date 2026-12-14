--!strict
-- The global Wakefulness Meter (shared by everyone on the server).
--  * Player actions push it up; Sleep Generators, snores and Snoozler pats push it down.
--  * Six states change gravity, hazards, spawns and visuals.
--  * At 1000 the planet WAKES: the Eye opens, Star Yawns appear and the
--    server must perform the Lullaby Ritual to put it back to sleep.
-- State replicates through ReplicatedStorage attributes so every client can
-- react without extra remotes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Planet = require(Shared.Config.Planet)
local Resources = require(Shared.Config.Resources)

local Wake = {}
local S: any

local value = 0
local stateIndex = 1
local awake = false
local awakeEndsAt = 0
local lullaby = 0
local lullabyGoal = 0
local wakeCount = 0
local gravityOverride: number? = nil
local participants: { [Player]: boolean } = {}
local witnesses: { [Player]: boolean } = {}

function Wake.Init(services)
	S = services
end

function Wake.Value(): number
	return value
end
function Wake.StateIndex(): number
	return stateIndex
end
function Wake.IsAwake(): boolean
	return awake
end

function Wake.SetGravityOverride(g: number?)
	gravityOverride = g
	Wake.ApplyGravity()
end

function Wake.ApplyGravity()
	local g = gravityOverride or Planet.States[stateIndex].gravity
	workspace.Gravity = g
	ReplicatedStorage:SetAttribute("Gravity", g)
end

local function publish()
	ReplicatedStorage:SetAttribute("Wakefulness", math.floor(value * 10) / 10)
	ReplicatedStorage:SetAttribute("PlanetState", stateIndex)
	ReplicatedStorage:SetAttribute("WakeCount", wakeCount)
	ReplicatedStorage:SetAttribute("Lullaby", lullaby)
	ReplicatedStorage:SetAttribute("LullabyGoal", lullabyGoal)
	ReplicatedStorage:SetAttribute("AwakeEndsAt", awakeEndsAt)
end

local function trackStatesFor(player: Player)
	for i = 1, stateIndex do
		S.Missions.Track(player, "state", Planet.States[i].id, 1)
	end
end

local function setState(newIndex: number)
	if newIndex == stateIndex then
		return
	end
	local rising = newIndex > stateIndex
	stateIndex = newIndex
	local def = Planet.States[newIndex]
	Wake.ApplyGravity()
	publish()
	S.Resources.OnStateChanged(newIndex)
	S.Net.SendAll("StateChanged", newIndex, rising)
	if rising then
		S.Net.SendAll("Announce", "The planet is now " .. string.upper(def.name) .. ". " .. def.flavor, def.color)
	end
	for _, p in Players:GetPlayers() do
		trackStatesFor(p)
	end
	-- the eye's crack glows as it gets close
	for _, crack in CollectionService:GetTagged("EyeCrack") do
		(crack :: BasePart).Transparency = if newIndex >= 5 then 0 elseif newIndex == 4 then 0.6 else 1
	end
end

-------------------------------------------------------------------------------
-- The Eye
-------------------------------------------------------------------------------
local lidClosed: CFrame? = nil
local function moveLid(open: boolean)
	local lid = S.World.Lid :: Model
	local E = S.World.EyeCenter :: Vector3
	if not lid then
		return
	end
	lidClosed = lidClosed or lid:GetPivot()
	local closed = lidClosed :: CFrame
	local target = if open then closed + Vector3.new(0, 45, 0) - Vector3.new(0, 0, 70) else closed
	local start = lid:GetPivot()
	local cv = Instance.new("CFrameValue")
	cv.Value = start
	cv.Changed:Connect(function(v)
		lid:PivotTo(v)
	end)
	local tw = TweenService:Create(cv, TweenInfo.new(if open then 6 else 4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Value = target })
	tw:Play()
	tw.Completed:Once(function()
		cv:Destroy()
	end)
	local iris = S.World.Eye and S.World.Eye:FindFirstChild("Iris")
	local light = iris and iris:FindFirstChildOfClass("PointLight")
	if light then
		light.Brightness = if open then 4 else 0
	end
	local _ = E
end

local function eyeTrack()
	-- while awake, the eye watches the nearest player. Creepy. Funny.
	local eye = S.World.Eye :: Model
	local E = S.World.EyeCenter :: Vector3
	local base = eye:GetPivot()
	while awake do
		local nearest: Vector3? = nil
		local best = math.huge
		for _, p in Players:GetPlayers() do
			local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp then
				local d = (hrp.Position - E).Magnitude
				if d < best then
					best, nearest = d, hrp.Position
				end
			end
		end
		if nearest then
			-- rotate the eye so the iris (which originally faces `fwd`) points at the player,
			-- clamped so it never rolls too far out of the lid opening
			local fwd = (S.World.EyeFacing :: CFrame).LookVector
			local dir = (nearest - E).Unit
			if dir:Dot(fwd) < 0.6 then
				dir = (fwd * 0.6 + dir * 0.4).Unit
			end
			local facingRot = CFrame.lookAt(Vector3.zero, fwd)
			local target = CFrame.lookAt(E, E + dir) * facingRot:Inverse()
			eye:PivotTo(eye:GetPivot():Lerp(target, 0.25))
		end
		task.wait(0.2)
	end
	eye:PivotTo(base)
end

-------------------------------------------------------------------------------
-- Awakening and the Lullaby Ritual
-------------------------------------------------------------------------------
local function awaken()
	awake = true
	wakeCount += 1
	value = Planet.MAX
	awakeEndsAt = workspace:GetServerTimeNow() + Planet.AWAKE_DURATION
	lullaby = 0
	lullabyGoal = Planet.LULLABY_PER_PLAYER * math.max(1, #Players:GetPlayers())
	participants = {}
	witnesses = {}
	for _, p in Players:GetPlayers() do
		witnesses[p] = true
		S.Progression.Stat(p, "wakesWitnessed", 1)
	end
	setState(6)
	publish()
	moveLid(true)
	task.spawn(eyeTrack)
	S.Events.StartAwakeEvent()
	S.Net.SendAll("Awake", true)
	local heart = workspace.Planet.Camp:FindFirstChild("PillowHeart")
	local prompt = heart and heart:FindFirstChild("LullabyPrompt") :: ProximityPrompt?
	if prompt then
		prompt.Enabled = true
	end
end

local function fallAsleep(success: boolean)
	awake = false
	awakeEndsAt = 0
	value = Planet.POST_WAKE_VALUE
	moveLid(false)
	S.Events.EndAwakeEvent()
	local heart = workspace.Planet.Camp:FindFirstChild("PillowHeart")
	local prompt = heart and heart:FindFirstChild("LullabyPrompt") :: ProximityPrompt?
	if prompt then
		prompt.Enabled = false
	end
	if success then
		S.Net.SendAll("Announce", "Sweet dreams... The planet is fast asleep again. Everyone who sang gets a reward!", Color3.fromRGB(180, 200, 255))
	else
		S.Net.SendAll("Announce", "The planet tired itself out and dozed off. Next time, sing the lullaby!", Color3.fromRGB(200, 180, 255))
	end
	for p in witnesses do
		if p.Parent == Players then
			local sang = participants[p] == true
			S.Progression.AddXp(p, if sang and success then 800 elseif sang then 300 else 150, "The Awakening")
			if sang and success then
				S.Inventory.GiveBundle(p, { SleepCrystal = 10, CosmicGoo = 5 }, "lullaby")
			end
		end
	end
	lullaby, lullabyGoal = 0, 0
	setState(1)
	publish()
	S.Net.SendAll("Awake", false)
end

function Wake.Lullaby(player: Player, points: number)
	if not awake then
		return
	end
	participants[player] = true
	witnesses[player] = true
	S.Events.Participate(player)
	lullaby = math.min(lullabyGoal, lullaby + points)
	publish()
	if lullaby >= lullabyGoal then
		fallAsleep(true)
	end
end

-------------------------------------------------------------------------------
-- Public: add wakefulness
-------------------------------------------------------------------------------
function Wake.Add(amount: number, player: Player?)
	if awake or amount == 0 or amount ~= amount then
		return
	end
	if player and amount > 0 then
		local data = S.Data.Get(player)
		if data then
			if data.lucidRank >= 5 then
				amount *= 0.7 -- Planet Whisperer
			end
			data.stats.wakeContributed += math.floor(amount + 0.5)
		end
	end
	value = math.clamp(value + amount, 0, Planet.MAX)
	if value >= Planet.MAX then
		awaken()
		return
	end
	setState(Planet.StateForValue(value).index)
	publish()
end

-------------------------------------------------------------------------------
-- World motion driven by the planet's mood
-------------------------------------------------------------------------------
local plateBase: { [BasePart]: CFrame } = {}
local function animatePlates()
	for _, p in CollectionService:GetTagged("RestlessPlate") do
		local part = p :: BasePart
		plateBase[part] = plateBase[part] or part.CFrame
		local base = plateBase[part]
		local target = base
		if stateIndex >= 3 then
			local rise = math.random() * (6 + stateIndex * 4)
			target = base + Vector3.new(0, rise, 0)
		end
		TweenService:Create(part, TweenInfo.new(2.5, Enum.EasingStyle.Sine), { CFrame = target }):Play()
	end
end

local function geyserTick()
	if stateIndex < 4 then
		return
	end
	local geysers = CollectionService:GetTagged("Geyser")
	if #geysers == 0 then
		return
	end
	local g = geysers[math.random(1, #geysers)] :: BasePart
	S.Net.SendAll("Fx", "Geyser", g.Position, 150 + stateIndex * 10)
end

local function updateMeter()
	local fill = workspace.Planet.Camp:FindFirstChild("MeterFill") :: BasePart?
	if not fill then
		return
	end
	local baseY = fill:GetAttribute("BaseY") :: number
	local maxH = fill:GetAttribute("MaxHeight") :: number
	local h = math.max(0.5, maxH * value / Planet.MAX)
	local size = Vector3.new(h, fill.Size.Y, fill.Size.Z)
	local cf = CFrame.new(fill.Position.X, baseY + h / 2, fill.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
	TweenService:Create(fill, TweenInfo.new(0.9), { Size = size, CFrame = cf, Color = Planet.States[stateIndex].color }):Play()
end

function Wake.Start()
	publish()
	Wake.ApplyGravity()
	-- lullaby prompt on the Pillow Heart
	local heart = workspace.Planet.Camp:FindFirstChild("PillowHeart") :: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LullabyPrompt"
	prompt.ActionText = "Fluff the Pillow (5 Dream Dust)"
	prompt.ObjectText = "Lullaby Ritual"
	prompt.HoldDuration = 0.8
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = heart
	prompt.Triggered:Connect(function(player)
		if not awake or not S.Net.Cooldown(player, "lullaby", 1.2) then
			return
		end
		if not S.Inventory.Spend(player, { DreamDust = 5 }) then
			S.Net.Send(player, "Notify", "You need 5 " .. Resources.Defs.DreamDust.name .. " to fluff the pillow!", Color3.fromRGB(255, 170, 120))
			return
		end
		S.Progression.Stat(player, "lullabies", 1)
		S.Missions.Track(player, "lullaby", nil, 1)
		S.Progression.AddXp(player, 30, nil)
		S.Net.SendAll("Fx", "Lullaby", heart.Position)
		Wake.Lullaby(player, 10)
	end)

	Players.PlayerAdded:Connect(function(p)
		task.wait(3)
		trackStatesFor(p)
		if awake then
			witnesses[p] = true
		end
	end)

	-- main loop
	local tick = 0
	task.spawn(function()
		while true do
			task.wait(1)
			tick += 1
			if awake then
				-- players standing by the Lullaby Stones hum along
				local stones = 0
				for _, p in Players:GetPlayers() do
					local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if hrp and (hrp.Position - heart.Position).Magnitude < 30 then
						stones += 1
						participants[p] = true
					end
				end
				if stones > 0 then
					lullaby = math.min(lullabyGoal, lullaby + stones * 1.5)
					publish()
					if lullaby >= lullabyGoal then
						fallAsleep(true)
					end
				end
				if awake and workspace:GetServerTimeNow() >= awakeEndsAt then
					fallAsleep(false)
				end
			else
				-- the planet slowly drifts back to sleep, faster with nobody around
				local decay = Planet.DECAY_PER_SEC * (if #Players:GetPlayers() == 0 then 10 else 1)
				value = math.max(0, value - decay)
				setState(Planet.StateForValue(value).index)
				publish()
			end
			if tick % 2 == 0 then
				updateMeter()
			end
			if tick % 5 == 0 then
				animatePlates()
			end
			if tick % 7 == 0 then
				geyserTick()
			end
			if not awake and tick % 10 == 0 and math.random() < Planet.States[stateIndex].tremorChance * 0.5 then
				S.Net.SendAll("Fx", "Tremor", 0.6 + stateIndex * 0.15)
			end
		end
	end)
end

-- Admin/testing hook (used by the in-Studio test command only).
function Wake.DebugSet(v: number)
	value = math.clamp(v, 0, Planet.MAX - 1)
	setState(Planet.StateForValue(value).index)
	publish()
end

return Wake

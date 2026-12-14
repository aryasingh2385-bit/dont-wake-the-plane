--!strict
-- Planet events. A scheduler picks a random eligible event for the current
-- planet state; each event runs its gameplay on the server and broadcasts
-- visuals to clients. Players who take part get rewards and mission credit.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage.Shared
local Events = require(Shared.Config.Events)

local NodeFactory -- set in Init (server-only module)
local Build

local EventService = {}
local S: any

local active: string? = nil
local participants: { [Player]: boolean } = {}
local eventFolder: Folder
local runToken = 0

function EventService.Init(services)
	S = services
	NodeFactory = require(script.Parent.Parent.World.NodeFactory)
	Build = require(script.Parent.Parent.World.Build)
end

function EventService.Active(): string?
	return active
end

function EventService.Participate(player: Player)
	if active and not participants[player] then
		participants[player] = true
		S.Net.Send(player, "Notify", "You're taking part in " .. Events.Defs[active].name .. "!", Events.Defs[active].color)
	end
end

function EventService.YieldBonus(resId: string): number
	local mult = 1
	if active == "DreamRain" and resId == "DreamDust" then
		mult *= 1.5
	end
	if S.Wake.StateIndex() >= 2 and resId == "DreamDust" then
		mult *= 1.2
	end
	if S.Wake.IsAwake() then
		mult *= 1.5
	end
	return mult
end

local function hrpOf(p: Player): BasePart?
	local c = p.Character
	return c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function randomAround(center: Vector3, radius: number): Vector3
	local a = math.random() * math.pi * 2
	local r = math.sqrt(math.random()) * radius
	local x, z = center.X + math.cos(a) * r, center.Z + math.sin(a) * r
	return Vector3.new(x, S.Terrain.HeightAt(x, z), z)
end

-------------------------------------------------------------------------------
-- Individual events
-------------------------------------------------------------------------------
local function dreamRain(token: number, duration: number)
	local endAt = os.clock() + duration
	while os.clock() < endAt and token == runToken do
		-- drops fall near players (and around camp if nobody's out)
		local anchors = {}
		for _, p in Players:GetPlayers() do
			local h = hrpOf(p)
			if h then
				table.insert(anchors, h.Position)
			end
		end
		if #anchors == 0 then
			table.insert(anchors, Vector3.zero)
		end
		for _ = 1, 3 do
			local land = randomAround(anchors[math.random(1, #anchors)], 45) + Vector3.new(0, 1.5, 0)
			local drop = Build.Ball(1.8, land + Vector3.new(0, 70, 0), Color3.fromRGB(255, 170, 255), Enum.Material.Neon, eventFolder, false)
			drop.Name = "DreamDrop"
			drop.CanTouch = true
			Build.Light(drop, Color3.fromRGB(255, 170, 255), 8, 1)
			local tw = TweenService:Create(drop, TweenInfo.new(2.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = land })
			tw:Play()
			local taken = false
			local function collect(player: Player)
				if taken then
					return
				end
				taken = true
				S.Inventory.Give(player, "DreamDust", 2, "rain")
				S.Progression.AddXp(player, 3, nil)
				EventService.Participate(player)
				drop:Destroy()
			end
			drop.Touched:Connect(function(hit)
				local plr = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
				if plr then
					collect(plr)
				end
			end)
			tw.Completed:Once(function()
				if taken or not drop.Parent then
					return
				end
				-- Cloud Vacuums slurp landed drops for their owners
				if S.Machines.Vacuum(land, "DreamDust", 2) then
					taken = true
					drop:Destroy()
					return
				end
				task.delay(10, function()
					if drop.Parent then
						drop:Destroy()
					end
				end)
			end)
		end
		task.wait(0.9)
	end
end

local function greatSnore(token: number, duration: number)
	local crater = S.World.CraterCenter :: Vector3
	S.Net.SendAll("Fx", "SnoreInhale", crater, duration * 0.55)
	task.wait(duration * 0.55)
	if token ~= runToken then
		return
	end
	S.Net.SendAll("Fx", "SnoreExhale", crater, S.World.HighIsland)
	for _, p in Players:GetPlayers() do
		local h = hrpOf(p)
		if h and (h.Position - crater).Magnitude < 260 then
			EventService.Participate(p)
		end
	end
	-- the snore relaxes the planet
	S.Wake.Add(-20)
	task.wait(duration * 0.45)
end

local function islandMigration(token: number, duration: number)
	local drifter = S.World.Drifter :: Model
	local cache = drifter:FindFirstChild("GooCache") :: BasePart
	local cracked: { [Player]: boolean } = {}
	local prompt = Build.Prompt(cache, "Crack Goo Cache", "Drifter Island", 1.2, 14)
	prompt.Triggered:Connect(function(player)
		if cracked[player] then
			S.Net.Send(player, "Notify", "You already cracked this cache.", Color3.fromRGB(200, 200, 255))
			return
		end
		cracked[player] = true
		S.Inventory.Give(player, "CosmicGoo", 3, "drifter")
		S.Progression.AddXp(player, 60, "Drifter cache")
		EventService.Participate(player)
	end)
	-- 3 hops across the meadow, hovering low enough to jump on from mushrooms
	local stops = {
		Vector3.new(-160, 0, 220), Vector3.new(-20, 0, 160), Vector3.new(130, 0, 120), Vector3.new(260, 0, 40),
	}
	for i, s in stops do
		stops[i] = Vector3.new(s.X, S.Terrain.HeightAt(s.X, s.Z) + 12, s.Z)
	end
	drifter:PivotTo(CFrame.new(stops[1] + Vector3.new(0, 200, 0)))
	local function glide(to: Vector3, t: number)
		local cv = Instance.new("CFrameValue")
		cv.Value = drifter:GetPivot()
		cv.Changed:Connect(function(v)
			drifter:PivotTo(v)
		end)
		local tw = TweenService:Create(cv, TweenInfo.new(t, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Value = CFrame.new(to) })
		tw:Play()
		tw.Completed:Wait()
		cv:Destroy()
	end
	-- regular islands sway sideways during the migration
	local islands = CollectionService:GetTagged("FloatingIsland")
	for _, isl in islands do
		local m = isl :: Model
		local home = m:GetAttribute("Home") :: Vector3
		local cv = Instance.new("CFrameValue")
		cv.Value = m:GetPivot()
		cv.Changed:Connect(function(v)
			m:PivotTo(v)
		end)
		local offset = Vector3.new(math.random(-14, 14), math.random(-6, 10), math.random(-14, 14))
		local tw = TweenService:Create(cv, TweenInfo.new(duration / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true), { Value = m:GetPivot() + offset })
		tw:Play()
		tw.Completed:Once(function()
			cv:Destroy()
			m:PivotTo(m:GetPivot() - m:GetPivot().Position + home)
		end)
	end
	glide(stops[1], 5)
	local hop = (duration - 5) / (#stops - 1)
	for i = 2, #stops do
		if token ~= runToken then
			break
		end
		task.wait(hop * 0.6)
		glide(stops[i], hop * 0.4)
	end
	glide(stops[#stops] + Vector3.new(0, 250, 0), 4)
	drifter:PivotTo(CFrame.new(0, -500, 0))
	prompt:Destroy()
end

local function nightmareStorm(token: number, duration: number)
	local rifts = {}
	local sealedCount = 0
	local NEED = 8
	for i = 1, 3 do
		local pos = randomAround(Vector3.new(60, 0, 80), 130) + Vector3.new(0, 6, 0)
		local m = Build.Model("StormRift" .. i, eventFolder)
		Build.Ring(CFrame.new(pos), 5, 1, 14, Color3.fromRGB(170, 60, 255), Enum.Material.Neon, m)
		local core = Build.Ball(6, pos, Color3.fromRGB(30, 0, 50), Enum.Material.Neon, m, false)
		core.CanQuery = true
		Build.Mist(core, Color3.fromRGB(90, 20, 140), 6, 12)
		Build.Light(core, Color3.fromRGB(170, 60, 255), 30, 2)
		local _, label = Build.Label(core, "Storm Rift 0/" .. NEED, Color3.fromRGB(220, 170, 255), 7, 200)
		local prompt = Build.Prompt(core, "Seal Rift", "Storm Rift (team effort)", 1.5, 16)
		local progress = 0
		prompt.Triggered:Connect(function(player)
			if progress >= NEED or not S.Net.Cooldown(player, "seal", 1.5) then
				return
			end
			progress += 1
			label.Text = "Storm Rift " .. progress .. "/" .. NEED
			EventService.Participate(player)
			S.Progression.AddXp(player, 15, nil)
			if progress >= NEED then
				sealedCount += 1
				S.Net.SendAll("Announce", string.format("A Storm Rift was sealed! (%d/3)", sealedCount), Color3.fromRGB(200, 150, 255))
				m:Destroy()
			end
		end)
		table.insert(rifts, m)
	end
	-- Nightmare Wisps: catchable creatures that drift around the meadow
	local wisps = {}
	for _ = 1, 8 do
		local pos = randomAround(Vector3.new(40, 0, 60), 140) + Vector3.new(0, 5, 0)
		local w = Build.Ball(2.4, pos, Color3.fromRGB(120, 30, 180), Enum.Material.Neon, eventFolder, false)
		w.Name = "NightmareWisp"
		w.CanQuery = true
		Build.Sparkles(w, Color3.fromRGB(200, 100, 255), 8, 0.4, 2)
		Build.Light(w, Color3.fromRGB(160, 60, 255), 12, 1.5)
		local prompt = Build.Prompt(w, "Catch", "Nightmare Wisp", 0.5, 12)
		prompt.Triggered:Connect(function(player)
			if not w.Parent then
				return
			end
			S.Inventory.Give(player, "NightmareFragment", 1, "wisp")
			S.Progression.AddXp(player, 30, nil)
			EventService.Participate(player)
			w:Destroy()
		end)
		table.insert(wisps, w)
	end
	local endAt = os.clock() + duration
	while os.clock() < endAt and token == runToken and sealedCount < 3 do
		for _, w in wisps do
			if w.Parent then
				local to = randomAround(w.Position, 25) + Vector3.new(0, 5, 0)
				TweenService:Create(w, TweenInfo.new(2.8, Enum.EasingStyle.Sine), { Position = to }):Play()
			end
		end
		task.wait(3)
	end
	if sealedCount >= 3 then
		S.Net.SendAll("Announce", "All Storm Rifts sealed! The storm breaks and the planet calms down.", Color3.fromRGB(200, 180, 255))
		for p in participants do
			if p.Parent == Players then
				S.Inventory.GiveBundle(p, { SleepCrystal = 5 }, "storm")
				S.Progression.AddXp(p, 250, "Storm sealed")
			end
		end
		S.Wake.Add(-40)
	else
		S.Net.SendAll("Announce", "The Nightmare Storm passes... the planet got grumpier.", Color3.fromRGB(200, 120, 200))
		S.Wake.Add(40)
	end
	for _, r in rifts do
		r:Destroy()
	end
	for _, w in wisps do
		w:Destroy()
	end
end

local function gravityReversal(token: number, duration: number)
	S.Wake.SetGravityOverride(28)
	-- Sky Crystals float overhead (any harvester tier can grab them)
	for _ = 1, 10 do
		local anchor = Vector3.new(math.random(-120, 120), 0, math.random(-120, 160))
		local p = randomAround(anchor, 30) + Vector3.new(0, math.random(25, 60), 0)
		local n = NodeFactory.SleepCrystal(p, eventFolder)
		n:SetAttribute("OneShot", true)
		n:SetAttribute("ToolTier", 1)
	end
	task.wait(duration)
	if token == runToken or active == nil then
		S.Wake.SetGravityOverride(nil)
	end
end

local function tremor(_token: number, duration: number)
	S.Net.SendAll("Fx", "Tremor", 2.2)
	local broke = S.Machines.DamageRandom(2)
	if broke > 0 then
		S.Net.SendAll("Announce", broke .. " Sleep Generator(s) were knocked loose! Anyone can repair them.", Color3.fromRGB(255, 190, 120))
	end
	task.wait(duration)
end

-------------------------------------------------------------------------------
-- Scheduler
-------------------------------------------------------------------------------
local runners: { [string]: (number, number) -> () } = {
	DreamRain = dreamRain,
	GreatSnore = greatSnore,
	IslandMigration = islandMigration,
	NightmareStorm = nightmareStorm,
	GravityReversal = gravityReversal,
	Tremor = tremor,
}

local function finish(id: string)
	if active ~= id then
		return
	end
	for p in participants do
		if p.Parent == Players then
			S.Progression.Stat(p, "events", 1)
			S.Missions.Track(p, "event", id, 1)
			S.Progression.AddXp(p, 80, Events.Defs[id].name)
		end
	end
	participants = {}
	active = nil
	ReplicatedStorage:SetAttribute("ActiveEvent", "")
	ReplicatedStorage:SetAttribute("EventEndsAt", 0)
	S.Net.SendAll("EventEnded", id)
end

function EventService.Run(id: string)
	local def = Events.Defs[id]
	local runner = runners[id]
	if not def or not runner or active then
		return
	end
	runToken += 1
	local token = runToken
	active = id
	participants = {}
	ReplicatedStorage:SetAttribute("ActiveEvent", id)
	ReplicatedStorage:SetAttribute("EventEndsAt", workspace:GetServerTimeNow() + def.duration)
	S.Net.SendAll("EventStarted", id)
	S.Net.SendAll("Announce", def.announce, def.color)
	S.Wake.Add(def.wake)
	task.spawn(function()
		local ok, err = pcall(runner, token, def.duration)
		if not ok then
			warn("[Events] " .. id .. " failed: " .. tostring(err))
		end
		if id == "GravityReversal" then
			S.Wake.SetGravityOverride(nil)
		end
		finish(id)
	end)
end

-- The awakening is its own event, controlled by the Wakefulness service.
local starLoop = 0
function EventService.StartAwakeEvent()
	if active and active ~= "EyeOpens" then
		runToken += 1 -- cancel the running event
		S.Wake.SetGravityOverride(nil)
		local prev = active
		participants = {}
		active = nil
		S.Net.SendAll("EventEnded", prev)
	end
	active = "EyeOpens"
	participants = {}
	ReplicatedStorage:SetAttribute("ActiveEvent", "EyeOpens")
	ReplicatedStorage:SetAttribute("EventEndsAt", ReplicatedStorage:GetAttribute("AwakeEndsAt"))
	S.Net.SendAll("EventStarted", "EyeOpens")
	starLoop += 1
	local myLoop = starLoop
	task.spawn(function()
		while starLoop == myLoop and S.Wake.IsAwake() do
			-- keep a handful of Star Yawns around the Eyelid at all times
			local existing = 0
			for _, c in eventFolder:GetChildren() do
				if c.Name == "StarYawn" then
					existing += 1
				end
			end
			local spots = S.World.StarSpots :: { Vector3 }
			for _ = existing + 1, 5 do
				local n = NodeFactory.StarYawn(spots[math.random(1, #spots)] + Vector3.new(math.random(-6, 6), 0, math.random(-6, 6)), eventFolder)
				n:SetAttribute("OneShot", true)
			end
			task.wait(35)
		end
	end)
	-- anyone who harvests or sings counts as a participant via Participate()
end

function EventService.EndAwakeEvent()
	starLoop += 1
	for _, c in eventFolder:GetChildren() do
		if c.Name == "StarYawn" then
			c:Destroy()
		end
	end
	if active == "EyeOpens" then
		finish("EyeOpens")
	end
end

function EventService.Start()
	eventFolder = Build.Folder("EventObjects", workspace)
	ReplicatedStorage:SetAttribute("ActiveEvent", "")
	ReplicatedStorage:SetAttribute("EventEndsAt", 0)
	task.spawn(function()
		task.wait(40)
		while true do
			task.wait(math.random(Events.MIN_GAP, Events.MAX_GAP))
			if not active and not S.Wake.IsAwake() and #Players:GetPlayers() > 0 then
				local state = S.Wake.StateIndex()
				local pool, total = {}, 0
				for _, def in Events.Defs do
					if def.weight > 0 and state >= def.minState and (def.maxState == nil or state <= def.maxState) then
						table.insert(pool, def)
						total += def.weight
					end
				end
				if total > 0 then
					local roll = math.random() * total
					for _, def in pool do
						roll -= def.weight
						if roll <= 0 then
							EventService.Run(def.id)
							break
						end
					end
				end
			end
		end
	end)
end

return EventService

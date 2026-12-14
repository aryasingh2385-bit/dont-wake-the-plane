--!strict
-- Machines: crafted items deployed into Dream Pores. Each deployed machine
-- ticks on the server, fills its storage, nudges the global meter and has
-- prompts for its owner (Collect), other players (Boost) and anyone (Repair).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage.Shared
local Machines = require(Shared.Config.Machines)
local Resources = require(Shared.Config.Resources)

local Build -- server-only, set in Init

local MachineService = {}
local S: any

type Deployed = {
	owner: Player,
	entry: any, -- the saved machine entry in the owner's data
	model: Model,
	socketId: string,
	storage: number,
	damaged: boolean,
	boostUntil: number,
	label: TextLabel,
}

local deployed: { [string]: Deployed } = {} -- key: userId .. ":" .. uid
local sockets: { [string]: Model } = {}
local socketOwner: { [string]: string } = {} -- socketId -> deployed key
local folder: Folder

function MachineService.Init(services)
	S = services
	Build = require(script.Parent.Parent.World.Build)
end

local function keyOf(player: Player, uid: number): string
	return player.UserId .. ":" .. uid
end

local function findEntry(player: Player, uid: number): any?
	local data = S.Data.Get(player)
	if not data then
		return nil
	end
	for _, m in data.machines do
		if m.uid == uid then
			return m
		end
	end
	return nil
end

local function capOf(d: Deployed): number
	local def = Machines.Defs[d.entry.kind]
	return def.storage * d.entry.level
end

local function labelText(d: Deployed): string
	local def = Machines.Defs[d.entry.kind]
	local name = if d.entry.name ~= "" then d.entry.name else def.name
	local status = ""
	if d.damaged then
		status = "  [DAMAGED]"
	elseif def.minState and S.Wake.StateIndex() < def.minState then
		status = "  [idle - needs Irritated]"
	elseif os.clock() < d.boostUntil then
		status = "  [BOOSTED]"
	end
	local store = if def.produces then string.format("  %d/%d %s", math.floor(d.storage), capOf(d), Resources.Defs[def.produces].icon) else ""
	return string.format("%s's %s  Lv%d%s%s", d.owner.DisplayName, name, d.entry.level, store, status)
end

-------------------------------------------------------------------------------
-- Procedural machine models
-------------------------------------------------------------------------------
local function buildModel(kind: string, level: number, color: Color3, at: CFrame): Model
	local m = Instance.new("Model")
	m.Name = kind
	local s = 1 + (level - 1) * 0.12
	local metal = Color3.fromRGB(90, 80, 120)
	local base = Build.Cylinder(1.2, 8 * s, at * CFrame.new(0, 0.6, 0), metal, Enum.Material.Metal, m, true)
	base.Name = "Base"
	local function spinner(p: BasePart, speed: number)
		p:SetAttribute("Spin", speed)
		Build.Tag(p, "Spinner")
	end
	if kind == "DreamExtractor" then
		local tube = Build.Cylinder(9 * s, 3.4 * s, at * CFrame.new(0, 5.5 * s, 0), Color3.fromRGB(230, 230, 255), Enum.Material.Glass, m, true)
		tube.Transparency = 0.5
		local juice = Build.Cylinder(6 * s, 2.6 * s, at * CFrame.new(0, 4.5 * s, 0), color, Enum.Material.Neon, m, false)
		juice.Name = "Juice"
		local cap = Build.Ellipsoid(Vector3.new(5, 2.4, 5) * s, at * CFrame.new(0, 10.5 * s, 0), color, Enum.Material.SmoothPlastic, m, false)
		spinner(cap, 1.5)
		-- the bendy straw
		local a = at * CFrame.new(0, 10 * s, 0)
		local p1 = (a * CFrame.new(3 * s, 3 * s, 0)).Position
		local p2 = (at * CFrame.new(5 * s, 0, 0)).Position
		Build.Segment(a.Position, p1, 0.7 * s, Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, m, false)
		Build.Segment(p1, p2, 0.7 * s, Color3.fromRGB(255, 120, 160), Enum.Material.SmoothPlastic, m, false)
		Build.Sparkles(juice, color, 3, 0.3, 1)
	elseif kind == "SleepGenerator" then
		local body = Build.Part({ Name = "Body", Size = Vector3.new(6, 6, 5) * s, CFrame = at * CFrame.new(0, 4 * s, 0), Color = color, Material = Enum.Material.SmoothPlastic, Parent = m })
		for _, x in { -1.6, 1.6 } do
			local cone = Build.Part({ Name = "Speaker", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 2.6 * s, 2.6 * s), CFrame = body.CFrame * CFrame.new(x * s, 0.5 * s, -2.6 * s) * CFrame.Angles(0, math.rad(90), 0),
				Color = Color3.fromRGB(50, 40, 80), Material = Enum.Material.Fabric, CanCollide = false, Parent = m })
			local _ = cone
		end
		local ant = (body.CFrame * CFrame.new(0, 3 * s, 0)).Position
		Build.Segment(ant, ant + Vector3.new(0, 4 * s, 0), 0.3, metal, Enum.Material.Metal, m, false)
		local moon = Build.Ball(1.8 * s, ant + Vector3.new(0, 4.6 * s, 0), Color3.fromRGB(255, 240, 160), Enum.Material.Neon, m, false)
		moon.Name = "Moon"
		Build.Light(moon, Color3.fromRGB(180, 200, 255), 16, 1)
		local z = Build.Part({ Name = "Zzz", Size = Vector3.one, CFrame = CFrame.new(ant + Vector3.new(0, 5, 0)), Transparency = 1, CanCollide = false, Parent = m })
		Build.Sparkles(z, Color3.fromRGB(200, 220, 255), 2, 0.8, 1.5)
	elseif kind == "GravityStabilizer" then
		local core = Build.Ball(3 * s, (at * CFrame.new(0, 6 * s, 0)).Position, color, Enum.Material.Neon, m, false)
		core.Name = "Core"
		Build.Light(core, color, 20, 1.5)
		Build.Segment((at * CFrame.new(0, 1, 0)).Position, core.Position, 0.8, metal, Enum.Material.Metal, m, true)
		for i = 1, 3 do
			local rings = Build.Ring(CFrame.new(core.Position) * CFrame.Angles(i * 1.1, i * 0.7, 0), 3.6 * s + i * 0.6, 0.35, 16, color:Lerp(Color3.new(1, 1, 1), i * 0.2), Enum.Material.Neon, m)
			for _, r in rings do
				r:SetAttribute("Pivot", core.Position)
				r:SetAttribute("Spin", 0.6 + i * 0.4)
				Build.Tag(r, "OrbitSpinner")
			end
		end
	elseif kind == "CloudVacuum" then
		local barrel = Build.Cylinder(5 * s, 5 * s, at * CFrame.new(0, 3.5 * s, 0), color, Enum.Material.SmoothPlastic, m, true)
		barrel.Name = "Barrel"
		local funnelCf = at * CFrame.new(0, 8 * s, -1 * s) * CFrame.Angles(math.rad(-30), 0, 0)
		Build.Cylinder(2 * s, 7 * s, funnelCf, Color3.fromRGB(240, 240, 255), Enum.Material.SmoothPlastic, m, false)
		local puff = Build.Ellipsoid(Vector3.new(6, 3, 5) * s, funnelCf * CFrame.new(0, 2 * s, 0), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, m, false)
		spinner(puff, 0.8)
		Build.Mist(puff, Color3.fromRGB(255, 255, 255), 2, 4)
	elseif kind == "NightmareCompressor" then
		local cube = Build.Part({ Name = "Press", Size = Vector3.new(6, 6, 6) * s, CFrame = at * CFrame.new(0, 4 * s, 0), Color = Color3.fromRGB(40, 25, 60), Material = Enum.Material.DiamondPlate, Parent = m })
		local core = Build.Ball(2.6 * s, cube.Position, color, Enum.Material.Neon, m, false)
		core.Transparency = 0.1
		core.Size = Vector3.one * 2.6 * s
		Build.Light(core, color, 18, 2)
		Build.Tag(core, "Heartbeat")
		for _, x in { -1, 1 } do
			local piston = Build.Part({ Name = "Piston", Size = Vector3.new(1, 4, 1) * s, CFrame = cube.CFrame * CFrame.new(x * 3.6 * s, 2 * s, 0), Color = color, Material = Enum.Material.Metal, Parent = m })
			piston:SetAttribute("Bob", 1.2)
			Build.Tag(piston, "Bobber")
		end
	end
	m.PrimaryPart = base
	m.Parent = folder
	return m
end

local function rebuild(d: Deployed)
	local socket = sockets[d.socketId]
	local cf = socket:GetPivot() * CFrame.new(0, 1, 0)
	local old = d.model
	local color = Machines.Palette[d.entry.color] or Machines.Defs[d.entry.kind].color
	d.model = buildModel(d.entry.kind, d.entry.level, color, cf)
	d.model:SetAttribute("OwnerUserId", d.owner.UserId)
	d.model:SetAttribute("Kind", d.entry.kind)
	if d.entry.kind == "GravityStabilizer" then
		d.model:SetAttribute("StabilizerRadius", 45 + d.entry.level * 5)
		Build.Tag(d.model, "Stabilizer")
	end
	-- prompts (the client hides whichever doesn't apply to the local player)
	local base = d.model.PrimaryPart :: BasePart
	local collect = Build.Prompt(base, "Collect", "", 0.3, 14)
	collect.Name = "CollectPrompt"
	collect:SetAttribute("OwnerOnly", true)
	collect:SetAttribute("OwnerUserId", d.owner.UserId)
	local boost = Build.Prompt(base, "Boost", "", 0.8, 14)
	boost.Name = "BoostPrompt"
	boost:SetAttribute("OthersOnly", true)
	boost:SetAttribute("OwnerUserId", d.owner.UserId)
	boost.UIOffset = Vector2.new(0, 80)
	local repair = Build.Prompt(base, "Repair (5 Pillow Wood)", "Damaged machine", 1.5, 14)
	repair.Name = "RepairPrompt"
	repair.Enabled = d.damaged
	repair.UIOffset = Vector2.new(0, 160)
	local _, label = Build.Label(base, "", Color3.fromRGB(255, 255, 255), 14, 120, 18)
	d.label = label
	if old then
		old:Destroy()
	end
	collect.Triggered:Connect(function(p)
		MachineService.Collect(p, d)
	end)
	boost.Triggered:Connect(function(p)
		MachineService.Boost(p, d)
	end)
	repair.Triggered:Connect(function(p)
		MachineService.Repair(p, d)
	end)
	label.Text = labelText(d)
	if d.damaged then
		for _, part in d.model:GetDescendants() do
			if part:IsA("BasePart") and part.Material == Enum.Material.Neon then
				part.Color = Color3.fromRGB(80, 70, 80)
			end
		end
	end
end

local function deploy(player: Player, entry: any, socketId: string, silent: boolean): (boolean, string?)
	local socket = sockets[socketId]
	if not socket then
		return false, "No such Dream Pore"
	end
	if socketOwner[socketId] then
		return false, "That Dream Pore is taken"
	end
	local k = keyOf(player, entry.uid)
	if deployed[k] then
		return false, "Already deployed"
	end
	local d: Deployed = {
		owner = player, entry = entry, model = nil :: any, socketId = socketId,
		storage = 0, damaged = false, boostUntil = 0, label = nil :: any,
	}
	deployed[k] = d
	socketOwner[socketId] = k
	entry.socket = socketId
	rebuild(d)
	local glow = socket:FindFirstChild("Glow") :: BasePart?
	if glow then
		glow.Color = Machines.Palette[entry.color] or Color3.new(1, 1, 1)
	end
	if not silent then
		S.Progression.Stat(player, "built", 1)
		S.Missions.Track(player, "build", entry.kind, 1)
		S.Progression.AddXp(player, 40, "Deployed machine")
		S.Wake.Add(5, player)
	end
	return true, nil
end

local function undeploy(k: string, giveStorage: boolean)
	local d = deployed[k]
	if not d then
		return
	end
	if giveStorage and d.storage >= 1 then
		local def = Machines.Defs[d.entry.kind]
		if def.produces then
			S.Inventory.Give(d.owner, def.produces, math.floor(d.storage), "machine")
		end
	end
	deployed[k] = nil
	socketOwner[d.socketId] = nil
	local glow = sockets[d.socketId] and sockets[d.socketId]:FindFirstChild("Glow") :: BasePart?
	if glow then
		glow.Color = Color3.fromRGB(255, 200, 255)
	end
	if d.model then
		d.model:Destroy()
	end
end

-------------------------------------------------------------------------------
-- Prompt handlers
-------------------------------------------------------------------------------
function MachineService.Collect(player: Player, d: Deployed)
	if player ~= d.owner or not deployed[keyOf(player, d.entry.uid)] then
		return
	end
	if not S.Net.Cooldown(player, "mcollect", 0.5) then
		return
	end
	local def = Machines.Defs[d.entry.kind]
	local amt = math.floor(d.storage)
	if not def.produces or amt < 1 then
		S.Net.Send(player, "Notify", "Nothing to collect yet.", Color3.fromRGB(220, 220, 255))
		return
	end
	local added = S.Inventory.Give(player, def.produces, amt, "machine")
	d.storage -= added
	if added > 0 then
		S.Missions.Track(player, "machinecollect", d.entry.kind, 1)
		S.Progression.AddXp(player, math.max(2, added), nil)
		S.Net.Send(player, "Fx", "Harvest", (d.model.PrimaryPart :: BasePart).Position, def.produces)
	end
	d.label.Text = labelText(d)
end

function MachineService.Boost(player: Player, d: Deployed)
	if player == d.owner or not d.model.Parent then
		return
	end
	if not S.Net.Cooldown(player, "boost:" .. d.owner.UserId .. ":" .. d.entry.uid, 60) then
		S.Net.Send(player, "Notify", "You boosted this machine recently.", Color3.fromRGB(220, 220, 255))
		return
	end
	d.boostUntil = os.clock() + 60
	S.Progression.AddXp(player, 25, "Boost")
	S.Progression.Stat(player, "boosts", 1)
	S.Missions.Track(player, "boost", nil, 1)
	S.Net.Send(d.owner, "Notify", player.DisplayName .. " boosted your " .. Machines.Defs[d.entry.kind].name .. "! (+50% for 60s)", Color3.fromRGB(160, 255, 200))
	S.Net.Send(player, "Notify", "Boosted " .. d.owner.DisplayName .. "'s machine!", Color3.fromRGB(160, 255, 200))
	d.label.Text = labelText(d)
end

function MachineService.Repair(player: Player, d: Deployed)
	if not d.damaged or not S.Net.Cooldown(player, "repair", 1) then
		return
	end
	if not S.Inventory.Spend(player, { PillowWood = 5 }) then
		S.Net.Send(player, "Notify", "You need 5 Pillow Wood to repair it.", Color3.fromRGB(255, 170, 120))
		return
	end
	d.damaged = false
	rebuild(d)
	S.Progression.AddXp(player, 60, "Repair")
	S.Progression.Stat(player, "repairs", 1)
	S.Missions.Track(player, "repair", d.entry.kind, 1)
	if player ~= d.owner then
		S.Net.Send(d.owner, "Notify", player.DisplayName .. " repaired your " .. Machines.Defs[d.entry.kind].name .. ".", Color3.fromRGB(160, 255, 200))
	end
end

-------------------------------------------------------------------------------
-- Public API used by other services
-------------------------------------------------------------------------------
function MachineService.DamageRandom(n: number): number
	local candidates = {}
	for _, d in deployed do
		if d.entry.kind == "SleepGenerator" and not d.damaged then
			table.insert(candidates, d)
		end
	end
	local count = 0
	for _ = 1, math.min(n, #candidates) do
		local i = math.random(1, #candidates)
		local d = table.remove(candidates, i) :: Deployed
		d.damaged = true
		rebuild(d)
		count += 1
		S.Net.Send(d.owner, "Notify", "Your Sleep Generator was damaged by the tremor! Repair it with Pillow Wood.", Color3.fromRGB(255, 170, 120))
	end
	return count
end

-- Cloud Vacuums slurp loose drops that land within their radius.
function MachineService.Vacuum(pos: Vector3, resId: string, amount: number): boolean
	for _, d in deployed do
		if d.entry.kind == "CloudVacuum" and not d.damaged and d.model.PrimaryPart then
			local r = 35 + d.entry.level * 10
			if ((d.model.PrimaryPart :: BasePart).Position - pos).Magnitude <= r then
				local def = Machines.Defs.CloudVacuum
				if def.produces == resId then
					d.storage = math.min(capOf(d), d.storage + amount * 2)
					d.label.Text = labelText(d)
					return true
				end
			end
		end
	end
	return false
end

function MachineService.RestoreFor(player: Player)
	local data = S.Data.Get(player)
	if not data then
		return
	end
	local count = 0
	local maxDeployed = Machines.MaxDeployed(data.lucidRank)
	for _, entry in data.machines do
		if entry.socket then
			if count < maxDeployed and deploy(player, entry, entry.socket, true) then
				count += 1
			else
				entry.socket = nil
			end
		end
	end
end

-------------------------------------------------------------------------------
-- Client actions
-------------------------------------------------------------------------------
local function countDeployed(player: Player): number
	local n = 0
	for _, d in deployed do
		if d.owner == player then
			n += 1
		end
	end
	return n
end

local function nearSocket(player: Player, socketId: string): boolean
	local socket = sockets[socketId]
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return socket ~= nil and hrp ~= nil and (hrp.Position - socket:GetPivot().Position).Magnitude <= 30
end

function MachineService.Start()
	folder = Build.Folder("Machines", workspace)
	for _, s in CollectionService:GetTagged("MachineSocket") do
		local id = s:GetAttribute("SocketId")
		if type(id) == "string" and s:IsA("Model") then
			sockets[id] = s
		end
	end

	-- deposit storage into the owner's data before their profile is released
	S.Data.OnBeforeRelease(function(player: Player)
		for k, d in deployed do
			if d.owner == player then
				undeploy(k, true)
			end
		end
	end)

	S.Net.Handle("DeployMachine", { "number", "string" }, function(player, uid: number, socketId: string)
		local data = S.Data.Get(player)
		local entry = findEntry(player, uid)
		if not data or not entry then
			return { ok = false, err = "Machine not found" }
		end
		if entry.socket and deployed[keyOf(player, uid)] then
			return { ok = false, err = "Already deployed" }
		end
		if not nearSocket(player, socketId) then
			return { ok = false, err = "Stand next to a free Dream Pore" }
		end
		if countDeployed(player) >= Machines.MaxDeployed(data.lucidRank) then
			return { ok = false, err = "You can deploy " .. Machines.MaxDeployed(data.lucidRank) .. " machines at once (more with Lucid ranks)" }
		end
		local ok, err = deploy(player, entry, socketId, false)
		S.Data.Changed(player)
		return { ok = ok, err = err }
	end, 1, 3)

	S.Net.Handle("RecallMachine", { "number" }, function(player, uid: number)
		local entry = findEntry(player, uid)
		if not entry then
			return { ok = false, err = "Machine not found" }
		end
		undeploy(keyOf(player, uid), true)
		entry.socket = nil
		S.Data.Changed(player)
		return { ok = true }
	end, 1, 3)

	S.Net.Handle("UpgradeMachine", { "number" }, function(player, uid: number)
		local entry = findEntry(player, uid)
		if not entry then
			return { ok = false, err = "Machine not found" }
		end
		if entry.level >= Machines.MAX_LEVEL then
			return { ok = false, err = "Max level" }
		end
		local def = Machines.Defs[entry.kind]
		if not S.Inventory.Spend(player, Machines.UpgradeCost(def, entry.level)) then
			return { ok = false, err = "Not enough resources" }
		end
		entry.level += 1
		local d = deployed[keyOf(player, uid)]
		if d then
			rebuild(d)
		end
		S.Progression.Stat(player, "upgrades", 1)
		S.Missions.Track(player, "upgrade", entry.kind, 1)
		S.Progression.AddXp(player, 50 * entry.level, "Upgrade")
		S.Wake.Add(4, player)
		S.Data.Changed(player)
		return { ok = true }
	end, 2, 4)

	S.Net.Handle("CustomizeMachine", { "number", "number", "string?" }, function(player, uid: number, colorIdx: number, name: string?)
		local entry = findEntry(player, uid)
		if not entry then
			return { ok = false, err = "Machine not found" }
		end
		colorIdx = math.floor(colorIdx)
		if colorIdx < 1 or colorIdx > #Machines.Palette then
			return { ok = false, err = "Bad colour" }
		end
		entry.color = colorIdx
		if name ~= nil then
			name = string.sub(string.gsub(name, "[%c]", ""), 1, 20)
			if name == "" then
				entry.name = ""
			else
				-- every player-written name goes through Roblox text filtering
				local ok, filtered = pcall(function()
					local result = TextService:FilterStringAsync(name :: string, player.UserId, Enum.TextFilterContext.PublicChat)
					return result:GetNonChatStringForBroadcastAsync()
				end)
				if not ok then
					return { ok = false, err = "Name filter unavailable, try again" }
				end
				entry.name = filtered
			end
		end
		local d = deployed[keyOf(player, uid)]
		if d then
			rebuild(d)
		end
		S.Data.Changed(player)
		return { ok = true }
	end, 0.5, 2)

	-- production loop
	task.spawn(function()
		while true do
			task.wait(Machines.TICK)
			local state = S.Wake.StateIndex()
			local wakeByOwner: { [Player]: number } = {}
			for _, d in deployed do
				local def = Machines.Defs[d.entry.kind]
				if not d.damaged and (def.minState == nil or state >= def.minState) and d.owner.Parent == Players then
					local mult = d.entry.level * (if os.clock() < d.boostUntil then 1.5 else 1)
					if d.entry.kind == "DreamExtractor" and S.Events.Active() == "DreamRain" then
						mult *= 2
					end
					if def.produces then
						d.storage = math.min(capOf(d), d.storage + def.rate * mult)
					end
					wakeByOwner[d.owner] = (wakeByOwner[d.owner] or 0) + def.wake * d.entry.level
				end
				if d.label then
					d.label.Text = labelText(d)
				end
			end
			for owner, w in wakeByOwner do
				if w > 0 then
					S.Wake.Add(w, owner)
				else
					S.Wake.Add(w)
				end
			end
		end
	end)
end

return MachineService

-- Headless playthrough of the real server code on the mock engine.
-- Usage: luaurun tests/smoke_server.luau <root> <file1.luau> <file2.luau> ...
local ROOT = arg[1]
local API = loadstring(readfile(ROOT .. "/build/api/api.luau"), "api")()
local D = loadstring(readfile(ROOT .. "/tests/mock/datatypes.luau"), "datatypes")()
local R = loadstring(readfile(ROOT .. "/tests/mock/roblox.luau"), "roblox")()(API, D)
local V3 = D.Vector3

-------------------------------------------------------------------------------
-- Build the DataModel from the Rojo layout
-------------------------------------------------------------------------------
local function ensureFolder(parent, name)
	local f = parent:FindFirstChild(name)
	if not f then
		f = R.Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end
local roots = {
	["src/shared"] = function()
		return ensureFolder(R.ReplicatedStorage, "Shared")
	end,
	["src/server"] = function()
		return ensureFolder(R.ServerScriptService, "Server")
	end,
}
local serverMain
for i = 2, #arg do
	local path = arg[i]
	for prefix, getRoot in roots do
		if string.sub(path, 1, #prefix) == prefix then
			local rel = string.sub(path, #prefix + 2)
			local parts = string.split(rel, "/")
			local parent = getRoot()
			for j = 1, #parts - 1 do
				parent = ensureFolder(parent, parts[j])
			end
			local file = parts[#parts]
			local name, kind = string.match(file, "^(.-)%.(%a+)%.luau$")
			local class = "ModuleScript"
			if kind == "server" then
				class = "Script"
			elseif kind == "client" then
				class = "LocalScript"
			else
				name = string.gsub(file, "%.luau$", "")
			end
			local s = R.Instance.new(class)
			s.Name = name
			rawset(s, "__source", readfile(path))
			rawset(s, "__path", path)
			s.Parent = parent
			if class == "Script" then
				serverMain = s
			end
		end
	end
end

local checks, fails = 0, 0
local function check(cond, msg)
	checks += 1
	if not cond then
		fails += 1
		print("CHECK FAILED: " .. msg)
	end
end

-------------------------------------------------------------------------------
-- Boot
-------------------------------------------------------------------------------
local t0 = os.clock()
R.runScript(serverMain)
local waited = 0
while not R.workspace:GetAttribute("WorldReady") and waited < 120 do
	R.step(0.1)
	waited += 0.1
end
check(R.workspace:GetAttribute("WorldReady") == true, "world built")
if not R.workspace:GetAttribute("WorldReady") then
	for _, e in R.threadErrors do
		print("BOOT THREAD ERROR: " .. e)
	end
	for _, e in R.errors do
		print("BOOT API: " .. e)
	end
	return
end
print(string.format("world built: %d voxel chunks, real time %.1fs", R.voxelWrites, os.clock() - t0))
R.run(2)

local CS = R.game:GetService("CollectionService")
local RS = R.ReplicatedStorage
local Action = RS:WaitForChild("Remotes"):WaitForChild("Action")
local Sync = RS.Remotes.Sync
local sent = {}
Sync.__custom = {
	FireClient = function(_, p, kind, ...)
		table.insert(sent, { p = p, kind = kind, args = { ... } })
	end,
	FireAllClients = function(_, kind, ...)
		table.insert(sent, { kind = kind, args = { ... } })
	end,
	OnServerEvent = R.newSignal("OnServerEvent"),
}
local function count(kind)
	local n = 0
	for _, s in sent do
		if s.kind == kind then
			n += 1
		end
	end
	return n
end

check(#CS:GetTagged("ResourceNode") > 150, "resource nodes exist: " .. #CS:GetTagged("ResourceNode"))
check(#CS:GetTagged("MachineSocket") >= 20, "dream pores exist")
check(#CS:GetTagged("DreamPortal") >= 12, "portals exist")
check(#CS:GetTagged("Discovery") == 16, "16 discoveries placed: " .. #CS:GetTagged("Discovery"))

-------------------------------------------------------------------------------
-- Player joins
-------------------------------------------------------------------------------
local p = R.addPlayer(1001, "Tester")
R.run(3)
check(p:GetAttribute("DataLoaded") == true, "data loaded")
check(p:GetAttribute("SaveStatus") == "ok", "save status ok: " .. tostring(p:GetAttribute("SaveStatus")))
check(count("Profile") > 0, "profile synced to client")

local function invoke(name, ...)
	local res = Action.OnServerInvoke(p, name, ...)
	R.run(0.3)
	return res
end
local function hrp()
	return p.Character.HumanoidRootPart
end
local function moveTo(pos)
	hrp().CFrame = D.CFrame.new(pos)
end
local function lastProfile()
	for i = #sent, 1, -1 do
		if sent[i].kind == "Profile" and sent[i].p == p then
			return sent[i].args[1], sent[i].args[2]
		end
	end
	return nil
end

-- Harvest Dream Dust nodes
local function harvestNodes(resId, times)
	local got = 0
	for _, node in CS:GetTagged("ResourceNode") do
		if got >= times then
			break
		end
		if node:GetAttribute("ResourceId") == resId then
			local core = node.PrimaryPart
			local prompt = core:FindFirstChildOfClass("ProximityPrompt")
			if prompt and prompt.Enabled then
				moveTo(core.Position + V3.new(2, 0, 0))
				prompt.Triggered:Fire(p)
				R.run(0.6)
				got += 1
			end
		end
	end
	return got
end
check(harvestNodes("DreamDust", 8) == 8, "harvested 8 dream puffs")
local data = lastProfile()
check(data.resources.DreamDust >= 8 * 3, "dream dust gained: " .. data.resources.DreamDust)
check((RS:GetAttribute("Wakefulness") or 0) > 0, "wakefulness increased")
harvestNodes("DreamDust", 6)
data = lastProfile()
check(data.missions.storyIndex >= 2, "story mission 1 completed (index " .. data.missions.storyIndex .. ")")

-- Sleep crystals need tier 2: should be refused
local before = lastProfile().resources.SleepCrystal
harvestNodes("SleepCrystal", 1)
check(lastProfile().resources.SleepCrystal == before, "tier gate blocks sleep crystals with scoop")

-- Pillow wood
check(harvestNodes("PillowWood", 6) == 6, "chopped pillow trees")
check(lastProfile().resources.PillowWood > 0, "pillow wood gained")

-------------------------------------------------------------------------------
-- Economy / crafting
-------------------------------------------------------------------------------
local res = invoke("Craft", "DreamNet")
check(res.ok == false, "cannot craft DreamNet at level 1 / without resources")
invoke("Dev", "/giveall 140")
invoke("Dev", "/xp 3000")
data = lastProfile()
check(data.level >= 6, "levelled up via xp: " .. data.level)
res = invoke("Craft", "FluffySlippers")
check(res.ok, "craft slippers: " .. tostring(res.err))
res = invoke("Craft", "FluffySlippers")
check(res.ok == false, "cannot craft twice")
res = invoke("Craft", "DreamNet")
check(res.ok, "craft dream net: " .. tostring(res.err))
data = lastProfile()
check(data.equipment.equipped.Tool == "DreamNet", "auto-equipped dream net")
check(p.Character.Humanoid.WalkSpeed == 24, "slippers speed applied: " .. tostring(p.Character.Humanoid.WalkSpeed))
check(harvestNodes("SleepCrystal", 2) == 2, "harvest crystals with net")
res = invoke("Equip", "PillowScoop")
check(res.ok and lastProfile().equipment.equipped.Tool == "PillowScoop", "equip back to scoop")
invoke("Equip", "DreamNet")
res = invoke("Equip", "VoidLadle")
check(res.ok == false, "cannot equip unowned item")
res = invoke("Unequip", "Boots")
check(res.ok and lastProfile().equipment.equipped.Boots == nil, "unequip boots")
invoke("Equip", "FluffySlippers")

-- invalid input / exploits
res = Action.OnServerInvoke(p, "Craft", { 1, 2, 3 })
check(res.ok == false, "type validation rejects tables")
res = Action.OnServerInvoke(p, "Craft", string.rep("x", 500))
check(res.ok == false, "long strings rejected")
res = Action.OnServerInvoke(p, "Nope")
check(res.ok == false, "unknown action rejected")
res = Action.OnServerInvoke(p, "UpgradeMachine", 0 / 0)
check(res.ok == false, "NaN rejected")
local limited = false
for _ = 1, 20 do
	local r2 = Action.OnServerInvoke(p, "Equip", "DreamNet")
	if r2.err == "slow down!" then
		limited = true
	end
end
check(limited, "rate limiter engages")
R.run(3)

-------------------------------------------------------------------------------
-- Machines
-------------------------------------------------------------------------------
invoke("Dev", "/giveall 140")
res = invoke("Craft", "DreamExtractor")
check(res.ok, "craft extractor: " .. tostring(res.err))
res = invoke("Craft", "SleepGenerator")
check(res.ok, "craft generator: " .. tostring(res.err))
data = lastProfile()
check(#data.machines == 2, "two machines owned")
local sockets = CS:GetTagged("MachineSocket")
local s1 = sockets[1]
res = invoke("DeployMachine", data.machines[1].uid, s1:GetAttribute("SocketId"))
check(res.ok == false, "deploy refused when far from pore")
moveTo(s1:GetPivot().Position + V3.new(5, 3, 0))
res = invoke("DeployMachine", data.machines[1].uid, s1:GetAttribute("SocketId"))
check(res.ok, "deploy extractor: " .. tostring(res.err))
res = invoke("DeployMachine", data.machines[2].uid, s1:GetAttribute("SocketId"))
check(res.ok == false, "pore already taken")
local s2 = sockets[2]
moveTo(s2:GetPivot().Position + V3.new(5, 3, 0))
res = invoke("DeployMachine", data.machines[2].uid, s2:GetAttribute("SocketId"))
check(res.ok, "deploy generator: " .. tostring(res.err))
R.run(30)
local machinesFolder = R.workspace:FindFirstChild("Machines")
check(#machinesFolder:GetChildren() == 2, "two machine models in world")
local ext
for _, m in machinesFolder:GetChildren() do
	if m:GetAttribute("Kind") == "DreamExtractor" then
		ext = m
	end
end
local dustBefore = lastProfile().resources.DreamDust
moveTo(ext:GetPivot().Position + V3.new(4, 0, 0))
ext.PrimaryPart.CollectPrompt.Triggered:Fire(p)
R.run(0.5)
check(lastProfile().resources.DreamDust > dustBefore, "collected machine output")
res = invoke("UpgradeMachine", data.machines[1].uid)
check(res.ok, "upgrade machine: " .. tostring(res.err))
check(lastProfile().machines[1].level == 2, "machine level 2")
res = invoke("CustomizeMachine", data.machines[1].uid, 3, "Slurpy")
check(res.ok and lastProfile().machines[1].name == "Slurpy" and lastProfile().machines[1].color == 3, "customize machine")
res = invoke("CustomizeMachine", data.machines[1].uid, 99, nil)
check(res.ok == false, "bad colour rejected")

-- a second player boosts and repairs
local p2 = R.addPlayer(2002, "Helper")
R.run(3)
for _, m in machinesFolder:GetChildren() do
	if m:GetAttribute("Kind") == "DreamExtractor" then
		ext = m
	end
end
ext.PrimaryPart.BoostPrompt.Triggered:Fire(p2)
R.run(0.5)
check(count("Notify") > 0, "boost notified")
invoke("Dev", "/event Tremor")
R.run(15)
local gen
for _, m in machinesFolder:GetChildren() do
	if m:GetAttribute("Kind") == "SleepGenerator" then
		gen = m
	end
end
local repairPrompt = gen.PrimaryPart.RepairPrompt
check(repairPrompt.Enabled == true, "tremor damaged the sleep generator")
Action.OnServerInvoke(p2, "Dev", "/giveall 50")
repairPrompt.Triggered:Fire(p2)
R.run(0.5)
for _, m in machinesFolder:GetChildren() do
	if m:GetAttribute("Kind") == "SleepGenerator" then
		gen = m
	end
end
check(gen.PrimaryPart.RepairPrompt.Enabled == false, "repaired by helper")

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
moveTo(V3.new(0, 20, 20))
for _, ev in { "DreamRain", "GreatSnore", "IslandMigration", "NightmareStorm", "GravityReversal" } do
	invoke("Dev", "/event " .. ev)
	check(RS:GetAttribute("ActiveEvent") == ev, ev .. " started")
	R.run(8)
	if ev == "DreamRain" then
		-- touch a drop
		local folder = R.workspace:FindFirstChild("EventObjects")
		for _, d in folder:GetChildren() do
			if d.Name == "DreamDrop" then
				d.Touched:Fire(hrp())
				break
			end
		end
	elseif ev == "GravityReversal" then
		check(R.workspace.Gravity < 50, "gravity lowered")
	elseif ev == "NightmareStorm" then
		local folder = R.workspace:FindFirstChild("EventObjects")
		for _, d in folder:GetDescendants() do
			if d.ClassName == "ProximityPrompt" and d.ActionText == "Seal Rift" then
				for _ = 1, 8 do
					d.Triggered:Fire(p)
					R.run(1.6)
				end
				break
			end
		end
	end
	R.run(70)
	check(RS:GetAttribute("ActiveEvent") == "", ev .. " ended")
end
check(R.workspace.Gravity > 150, "gravity restored: " .. R.workspace.Gravity)

-------------------------------------------------------------------------------
-- Planet states and the awakening
-------------------------------------------------------------------------------
invoke("Dev", "/wake 600")
R.run(2)
check(RS:GetAttribute("PlanetState") == 4, "irritated state")
local nightmare = 0
for _, n in CS:GetTagged("ResourceNode") do
	if n:GetAttribute("ResourceId") == "NightmareFragment" and n.PrimaryPart:FindFirstChildOfClass("ProximityPrompt").Enabled then
		nightmare += 1
	end
end
check(nightmare > 0, "nightmare nodes active when irritated")
invoke("Dev", "/wake 1000")
R.run(8)
check(RS:GetAttribute("PlanetState") == 6, "planet awake")
check(RS:GetAttribute("ActiveEvent") == "EyeOpens", "eye opens event")
local stars = 0
for _, d in R.workspace.EventObjects:GetChildren() do
	if d.Name == "StarYawn" then
		stars += 1
	end
end
check(stars > 0, "star yawns spawned: " .. stars)
invoke("Equip", "DreamNet")
invoke("Dev", "/xp 20000")
invoke("Dev", "/giveall 300")
invoke("Craft", "LullabyHammer")
check(lastProfile().equipment.equipped.Tool == "LullabyHammer", "hammer equipped")
check(harvestNodes("StarYawn", 1) == 1, "caught a star yawn")
local heart = R.workspace.Planet.Camp.PillowHeart
local lp = heart.LullabyPrompt
check(lp.Enabled, "lullaby prompt enabled")
moveTo(heart.Position + V3.new(3, 0, 0))
local tries = 0
while RS:GetAttribute("PlanetState") == 6 and tries < 200 do
	lp.Triggered:Fire(p)
	lp.Triggered:Fire(p2)
	R.run(1.3)
	tries += 1
end
check(RS:GetAttribute("PlanetState") == 1, "sung back to sleep")
check((RS:GetAttribute("WakeCount") or 0) == 1, "wake count 1")
R.run(5)

-------------------------------------------------------------------------------
-- Discoveries, portals, missions
-------------------------------------------------------------------------------
local discovered = 0
for _, d in CS:GetTagged("Discovery") do
	moveTo(d.Position)
	d.Touched:Fire(hrp())
	R.run(0.2)
end
data = lastProfile()
for _ in data.discoveries do
	discovered += 1
end
check(discovered == 13, "13 non-lucid discoveries found: " .. discovered)
local portal
for _, m in CS:GetTagged("DreamPortal") do
	if m:GetAttribute("PortalId") == "CampForest" then
		portal = m
	end
end
moveTo(portal.PrimaryPart.Position)
portal.PrimaryPart.Touched:Fire(hrp())
R.run(0.5)
check((hrp().Position - V3.new(-270, 0, -170)).Magnitude < 160, "portal to forest works")
R.run(3)
check(lastProfile().visited.Forest == true, "forest visited")
for i = 1, 3 do
	local e = lastProfile().missions.daily[i]
	check(e ~= nil, "daily mission " .. i .. " assigned")
end
res = invoke("ClaimDaily", 1)
check(res.ok == false or res.ok == true, "claim daily responds")

-------------------------------------------------------------------------------
-- Snoozlers
-------------------------------------------------------------------------------
local creatures = R.workspace:FindFirstChild("Creatures")
check(creatures and #creatures:GetChildren() >= 10, "snoozlers spawned")
local sn = creatures:GetChildren()[1]
sn.PrimaryPart:FindFirstChildOfClass("ProximityPrompt").Triggered:Fire(p)
R.run(1)
check(lastProfile().stats.pets >= 1, "petted a snoozler")

-------------------------------------------------------------------------------
-- Prestige
-------------------------------------------------------------------------------
invoke("Dev", "/xp 900000")
check(lastProfile().level >= 20, "level 20+")
res = invoke("Ascend")
check(res.ok, "ascend: " .. tostring(res.err))
data = lastProfile()
check(data.lucidRank == 1 and data.level == 1, "lucid rank 1, level reset")
check(data.equipment.owned.LullabyHammer == true, "equipment kept after ascend")
check(#data.machines == 2, "machines kept after ascend")

-------------------------------------------------------------------------------
-- Leave and rejoin: data must persist (session lock released)
-------------------------------------------------------------------------------
R.run(160) -- leaderboard refresh
check(count("Leaderboard") > 0, "leaderboard pushed")
local savedWood = lastProfile().resources.PillowWood
R.removePlayer(p)
R.run(3)
local stored = R.stores["DWTP_Players_v1"]["u_1001"]
check(stored ~= nil and stored.data ~= nil, "profile saved on leave")
check(stored.lock == nil, "session lock released")
check(stored.data.lucidRank == 1, "saved lucid rank")
check(R.workspace.Machines:GetChildren()[1] == nil or #R.workspace.Machines:GetChildren() == 0, "machines removed with owner")
p = R.addPlayer(1001, "Tester")
R.run(3)
data = lastProfile()
if not data then
	print("DEBUG rejoin: DataLoaded=", p:GetAttribute("DataLoaded"), "save=", p:GetAttribute("SaveStatus"))
	for _, e in R.threadErrors do
		print("  THREAD: " .. e)
	end
	for i = math.max(1, #R.warnings - 5), #R.warnings do
		print("  WARN: " .. tostring(R.warnings[i]))
	end
end
check(data and data.lucidRank == 1, "rejoin restores data")
check(data.resources.PillowWood >= savedWood, "rejoin keeps resources (machine storage deposited)")
check(#R.workspace.Machines:GetChildren() == 2, "machines redeployed on rejoin")

-- shutdown flush
for _, fn in R.closeFns do
	R.task.spawn(fn)
end
R.run(2)

-------------------------------------------------------------------------------
print(string.format("\n%d checks, %d failed", checks, fails))
print("API/member problems: " .. #R.errors)
for _, e in R.errors do
	print("  API: " .. e)
end
print("Thread errors: " .. #R.threadErrors)
for i, e in R.threadErrors do
	if i <= 15 then
		print("  THREAD: " .. e)
	end
end
local interesting = 0
for _, w in R.warnings do
	if string.find(w, "fail") or string.find(w, "error") then
		interesting += 1
		if interesting <= 15 then
			print("  WARN: " .. w)
		end
	end
end
print("Warnings mentioning failures: " .. interesting)

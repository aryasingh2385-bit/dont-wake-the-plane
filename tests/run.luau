-- Run: luaurun tests/run.luau <projectRoot>
local ROOT = arg[1] or "."
local hsrc = readfile(ROOT .. "/tests/harness.luau")
local H = loadstring(hsrc, "harness")()
local test, eq = H.test, H.eq

local Economy = H.module("src/shared/Logic/Economy")
local Leveling = H.module("src/shared/Logic/Leveling")
local MissionLogic = H.module("src/shared/Logic/MissionLogic")
local DataTemplate = H.module("src/shared/Logic/DataTemplate")
local Resources = H.module("src/shared/Config/Resources")
local Equipment = H.module("src/shared/Config/Equipment")
local Machines = H.module("src/shared/Config/Machines")
local Missions = H.module("src/shared/Config/Missions")
local Planet = H.module("src/shared/Config/Planet")
local Progression = H.module("src/shared/Config/Progression")
local Events = H.module("src/shared/Config/Events")
local World = H.module("src/shared/Config/World")

-- Economy ------------------------------------------------------------------
test("deduct is atomic", function()
	local bag = { DreamDust = 10, PillowWood = 1 }
	eq(Economy.Deduct(bag, { DreamDust = 5, PillowWood = 2 }), false)
	eq(bag.DreamDust, 10, "unchanged on failure")
	eq(Economy.Deduct(bag, { DreamDust = 5, PillowWood = 1 }), true)
	eq(bag.DreamDust, 5)
	eq(bag.PillowWood, 0)
end)
test("add respects capacity", function()
	local bag = { DreamDust = 145 }
	eq(Economy.Add(bag, "DreamDust", 10, 150), 5)
	eq(bag.DreamDust, 150)
	eq(Economy.Add(bag, "DreamDust", 10, 150), 0)
	eq(Economy.Add(bag, "DreamDust", -50, 150), 0, "negative never subtracts")
end)
test("sanitize drops junk", function()
	local out = Economy.Sanitize({ DreamDust = 0 / 0, PillowWood = -5, Hax = 99, SleepCrystal = 3.7 }, Resources.Order)
	eq(out.DreamDust, 0)
	eq(out.PillowWood, 0)
	eq(out.Hax, nil)
	eq(out.SleepCrystal, 3)
end)

-- Leveling -----------------------------------------------------------------
test("level up carries remainder", function()
	local need = Progression.XpForLevel(1)
	local lvl, xp, gained = Leveling.AddXp(1, 0, need + 7)
	eq(lvl, 2)
	eq(xp, 7)
	eq(gained, 1)
end)
test("multi level and cap", function()
	local lvl = Leveling.AddXp(1, 0, 1e9)
	eq(lvl, Progression.MAX_LEVEL)
end)
test("ascend gate", function()
	eq(Leveling.CanAscend(Progression.PRESTIGE_LEVEL, 0), true)
	eq(Leveling.CanAscend(Progression.PRESTIGE_LEVEL - 1, 0), false)
	eq(Leveling.CanAscend(30, Progression.MAX_LUCID), false)
end)

-- Missions -----------------------------------------------------------------
test("mission progress", function()
	local m = Missions.Story[2]
	local prog = {}
	eq(MissionLogic.Apply(m, prog, "collect", "PillowWood", 5), true)
	eq(MissionLogic.Apply(m, prog, "collect", "DreamDust", 5), false)
	eq(MissionLogic.IsComplete(m, prog), false)
	MissionLogic.Apply(m, prog, "collect", "PillowWood", 50)
	MissionLogic.Apply(m, prog, "visit", "Forest", 1)
	eq(prog[1], 12, "clamped")
	eq(MissionLogic.IsComplete(m, prog), true)
end)
test("daily pick deterministic & level-gated", function()
	local a = MissionLogic.PickDaily(Missions.DailyPool, 100, 42, 3, 1)
	local b = MissionLogic.PickDaily(Missions.DailyPool, 100, 42, 3, 1)
	eq(#a, 3)
	for i = 1, 3 do
		eq(a[i], b[i])
		local m = Missions.Find(a[i])
		assert((m.level or 1) <= 1, "level gate")
	end
	local c = MissionLogic.PickDaily(Missions.DailyPool, 101, 42, 3, 1)
	assert(c[1] ~= a[1] or c[2] ~= a[2] or c[3] ~= a[3], "changes daily")
end)

-- Config integrity ---------------------------------------------------------
local function checkCost(cost, where)
	for res, n in cost do
		assert(Resources.Defs[res], where .. ": unknown resource " .. res)
		assert(n > 0 and n == math.floor(n), where .. ": bad amount")
	end
end
test("equipment costs valid", function()
	for id, item in Equipment.Items do
		eq(item.id, id)
		checkCost(item.cost, id)
		assert(table.find(Equipment.Slots, item.slot), id .. " slot")
	end
end)
test("machine costs valid", function()
	for id, def in Machines.Defs do
		eq(def.id, id)
		checkCost(def.cost, id)
		for lvl = 1, Machines.MAX_LEVEL - 1 do
			checkCost(Machines.UpgradeCost(def, lvl), id .. " upgrade")
		end
		assert(def.produces == nil or Resources.Defs[def.produces], id .. " produces")
	end
	eq(#Machines.Order, 5)
end)
test("mission keys valid", function()
	local validActions = { collect = true, craft = true, build = true, upgrade = true, visit = true, discover = true,
		event = true, pet = true, repair = true, state = true, lullaby = true, boost = true, machinecollect = true }
	local ids = {}
	for _, list in { Missions.Story, Missions.DailyPool, Missions.Coop } do
		for _, m in list do
			assert(not ids[m.id], "dup mission " .. m.id)
			ids[m.id] = true
			for _, o in m.objectives do
				assert(validActions[o.action], m.id .. " action " .. o.action)
				if o.action == "collect" then
					assert(Resources.Defs[o.key], m.id .. " key")
				elseif o.action == "craft" or o.action == "build" then
					assert(Equipment.Items[o.key] or Machines.Defs[o.key], m.id .. " craft key " .. tostring(o.key))
				elseif o.action == "visit" and o.key then
					assert(World.ZoneById[o.key], m.id .. " zone")
				elseif o.action == "state" then
					local found = false
					for _, s in Planet.States do
						if s.id == o.key then
							found = true
						end
					end
					assert(found, m.id .. " state")
				end
				assert(#m.objectives <= 8, "max 8 objectives")
			end
			if m.rewards.resources then
				checkCost(m.rewards.resources, m.id)
			end
		end
	end
end)
test("planet states ordered", function()
	for i = 2, #Planet.States do
		assert(Planet.States[i].threshold > Planet.States[i - 1].threshold)
		eq(Planet.States[i].index, i)
	end
	eq(Planet.StateForValue(0).id, "DeepSleep")
	eq(Planet.StateForValue(149).id, "DeepSleep")
	eq(Planet.StateForValue(150).id, "Dreaming")
	eq(Planet.StateForValue(999).id, "AlmostAwake")
	eq(Planet.StateForValue(1000).id, "Awake")
end)
test("events valid", function()
	for id, e in Events.Defs do
		eq(e.id, id)
		assert(e.minState >= 1 and e.minState <= 6)
	end
end)
test("achievement stats exist", function()
	local keys = {}
	for _, k in DataTemplate.STAT_KEYS do
		keys[k] = true
	end
	keys.lucidRank = true
	for _, a in Progression.Achievements do
		assert(keys[a.stat], a.id .. " stat " .. a.stat)
	end
end)

-- Data sanitisation --------------------------------------------------------
test("sanitize garbage", function()
	local d = DataTemplate.Sanitize("lol")
	eq(d.level, 1)
	d = DataTemplate.Sanitize({ level = 9999, xp = -4, resources = { DreamDust = 1e20 } })
	eq(d.level, Progression.MAX_LEVEL)
	eq(d.xp, 0)
	eq(d.resources.DreamDust, 0)
end)
test("sanitize equipment ownership", function()
	local d = DataTemplate.Sanitize({ equipment = { owned = { VoidLadle = false, DreamNet = true, Fake = true },
		equipped = { Tool = "VoidLadle", Boots = "DreamNet" } } })
	eq(d.equipment.owned.DreamNet, true)
	eq(d.equipment.owned.Fake, nil)
	eq(d.equipment.equipped.Tool, "PillowScoop", "unowned item not equipped")
	eq(d.equipment.equipped.Boots, nil, "wrong slot rejected")
end)
test("sanitize machines", function()
	local d = DataTemplate.Sanitize({ machines = {
		{ uid = 4, kind = "DreamExtractor", level = 99, color = 3, name = string.rep("x", 50) },
		{ uid = 5, kind = "Nope" },
	}, nextMachineId = 2 })
	eq(#d.machines, 1)
	eq(d.machines[1].level, Machines.MAX_LEVEL)
	eq(#d.machines[1].name, 20)
	eq(d.nextMachineId, 5)
end)
test("roundtrip keeps data", function()
	local d = DataTemplate.New()
	d.level = 7
	d.resources.CosmicGoo = 12
	d.discoveries.GreatPillow = 123
	d.achievements.A_pet = true
	d.missions.daily = { { id = "D_pet", progress = { 2 }, claimed = false } }
	local d2 = DataTemplate.Sanitize(d)
	eq(d2.level, 7)
	eq(d2.resources.CosmicGoo, 12)
	eq(d2.discoveries.GreatPillow, 123)
	eq(d2.achievements.A_pet, true)
	eq(d2.missions.daily[1].progress[1], 2)
end)

return H.finish()

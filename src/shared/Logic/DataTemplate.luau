--!strict
-- The saved player profile and a sanitiser that repairs any loaded data.
-- Everything loaded from a DataStore passes through Sanitize so corrupted or
-- tampered data can never crash the server or inject invalid values.

local Config = script.Parent.Parent.Config
local Resources = require(Config.Resources)
local Equipment = require(Config.Equipment)
local Machines = require(Config.Machines)
local Progression = require(Config.Progression)
local Missions = require(Config.Missions)
local Economy = require(script.Parent.Economy)

local VERSION = 1

local DataTemplate = {}

local STAT_KEYS = {
	"harvests", "crafted", "built", "upgrades", "pets", "events", "wakesWitnessed",
	"lullabies", "discoveries", "repairs", "starYawns", "wakeContributed", "boosts", "playSeconds",
}
DataTemplate.STAT_KEYS = STAT_KEYS

function DataTemplate.New(): any
	local stats = {}
	for _, k in STAT_KEYS do
		stats[k] = 0
	end
	return {
		version = VERSION,
		level = 1,
		xp = 0,
		lucidRank = 0,
		resources = Economy.Sanitize({}, Resources.Order),
		equipment = {
			owned = { PillowScoop = true, SleepSack = true },
			equipped = { Tool = "PillowScoop", Pack = "SleepSack" },
		},
		machines = {},
		nextMachineId = 1,
		discoveries = {},
		achievements = {},
		visited = {},
		missions = {
			storyIndex = 1,
			storyProgress = {},
			dailyDay = 0,
			daily = {},
		},
		stats = stats,
		settings = { music = 0.5, sfx = 0.7, shake = true, effects = true, uiScale = 1 },
	}
end

local function num(v: any, default: number, min: number, max: number): number
	if type(v) ~= "number" or v ~= v then
		return default
	end
	return math.clamp(v, min, max)
end

function DataTemplate.Sanitize(raw: any): any
	local d = DataTemplate.New()
	if type(raw) ~= "table" then
		return d
	end
	d.level = math.floor(num(raw.level, 1, 1, Progression.MAX_LEVEL))
	d.xp = math.floor(num(raw.xp, 0, 0, 1e9))
	d.lucidRank = math.floor(num(raw.lucidRank, 0, 0, Progression.MAX_LUCID))
	d.resources = Economy.Sanitize(raw.resources, Resources.Order)

	-- equipment
	if type(raw.equipment) == "table" then
		if type(raw.equipment.owned) == "table" then
			for id, v in raw.equipment.owned do
				if Equipment.Items[id] and v == true then
					d.equipment.owned[id] = true
				end
			end
		end
		if type(raw.equipment.equipped) == "table" then
			for _, slot in Equipment.Slots do
				local id = raw.equipment.equipped[slot]
				local def = Equipment.Items[id]
				if def and def.slot == slot and d.equipment.owned[id] then
					d.equipment.equipped[slot] = id
				end
			end
		end
	end

	-- machines
	if type(raw.machines) == "table" then
		local maxId = 0
		for _, m in raw.machines do
			if #d.machines >= Machines.MaxOwned then
				break
			end
			if type(m) == "table" and Machines.Defs[m.kind] and type(m.uid) == "number" then
				local color = math.floor(num(m.color, 1, 1, #Machines.Palette))
				table.insert(d.machines, {
					uid = math.floor(m.uid),
					kind = m.kind,
					level = math.floor(num(m.level, 1, 1, Machines.MAX_LEVEL)),
					color = color,
					name = if type(m.name) == "string" then string.sub(m.name, 1, 20) else "",
					socket = if type(m.socket) == "string" then string.sub(m.socket, 1, 32) else nil,
				})
				maxId = math.max(maxId, math.floor(m.uid))
			end
		end
		d.nextMachineId = math.max(maxId + 1, math.floor(num(raw.nextMachineId, 1, 1, 1e9)))
	end

	-- discoveries / achievements / visited: sets of known ids
	local validDisc = {}
	for _, disc in Progression.Discoveries do
		validDisc[disc.id] = true
	end
	if type(raw.discoveries) == "table" then
		for id, v in raw.discoveries do
			if validDisc[id] and type(v) == "number" then
				d.discoveries[id] = v
			end
		end
	end
	local validAch = {}
	for _, a in Progression.Achievements do
		validAch[a.id] = true
	end
	if type(raw.achievements) == "table" then
		for id, v in raw.achievements do
			if validAch[id] and v == true then
				d.achievements[id] = true
			end
		end
	end
	if type(raw.visited) == "table" then
		for id, v in raw.visited do
			if type(id) == "string" and v == true and #id < 32 then
				d.visited[id] = true
			end
		end
	end

	-- missions
	local rm = raw.missions
	if type(rm) == "table" then
		d.missions.storyIndex = math.floor(num(rm.storyIndex, 1, 1, #Missions.Story + 1))
		if type(rm.storyProgress) == "table" then
			for i = 1, 8 do
				d.missions.storyProgress[i] = math.floor(num(rm.storyProgress[i], 0, 0, 1e6))
			end
		end
		d.missions.dailyDay = math.floor(num(rm.dailyDay, 0, 0, 1e7))
		if type(rm.daily) == "table" then
			for _, entry in rm.daily do
				if type(entry) == "table" and type(entry.id) == "string" and Missions.Find(entry.id) then
					local prog = {}
					if type(entry.progress) == "table" then
						for i = 1, 8 do
							prog[i] = math.floor(num(entry.progress[i], 0, 0, 1e6))
						end
					end
					table.insert(d.missions.daily, { id = entry.id, progress = prog, claimed = entry.claimed == true })
				end
			end
		end
	end

	if type(raw.stats) == "table" then
		for _, k in STAT_KEYS do
			d.stats[k] = math.floor(num(raw.stats[k], 0, 0, 1e12))
		end
	end

	if type(raw.settings) == "table" then
		local s = raw.settings
		d.settings.music = num(s.music, 0.5, 0, 1)
		d.settings.sfx = num(s.sfx, 0.7, 0, 1)
		d.settings.shake = if type(s.shake) == "boolean" then s.shake else true
		d.settings.effects = if type(s.effects) == "boolean" then s.effects else true
		d.settings.uiScale = num(s.uiScale, 1, 0.7, 1.4)
	end
	return d
end

return DataTemplate

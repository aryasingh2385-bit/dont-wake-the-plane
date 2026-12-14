--!strict
-- Modular missions. Gameplay code calls Missions.Track(player, action, key, n)
-- and this service advances: the player's story mission, their daily missions,
-- and the server-wide co-op mission.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Missions = require(Shared.Config.Missions)
local MissionLogic = require(Shared.Logic.MissionLogic)

local MissionService = {}
local S: any

-- co-op state
local coopIndex = 0
local coopProgress: { number } = {}
local coopContrib: { [number]: number } = {} -- userId -> amount
local coopDirty = false

function MissionService.Init(services)
	S = services
end

local function today(): number
	return math.floor(os.time() / 86400)
end

local function reward(player: Player, m: any, label: string)
	S.Progression.AddXp(player, m.rewards.xp, label)
	S.Inventory.GiveBundle(player, m.rewards.resources, "mission")
end

function MissionService.RefreshDailyIfNeeded(player: Player)
	local data = S.Data.Get(player)
	if not data then
		return
	end
	local d = today()
	if data.missions.dailyDay ~= d or #data.missions.daily == 0 then
		local ids = MissionLogic.PickDaily(Missions.DailyPool, d, player.UserId % 100000, Missions.DAILY_COUNT, data.level)
		data.missions.dailyDay = d
		data.missions.daily = {}
		for _, id in ids do
			table.insert(data.missions.daily, { id = id, progress = {}, claimed = false })
		end
		S.Data.Changed(player)
	end
end

local function trackStory(player: Player, data: any, action: string, key: string?, amount: number)
	local idx = data.missions.storyIndex
	local m = Missions.Story[idx]
	if not m then
		return
	end
	if m.level and data.level < m.level then
		return
	end
	if MissionLogic.Apply(m, data.missions.storyProgress, action, key, amount) then
		if MissionLogic.IsComplete(m, data.missions.storyProgress) then
			data.missions.storyIndex = idx + 1
			data.missions.storyProgress = {}
			S.Net.Send(player, "MissionComplete", m.id, m.name)
			reward(player, m, "Mission: " .. m.name)
			-- progress for the next mission may already be satisfiable by state
			if Missions.Story[idx + 1] then
				task.defer(function()
					local w = S.Wake.StateIndex()
					local Planet = require(Shared.Config.Planet)
					for i = 1, w do
						MissionService.Track(player, "state", Planet.States[i].id, 1)
					end
				end)
			end
		end
		S.Data.Changed(player)
	end
end

local function trackDaily(player: Player, data: any, action: string, key: string?, amount: number)
	for _, entry in data.missions.daily do
		if not entry.claimed then
			local m = Missions.Find(entry.id)
			if m and MissionLogic.Apply(m, entry.progress, action, key, amount) then
				S.Data.Changed(player)
				if MissionLogic.IsComplete(m, entry.progress) then
					S.Net.Send(player, "Notify", "Daily mission ready to claim: " .. m.name, Color3.fromRGB(255, 220, 120))
				end
			end
		end
	end
end

local function publishCoop()
	local m = Missions.Coop[coopIndex]
	if not m then
		return
	end
	S.Net.SendAll("Coop", { id = m.id, progress = coopProgress, contributors = (function()
		local n = 0
		for _ in coopContrib do
			n += 1
		end
		return n
	end)() })
end

local function nextCoop()
	coopIndex = (coopIndex % #Missions.Coop) + 1
	coopProgress = {}
	coopContrib = {}
	publishCoop()
end

local function trackCoop(player: Player, action: string, key: string?, amount: number)
	local m = Missions.Coop[coopIndex]
	if not m then
		return
	end
	if MissionLogic.Apply(m, coopProgress, action, key, amount) then
		coopContrib[player.UserId] = (coopContrib[player.UserId] or 0) + amount
		coopDirty = true
		if MissionLogic.IsComplete(m, coopProgress) then
			S.Net.SendAll("Announce", "SERVER GOAL COMPLETE: " .. m.name .. "! Everyone who helped gets a reward.", Color3.fromRGB(140, 255, 200))
			for uid in coopContrib do
				local p = Players:GetPlayerByUserId(uid)
				if p then
					reward(p, m, "Co-op: " .. m.name)
				end
			end
			coopIndex = -coopIndex -- pause until the next one starts
			task.delay(30, function()
				coopIndex = -coopIndex
				nextCoop()
			end)
			coopDirty = false
			publishCoop()
		end
	end
end

function MissionService.Track(player: Player, action: string, key: string?, amount: number)
	local data = S.Data.Get(player)
	if not data or amount <= 0 then
		return
	end
	trackStory(player, data, action, key, amount)
	trackDaily(player, data, action, key, amount)
	if coopIndex > 0 then
		trackCoop(player, action, key, amount)
	end
end

function MissionService.Start()
	nextCoop()
	S.Net.Handle("ClaimDaily", { "number" }, function(player, index: number)
		local data = S.Data.Get(player)
		if not data then
			return { ok = false }
		end
		MissionService.RefreshDailyIfNeeded(player)
		local entry = data.missions.daily[math.floor(index)]
		if not entry or entry.claimed then
			return { ok = false, err = "Nothing to claim" }
		end
		local m = Missions.Find(entry.id)
		if not m or not MissionLogic.IsComplete(m, entry.progress) then
			return { ok = false, err = "Not finished yet" }
		end
		entry.claimed = true
		reward(player, m, "Daily: " .. m.name)
		S.Data.Changed(player)
		return { ok = true }
	end, 2, 4)

	S.Net.Handle("GetCoop", {}, function(player)
		local m = Missions.Coop[math.abs(coopIndex)]
		return { ok = true, id = m and m.id, progress = coopProgress, mine = coopContrib[player.UserId] or 0 }
	end, 1, 3)

	-- throttle co-op broadcasts
	task.spawn(function()
		while true do
			task.wait(2)
			if coopDirty then
				coopDirty = false
				publishCoop()
			end
		end
	end)
	Players.PlayerAdded:Connect(function()
		task.wait(5)
		publishCoop()
	end)
end

return MissionService

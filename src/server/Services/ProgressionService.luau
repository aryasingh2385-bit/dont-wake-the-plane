--!strict
-- XP / levels, achievements, discoveries, zone visits and Lucid Ascension.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Progression = require(Shared.Config.Progression)
local World = require(Shared.Config.World)
local Resources = require(Shared.Config.Resources)
local Leveling = require(Shared.Logic.Leveling)
local Economy = require(Shared.Logic.Economy)

local ProgressionService = {}
local S: any

local discoveryById: { [string]: any } = {}
for _, d in Progression.Discoveries do
	discoveryById[d.id] = d
end

function ProgressionService.Init(services)
	S = services
end

function ProgressionService.AddXp(player: Player, amount: number, reason: string?)
	local data = S.Data.Get(player)
	if not data or amount <= 0 then
		return
	end
	local lvl, xp, gained = Leveling.AddXp(data.level, data.xp, amount)
	data.level, data.xp = lvl, xp
	S.Net.Send(player, "XpGain", math.floor(amount), reason)
	if gained > 0 then
		player:SetAttribute("Level", lvl)
		S.Net.Send(player, "LevelUp", lvl)
		if lvl % 5 == 0 or lvl >= Progression.PRESTIGE_LEVEL then
			S.Net.SendAll("Announce", string.format("%s reached level %d!", player.DisplayName, lvl), Color3.fromRGB(255, 230, 140))
		end
		S.Players.ApplyStats(player)
		S.Missions.RefreshDailyIfNeeded(player)
	end
	S.Data.Changed(player)
end

-- Increments a stat and checks achievements that depend on it.
function ProgressionService.Stat(player: Player, stat: string, amount: number?)
	local data = S.Data.Get(player)
	if not data then
		return
	end
	if data.stats[stat] ~= nil then
		data.stats[stat] += amount or 1
	end
	ProgressionService.CheckAchievements(player)
end

function ProgressionService.CheckAchievements(player: Player)
	local data = S.Data.Get(player)
	if not data then
		return
	end
	for _, a in Progression.Achievements do
		if not data.achievements[a.id] then
			local v = if a.stat == "lucidRank" then data.lucidRank else (data.stats[a.stat] or 0)
			if v >= a.goal then
				data.achievements[a.id] = true
				S.Net.Send(player, "Achievement", a.id)
				S.Net.SendAll("Announce", string.format("%s earned the achievement \"%s\"", player.DisplayName, a.name), Color3.fromRGB(255, 210, 120))
				if a.xp > 0 then
					ProgressionService.AddXp(player, a.xp, a.name)
				end
			end
		end
	end
	S.Data.Changed(player)
end

function ProgressionService.Discover(player: Player, id: string)
	local data = S.Data.Get(player)
	local def = discoveryById[id]
	if not data or not def or data.discoveries[id] then
		return
	end
	if def.lucid and data.lucidRank < def.lucid then
		return
	end
	data.discoveries[id] = os.time()
	S.Net.Send(player, "Discovery", id)
	ProgressionService.AddXp(player, def.xp, "Discovery")
	ProgressionService.Stat(player, "discoveries", 1)
	S.Missions.Track(player, "discover", id, 1)
end

-- Zone visits: a cheap server loop checks each character's horizontal distance
-- to zone centres (ignores Y except for the sky/underground zones).
local function zoneAt(pos: Vector3): string?
	for _, z in World.Zones do
		if z.id ~= "Camp" and z.id ~= "Meadow" then
			local flat = Vector2.new(pos.X - z.center.X, pos.Z - z.center.Z).Magnitude
			local yOk = if z.id == "DreamRealm" then pos.Y > 600 elseif z.id == "InnerDream" then pos.Y < -150 elseif z.id == "Islands" then pos.Y > 70 else pos.Y > -120 and pos.Y < 400
			if flat < z.radius * 0.8 and yOk then
				return z.id
			end
		end
	end
	if pos.Magnitude < 75 then
		return "Camp"
	end
	local m = World.ZoneById.Meadow
	if Vector2.new(pos.X - m.center.X, pos.Z - m.center.Z).Magnitude < m.radius then
		return "Meadow"
	end
	return nil
end
ProgressionService.ZoneAt = zoneAt

function ProgressionService.Ascend(player: Player)
	local data = S.Data.Get(player)
	if not data then
		return { ok = false, err = "no data" }
	end
	if not Leveling.CanAscend(data.level, data.lucidRank) then
		return { ok = false, err = "Reach level " .. Progression.PRESTIGE_LEVEL .. " to ascend." }
	end
	-- Lucid Ascension: reset level, XP and raw resources. Keep equipment,
	-- machines, discoveries, achievements and missions. Gain a new ability.
	data.lucidRank += 1
	data.level = 1
	data.xp = 0
	data.resources = Economy.Sanitize({}, Resources.Order)
	player:SetAttribute("Level", 1)
	player:SetAttribute("LucidRank", data.lucidRank)
	local rank = Progression.LucidRanks[data.lucidRank]
	S.Net.SendAll("Announce", string.format("%s ascended to Lucid Rank %d: %s!", player.DisplayName, data.lucidRank, rank.name), Color3.fromRGB(255, 150, 255))
	S.Net.Send(player, "Ascended", data.lucidRank)
	S.Players.ApplyStats(player)
	ProgressionService.CheckAchievements(player)
	S.Data.Changed(player)
	S.Data.SaveNow(player)
	return { ok = true }
end

function ProgressionService.Start()
	-- discovery triggers: server-side touch + distance validation
	local function hookDiscovery(part: Instance)
		if not part:IsA("BasePart") then
			return
		end
		local id = part:GetAttribute("DiscoveryId")
		if type(id) ~= "string" then
			return
		end
		local radius = part.Size.X / 2 + 8
		part.Touched:Connect(function(hit)
			local char = hit.Parent
			local player = char and Players:GetPlayerFromCharacter(char)
			if not player then
				return
			end
			local hrp = (char :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp and (hrp.Position - part.Position).Magnitude <= radius then
				ProgressionService.Discover(player, id)
			end
		end)
	end
	for _, p in CollectionService:GetTagged("Discovery") do
		hookDiscovery(p)
	end
	CollectionService:GetInstanceAddedSignal("Discovery"):Connect(hookDiscovery)

	-- zone tracking loop
	task.spawn(function()
		while true do
			task.wait(1.5)
			for _, player in Players:GetPlayers() do
				local data = S.Data.Get(player)
				local char = player.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
				if data and hrp then
					local z = zoneAt(hrp.Position)
					if z and player:GetAttribute("Zone") ~= z then
						player:SetAttribute("Zone", z)
						if not data.visited[z] then
							data.visited[z] = true
							S.Data.Changed(player)
							local zdef = World.ZoneById[z]
							S.Net.Send(player, "ZoneFirst", z)
							ProgressionService.AddXp(player, 40 + zdef.level * 10, "New region")
						end
						S.Missions.Track(player, "visit", z, 1)
					end
				end
			end
		end
	end)
end

return ProgressionService

--!strict
-- DON'T WAKE THE PLANET - server bootstrap.
-- Builds the world, then initialises and starts every service in order.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local World = script.Parent.World
local Services = script.Parent.Services

local WorldBuilder = require(World.WorldBuilder)
local TerrainGen = require(World.TerrainGen)

local S = {
	World = WorldBuilder,
	Terrain = TerrainGen,
	Net = require(Services.Net),
	Data = require(Services.DataService),
	Players = require(Services.PlayerService),
	Progression = require(Services.ProgressionService),
	Inventory = require(Services.InventoryService),
	Resources = require(Services.ResourceService),
	Machines = require(Services.MachineService),
	Wake = require(Services.WakefulnessService),
	Events = require(Services.EventService),
	Missions = require(Services.MissionService),
	Creatures = require(Services.CreatureService),
	Leaderboard = require(Services.LeaderboardService),
	Travel = require(Services.TravelService),
}

-- Order matters: world first, then data, then everything that uses data.
local ORDER = {
	"Net", "Data", "Players", "Progression", "Inventory", "Wake", "Resources",
	"Machines", "Events", "Missions", "Creatures", "Leaderboard", "Travel",
}

WorldBuilder.Build()

for _, name in ORDER do
	local svc = (S :: any)[name]
	if svc.Init then
		svc.Init(S)
	end
end
for _, name in ORDER do
	local svc = (S :: any)[name]
	if svc.Start then
		local ok, err = pcall(svc.Start)
		if not ok then
			warn("[Main] " .. name .. " failed to start: " .. tostring(err))
		end
	end
end

-------------------------------------------------------------------------------
-- Developer test commands (Studio, or the game's creator in live servers).
-- Type in chat:  /wake 800   /event DreamRain   /give DreamDust 100   /xp 5000
-------------------------------------------------------------------------------
local function isDev(player: Player): boolean
	return RunService:IsStudio() or player.UserId == game.CreatorId
end

local function onChat(player: Player, msg: string): boolean
	if not isDev(player) or string.sub(msg, 1, 1) ~= "/" then
		return false
	end
	local args = string.split(msg, " ")
	local cmd = string.lower(args[1])
	if cmd == "/wake" then
		local v = tonumber(args[2])
		if v then
			if v >= 1000 then
				S.Wake.DebugSet(999)
				S.Wake.Add(5)
			else
				S.Wake.DebugSet(v)
			end
		end
	elseif cmd == "/wakeadd" then
		local v = tonumber(args[2]) or 100
		if S.Wake.Value() + v >= 1000 then
			S.Wake.DebugSet(999)
			S.Wake.Add(5)
		else
			S.Wake.DebugSet(S.Wake.Value() + v)
		end
	elseif cmd == "/giveall" then
		local Res = require(game:GetService("ReplicatedStorage").Shared.Config.Resources)
		for _, id in Res.Order do
			S.Inventory.Give(player, id, tonumber(args[2]) or 100, "dev")
		end
	elseif cmd == "/event" and args[2] then
		S.Events.Run(args[2])
	elseif cmd == "/give" and args[2] then
		S.Inventory.Give(player, args[2], tonumber(args[3]) or 50, "dev")
	elseif cmd == "/xp" then
		S.Progression.AddXp(player, tonumber(args[2]) or 1000, "dev")
	elseif cmd == "/tp" and args[2] then
		local Zones = require(game:GetService("ReplicatedStorage").Shared.Config.World)
		local z = Zones.ZoneById[args[2]]
		if z and player.Character then
			local y = if z.center.Y ~= 0 then z.center.Y + 10 else TerrainGen.HeightAt(z.center.X, z.center.Z) + 10
			player.Character:PivotTo(CFrame.new(z.center.X, y, z.center.Z))
		end
	else
		return false
	end
	return true
end

S.Net.Handle("Dev", { "string" }, function(player, command: string)
	if not isDev(player) then
		return { ok = false, err = "Developers only" }
	end
	return { ok = onChat(player, command) }
end, 2, 4)

Players.PlayerAdded:Connect(function(p)
	p.Chatted:Connect(function(m)
		onChat(p, m)
	end)
end)
for _, p in Players:GetPlayers() do
	p.Chatted:Connect(function(m)
		onChat(p, m)
	end)
end

print("[DON'T WAKE THE PLANET] server ready. Shhh.")

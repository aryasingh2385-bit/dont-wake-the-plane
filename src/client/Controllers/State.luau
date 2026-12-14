--!strict
-- Client-side mirror of the player's profile and server-wide state, with
-- change signals that UI widgets subscribe to.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClientNet = require(script.Parent.ClientNet)

local State = {
	profile = nil :: any,
	stats = { tier = 1, yield = 1, capacity = 150, speed = 0, jump = 0, light = 0 },
	leaderboard = { Wake = {}, Level = {} },
	coop = nil :: any,
}

local changed = Instance.new("BindableEvent")
State.Changed = changed.Event -- fires (what: string)

function State.Fire(what: string)
	changed:Fire(what)
end

ClientNet.On("Profile", function(data, stats)
	State.profile = data
	State.stats = stats
	changed:Fire("profile")
end)
ClientNet.On("Leaderboard", function(boards)
	State.leaderboard = boards
	changed:Fire("leaderboard")
end)
ClientNet.On("Coop", function(c)
	State.coop = c
	changed:Fire("coop")
end)

for _, attr in { "Wakefulness", "PlanetState", "ActiveEvent", "EventEndsAt", "Lullaby", "LullabyGoal", "WakeCount", "AwakeEndsAt", "Gravity" } do
	ReplicatedStorage:GetAttributeChangedSignal(attr):Connect(function()
		changed:Fire("planet")
	end)
end

function State.Planet()
	return {
		value = ReplicatedStorage:GetAttribute("Wakefulness") or 0,
		state = ReplicatedStorage:GetAttribute("PlanetState") or 1,
		event = ReplicatedStorage:GetAttribute("ActiveEvent") or "",
		eventEnds = ReplicatedStorage:GetAttribute("EventEndsAt") or 0,
		lullaby = ReplicatedStorage:GetAttribute("Lullaby") or 0,
		lullabyGoal = ReplicatedStorage:GetAttribute("LullabyGoal") or 0,
		wakeCount = ReplicatedStorage:GetAttribute("WakeCount") or 0,
		awakeEnds = ReplicatedStorage:GetAttribute("AwakeEndsAt") or 0,
	}
end

function State.Request()
	ClientNet.Action("RequestProfile")
	local lb = ClientNet.Action("GetLeaderboard")
	if lb.ok and lb.boards then
		State.leaderboard = lb.boards
		changed:Fire("leaderboard")
	end
end

return State

--!strict
-- Player lifecycle: leaderstats, character stats from equipment, lantern
-- lights, profile replication to the owning client, settings, unstuck.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Equipment = require(Shared.Config.Equipment)
local World = require(Shared.Config.World)

local PlayerService = {}
local S: any

local pendingSync: { [Player]: boolean } = {}

function PlayerService.Init(services)
	S = services
end

local BASE_SPEED = 20
local BASE_JUMP = 55

function PlayerService.Stats(player: Player): { tier: number, yield: number, capacity: number, speed: number, jump: number, light: number }
	local data = S.Data.Get(player)
	local out = { tier = 1, yield = 1, capacity = 150, speed = 0, jump = 0, light = 0 }
	if not data then
		return out
	end
	for _, slot in Equipment.Slots do
		local id = data.equipment.equipped[slot]
		local def = id and Equipment.Items[id]
		if def then
			for k, v in def.stats do
				(out :: any)[k] = v
			end
		end
	end
	return out
end

function PlayerService.ApplyStats(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local st = PlayerService.Stats(player)
	hum.WalkSpeed = BASE_SPEED + st.speed
	hum.UseJumpPower = true
	hum.JumpPower = BASE_JUMP + st.jump
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp then
		local light = hrp:FindFirstChild("Lantern") :: PointLight?
		if st.light > 0 then
			if not light then
				local l = Instance.new("PointLight")
				l.Name = "Lantern"
				l.Color = Color3.fromRGB(255, 220, 170)
				l.Brightness = 1.6
				l.Shadows = true
				l.Parent = hrp
				light = l
			end
			(light :: PointLight).Range = st.light
		elseif light then
			light:Destroy()
		end
	end
	local data = S.Data.Get(player)
	if data then
		player:SetAttribute("Level", data.level)
		player:SetAttribute("LucidRank", data.lucidRank)
		player:SetAttribute("Tool", data.equipment.equipped.Tool)
	end
	PlayerService.UpdateLeaderstats(player)
end

function PlayerService.UpdateLeaderstats(player: Player)
	local data = S.Data.Get(player)
	local ls = player:FindFirstChild("leaderstats")
	if not data or not ls then
		return
	end
	(ls:FindFirstChild("Level") :: IntValue).Value = data.level;
	(ls:FindFirstChild("Lucid") :: IntValue).Value = data.lucidRank;
	(ls:FindFirstChild("Wake") :: IntValue).Value = data.stats.wakeContributed
end

-- Coalesces many changes per frame into one profile push.
function PlayerService.QueueSync(player: Player)
	if pendingSync[player] then
		return
	end
	pendingSync[player] = true
	task.delay(0.15, function()
		pendingSync[player] = nil
		local data = S.Data.Get(player)
		if data then
			S.Net.Send(player, "Profile", data, PlayerService.Stats(player))
			PlayerService.UpdateLeaderstats(player)
		end
	end)
end

local function setupLeaderstats(player: Player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	for _, n in { "Level", "Lucid", "Wake" } do
		local v = Instance.new("IntValue")
		v.Name = n
		v.Parent = ls
	end
	ls.Parent = player
end

function PlayerService.Start()
	S.Data.OnChanged(PlayerService.QueueSync)

	S.Data.Loaded:Connect(function(player: Player, data: any)
		player:SetAttribute("Level", data.level)
		player:SetAttribute("LucidRank", data.lucidRank)
		PlayerService.ApplyStats(player)
		S.Missions.RefreshDailyIfNeeded(player)
		S.Machines.RestoreFor(player)
		S.Progression.CheckAchievements(player)
		PlayerService.QueueSync(player)
		local status = player:GetAttribute("SaveStatus")
		if status == "offline" then
			S.Net.Send(player, "Notify", "Saving is OFF: DataStores are unavailable (enable Studio API access).", Color3.fromRGB(255, 140, 120))
		elseif status == "readonly" then
			S.Net.Send(player, "Notify", "Couldn't load your save safely - progress this session won't be saved. Try rejoining.", Color3.fromRGB(255, 140, 120))
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		setupLeaderstats(player)
		player.CharacterAdded:Connect(function(char)
			char:WaitForChild("Humanoid", 10)
			char:WaitForChild("HumanoidRootPart", 10)
			PlayerService.ApplyStats(player)
		end)
	end)
	for _, p in Players:GetPlayers() do
		if not p:FindFirstChild("leaderstats") then
			setupLeaderstats(p)
		end
	end

	-- client actions --------------------------------------------------------
	S.Net.Handle("RequestProfile", {}, function(player)
		PlayerService.QueueSync(player)
		return { ok = true }
	end, 1, 3)

	S.Net.Handle("SaveSettings", { "table" }, function(player, s: any)
		local data = S.Data.Get(player)
		if not data then
			return { ok = false }
		end
		if type(s.music) == "number" then
			data.settings.music = math.clamp(s.music, 0, 1)
		end
		if type(s.sfx) == "number" then
			data.settings.sfx = math.clamp(s.sfx, 0, 1)
		end
		if type(s.shake) == "boolean" then
			data.settings.shake = s.shake
		end
		if type(s.effects) == "boolean" then
			data.settings.effects = s.effects
		end
		if type(s.uiScale) == "number" then
			data.settings.uiScale = math.clamp(s.uiScale, 0.7, 1.4)
		end
		S.Data.Changed(player)
		return { ok = true }
	end, 1, 3)

	S.Net.Handle("Unstuck", {}, function(player)
		local char = player.Character
		if char and S.Net.Cooldown(player, "unstuck", 10) then
			char:PivotTo(CFrame.new(World.SPAWN + Vector3.new(math.random(-6, 6), 3, math.random(-4, 4))))
			return { ok = true }
		end
		return { ok = false, err = "Wait a moment before teleporting again." }
	end, 0.2, 1)

	S.Net.Handle("Ascend", {}, function(player)
		return S.Progression.Ascend(player)
	end, 0.1, 1)
end

return PlayerService

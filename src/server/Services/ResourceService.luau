--!strict
-- Resource nodes: adds a ProximityPrompt to every "ResourceNode", validates
-- harvests on the server (tool tier, planet state, cooldown, distance) and
-- regrows depleted nodes. Nodes with a MinState attribute stay dormant until
-- the planet's mood reaches that state.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Resources = require(Shared.Config.Resources)

local ResourceService = {}
local S: any

local HARVEST_GAP = 0.45 -- minimum seconds between two harvests per player
local TIER_NAMES = { "Pillow Scoop", "Dream Net", "Lullaby Hammer", "Void Ladle" }

local nodeState: { [Model]: { depleted: boolean, dormant: boolean, prompt: ProximityPrompt } } = {}

function ResourceService.Init(services)
	S = services
end

local function setVisible(model: Model, visible: boolean)
	local hasRegrow = false
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("Regrow") then
			hasRegrow = true
			break
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			if not hasRegrow or d:GetAttribute("Regrow") then
				local base = d:GetAttribute("BaseT")
				d.Transparency = if visible then (if type(base) == "number" then base else 0) else 1
			end
		elseif d:IsA("Light") or d:IsA("ParticleEmitter") then
			(d :: any).Enabled = visible
		end
	end
end

local function refresh(model: Model)
	local st = nodeState[model]
	if not st then
		return
	end
	setVisible(model, not st.depleted and not st.dormant)
	st.prompt.Enabled = not st.depleted and not st.dormant
end

local function harvest(player: Player, model: Model)
	local st = nodeState[model]
	local resId = model:GetAttribute("ResourceId")
	local def = type(resId) == "string" and Resources.Defs[resId]
	if not st or not def or st.depleted or st.dormant then
		return
	end
	local data = S.Data.Get(player)
	if not data then
		return
	end
	if not S.Net.Cooldown(player, "harvest", HARVEST_GAP) then
		return
	end
	-- distance check (prompt already enforces this; double-check against teleport exploits)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local core = model.PrimaryPart
	if not hrp or not core or (hrp.Position - core.Position).Magnitude > 22 then
		return
	end
	local stats = S.Players.Stats(player)
	local tierAttr = model:GetAttribute("ToolTier")
	local needTier = if type(tierAttr) == "number" then tierAttr else def.toolTier
	if stats.tier < needTier then
		S.Net.Send(player, "Notify", "You need a " .. TIER_NAMES[needTier] .. " (or better) to harvest " .. def.name .. ".", Color3.fromRGB(255, 170, 120))
		return
	end
	-- yield: base x tool, with fractional part rolled randomly
	local raw = def.baseYield * stats.yield * S.Events.YieldBonus(def.id)
	local amount = math.floor(raw)
	if math.random() < raw - amount then
		amount += 1
	end
	amount = math.max(1, amount)
	st.depleted = true
	refresh(model)
	local added = S.Inventory.Give(player, def.id, amount, "harvest")
	S.Net.Send(player, "Fx", "Harvest", core.Position, def.id)
	if added > 0 then
		S.Progression.AddXp(player, def.xp, nil)
		S.Progression.Stat(player, "harvests", 1)
		if def.id == "StarYawn" then
			S.Progression.Stat(player, "starYawns", 1)
			S.Net.SendAll("Announce", player.DisplayName .. " caught a STAR YAWN!", def.color)
		end
		S.Wake.Add(def.wake, player)
		if S.Events.Active() then
			S.Events.Participate(player)
		end
	end
	if model:GetAttribute("OneShot") then
		task.delay(0.5, function()
			model:Destroy()
		end)
		return
	end
	local respawn = model:GetAttribute("Respawn")
	local t = if type(respawn) == "number" then respawn else def.respawn
	-- the planet regrows faster while it dreams
	t *= if S.Wake.StateIndex() >= 2 then 0.8 else 1
	task.delay(t, function()
		if model.Parent then
			st.depleted = false
			refresh(model)
		end
	end)
end

local function setupNode(model: Instance)
	if not model:IsA("Model") or nodeState[model] then
		return
	end
	local resId = model:GetAttribute("ResourceId")
	local def = type(resId) == "string" and Resources.Defs[resId]
	local core = model.PrimaryPart
	if not def or not core then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = if def.id == "PillowWood" then "Chop" elseif def.id == "DreamDust" then "Scoop" else "Harvest"
	prompt.ObjectText = def.name .. "  [" .. def.rarity .. "]"
	prompt.HoldDuration = def.harvestTime
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = core
	local minState = model:GetAttribute("MinState")
	local st = { depleted = false, dormant = false, prompt = prompt }
	if type(minState) == "number" then
		st.dormant = S.Wake.StateIndex() < minState
	end
	nodeState[model] = st
	refresh(model)
	prompt.Triggered:Connect(function(player)
		harvest(player, model)
	end)
	model.Destroying:Connect(function()
		nodeState[model] = nil
	end)
end

function ResourceService.OnStateChanged(stateIndex: number)
	for model, st in nodeState do
		local minState = model:GetAttribute("MinState")
		if type(minState) == "number" then
			local dormant = stateIndex < minState
			if dormant ~= st.dormant then
				st.dormant = dormant
				refresh(model)
			end
		end
	end
end

function ResourceService.Start()
	for _, m in CollectionService:GetTagged("ResourceNode") do
		setupNode(m)
	end
	CollectionService:GetInstanceAddedSignal("ResourceNode"):Connect(function(m)
		task.defer(setupNode, m)
	end)
end

return ResourceService

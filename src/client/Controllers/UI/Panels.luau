--!strict
-- All menu windows. One window is open at a time; each panel has a build
-- function that (re)renders it from State whenever the profile changes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Resources = require(Shared.Config.Resources)
local Equipment = require(Shared.Config.Equipment)
local Machines = require(Shared.Config.Machines)
local Missions = require(Shared.Config.Missions)
local Progression = require(Shared.Config.Progression)
local World = require(Shared.Config.World)
local Events = require(Shared.Config.Events)
local MissionLogic = require(Shared.Logic.MissionLogic)
local Economy = require(Shared.Logic.Economy)
local Leveling = require(Shared.Logic.Leveling)

local Kit = require(script.Parent.Kit)
local HUD = require(script.Parent.HUD)
local State = require(script.Parent.Parent.State)
local ClientNet = require(script.Parent.Parent.ClientNet)

local T = Kit.Theme
local player = Players.LocalPlayer

local Panels = {}
Panels.OnSettingsChanged = nil :: ((any) -> ())?

local window: Frame
local titleLabel: TextLabel
local body: Frame
local current: string? = nil
local builders: { [string]: (Frame) -> () } = {}
local TITLES = {
	Inventory = "🎒 Inventory", Craft = "🔨 Dream Workbench", Equipment = "🧤 Equipment", Machines = "🛠️ Machines",
	Map = "🗺️ World Map", Missions = "📜 Missions", Journal = "📖 Discovery Journal", Leaderboard = "🏆 Leaderboards", Settings = "⚙️ Settings",
}

local function result(res: any, okText: string?)
	if res.ok then
		if okText then
			HUD.Toast(okText, T.Good)
		end
	else
		HUD.Toast(res.err or "Couldn't do that.", T.Bad)
		Kit.Sound("error")
	end
end

local function costChips(parent: Instance, cost: { [string]: number }, order: number)
	local row = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = order, Parent = parent })
	Kit.List(Enum.FillDirection.Horizontal, 6).Parent = row
	local d = State.profile
	local any = false
	for _, id in Resources.Order do
		local n = cost[id]
		if n then
			any = true
			local have = d and d.resources[id] or 0
			local ok = have >= n
			local chip = Kit.New("Frame", { BackgroundColor3 = if ok then Color3.fromRGB(40, 70, 60) else Color3.fromRGB(80, 40, 55), Size = UDim2.fromOffset(10, 24), AutomaticSize = Enum.AutomaticSize.X, Parent = row }, { Kit.Corner(8), Kit.Padding(4) })
			Kit.Label(string.format('<font color="%s">%s</font> %d/%d', Kit.Hex(Resources.Defs[id].color), Resources.Defs[id].icon, math.min(have, n), n),
				{ Size = UDim2.fromOffset(10, 16), AutomaticSize = Enum.AutomaticSize.X, TextSize = 13, Font = T.Bold, TextColor3 = if ok then T.Good else T.Bad, Parent = chip })
		end
	end
	if not any then
		Kit.Label("Free", { Size = UDim2.fromOffset(60, 20), TextSize = 13, TextColor3 = T.Good, Parent = row })
	end
end

local function header(parent: Instance, text: string, order: number)
	Kit.Label(text, { LayoutOrder = order, Font = T.Title, TextSize = 20, Size = UDim2.new(1, 0, 0, 28), TextColor3 = T.Gold, Parent = parent })
end

local function scrollBody(container: Frame): ScrollingFrame
	local s = Kit.Scroll({ Parent = container })
	local l = Kit.List(nil, 8)
	l.Parent = s
	Kit.New("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), Parent = s })
	return s
end

-------------------------------------------------------------------------------
-- Inventory
-------------------------------------------------------------------------------
builders.Inventory = function(container)
	local s = scrollBody(container)
	local d = State.profile
	local cap = State.stats.capacity
	Kit.Label(string.format("Pack capacity: <b>%d</b> of each resource. Craft a bigger Pack to carry more.", cap), { LayoutOrder = 0, TextSize = 14, TextColor3 = T.Muted, AutomaticSize = Enum.AutomaticSize.Y, Parent = s })
	for i, id in Resources.Order do
		local def = Resources.Defs[id]
		local n = d and d.resources[id] or 0
		local card = Kit.Card(nil, { LayoutOrder = i, Parent = s })
		Kit.List(nil, 4).Parent = card
		Kit.Label(string.format('<font color="%s">%s</font>  <b>%s</b>   <font color="%s">%s</font>', Kit.Hex(def.color), def.icon, def.name, Kit.Hex(Resources.RarityColors[def.rarity]), def.rarity),
			{ TextSize = 18, Font = T.Title, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 1, Parent = card })
		local _, fill = Kit.Bar({ LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 10), Parent = card })
		fill.BackgroundColor3 = def.color
		Kit.SetBar(fill, n / cap, false)
		Kit.Label(string.format("<b>%d</b> / %d   ·   Found in: %s   ·   Needs harvester tier %d", n, cap, def.biome, def.toolTier), { LayoutOrder = 3, TextSize = 13, TextColor3 = T.Muted, AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
		Kit.Label(def.description, { LayoutOrder = 4, TextSize = 14, AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
	end
end

-------------------------------------------------------------------------------
-- Crafting
-------------------------------------------------------------------------------
local craftTab = "Equipment"
builders.Craft = function(container)
	local tabs = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = container })
	Kit.List(Enum.FillDirection.Horizontal, 8).Parent = tabs
	for i, name in { "Equipment", "Machines" } do
		local b = Kit.Button(name, if craftTab == name then T.Accent else T.PanelLight, function()
			craftTab = name
			Panels.Refresh()
		end, { LayoutOrder = i, Size = UDim2.fromOffset(140, 34), TextColor3 = if craftTab == name then Color3.fromRGB(40, 20, 60) else T.Text })
		b.Parent = tabs
	end
	local holder = Kit.New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 1, -46), Parent = container })
	local s = scrollBody(holder)
	local d = State.profile
	if not d then
		return
	end
	local entries = {}
	if craftTab == "Equipment" then
		for _, item in Equipment.Items do
			if next(item.cost) ~= nil then
				table.insert(entries, { id = item.id, name = item.name, level = item.level, cost = item.cost, desc = item.description, sub = item.slot .. " · Tier " .. item.tier, owned = d.equipment.owned[item.id] == true })
			end
		end
	else
		for _, id in Machines.Order do
			local m = Machines.Defs[id]
			table.insert(entries, { id = id, name = m.name, level = m.level, cost = m.cost, desc = m.description .. "\n<i>" .. m.special .. "</i>", sub = "Machine", owned = false })
		end
	end
	table.sort(entries, function(a, b)
		if a.level ~= b.level then
			return a.level < b.level
		end
		return a.name < b.name
	end)
	for i, e in entries do
		local card = Kit.Card(nil, { LayoutOrder = i, Parent = s })
		Kit.List(nil, 5).Parent = card
		local locked = d.level < e.level
		Kit.Label(string.format("<b>%s</b>   <font color=\"#B8A8D8\">%s · Lv %d</font>", e.name, e.sub, e.level), { LayoutOrder = 1, Font = T.Title, TextSize = 18, Size = UDim2.new(1, -130, 0, 24), Parent = card })
		Kit.Label(e.desc, { LayoutOrder = 2, TextSize = 14, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, -130, 0, 16), Parent = card })
		costChips(card, e.cost, 3)
		local canAfford = Economy.CanAfford(d.resources, e.cost)
		local text = if e.owned then "Owned" elseif locked then "Lv " .. e.level else "Craft"
		local b = Kit.Button(text, if e.owned then T.PanelLight elseif canAfford and not locked then T.Good else T.Accent, function()
			local res = ClientNet.Action("Craft", e.id)
			result(res, "Crafted " .. e.name .. "!")
		end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(118, 38) })
		b.Parent = card
		Kit.SetEnabled(b, not e.owned and not locked and canAfford)
	end
end

-------------------------------------------------------------------------------
-- Equipment
-------------------------------------------------------------------------------
builders.Equipment = function(container)
	local s = scrollBody(container)
	local d = State.profile
	if not d then
		return
	end
	local st = State.stats
	Kit.Label(string.format("Harvester tier <b>%d</b>  ·  Yield <b>x%.2f</b>  ·  Capacity <b>%d</b>  ·  Speed <b>+%d</b>  ·  Jump <b>+%d</b>  ·  Light <b>%d</b>",
		st.tier, st.yield, st.capacity, st.speed, st.jump, st.light), { LayoutOrder = 0, TextSize = 14, AutomaticSize = Enum.AutomaticSize.Y, TextColor3 = T.Muted, Parent = s })
	local order = 1
	for _, slot in Equipment.Slots do
		header(s, slot, order)
		order += 1
		local items = {}
		for _, item in Equipment.Items do
			if item.slot == slot then
				table.insert(items, item)
			end
		end
		table.sort(items, function(a, b)
			return a.tier < b.tier
		end)
		for _, item in items do
			local owned = d.equipment.owned[item.id] == true
			local equipped = d.equipment.equipped[slot] == item.id
			local card = Kit.Card(64, { LayoutOrder = order, Parent = s })
			order += 1
			Kit.Label(string.format("<b>%s</b>%s", item.name, if equipped then "  <font color=\"#82F0AA\">EQUIPPED</font>" else ""), { Font = T.Title, TextSize = 17, Size = UDim2.new(1, -130, 0, 22), TextTransparency = if owned then 0 else 0.5, Parent = card })
			Kit.Label(item.description, { Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, -130, 0, 20), TextSize = 13, TextColor3 = T.Muted, TextTransparency = if owned then 0 else 0.4, Parent = card })
			local label = if equipped then (if Equipment.Defaults[slot] == item.id then "Default" else "Unequip") elseif owned then "Equip" else "Craft it"
			local b = Kit.Button(label, if owned then T.Accent else T.PanelLight, function()
				if equipped then
					result(ClientNet.Action("Unequip", slot))
				elseif owned then
					result(ClientNet.Action("Equip", item.id), "Equipped " .. item.name)
				else
					Panels.Open("Craft")
				end
			end, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(118, 36) })
			b.Parent = card
			if equipped and Equipment.Defaults[slot] == item.id then
				Kit.SetEnabled(b, false)
			end
		end
	end
end

-------------------------------------------------------------------------------
-- Machines
-------------------------------------------------------------------------------
local customizing: number? = nil
local function nearestFreePore(): (string?, number)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return nil, math.huge
	end
	local occupied: { [Vector3]: boolean } = {}
	local folder = workspace:FindFirstChild("Machines")
	local best, bestD = nil, math.huge
	for _, s in CollectionService:GetTagged("MachineSocket") do
		local m = s :: Model
		local pos = m:GetPivot().Position
		local taken = false
		if folder then
			for _, mach in folder:GetChildren() do
				if mach:IsA("Model") and (mach:GetPivot().Position - pos).Magnitude < 3 then
					taken = true
				end
			end
		end
		local dist = (hrp.Position - pos).Magnitude
		if not taken and dist < bestD then
			best, bestD = m:GetAttribute("SocketId"), dist
		end
	end
	local _ = occupied
	return best, bestD
end

builders.Machines = function(container)
	local s = scrollBody(container)
	local d = State.profile
	if not d then
		return
	end
	local deployedCount = 0
	for _, m in d.machines do
		if m.socket then
			deployedCount += 1
		end
	end
	local poreId, poreDist = nearestFreePore()
	Kit.Label(string.format("Deployed <b>%d / %d</b>   ·   Owned %d / %d   ·   %s", deployedCount, Machines.MaxDeployed(d.lucidRank), #d.machines, Machines.MaxOwned,
		if poreId and poreDist <= 30 then "<font color=\"#82F0AA\">A free Dream Pore is nearby!</font>" else "Walk to a glowing <b>Dream Pore</b> to deploy."),
		{ LayoutOrder = 0, TextSize = 14, AutomaticSize = Enum.AutomaticSize.Y, TextColor3 = T.Muted, Parent = s })
	if #d.machines == 0 then
		local c = Kit.Card(nil, { LayoutOrder = 1, Parent = s })
		Kit.Label("You don't own any machines yet. Craft one at the Dream Workbench!", { TextSize = 16, AutomaticSize = Enum.AutomaticSize.Y, Parent = c })
		Kit.Button("Open Workbench", T.Accent, function()
			craftTab = "Machines"
			Panels.Open("Craft")
		end, { Position = UDim2.fromOffset(0, 30), Size = UDim2.fromOffset(160, 36), Parent = c })
		return
	end
	for i, m in d.machines do
		local def = Machines.Defs[m.kind]
		local card = Kit.Card(nil, { LayoutOrder = i, Parent = s })
		Kit.List(nil, 6).Parent = card
		local color = Machines.Palette[m.color] or def.color
		Kit.Label(string.format('<font color="%s">⬤</font> <b>%s</b>  <font color="#B8A8D8">%s · Lv %d/%d</font>', Kit.Hex(color), if m.name ~= "" then m.name else def.name, def.name, m.level, Machines.MAX_LEVEL),
			{ LayoutOrder = 1, Font = T.Title, TextSize = 18, Size = UDim2.new(1, 0, 0, 24), Parent = card })
		Kit.Label(if m.socket then "📍 Deployed in Dream Pore " .. m.socket else "📦 In storage", { LayoutOrder = 2, TextSize = 13, TextColor3 = T.Muted, Parent = card })
		Kit.Label(def.special, { LayoutOrder = 3, TextSize = 13, AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
		if m.level < Machines.MAX_LEVEL then
			Kit.Label("Upgrade cost:", { LayoutOrder = 4, TextSize = 13, TextColor3 = T.Muted, Parent = card })
			costChips(card, Machines.UpgradeCost(def, m.level), 5)
		end
		local row = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = 6, Parent = card })
		Kit.List(Enum.FillDirection.Horizontal, 8).Parent = row
		if m.socket then
			Kit.Button("Recall", T.PanelLight, function()
				result(ClientNet.Action("RecallMachine", m.uid), "Machine recalled (storage collected).")
			end, { LayoutOrder = 1, TextColor3 = T.Text, Parent = row })
		else
			local deploy = Kit.Button("Deploy here", T.Good, function()
				local id, dist = nearestFreePore()
				if not id or dist > 30 then
					HUD.Toast("Stand next to a free glowing Dream Pore first (see the Map).", T.Bad)
					Kit.Sound("error")
					return
				end
				result(ClientNet.Action("DeployMachine", m.uid, id), "Deployed into Dream Pore " .. id .. "!")
			end, { LayoutOrder = 1, Parent = row })
			Kit.SetEnabled(deploy, poreId ~= nil and poreDist <= 30)
		end
		local up = Kit.Button(if m.level >= Machines.MAX_LEVEL then "MAX" else "Upgrade", T.Gold, function()
			result(ClientNet.Action("UpgradeMachine", m.uid), "Upgraded!")
		end, { LayoutOrder = 2, Parent = row })
		Kit.SetEnabled(up, m.level < Machines.MAX_LEVEL and Economy.CanAfford(d.resources, Machines.UpgradeCost(def, m.level)))
		Kit.Button(if customizing == m.uid then "Close" else "Customize", T.Accent, function()
			customizing = if customizing == m.uid then nil else m.uid
			Panels.Refresh()
		end, { LayoutOrder = 3, Parent = row })
		if customizing == m.uid then
			local sw = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 7, Parent = card })
			Kit.List(Enum.FillDirection.Horizontal, 6).Parent = sw
			for ci, c in Machines.Palette do
				local b = Kit.New("TextButton", { Text = if ci == m.color then "✓" else "", Font = T.Title, TextSize = 18, BackgroundColor3 = c, Size = UDim2.fromOffset(32, 32), AutoButtonColor = true, Parent = sw }, { Kit.Corner(16), Kit.Stroke(Color3.new(1, 1, 1), 2, if ci == m.color then 0 else 0.8) })
				b.Activated:Connect(function()
					Kit.Sound("click")
					result(ClientNet.Action("CustomizeMachine", m.uid, ci, nil))
				end)
			end
			local nameRow = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 8, Parent = card })
			local box = Kit.New("TextBox", { Text = m.name, PlaceholderText = "Give it a silly name...", ClearTextOnFocus = false, Font = T.Body, TextSize = 15, TextColor3 = T.Text, PlaceholderColor3 = T.Muted,
				BackgroundColor3 = Color3.fromRGB(25, 15, 45), Size = UDim2.new(1, -130, 1, 0), TextXAlignment = Enum.TextXAlignment.Left, Parent = nameRow }, { Kit.Corner(8), Kit.Padding(6) })
			box:GetPropertyChangedSignal("Text"):Connect(function()
				if #box.Text > 20 then
					box.Text = string.sub(box.Text, 1, 20)
				end
			end)
			Kit.Button("Save name", T.Good, function()
				result(ClientNet.Action("CustomizeMachine", m.uid, m.color, box.Text), "Name saved.")
			end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(120, 36), Parent = nameRow })
		end
	end
end

-------------------------------------------------------------------------------
-- World map
-------------------------------------------------------------------------------
local mapConn: RBXScriptConnection? = nil
builders.Map = function(container)
	local d = State.profile
	local size = 440
	local holder = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 0), Parent = container })
	local map = Kit.New("Frame", { BackgroundColor3 = Color3.fromRGB(70, 50, 110), Size = UDim2.fromOffset(size, size), Parent = holder },
		{ Kit.Corner(220), Kit.Stroke(T.Stroke, 3, 0.2), Kit.Gradient(Color3.fromRGB(190, 160, 236), Color3.fromRGB(120, 90, 170), 120) })
	local info = Kit.Label("Tap a region for details.", { Position = UDim2.fromOffset(size + 16, 0), Size = UDim2.new(1, -size - 16, 0, 220), TextSize = 15, TextYAlignment = Enum.TextYAlignment.Top, Parent = holder })
	local function toMap(p: Vector3): UDim2
		local half = World.HALF_SIZE
		return UDim2.fromOffset((p.X + half) / (2 * half) * size, (p.Z + half) / (2 * half) * size)
	end
	for _, z in World.Zones do
		local known = not z.hidden or (d and d.visited[z.id])
		if known and z.center.Y == 0 or (known and z.id == "Islands") then
			local r = z.radius / (2 * World.HALF_SIZE) * size
			local b = Kit.New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = z.color, BackgroundTransparency = 0.45, AnchorPoint = Vector2.new(0.5, 0.5),
				Position = toMap(z.center), Size = UDim2.fromOffset(r * 2, r * 2), Parent = map }, { Kit.Corner(math.floor(r)) })
			Kit.Label(z.name .. (if d and d.visited[z.id] then "" else " ?"), { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(120, 30), TextXAlignment = Enum.TextXAlignment.Center, TextSize = 12, Font = T.Title, TextStrokeTransparency = 0.4, Parent = b })
			b.Activated:Connect(function()
				Kit.Sound("click")
				info.Text = string.format("<b><font color=\"%s\">%s</font></b>\nRecommended level %d%s\n\n%s\n\n%s", Kit.Hex(z.color), z.name, z.level,
					if z.lucid then ("  ·  Lucid " .. z.lucid) else "", z.blurb, if d and d.visited[z.id] then "✅ Visited" else "Not visited yet")
			end)
		end
	end
	-- Dream Pores
	for _, s in CollectionService:GetTagged("MachineSocket") do
		local pos = (s :: Model):GetPivot().Position
		if pos.Y < 200 then
			Kit.New("Frame", { BackgroundColor3 = Color3.fromRGB(255, 220, 255), AnchorPoint = Vector2.new(0.5, 0.5), Position = toMap(pos), Size = UDim2.fromOffset(6, 6), Parent = map }, { Kit.Corner(3) })
		end
	end
	-- players
	local dots: { [Player]: Frame } = {}
	local function updateDots()
		for _, p in Players:GetPlayers() do
			local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp then
				local dot = dots[p]
				if not dot then
					dot = Kit.New("Frame", { BackgroundColor3 = if p == player then Color3.fromRGB(255, 255, 120) else Color3.fromRGB(120, 255, 220), AnchorPoint = Vector2.new(0.5, 0.5),
						Size = UDim2.fromOffset(if p == player then 14 else 10, if p == player then 14 else 10), ZIndex = 5, Parent = map }, { Kit.Corner(7), Kit.Stroke(Color3.fromRGB(40, 20, 60), 2, 0) })
					dots[p] = dot
				end
				(dot :: Frame).Position = toMap(hrp.Position)
			end
		end
	end
	updateDots()
	if mapConn then
		mapConn:Disconnect()
	end
	local acc = 0
	mapConn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc > 0.4 then
			acc = 0
			if map.Parent then
				updateDots()
			elseif mapConn then
				mapConn:Disconnect()
			end
		end
	end)
	Kit.Label("🟡 You   🟢 Others   ✦ Dream Pores", { Position = UDim2.fromOffset(size + 16, 240), Size = UDim2.new(1, -size - 16, 0, 20), TextSize = 13, TextColor3 = T.Muted, Parent = holder })
	Kit.Button("Return to Camp", T.Accent, function()
		result(ClientNet.Action("Unstuck"), "Whoosh! Back to Lullaby Camp.")
	end, { Position = UDim2.fromOffset(size + 16, 270), Size = UDim2.fromOffset(170, 38), Parent = holder })
end

-------------------------------------------------------------------------------
-- Missions
-------------------------------------------------------------------------------
builders.Missions = function(container)
	local s = scrollBody(container)
	local d = State.profile
	if not d then
		return
	end
	header(s, "Story", 1)
	local m = Missions.Story[d.missions.storyIndex]
	local storyCard = Kit.Card(nil, { LayoutOrder = 2, Parent = s })
	Kit.List(nil, 4).Parent = storyCard
	if m then
		Kit.Label(string.format("<b>%s</b>  <font color=\"#B8A8D8\">(%d / %d)</font>", m.name, d.missions.storyIndex, #Missions.Story), { Font = T.Title, TextSize = 18, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 1, Parent = storyCard })
		Kit.Label(m.description, { TextSize = 14, AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = storyCard })
		for i, o in m.objectives do
			local cur = d.missions.storyProgress[i] or 0
			Kit.Label(string.format("%s %s  <b>%d/%d</b>", if cur >= o.count then "✅" else "▫️", o.text, math.min(cur, o.count), o.count), { TextSize = 14, LayoutOrder = 2 + i, Parent = storyCard })
		end
		Kit.Label(string.format("Reward: <b>%d XP</b>", m.rewards.xp), { TextSize = 13, TextColor3 = T.Gold, LayoutOrder = 20, Parent = storyCard })
	else
		Kit.Label("You finished the story! The planet thanks you. Grumpily.", { TextSize = 15, AutomaticSize = Enum.AutomaticSize.Y, Parent = storyCard })
	end
	header(s, "Daily Missions  (reset every 24h)", 3)
	for i, e in d.missions.daily do
		local dm = Missions.Find(e.id)
		if dm then
			local card = Kit.Card(nil, { LayoutOrder = 3 + i, Parent = s })
			Kit.List(nil, 4).Parent = card
			Kit.Label("<b>" .. dm.name .. "</b>", { Font = T.Title, TextSize = 17, Size = UDim2.new(1, -130, 0, 22), LayoutOrder = 1, Parent = card })
			for oi, o in dm.objectives do
				local cur = e.progress[oi] or 0
				local _, fill = Kit.Bar({ LayoutOrder = 2 + oi * 2, Size = UDim2.new(1, -130, 0, 10), Parent = card })
				fill.BackgroundColor3 = T.Good
				Kit.SetBar(fill, cur / o.count, false)
				Kit.Label(string.format("%s  %d/%d", o.text, math.min(cur, o.count), o.count), { TextSize = 13, TextColor3 = T.Muted, LayoutOrder = 1 + oi * 2, Size = UDim2.new(1, -130, 0, 18), Parent = card })
			end
			local done = MissionLogic.IsComplete(dm, e.progress)
			local b = Kit.Button(if e.claimed then "Claimed" elseif done then "Claim!" else (dm.rewards.xp .. " XP"), if done and not e.claimed then T.Gold else T.PanelLight, function()
				result(ClientNet.Action("ClaimDaily", i), "Reward claimed!")
			end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(118, 36), Parent = card })
			Kit.SetEnabled(b, done and not e.claimed)
		end
	end
	header(s, "Server Co-op Goal", 20)
	local c = State.coop
	local cm = c and Missions.Find(c.id)
	local coopCard = Kit.Card(nil, { LayoutOrder = 21, Parent = s })
	Kit.List(nil, 4).Parent = coopCard
	if cm then
		local o = cm.objectives[1]
		Kit.Label("<b>" .. cm.name .. "</b> - " .. cm.description, { TextSize = 15, AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = coopCard })
		local _, fill = Kit.Bar({ LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 12), Parent = coopCard })
		fill.BackgroundColor3 = Color3.fromRGB(150, 255, 210)
		Kit.SetBar(fill, (c.progress[1] or 0) / o.count, false)
		Kit.Label(string.format("%d / %d · %d players helping · Everyone who helps gets %d XP", c.progress[1] or 0, o.count, c.contributors or 0, cm.rewards.xp), { TextSize = 13, TextColor3 = T.Muted, LayoutOrder = 3, AutomaticSize = Enum.AutomaticSize.Y, Parent = coopCard })
	else
		Kit.Label("A new server goal is coming up shortly...", { TextSize = 14, Parent = coopCard })
	end
end

-------------------------------------------------------------------------------
-- Journal (discoveries, achievements, Lucid Ascension)
-------------------------------------------------------------------------------
local journalTab = "Discoveries"
local confirmAscend = false
builders.Journal = function(container)
	local tabs = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), Parent = container })
	Kit.List(Enum.FillDirection.Horizontal, 8).Parent = tabs
	for i, name in { "Discoveries", "Achievements", "Lucid" } do
		Kit.Button(name, if journalTab == name then T.Accent else T.PanelLight, function()
			journalTab = name
			Panels.Refresh()
		end, { LayoutOrder = i, Size = UDim2.fromOffset(140, 34), TextColor3 = if journalTab == name then Color3.fromRGB(40, 20, 60) else T.Text, Parent = tabs })
	end
	local holder = Kit.New("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 1, -46), Parent = container })
	local s = scrollBody(holder)
	local d = State.profile
	if not d then
		return
	end
	if journalTab == "Discoveries" then
		local found = 0
		for _ in d.discoveries do
			found += 1
		end
		Kit.Label(string.format("Discovered <b>%d / %d</b> secrets of the sleeping planet.", found, #Progression.Discoveries), { LayoutOrder = 0, TextSize = 15, Parent = s })
		for i, dsc in Progression.Discoveries do
			local card = Kit.Card(nil, { LayoutOrder = i, Parent = s })
			Kit.List(nil, 4).Parent = card
			if d.discoveries[dsc.id] then
				Kit.Label("✨ <b>" .. dsc.name .. "</b>", { Font = T.Title, TextSize = 17, Size = UDim2.new(1, 0, 0, 22), Parent = card })
				Kit.Label(dsc.lore, { TextSize = 14, AutomaticSize = Enum.AutomaticSize.Y, TextColor3 = T.Muted, Parent = card })
			else
				Kit.Label("❔ <b>???</b>" .. (if dsc.lucid then string.format("  <font color=\"#FFA8FF\">(needs Lucid %d)</font>", dsc.lucid) else ""), { Font = T.Title, TextSize = 17, Size = UDim2.new(1, 0, 0, 22), Parent = card })
				Kit.Label("Somewhere out there... (" .. dsc.xp .. " XP)", { TextSize = 13, TextColor3 = T.Muted, Parent = card })
			end
		end
	elseif journalTab == "Achievements" then
		for i, a in Progression.Achievements do
			local v = if a.stat == "lucidRank" then d.lucidRank else (d.stats[a.stat] or 0)
			local got = d.achievements[a.id] == true
			local card = Kit.Card(nil, { LayoutOrder = i, Parent = s })
			Kit.List(nil, 4).Parent = card
			Kit.Label((if got then "🏅 " else "🔒 ") .. "<b>" .. a.name .. "</b>  <font color=\"#B8A8D8\">" .. a.description .. "</font>", { TextSize = 15, AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
			local _, fill = Kit.Bar({ Size = UDim2.new(1, 0, 0, 8), Parent = card })
			fill.BackgroundColor3 = if got then T.Gold else T.Accent
			Kit.SetBar(fill, v / a.goal, false)
		end
	else
		local card = Kit.Card(nil, { LayoutOrder = 1, Parent = s })
		Kit.List(nil, 6).Parent = card
		Kit.Label(string.format("<b>Lucid Ascension</b>  -  current rank %d / %d", d.lucidRank, Progression.MAX_LUCID), { Font = T.Title, TextSize = 19, Size = UDim2.new(1, 0, 0, 26), Parent = card })
		Kit.Label(string.format("At level %d you can wake up <i>inside</i> the dream. Your level, XP and loose resources reset; your equipment, machines, discoveries and achievements stay. Each rank grants a new way to explore - not a multiplier.", Progression.PRESTIGE_LEVEL),
			{ TextSize = 14, AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
		for _, r in Progression.LucidRanks do
			Kit.Label(string.format("%s <b>Rank %d - %s</b>: %s", if d.lucidRank >= r.rank then "✦" else "✧", r.rank, r.name, r.description),
				{ TextSize = 14, AutomaticSize = Enum.AutomaticSize.Y, TextColor3 = if d.lucidRank >= r.rank then Color3.fromRGB(255, 180, 255) else T.Muted, Parent = card })
		end
		local can = Leveling.CanAscend(d.level, d.lucidRank)
		local b = Kit.Button(if confirmAscend then "Really? Tap again!" elseif can then "Ascend" else ("Reach level " .. Progression.PRESTIGE_LEVEL), Color3.fromRGB(255, 160, 255), function()
			if not confirmAscend then
				confirmAscend = true
				Panels.Refresh()
				task.delay(4, function()
					confirmAscend = false
				end)
				return
			end
			confirmAscend = false
			result(ClientNet.Action("Ascend"), "You are Lucid.")
		end, { Size = UDim2.fromOffset(200, 40), Parent = card })
		Kit.SetEnabled(b, can)
	end
end

-------------------------------------------------------------------------------
-- Leaderboards
-------------------------------------------------------------------------------
builders.Leaderboard = function(container)
	local cols = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = container })
	Kit.List(Enum.FillDirection.Horizontal, 12).Parent = cols
	for i, info in { { "Wake", "Rudest Awakeners", "wakefulness caused" }, { "Level", "Deepest Dreamers", "Lucid×100 + level" } } do
		local col = Kit.Card(nil, { LayoutOrder = i, Size = UDim2.new(0.5, -8, 0, 40), Parent = cols })
		Kit.List(nil, 4).Parent = col
		Kit.Label("<b>" .. info[2] .. "</b>", { Font = T.Title, TextSize = 19, TextColor3 = T.Gold, Size = UDim2.new(1, 0, 0, 26), Parent = col })
		Kit.Label(info[3], { TextSize = 12, TextColor3 = T.Muted, Parent = col })
		local rows = State.leaderboard[info[1]] or {}
		for r, row in rows do
			Kit.Label(string.format("%s <b>%s</b>   %s", if r == 1 then "🥇" elseif r == 2 then "🥈" elseif r == 3 then "🥉" else (r .. "."), row.name, Kit.Fmt(row.value)), { TextSize = 15, Parent = col })
		end
		if #rows == 0 then
			Kit.Label("Loading... (updates every few minutes)", { TextSize = 14, TextColor3 = T.Muted, Parent = col })
		end
	end
end

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------
local function slider(parent: Instance, label: string, value: number, min: number, max: number, order: number, onChange: (number) -> ())
	local row = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = order, Parent = parent })
	local text = Kit.Label("", { Size = UDim2.new(1, 0, 0, 18), TextSize = 14, Parent = row })
	local track = Kit.New("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromRGB(20, 12, 36), Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, -20, 0, 12), Parent = row }, { Kit.Corner(6) })
	local fill = Kit.New("Frame", { BackgroundColor3 = T.Accent, Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, Parent = track }, { Kit.Corner(6) })
	local knob = Kit.New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(20, 20), Parent = track }, { Kit.Corner(10) })
	local function set(v: number, fire: boolean)
		v = math.clamp(v, min, max)
		local f = (v - min) / (max - min)
		fill.Size = UDim2.fromScale(f, 1)
		knob.Position = UDim2.fromScale(f, 0.5)
		text.Text = string.format("%s: <b>%d%%</b>", label, math.floor(v * 100 + 0.5))
		if fire then
			onChange(v)
		end
	end
	set(value, false)
	local dragging = false
	local function fromInput(x: number)
		local f = (x - track.AbsolutePosition.X) / track.AbsoluteSize.X
		set(min + f * (max - min), true)
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			fromInput(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			fromInput(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

local pendingSettings: any = nil
local function queueSettings(patch: { [string]: any })
	local d = State.profile
	if not d then
		return
	end
	for k, v in patch do
		d.settings[k] = v
	end
	if Panels.OnSettingsChanged then
		(Panels.OnSettingsChanged :: (any) -> ())(d.settings)
	end
	if pendingSettings then
		for k, v in patch do
			pendingSettings[k] = v
		end
		return
	end
	pendingSettings = table.clone(patch)
	task.delay(0.8, function()
		local p = pendingSettings
		pendingSettings = nil
		ClientNet.Action("SaveSettings", p)
	end)
end

builders.Settings = function(container)
	local s = scrollBody(container)
	local d = State.profile
	if not d then
		return
	end
	local st = d.settings
	header(s, "Audio", 1)
	slider(s, "Music", st.music, 0, 1, 2, function(v)
		queueSettings({ music = v })
	end)
	slider(s, "Sound effects", st.sfx, 0, 1, 3, function(v)
		queueSettings({ sfx = v })
	end)
	header(s, "Display", 4)
	slider(s, "Interface size", st.uiScale, 0.7, 1.4, 5, function(v)
		queueSettings({ uiScale = v })
	end)
	local toggles = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 6, Parent = s })
	Kit.List(Enum.FillDirection.Horizontal, 8).Parent = toggles
	Kit.Button("Camera shake: " .. (if st.shake then "ON" else "OFF"), if st.shake then T.Good else T.PanelLight, function()
		queueSettings({ shake = not st.shake })
		Panels.Refresh()
	end, { Size = UDim2.fromOffset(210, 36), Parent = toggles })
	Kit.Button("Fancy effects: " .. (if st.effects then "ON" else "OFF"), if st.effects then T.Good else T.PanelLight, function()
		queueSettings({ effects = not st.effects })
		Panels.Refresh()
	end, { Size = UDim2.fromOffset(210, 36), Parent = toggles })
	header(s, "Help", 7)
	Kit.Label("<b>How to play:</b> Harvest resources (hold the prompt), craft gear and machines at the Workbench, deploy machines into glowing Dream Pores. Everything you do wakes the planet. Each mood changes the world. At 1000 it WAKES - grab Star Yawns, then sing it back to sleep at the Great Pillow.\n<b>PC:</b> WASD, Space to jump (double-jump with Lucid 2), E to interact, M map, Tab missions.\n<b>Mobile:</b> tap the buttons below; hold prompts to harvest.",
		{ LayoutOrder = 8, TextSize = 14, AutomaticSize = Enum.AutomaticSize.Y, Parent = s })
	Kit.Button("Stuck? Return to Camp", T.Accent, function()
		result(ClientNet.Action("Unstuck"), "Back at Lullaby Camp.")
	end, { LayoutOrder = 9, Size = UDim2.fromOffset(220, 38), Parent = s })
	local saveStatus = player:GetAttribute("SaveStatus")
	Kit.Label("Save status: " .. (if saveStatus == "ok" then "✅ autosaving" elseif saveStatus == "offline" then "⚠ offline (enable API access in Studio)" else "⚠ not saving this session"),
		{ LayoutOrder = 10, TextSize = 13, TextColor3 = T.Muted, Parent = s })
	-- developer tools (Studio / game owner only; the server re-checks)
	if RunService:IsStudio() or player.UserId == game.CreatorId then
		header(s, "Developer tools", 11)
		local grid = Kit.New("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 10), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 12, Parent = s })
		Kit.New("UIGridLayout", { CellSize = UDim2.fromOffset(150, 34), CellPadding = UDim2.fromOffset(6, 6), Parent = grid })
		local cmds = { { "Wake +200", "/wakeadd 200" }, { "Wake = 990", "/wake 990" }, { "WAKE NOW", "/wake 1000" }, { "Sleep (0)", "/wake 0" }, { "+500 each res", "/giveall 500" }, { "+5000 XP", "/xp 5000" } }
		for id in Events.Defs do
			if id ~= "EyeOpens" then
				table.insert(cmds, { "Event: " .. id, "/event " .. id })
			end
		end
		for _, c in cmds do
			Kit.Button(c[1], T.PanelLight, function()
				result(ClientNet.Action("Dev", c[2]), "Done: " .. c[1])
			end, { TextColor3 = T.Text, TextSize = 13, Parent = grid })
		end
	end
end

-------------------------------------------------------------------------------
-- Window management
-------------------------------------------------------------------------------
function Panels.Refresh()
	if not current then
		return
	end
	Kit.Clear(body)
	local ok, err = pcall(builders[current :: string], body)
	if not ok then
		warn("[Panels] " .. tostring(current) .. ": " .. tostring(err))
	end
end

function Panels.Open(name: string)
	if not builders[name] then
		return
	end
	if current == name then
		Panels.Close()
		return
	end
	current = name
	titleLabel.Text = TITLES[name] or name
	window.Visible = true
	Kit.Sound("open")
	local sc = window:FindFirstChildOfClass("UIScale") :: UIScale
	sc.Scale = 0.85
	window.BackgroundTransparency = 0.6
	TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(window, TweenInfo.new(0.2), { BackgroundTransparency = 0.06 }):Play()
	Panels.Refresh()
end

function Panels.Close()
	if not current then
		return
	end
	current = nil
	if mapConn then
		mapConn:Disconnect()
		mapConn = nil
	end
	local sc = window:FindFirstChildOfClass("UIScale") :: UIScale
	local tw = TweenService:Create(sc, TweenInfo.new(0.15), { Scale = 0.9 })
	tw:Play()
	tw.Completed:Once(function()
		if not current then
			window.Visible = false
		end
	end)
end

function Panels.Current(): string?
	return current
end

function Panels.Build()
	local root = HUD.Root()
	window = Kit.Panel({ Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -10), Size = UDim2.new(0.72, 0, 0.7, 0), Visible = false, ZIndex = 10, Parent = root })
	window.BackgroundTransparency = 0.06
	Kit.New("UISizeConstraint", { MaxSize = Vector2.new(880, 620), MinSize = Vector2.new(520, 360), Parent = window })
	Kit.New("UIScale", { Parent = window })
	titleLabel = Kit.Label("", { Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -80, 0, 34), Font = T.Title, TextSize = 26, Parent = window })
	local close = Kit.Button("✕", T.Bad, Panels.Close, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(40, 36), TextSize = 20 })
	close.Parent = window
	body = Kit.New("Frame", { Name = "Body", BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 54), Size = UDim2.new(1, -32, 1, -66), Parent = window })

	HUD.OnMenu = Panels.Open
	State.Changed:Connect(function(what)
		if current and (what == "profile" or (what == "leaderboard" and current == "Leaderboard") or (what == "coop" and current == "Missions")) then
			-- don't re-render while the player is typing a machine name
			local focused = UserInputService:GetFocusedTextBox()
			if focused and focused:IsDescendantOf(window) then
				return
			end
			Panels.Refresh()
		end
	end)
	ClientNet.On("OpenPanel", function(name)
		if current ~= name then
			Panels.Open(name)
		end
	end)
	-- keyboard shortcuts
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local map = {
			[Enum.KeyCode.M] = "Map", [Enum.KeyCode.Tab] = "Missions", [Enum.KeyCode.B] = "Inventory", [Enum.KeyCode.C] = "Craft",
			[Enum.KeyCode.G] = "Equipment", [Enum.KeyCode.J] = "Journal", [Enum.KeyCode.N] = "Machines",
		}
		local target = map[input.KeyCode]
		if target then
			Panels.Open(target)
		elseif input.KeyCode == Enum.KeyCode.Escape then
			Panels.Close()
		end
	end)
end

return Panels

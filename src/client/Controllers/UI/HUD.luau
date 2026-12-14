--!strict
-- The always-on HUD: Wakefulness Meter, level/XP, resources, mission tracker,
-- menu bar, plus notifications (toasts, announcements, banners).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Planet = require(Shared.Config.Planet)
local Resources = require(Shared.Config.Resources)
local Events = require(Shared.Config.Events)
local Missions = require(Shared.Config.Missions)
local Progression = require(Shared.Config.Progression)
local Kit = require(script.Parent.Kit)
local State = require(script.Parent.Parent.State)
local ClientNet = require(script.Parent.Parent.ClientNet)

local T = Kit.Theme
local player = Players.LocalPlayer

local HUD = {}
HUD.OnMenu = nil :: ((string) -> ())?

local FACES = { "😴", "💭", "😪", "😠", "😳", "👁️" }

local gui: ScreenGui
local root: Frame
local uiScale: UIScale

-------------------------------------------------------------------------------
-- Responsive scaling
-------------------------------------------------------------------------------
local userScale = 1
local function rescale()
	local cam = workspace.CurrentCamera
	local v = cam.ViewportSize
	local s = math.min(v.X / 1366, v.Y / 768)
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		s *= 1.15 -- slightly bigger touch targets on phones/tablets
	end
	uiScale.Scale = math.clamp(s, 0.55, 1.25) * userScale
end
function HUD.SetUserScale(s: number)
	userScale = s
	rescale()
end
function HUD.Root(): Frame
	return root
end
function HUD.Gui(): ScreenGui
	return gui
end

-------------------------------------------------------------------------------
-- Wakefulness Meter
-------------------------------------------------------------------------------
local meter: { face: TextLabel, state: TextLabel, value: TextLabel, fill: Frame, frame: Frame, event: Frame, eventText: TextLabel, lull: Frame, lullFill: Frame, lullText: TextLabel }

local function buildMeter()
	local f = Kit.Panel({ Name = "Meter", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.fromOffset(540, 74), Parent = root })
	local face = Kit.Label("😴", { Size = UDim2.fromOffset(56, 56), Position = UDim2.fromOffset(8, 9), TextSize = 40, TextXAlignment = Enum.TextXAlignment.Center, Font = T.Title, Parent = f })
	Kit.Label("THE PLANET IS", { Position = UDim2.fromOffset(70, 6), Size = UDim2.fromOffset(200, 16), TextSize = 12, TextColor3 = T.Muted, Font = T.Bold, Parent = f })
	local st = Kit.Label("DEEP SLEEP", { Position = UDim2.fromOffset(70, 20), Size = UDim2.fromOffset(300, 26), TextSize = 24, Font = T.Title, Parent = f })
	local val = Kit.Label("0 / 1000", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 22), Size = UDim2.fromOffset(140, 20), TextSize = 16, Font = T.Bold, TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = T.Muted, Parent = f })
	local bar, fill = Kit.Bar({ Position = UDim2.fromOffset(70, 50), Size = UDim2.new(1, -84, 0, 14), Parent = f })
	Kit.Gradient(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 220), 0).Parent = fill
	for i = 2, #Planet.States do
		local x = Planet.States[i].threshold / Planet.MAX
		Kit.New("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.4, BorderSizePixel = 0, Size = UDim2.new(0, 2, 1, 4), Position = UDim2.new(x, -1, 0, -2), ZIndex = 3, Parent = bar })
	end
	-- event pill
	local ev = Kit.Panel({ Name = "EventPill", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 6), Size = UDim2.fromOffset(420, 30), Visible = false, Parent = f })
	local evText = Kit.Label("", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Font = T.Title, TextSize = 16, Parent = ev })
	-- lullaby bar (while AWAKE)
	local lull = Kit.Panel({ Name = "Lullaby", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 42), Size = UDim2.fromOffset(420, 46), Visible = false, Parent = f })
	local lText = Kit.Label("", { Position = UDim2.fromOffset(12, 4), Size = UDim2.new(1, -24, 0, 18), TextXAlignment = Enum.TextXAlignment.Center, Font = T.Title, TextSize = 15, Parent = lull })
	local _, lFill = Kit.Bar({ Position = UDim2.new(0, 12, 0, 26), Size = UDim2.new(1, -24, 0, 12), Parent = lull })
	lFill.BackgroundColor3 = Color3.fromRGB(160, 200, 255)
	meter = { face = face, state = st, value = val, fill = fill, frame = f, event = ev, eventText = evText, lull = lull, lullFill = lFill, lullText = lText }
end

local lastState = 0
local function updateMeter()
	local p = State.Planet()
	local def = Planet.States[p.state] or Planet.States[1]
	meter.state.Text = string.upper(def.name)
	meter.state.TextColor3 = def.color:Lerp(Color3.new(1, 1, 1), 0.35)
	meter.value.Text = string.format("%d / %d", math.floor(p.value), Planet.MAX)
	meter.fill.BackgroundColor3 = def.color
	Kit.SetBar(meter.fill, p.value / Planet.MAX)
	meter.face.Text = FACES[p.state] or "😴"
	if p.state ~= lastState then
		Kit.Pop(meter.face, 0.5)
		lastState = p.state
	end
	meter.lull.Visible = p.state == 6 and p.lullabyGoal > 0
	if meter.lull.Visible then
		meter.lullText.Text = string.format("LULLABY RITUAL  %d / %d  - fluff the Great Pillow!", math.floor(p.lullaby), math.floor(p.lullabyGoal))
		Kit.SetBar(meter.lullFill, p.lullaby / math.max(1, p.lullabyGoal))
	end
end

-------------------------------------------------------------------------------
-- Level / XP badge
-------------------------------------------------------------------------------
local badge: { level: TextLabel, xpFill: Frame, xpText: TextLabel, lucid: TextLabel, save: TextLabel }
local function buildBadge()
	local f = Kit.Panel({ Name = "Badge", Position = UDim2.fromOffset(12, 62), Size = UDim2.fromOffset(250, 70), Parent = root })
	local circle = Kit.New("Frame", { BackgroundColor3 = T.Accent, Size = UDim2.fromOffset(54, 54), Position = UDim2.fromOffset(8, 8), Parent = f },
		{ Kit.Corner(27), Kit.Gradient(Color3.fromRGB(255, 200, 240), Color3.fromRGB(180, 140, 255), 45) })
	local lvl = Kit.Label("1", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Font = T.Title, TextSize = 26, TextColor3 = Color3.fromRGB(50, 20, 70), Parent = circle })
	Kit.Label("LEVEL", { Position = UDim2.fromOffset(70, 8), Size = UDim2.fromOffset(60, 14), TextSize = 11, Font = T.Bold, TextColor3 = T.Muted, Parent = f })
	local lucid = Kit.Label("", { Position = UDim2.fromOffset(120, 6), Size = UDim2.fromOffset(120, 16), TextSize = 13, Font = T.Title, TextColor3 = Color3.fromRGB(255, 170, 255), TextXAlignment = Enum.TextXAlignment.Right, Parent = f })
	local _, fill = Kit.Bar({ Position = UDim2.fromOffset(70, 28), Size = UDim2.new(1, -80, 0, 12), Parent = f })
	fill.BackgroundColor3 = Color3.fromRGB(150, 220, 255)
	local xpText = Kit.Label("", { Position = UDim2.fromOffset(70, 44), Size = UDim2.new(1, -80, 0, 14), TextSize = 12, Font = T.Bold, TextColor3 = T.Muted, Parent = f })
	local save = Kit.Label("", { Position = UDim2.fromOffset(0, 74), Size = UDim2.fromOffset(250, 14), TextSize = 11, Font = T.Bold, TextColor3 = Color3.fromRGB(255, 150, 140), Parent = f })
	badge = { level = lvl, xpFill = fill, xpText = xpText, lucid = lucid, save = save }
end

local lastLevel = 0
local function updateBadge()
	local d = State.profile
	if not d then
		return
	end
	badge.level.Text = tostring(d.level)
	local need = Progression.XpForLevel(d.level)
	if d.level >= Progression.MAX_LEVEL then
		badge.xpText.Text = "MAX LEVEL"
		Kit.SetBar(badge.xpFill, 1)
	else
		badge.xpText.Text = string.format("%s / %s XP", Kit.Fmt(d.xp), Kit.Fmt(need))
		Kit.SetBar(badge.xpFill, d.xp / need)
	end
	badge.lucid.Text = if d.lucidRank > 0 then string.rep("✦", d.lucidRank) .. " Lucid" else ""
	if lastLevel ~= 0 and d.level ~= lastLevel then
		Kit.Pop(badge.level.Parent :: GuiObject, 0.6)
	end
	lastLevel = d.level
	local status = player:GetAttribute("SaveStatus")
	badge.save.Text = if status == "offline" then "⚠ Saving OFF (Studio API access disabled)" elseif status == "readonly" then "⚠ Save locked - rejoin to save" else ""
end

-------------------------------------------------------------------------------
-- Resource list
-------------------------------------------------------------------------------
local resRows: { [string]: TextLabel } = {}
local resFrame: Frame
local function buildResources()
	resFrame = Kit.Panel({ Name = "Resources", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 62), Size = UDim2.fromOffset(190, 20), AutomaticSize = Enum.AutomaticSize.Y, Parent = root })
	Kit.Padding(8).Parent = resFrame
	Kit.List(nil, 2).Parent = resFrame
	for i, id in Resources.Order do
		local def = Resources.Defs[id]
		local row = Kit.Label("", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 22), TextSize = 15, Font = T.Bold, Parent = resFrame })
		row:SetAttribute("Color", def.color)
		resRows[id] = row
	end
end
local function updateResources()
	local d = State.profile
	if not d then
		return
	end
	local cap = State.stats.capacity
	for id, row in resRows do
		local def = Resources.Defs[id]
		local n = d.resources[id] or 0
		row.Visible = n > 0 or def.rarity == "Common" or def.rarity == "Uncommon"
		local full = n >= cap
		row.Text = string.format('<font color="%s">%s</font> %s  <font color="%s">%s</font>', Kit.Hex(def.color), def.icon, def.name,
			if full then "#FF9A9A" else "#FFFFFF", Kit.Fmt(n) .. (if full then " MAX" else ""))
	end
end

-------------------------------------------------------------------------------
-- Mission tracker
-------------------------------------------------------------------------------
local tracker: Frame
local function buildTracker()
	tracker = Kit.Panel({ Name = "Tracker", Position = UDim2.new(0, 12, 0, 150), Size = UDim2.fromOffset(270, 40), AutomaticSize = Enum.AutomaticSize.Y, Parent = root })
	Kit.Padding(10).Parent = tracker
	Kit.List(nil, 4).Parent = tracker
end
local function objLine(text: string, cur: number, goal: number, order: number)
	local done = cur >= goal
	Kit.Label(string.format("%s %s  <b>%s/%s</b>", if done then "✅" else "▫️", text, Kit.Fmt(math.min(cur, goal)), Kit.Fmt(goal)), {
		LayoutOrder = order, TextSize = 14, AutomaticSize = Enum.AutomaticSize.Y, TextColor3 = if done then T.Good else T.Text, Parent = tracker,
	})
end
local function updateTracker()
	local d = State.profile
	if not d then
		return
	end
	Kit.Clear(tracker)
	local order = 0
	local function nextOrder()
		order += 1
		return order
	end
	local m = Missions.Story[d.missions.storyIndex]
	if m then
		Kit.Label("📜 " .. m.name, { LayoutOrder = nextOrder(), Font = T.Title, TextSize = 17, TextColor3 = T.Gold, Parent = tracker })
		if m.level and d.level < m.level then
			Kit.Label("Reach level " .. m.level .. " to continue the story.", { LayoutOrder = nextOrder(), TextSize = 13, TextColor3 = T.Muted, AutomaticSize = Enum.AutomaticSize.Y, Parent = tracker })
		else
			for i, o in m.objectives do
				objLine(o.text, d.missions.storyProgress[i] or 0, o.count, nextOrder())
			end
		end
	else
		Kit.Label("📜 Story complete! Daily and co-op missions keep going.", { LayoutOrder = nextOrder(), TextSize = 14, TextColor3 = T.Gold, AutomaticSize = Enum.AutomaticSize.Y, Parent = tracker })
	end
	local c = State.coop
	local cm = c and Missions.Find(c.id)
	if cm then
		Kit.Label("🤝 Server: " .. cm.name, { LayoutOrder = nextOrder(), Font = T.Title, TextSize = 15, TextColor3 = Color3.fromRGB(150, 255, 210), Parent = tracker })
		local o = cm.objectives[1]
		local bar, fill = Kit.Bar({ LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, 10), Parent = tracker })
		fill.BackgroundColor3 = Color3.fromRGB(150, 255, 210)
		Kit.SetBar(fill, (c.progress[1] or 0) / o.count, false)
		Kit.Label(string.format("%s / %s  (%d helping)", Kit.Fmt(c.progress[1] or 0), Kit.Fmt(o.count), c.contributors or 0), { LayoutOrder = nextOrder(), TextSize = 12, TextColor3 = T.Muted, Parent = tracker })
		local _ = bar
	end
	-- daily summary
	local ready = 0
	for _, e in d.missions.daily do
		local dm = Missions.Find(e.id)
		if dm and not e.claimed then
			local all = true
			for i, o in dm.objectives do
				if (e.progress[i] or 0) < o.count then
					all = false
				end
			end
			if all then
				ready += 1
			end
		end
	end
	if ready > 0 then
		Kit.Label(string.format("🎁 %d daily reward%s ready! (Missions)", ready, if ready > 1 then "s" else ""), { LayoutOrder = nextOrder(), TextSize = 13, Font = T.Bold, TextColor3 = T.Gold, AutomaticSize = Enum.AutomaticSize.Y, Parent = tracker })
	end
end

-------------------------------------------------------------------------------
-- Menu bar
-------------------------------------------------------------------------------
local MENU = {
	{ "Inventory", "🎒", "Bag" }, { "Craft", "🔨", "Craft" }, { "Equipment", "🧤", "Gear" }, { "Machines", "🛠️", "Machines" },
	{ "Map", "🗺️", "Map" }, { "Missions", "📜", "Missions" }, { "Journal", "📖", "Journal" }, { "Leaderboard", "🏆", "Ranks" }, { "Settings", "⚙️", "Settings" },
}
local menuButtons: { [string]: TextButton } = {}
local function buildMenu()
	local bar = Kit.Panel({ Name = "Menu", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(#MENU * 66 + 12, 76), Parent = root })
	Kit.Padding(6).Parent = bar
	Kit.List(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center).Parent = bar
	for i, m in MENU do
		local b = Kit.Button("", T.PanelLight, function()
			if HUD.OnMenu then
				(HUD.OnMenu :: (string) -> ())(m[1])
			end
		end, { LayoutOrder = i, Size = UDim2.fromOffset(60, 64) })
		b:FindFirstChildOfClass("UIGradient"):Destroy()
		Kit.Stroke(T.Stroke, 1, 0.6).Parent = b
		Kit.Label(m[2], { Size = UDim2.new(1, 0, 0, 36), Position = UDim2.fromOffset(0, 4), TextSize = 28, TextXAlignment = Enum.TextXAlignment.Center, Font = T.Title, Parent = b })
		Kit.Label(m[3], { Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 42), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, Font = T.Bold, TextColor3 = T.Muted, Parent = b })
		menuButtons[m[1]] = b
	end
end
function HUD.MenuButton(name: string): TextButton?
	return menuButtons[name]
end

-------------------------------------------------------------------------------
-- Notifications
-------------------------------------------------------------------------------
local toastHolder: Frame
local announceHolder: Frame
local banner: Frame
local bannerTitle: TextLabel
local bannerSub: TextLabel

local function buildNotifications()
	toastHolder = Kit.New("Frame", { Name = "Toasts", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -96), Size = UDim2.fromOffset(330, 300), Parent = root })
	local l = Kit.List(nil, 6, Enum.HorizontalAlignment.Right)
	l.VerticalAlignment = Enum.VerticalAlignment.Bottom
	l.Parent = toastHolder
	announceHolder = Kit.New("Frame", { Name = "Announcements", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 176), Size = UDim2.fromOffset(640, 200), Parent = root })
	Kit.List(nil, 4, Enum.HorizontalAlignment.Center).Parent = announceHolder
	banner = Kit.New("Frame", { Name = "Banner", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.38), Size = UDim2.fromOffset(800, 120), Visible = false, Parent = root })
	bannerTitle = Kit.Label("", { Size = UDim2.new(1, 0, 0, 64), TextXAlignment = Enum.TextXAlignment.Center, Font = T.Title, TextSize = 56, TextStrokeTransparency = 0.3, Parent = banner })
	bannerSub = Kit.Label("", { Position = UDim2.fromOffset(0, 66), Size = UDim2.new(1, 0, 0, 50), TextXAlignment = Enum.TextXAlignment.Center, Font = T.Bold, TextSize = 20, TextStrokeTransparency = 0.5, Parent = banner })
end

function HUD.Toast(text: string, color: Color3?)
	local t = Kit.Panel({ Size = UDim2.fromOffset(330, 34), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 0.2, Parent = toastHolder })
	Kit.Padding(8).Parent = t
	local lbl = Kit.Label(text, { Size = UDim2.new(1, 0, 0, 18), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 15, Font = T.Bold, TextColor3 = color or T.Text, Parent = t })
	Kit.Pop(t, 0.3)
	task.delay(4.5, function()
		TweenService:Create(t, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(lbl, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		task.wait(0.45)
		t:Destroy()
	end)
	local kids = toastHolder:GetChildren()
	if #kids > 7 then
		for _, k in kids do
			if k:IsA("Frame") then
				k:Destroy()
				break
			end
		end
	end
end

function HUD.Announce(text: string, color: Color3?)
	local l = Kit.Label(text, { Size = UDim2.fromOffset(640, 22), AutomaticSize = Enum.AutomaticSize.Y, TextXAlignment = Enum.TextXAlignment.Center, Font = T.Title, TextSize = 19,
		TextColor3 = color or T.Text, TextStrokeTransparency = 0.35, TextStrokeColor3 = Color3.fromRGB(30, 10, 50), Parent = announceHolder })
	local kids = {}
	for _, k in announceHolder:GetChildren() do
		if k:IsA("TextLabel") then
			table.insert(kids, k)
		end
	end
	if #kids > 4 then
		kids[1]:Destroy()
	end
	task.delay(6, function()
		TweenService:Create(l, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.wait(0.65)
		l:Destroy()
	end)
end

local bannerToken = 0
function HUD.Banner(title: string, sub: string?, color: Color3?, duration: number?)
	bannerToken += 1
	local my = bannerToken
	banner.Visible = true
	bannerTitle.Text = title
	bannerTitle.TextColor3 = color or T.Text
	bannerSub.Text = sub or ""
	bannerTitle.TextTransparency, bannerSub.TextTransparency = 0, 0
	bannerTitle.TextStrokeTransparency, bannerSub.TextStrokeTransparency = 0.3, 0.5
	Kit.Pop(banner, 0.5)
	task.delay(duration or 3.5, function()
		if my ~= bannerToken then
			return
		end
		TweenService:Create(bannerTitle, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(bannerSub, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.wait(0.65)
		if my == bannerToken then
			banner.Visible = false
		end
	end)
end

-- floating "+3 ✦" near the resource list
function HUD.Gain(resId: string, amount: number)
	local def = Resources.Defs[resId]
	if not def then
		return
	end
	local row = resRows[resId]
	local pos = if row and row.Visible then row.AbsolutePosition - root.AbsolutePosition else Vector2.new(0, 0)
	local l = Kit.Label(string.format("+%d %s", amount, def.icon), { Position = UDim2.fromOffset(pos.X / uiScale.Scale - 70, pos.Y / uiScale.Scale), Size = UDim2.fromOffset(70, 22),
		TextColor3 = def.color, Font = T.Title, TextSize = 20, TextStrokeTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Right, Parent = root })
	TweenService:Create(l, TweenInfo.new(1.1, Enum.EasingStyle.Quad), { Position = l.Position - UDim2.fromOffset(0, 40), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.2, function()
		l:Destroy()
	end)
	Kit.Sound("gain", 0.9 + math.random() * 0.3)
end

-------------------------------------------------------------------------------
-- Event pill countdown
-------------------------------------------------------------------------------
local function updateEventPill()
	local p = State.Planet()
	local def = p.event ~= "" and Events.Defs[p.event]
	if def then
		meter.event.Visible = true
		local left = math.max(0, math.floor(p.eventEnds - workspace:GetServerTimeNow()))
		meter.eventText.Text = string.format("⚡ %s  -  %d:%02d", def.name, left // 60, left % 60)
		meter.eventText.TextColor3 = def.color:Lerp(Color3.new(1, 1, 1), 0.3)
	else
		meter.event.Visible = false
	end
end

-------------------------------------------------------------------------------
function HUD.Build()
	gui = Kit.New("ScreenGui", { Name = "DWTP_HUD", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui") })
	root = Kit.New("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	uiScale = Kit.New("UIScale", { Parent = root })
	-- the root is sized so that scaled children still fill the screen
	local function fit()
		rescale()
		root.Size = UDim2.fromScale(1 / uiScale.Scale, 1 / uiScale.Scale)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	uiScale:GetPropertyChangedSignal("Scale"):Connect(function()
		root.Size = UDim2.fromScale(1 / uiScale.Scale, 1 / uiScale.Scale)
	end)
	buildMeter()
	buildBadge()
	buildResources()
	buildTracker()
	buildMenu()
	buildNotifications()
	fit()

	State.Changed:Connect(function(what)
		if what == "planet" then
			updateMeter()
		elseif what == "profile" then
			updateBadge()
			updateResources()
			updateTracker()
		elseif what == "coop" then
			updateTracker()
		end
	end)
	player:GetAttributeChangedSignal("SaveStatus"):Connect(updateBadge)
	updateMeter()

	-- countdowns
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc > 0.5 then
			acc = 0
			updateEventPill()
		end
	end)

	-- server pushes -> notifications
	ClientNet.On("Notify", function(text, color)
		HUD.Toast(text, color)
	end)
	ClientNet.On("Announce", function(text, color)
		HUD.Announce(text, color)
	end)
	ClientNet.On("Gain", function(resId, amount)
		HUD.Gain(resId, amount)
	end)
	ClientNet.On("XpGain", function(amount, reason)
		if reason then
			HUD.Toast(string.format("+%d XP  %s", amount, reason), Color3.fromRGB(150, 220, 255))
		end
	end)
	ClientNet.On("LevelUp", function(level)
		HUD.Banner("LEVEL " .. level .. "!", "New recipes and areas may be unlocked.", T.Gold, 3)
		Kit.Sound("level")
	end)
	ClientNet.On("Achievement", function(id)
		for _, a in Progression.Achievements do
			if a.id == id then
				HUD.Banner("🏅 " .. a.name, a.description, T.Gold, 3.5)
				Kit.Sound("level", 1.3)
			end
		end
	end)
	ClientNet.On("Discovery", function(id)
		for _, dsc in Progression.Discoveries do
			if dsc.id == id then
				HUD.Banner("✨ DISCOVERED: " .. dsc.name, dsc.lore, Color3.fromRGB(200, 240, 255), 6)
				Kit.Sound("level", 1.6)
			end
		end
	end)
	ClientNet.On("ZoneFirst", function(zoneId)
		local World = require(Shared.Config.World)
		local z = World.ZoneById[zoneId]
		if z then
			HUD.Banner(z.name, z.blurb, z.color, 4)
		end
	end)
	ClientNet.On("MissionComplete", function(_, name)
		HUD.Banner("MISSION COMPLETE", name, T.Good, 3)
		Kit.Sound("level", 1.15)
	end)
	ClientNet.On("StateChanged", function(index, rising)
		local def = Planet.States[index]
		if def and rising then
			HUD.Banner(FACES[index] .. " " .. string.upper(def.name), def.flavor, def.color, 4)
		end
	end)
	ClientNet.On("EventStarted", function(id)
		local def = Events.Defs[id]
		if def then
			HUD.Banner(def.name, def.hint, def.color, 5)
		end
	end)
	ClientNet.On("Ascended", function(rank)
		local r = Progression.LucidRanks[rank]
		HUD.Banner("LUCID RANK " .. rank, r.name .. ": " .. r.description, Color3.fromRGB(255, 160, 255), 6)
	end)
end

return HUD

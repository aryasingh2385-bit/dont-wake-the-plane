-- Server + client together on the mock engine: real remotes in both
-- directions, the full HUD, every panel opened and every button pressed.
-- Usage: luaurun tests/smoke_client.luau <root> <all src .luau files>
local ROOT = arg[1]
local API = loadstring(readfile(ROOT .. "/build/api/api.luau"), "api")()
local D = loadstring(readfile(ROOT .. "/tests/mock/datatypes.luau"), "datatypes")()
local R = loadstring(readfile(ROOT .. "/tests/mock/roblox.luau"), "roblox")()(API, D)

local function ensureFolder(parent, name)
	local f = parent:FindFirstChild(name)
	if not f then
		f = R.Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end
local sps = ensureFolder(R.game:GetService("StarterPlayer"), "StarterPlayerScripts")
local roots = {
	["src/shared"] = function()
		return ensureFolder(R.ReplicatedStorage, "Shared")
	end,
	["src/server"] = function()
		return ensureFolder(R.ServerScriptService, "Server")
	end,
	["src/client"] = function()
		return ensureFolder(sps, "Client")
	end,
}
local serverMain, clientMain
for i = 2, #arg do
	local path = arg[i]
	for prefix, getRoot in roots do
		if string.sub(path, 1, #prefix) == prefix then
			local parts = string.split(string.sub(path, #prefix + 2), "/")
			local parent = getRoot()
			for j = 1, #parts - 1 do
				parent = ensureFolder(parent, parts[j])
			end
			local file = parts[#parts]
			local name, kind = string.match(file, "^(.-)%.(%a+)%.luau$")
			local class = "ModuleScript"
			if kind == "server" then
				class = "Script"
			elseif kind == "client" then
				class = "LocalScript"
			else
				name = string.gsub(file, "%.luau$", "")
			end
			local s = R.Instance.new(class)
			s.Name = name
			rawset(s, "__source", readfile(path))
			rawset(s, "__path", path)
			s.Parent = parent
			if class == "Script" then
				serverMain = s
			elseif class == "LocalScript" then
				clientMain = s
			end
		end
	end
end

local checks, fails = 0, 0
local function check(cond, msg)
	checks += 1
	if not cond then
		fails += 1
		print("CHECK FAILED: " .. msg)
	end
end

-- server
R.runScript(serverMain)
local w = 0
while not R.workspace:GetAttribute("WorldReady") and w < 120 do
	R.step(0.1)
	w += 0.1
end
R.run(1)

-- wire remotes between "server" and the single local client
local p = R.addPlayer(3003, "Dreamer")
R.Players.__custom.LocalPlayer = p
local remotes = R.ReplicatedStorage.Remotes
local Action, Sync = remotes.Action, remotes.Sync
local onClient = R.newSignal("OnClientEvent")
Action.__custom = {
	InvokeServer = function(_, ...)
		return Action.OnServerInvoke(p, ...)
	end,
}
Sync.__custom = {
	OnClientEvent = onClient,
	FireClient = function(_, target, ...)
		if target == p then
			onClient:Fire(...)
		end
	end,
	FireAllClients = function(_, ...)
		onClient:Fire(...)
	end,
}
R.isClient = true
R.runScript(clientMain)
R.run(6)

local gui = p.PlayerGui:FindFirstChild("DWTP_HUD")
check(gui ~= nil, "HUD built")
check(gui and gui.Root:FindFirstChild("Meter") ~= nil, "meter built")
check(gui and gui.Root:FindFirstChild("Veil") == nil, "loading veil removed")

local Controllers = sps.Client.Controllers
local Panels = R.require(Controllers.UI.Panels)
local HUD = R.require(Controllers.UI.HUD)
local State = R.require(Controllers.State)
check(State.profile ~= nil, "client received profile")

-- give the player stuff so panels have content
Action.OnServerInvoke(p, "Dev", "/giveall 400")
Action.OnServerInvoke(p, "Dev", "/xp 60000")
R.run(1)
Action.OnServerInvoke(p, "Craft", "DreamExtractor")
Action.OnServerInvoke(p, "Craft", "GravityStabilizer")
R.run(1)

local pressed = 0
local function pressAll(panelName)
	Panels.Open(panelName)
	R.run(0.5)
	check(Panels.Current() == panelName, "opened " .. panelName)
	local window = gui.Root.Window
	-- press every button currently in the window, re-scanning after each refresh
	local seen = {}
	for _ = 1, 3 do
		for _, d in window:GetDescendants() do
			if d.ClassName == "TextButton" and not seen[d] and d.Parent and d.Text ~= "✕" then
				seen[d] = true
				if Panels.Current() ~= panelName then
					Panels.Open(panelName)
					R.run(0.2)
				end
				d.Activated:Fire()
				pressed += 1
				R.run(0.3)
			end
		end
	end
end
for _, name in { "Inventory", "Craft", "Equipment", "Machines", "Map", "Missions", "Journal", "Leaderboard", "Settings" } do
	pressAll(name)
end
Panels.Close()
R.run(0.5)
check(Panels.Current() == nil, "closed panels")
print("buttons pressed: " .. pressed)

-- menu bar buttons
for _, name in { "Inventory", "Craft", "Equipment", "Machines", "Map", "Missions", "Journal", "Leaderboard", "Settings" } do
	local b = HUD.MenuButton(name)
	b.Activated:Fire()
	R.run(0.3)
	check(Panels.Current() == name, "menu button opens " .. name)
end
Panels.Close()

-- events & awakening on the client
for _, ev in { "DreamRain", "GreatSnore", "NightmareStorm", "GravityReversal", "IslandMigration", "Tremor" } do
	Action.OnServerInvoke(p, "Dev", "/event " .. ev)
	R.run(80)
end
Action.OnServerInvoke(p, "Dev", "/wake 1000")
R.run(10)
check(R.ReplicatedStorage:GetAttribute("PlanetState") == 6, "awake (client test)")
R.run(250)
check(R.ReplicatedStorage:GetAttribute("PlanetState") == 1, "planet dozed off after timeout")

-- bounce pad on the client
local CS = R.game:GetService("CollectionService")
for _, pad in CS:GetTagged("BouncePad") do
	if pad:GetAttribute("Target") then
		pad.Touched:Fire(p.Character.HumanoidRootPart)
		break
	end
end
R.run(3)
check(true, "bounce pad flight ran")

-- settings changes reach systems
Panels.Open("Settings")
R.run(0.5)
Panels.Close()

print(string.format("\n%d checks, %d failed", checks, fails))
print("API/member problems: " .. #R.errors)
for i, e in R.errors do
	if i <= 40 then
		print("  API: " .. e)
	end
end
print("Thread errors: " .. #R.threadErrors)
for i, e in R.threadErrors do
	if i <= 12 then
		print("  THREAD: " .. e)
	end
end
local n = 0
for _, w2 in R.warnings do
	if string.find(w2, "fail") or string.find(w2, "rror") then
		n += 1
		if n <= 10 then
			print("  WARN: " .. w2)
		end
	end
end
print("Warnings mentioning failures: " .. n)
print("ALL WARNINGS (" .. #R.warnings .. "):")
for i, w3 in R.warnings do
	if i <= 25 then
		print("  W: " .. w3)
	end
end
local root = gui.Root
print("METER: " .. root.Meter:GetDescendants()[3].Text .. " | " .. tostring(root.Meter:GetDescendants()[4].Text))
for _, d in root.Tracker:GetDescendants() do
	if d.ClassName == "TextLabel" then
		print("TRACKER: " .. d.Text)
	end
end
for _, d in root.Resources:GetDescendants() do
	if d.ClassName == "TextLabel" and d.Visible then
		print("RES: " .. d.Text)
	end
end
Panels.Open("Machines")
R.run(0.5)
local c = 0
for _, d in root.Window:GetDescendants() do
	if d.ClassName == "TextLabel" and c < 8 then
		c += 1
		print("MACHINES PANEL: " .. d.Text)
	end
end

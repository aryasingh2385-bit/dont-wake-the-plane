--!strict
-- DON'T WAKE THE PLANET - client bootstrap.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
local Controllers = script.Parent:WaitForChild("Controllers")

ReplicatedStorage:WaitForChild("Shared")
ReplicatedStorage:WaitForChild("Remotes")

local State = require(Controllers.State)
local HUD = require(Controllers.UI.HUD)
local Panels = require(Controllers.UI.Panels)
local PlanetFX = require(Controllers.PlanetFX)
local Movement = require(Controllers.Movement)
local Audio = require(Controllers.Audio)
local Kit = require(Controllers.UI.Kit)

-- Hide the default backpack; this game has its own inventory.
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

HUD.Build()
Panels.Build()

-- loading veil while the world finishes generating
local veil = Kit.New("Frame", { BackgroundColor3 = Color3.fromRGB(30, 20, 55), Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = HUD.Gui() })
local veilText = Kit.Label("shhh... the planet is sleeping.\nloading the dream...", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Font = Kit.Theme.Title, TextSize = 30, ZIndex = 51, Parent = veil })
task.spawn(function()
	local t0 = os.clock()
	while not workspace:GetAttribute("WorldReady") and os.clock() - t0 < 45 do
		task.wait(0.25)
	end
	while not player:GetAttribute("DataLoaded") and os.clock() - t0 < 60 do
		task.wait(0.25)
	end
	local TweenService = game:GetService("TweenService")
	TweenService:Create(veil, TweenInfo.new(1.2), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(veilText, TweenInfo.new(1.2), { TextTransparency = 1 }):Play()
	task.wait(1.3)
	veil:Destroy()
	HUD.Banner("DON'T WAKE THE PLANET", "Everything you do makes it stir. Shhh...", Color3.fromRGB(255, 200, 250), 5)
end)

-- settings -> systems
local function applySettings(s: any)
	PlanetFX.ApplySettings(s)
	HUD.SetUserScale(s.uiScale or 1)
	Audio.Apply(s)
end
Panels.OnSettingsChanged = applySettings
local appliedOnce = false
State.Changed:Connect(function(what)
	if what == "profile" and State.profile and not appliedOnce then
		appliedOnce = true
		applySettings(State.profile.settings)
	end
end)

task.spawn(function()
	workspace:WaitForChild("Planet", 60)
	PlanetFX.Start()
	Movement.Start()
	Audio.Start()
end)

-- request initial state once the server has our data
task.spawn(function()
	while not player:GetAttribute("DataLoaded") do
		task.wait(0.3)
	end
	State.Request()
end)

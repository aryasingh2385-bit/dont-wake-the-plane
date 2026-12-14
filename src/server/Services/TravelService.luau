--!strict
-- Dream Portals (server-validated teleports with level / Lucid requirements)
-- and the Dream Workbench prompt that opens the crafting menu.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local TravelService = {}
local S: any

local portals: { [string]: Model } = {}

function TravelService.Init(services)
	S = services
end

local function travel(player: Player, from: Model)
	local data = S.Data.Get(player)
	local char = player.Character
	if not data or not char then
		return
	end
	if not S.Net.Cooldown(player, "portal", 2.5) then
		return
	end
	local reqLevel = from:GetAttribute("ReqLevel") :: number
	local reqLucid = from:GetAttribute("ReqLucid") :: number
	if data.lucidRank < reqLucid then
		S.Net.Send(player, "Notify", "This portal only opens for Lucid Rank " .. reqLucid .. "+ dreamers.", Color3.fromRGB(255, 160, 255))
		return
	end
	if data.level < reqLevel and data.lucidRank == 0 then
		S.Net.Send(player, "Notify", "This portal needs level " .. reqLevel .. ".", Color3.fromRGB(255, 200, 150))
		return
	end
	local dest = portals[from:GetAttribute("Dest") :: string]
	if not dest then
		return
	end
	local exit = dest:GetAttribute("Exit") :: Vector3
	S.Net.Send(player, "Fx", "Portal")
	local dir = (exit - dest:GetPivot().Position) * Vector3.new(1, 0, 1)
	char:PivotTo(if dir.Magnitude > 0.1 then CFrame.lookAt(exit, exit + dir) else CFrame.new(exit))
end

function TravelService.Start()
	for _, p in CollectionService:GetTagged("DreamPortal") do
		local m = p :: Model
		portals[m:GetAttribute("PortalId") :: string] = m
	end
	for _, m in portals do
		local field = m.PrimaryPart :: BasePart
		field.Touched:Connect(function(hit)
			local player = hit.Parent and Players:GetPlayerFromCharacter(hit.Parent)
			local hrp = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if player and hrp and (hrp.Position - field.Position).Magnitude < 14 then
				travel(player, m)
			end
		end)
	end
	-- Workbench prompts open the crafting UI
	for _, bench in CollectionService:GetTagged("Workbench") do
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Craft"
		prompt.ObjectText = "Dream Workbench"
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = bench
		prompt.Triggered:Connect(function(player)
			S.Net.Send(player, "OpenPanel", "Craft")
		end)
	end
end

return TravelService

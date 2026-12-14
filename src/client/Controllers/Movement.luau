--!strict
-- Local movement & physics features. The character's physics is owned by the
-- client in Roblox, so launches and abilities are applied here, triggered by
-- tagged world objects or server Fx pushes.
--  * Cloud pads / mushroom caps (guided ballistic arcs to a target)
--  * Grumble Geysers, Great Snore inhale pull + exhale launch, grumpy bumps
--  * Lucid abilities: Dream Walk (double jump), Dream Glide
--  * Level gates and Lucid-only Dream Platforms (local collision)
--  * Gravity Stabilizers (local gravity override)
--  * Owner-only / others-only machine prompts

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClientNet = require(script.Parent.ClientNet)
local PlanetFX = require(script.Parent.PlanetFX)
local Kit = require(script.Parent.UI.Kit)

local Movement = {}
local player = Players.LocalPlayer

local function hrpAndHum(): (BasePart?, Humanoid?)
	local c = player.Character
	if not c then
		return nil, nil
	end
	return c:FindFirstChild("HumanoidRootPart") :: BasePart?, c:FindFirstChildOfClass("Humanoid")
end

-------------------------------------------------------------------------------
-- Guided flight along a parabola (reliable regardless of humanoid air control)
-------------------------------------------------------------------------------
local flightConn: RBXScriptConnection? = nil
local function endFlight()
	if flightConn then
		flightConn:Disconnect()
		flightConn = nil
	end
	local hrp = hrpAndHum()
	local lv = hrp and hrp:FindFirstChild("DreamFlight")
	if lv then
		lv:Destroy()
	end
	local att = hrp and hrp:FindFirstChild("DreamFlightAtt")
	if att then
		att:Destroy()
	end
end

function Movement.LaunchTo(target: Vector3, extraApex: number?)
	local hrp, hum = hrpAndHum()
	if not hrp or not hum then
		return
	end
	endFlight()
	local g = math.max(workspace.Gravity, 20)
	local start = hrp.Position
	local apex = math.max(start.Y, target.Y) + (extraApex or 22)
	local vy = math.sqrt(2 * g * (apex - start.Y))
	local tUp = vy / g
	local tDown = math.sqrt(2 * math.max(0.1, apex - target.Y) / g)
	local total = tUp + tDown
	local flat = (target - start) * Vector3.new(1, 0, 1)
	local vxz = flat / total
	local att = Instance.new("Attachment")
	att.Name = "DreamFlightAtt"
	att.Parent = hrp
	local lv = Instance.new("LinearVelocity")
	lv.Name = "DreamFlight"
	lv.Attachment0 = att
	lv.MaxForce = math.huge
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = vxz + Vector3.new(0, vy, 0)
	lv.Parent = hrp
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
	local elapsed = 0
	Kit.Sound("open", 1.2, 0.8)
	PlanetFX.Burst(start, Color3.fromRGB(220, 240, 255), 16, 12)
	flightConn = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= total * 0.98 or not lv.Parent then
			endFlight()
			hrp.AssemblyLinearVelocity = vxz * 0.3 + Vector3.new(0, -g * tDown * 0.5, 0)
			return
		end
		lv.VectorVelocity = vxz + Vector3.new(0, vy - g * elapsed, 0)
	end)
end

function Movement.Pop(power: number, push: Vector3?)
	local hrp, hum = hrpAndHum()
	if not hrp or not hum then
		return
	end
	endFlight()
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
	hrp.AssemblyLinearVelocity = Vector3.new(0, power, 0) + (push or Vector3.zero)
end

-------------------------------------------------------------------------------
-- Bounce pads
-------------------------------------------------------------------------------
local lastPad = 0
local function hookPad(pad: Instance)
	if not pad:IsA("BasePart") then
		return
	end
	pad.Touched:Connect(function(hit)
		local c = player.Character
		if not c or not hit:IsDescendantOf(c) or os.clock() - lastPad < 1 then
			return
		end
		lastPad = os.clock()
		local target = pad:GetAttribute("Target")
		if typeof(target) == "Vector3" then
			Movement.LaunchTo(target + Vector3.new(0, 3, 0))
		else
			local power = pad:GetAttribute("Power")
			Movement.Pop(if type(power) == "number" then power else 100)
			Kit.Sound("open", 1.5, 0.6)
		end
	end)
end

-------------------------------------------------------------------------------
-- Lucid abilities
-------------------------------------------------------------------------------
local usedDouble = false
local function lucid(): number
	return (player:GetAttribute("LucidRank") :: number?) or 0
end

local function setupAbilities()
	UserInputService.JumpRequest:Connect(function()
		local hrp, hum = hrpAndHum()
		if not hrp or not hum or lucid() < 2 or usedDouble then
			return
		end
		local st = hum:GetState()
		if st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping then
			if hrp.AssemblyLinearVelocity.Y < hum.JumpPower * 0.6 then
				usedDouble = true
				hrp.AssemblyLinearVelocity = Vector3.new(hrp.AssemblyLinearVelocity.X, hum.JumpPower * 1.05, hrp.AssemblyLinearVelocity.Z)
				PlanetFX.Burst(hrp.Position - Vector3.new(0, 2.5, 0), Color3.fromRGB(255, 180, 255), 12, 8)
				Kit.Sound("click", 0.8)
			end
		end
	end)
	RunService.Heartbeat:Connect(function()
		local hrp, hum = hrpAndHum()
		if not hrp or not hum then
			return
		end
		local st = hum:GetState()
		if st == Enum.HumanoidStateType.Landed or st == Enum.HumanoidStateType.Running then
			usedDouble = false
		end
		-- Dream Glide: hold jump while falling
		if lucid() >= 4 and st == Enum.HumanoidStateType.Freefall and not flightConn then
			local holding = UserInputService:IsKeyDown(Enum.KeyCode.Space) or hum.Jump
			local v = hrp.AssemblyLinearVelocity
			if holding and v.Y < -12 then
				hrp.AssemblyLinearVelocity = Vector3.new(v.X, -12, v.Z)
			end
		end
	end)
end

-------------------------------------------------------------------------------
-- Gates, Dream Platforms, machine prompts
-------------------------------------------------------------------------------
local function refreshGates()
	local level = (player:GetAttribute("Level") :: number?) or 1
	for _, g in CollectionService:GetTagged("LevelGate") do
		local part = g :: BasePart
		local req = (part:GetAttribute("ReqLevel") :: number?) or 1
		local open = level >= req or lucid() > 0
		part.CanCollide = not open
		part.Transparency = if open then 0.85 else 0.2
	end
	local seeDream = lucid() >= 1
	for _, p in CollectionService:GetTagged("DreamPlatform") do
		local part = p :: BasePart
		part.CanCollide = seeDream
		part.Transparency = if seeDream then 0.25 else 1
	end
end

local function filterPrompt(p: Instance)
	if not p:IsA("ProximityPrompt") then
		return
	end
	local owner = p:GetAttribute("OwnerUserId")
	if owner == nil then
		return
	end
	if p:GetAttribute("OwnerOnly") then
		p.Enabled = owner == player.UserId
	elseif p:GetAttribute("OthersOnly") then
		p.Enabled = owner ~= player.UserId
	end
end

-------------------------------------------------------------------------------
function Movement.Start()
	for _, pad in CollectionService:GetTagged("BouncePad") do
		hookPad(pad)
	end
	CollectionService:GetInstanceAddedSignal("BouncePad"):Connect(hookPad)
	setupAbilities()

	refreshGates()
	player:GetAttributeChangedSignal("Level"):Connect(refreshGates)
	player:GetAttributeChangedSignal("LucidRank"):Connect(refreshGates)
	CollectionService:GetInstanceAddedSignal("DreamPlatform"):Connect(refreshGates)

	local machines = workspace:WaitForChild("Machines", 30)
	if machines then
		for _, d in machines:GetDescendants() do
			filterPrompt(d)
		end
		machines.DescendantAdded:Connect(function(d)
			task.defer(filterPrompt, d)
		end)
	end

	ClientNet.On("Fx", function(kind: string, a: any, b: any)
		local hrp = hrpAndHum()
		if not hrp then
			return
		end
		if kind == "Geyser" then
			if (hrp.Position - a).Magnitude < 14 then
				Movement.Pop(b or 160)
			end
		elseif kind == "Bump" then
			local away = (hrp.Position - a) * Vector3.new(1, 0, 1)
			if away.Magnitude > 0.1 then
				Movement.Pop(35, away.Unit * 45)
			end
		elseif kind == "SnoreExhale" then
			local dist = (hrp.Position - a).Magnitude
			if dist < 95 then
				Movement.LaunchTo(b + Vector3.new(math.random(-6, 6), 5, math.random(-6, 6)), 40)
			elseif dist < 240 then
				Movement.Pop(80, (hrp.Position - a).Unit * 40)
			end
		elseif kind == "SnoreInhale" then
			-- pull towards the crater for the inhale duration
			local untilT = os.clock() + (b or 15)
			local conn: RBXScriptConnection
			conn = RunService.Heartbeat:Connect(function(dt)
				local h = hrpAndHum()
				if os.clock() > untilT or not h then
					conn:Disconnect()
					return
				end
				local to = (a - h.Position) * Vector3.new(1, 0, 1)
				if to.Magnitude < 230 and to.Magnitude > 8 and not PlanetFX.GravityLocked then
					h.AssemblyLinearVelocity += to.Unit * dt * 28
				end
			end)
		end
	end)

	-- Gravity Stabilizers keep nearby players at normal gravity
	task.spawn(function()
		while true do
			task.wait(0.3)
			local hrp = hrpAndHum()
			local inside = false
			if hrp then
				for _, m in CollectionService:GetTagged("Stabilizer") do
					local model = m :: Model
					local r = (model:GetAttribute("StabilizerRadius") :: number?) or 45
					if (model:GetPivot().Position - hrp.Position).Magnitude <= r then
						inside = true
						break
					end
				end
			end
			local serverG = (ReplicatedStorage:GetAttribute("Gravity") :: number?) or 196.2
			if inside and serverG < 196.2 then
				if not PlanetFX.GravityLocked then
					PlanetFX.GravityLocked = true
				end
				workspace.Gravity = 196.2
			elseif PlanetFX.GravityLocked then
				PlanetFX.GravityLocked = false
				workspace.Gravity = serverG
			end
		end
	end)

	player.CharacterAdded:Connect(function()
		endFlight()
		usedDouble = false
		task.wait(1)
		refreshGates()
	end)
end

return Movement

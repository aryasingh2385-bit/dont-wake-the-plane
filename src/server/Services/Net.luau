--!strict
-- Networking: one RemoteFunction for client requests ("Action") and one
-- RemoteEvent for server pushes ("Sync"). Every client request passes through
-- type validation and a per-player, per-action token-bucket rate limiter.
-- Handlers only ever receive validated arguments.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = {}

type Schema = { [number]: string } -- list of expected Luau types, "?" suffix = optional
type Handler = (player: Player, ...any) -> any

local handlers: { [string]: { fn: Handler, schema: Schema, rate: number, burst: number } } = {}
local buckets: { [Player]: { [string]: { tokens: number, last: number } } } = {}
local strikes: { [Player]: number } = {}

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local actionRF = Instance.new("RemoteFunction")
actionRF.Name = "Action"
actionRF.Parent = remotes
local syncRE = Instance.new("RemoteEvent")
syncRE.Name = "Sync"
syncRE.Parent = remotes

local MAX_STRING = 64

local function validate(schema: Schema, args: { any }, n: number): boolean
	if n > #schema then
		return false
	end
	for i, expected in schema do
		local v = args[i]
		local optional = string.sub(expected, -1) == "?"
		local t = if optional then string.sub(expected, 1, -2) else expected
		if v == nil then
			if not optional then
				return false
			end
		elseif typeof(v) ~= t then
			return false
		elseif t == "string" and (#v > MAX_STRING or not utf8.len(v)) then
			return false
		elseif t == "number" and (v ~= v or v == math.huge or v == -math.huge) then
			return false
		elseif t == "table" then
			-- tables are only allowed shallow, small, with string keys and primitive values
			local count = 0
			for k, val in v do
				count += 1
				if count > 16 or type(k) ~= "string" or #k > 24 then
					return false
				end
				local vt = type(val)
				if vt ~= "number" and vt ~= "boolean" and vt ~= "string" then
					return false
				end
				if vt == "number" and (val ~= val or math.abs(val) == math.huge) then
					return false
				end
				if vt == "string" and #val > MAX_STRING then
					return false
				end
			end
		end
	end
	return true
end

local function allow(player: Player, action: string, rate: number, burst: number): boolean
	local pb = buckets[player]
	if not pb then
		pb = {}
		buckets[player] = pb
	end
	local b = pb[action]
	local now = os.clock()
	if not b then
		b = { tokens = burst, last = now }
		pb[action] = b
	end
	b.tokens = math.min(burst, b.tokens + (now - b.last) * rate)
	b.last = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

-- Register a client-callable action.
-- rate = requests per second refilled, burst = bucket size.
function Net.Handle(action: string, schema: Schema, fn: Handler, rate: number?, burst: number?)
	handlers[action] = { fn = fn, schema = schema, rate = rate or 2, burst = burst or 4 }
end

function Net.Send(player: Player, kind: string, ...: any)
	if player.Parent == Players then
		syncRE:FireClient(player, kind, ...)
	end
end

function Net.SendAll(kind: string, ...: any)
	syncRE:FireAllClients(kind, ...)
end

function Net.Init()
	remotes.Parent = ReplicatedStorage
	actionRF.OnServerInvoke = function(player: Player, action: any, ...: any)
		if type(action) ~= "string" then
			return { ok = false, err = "bad request" }
		end
		local h = handlers[action]
		if not h then
			return { ok = false, err = "unknown action" }
		end
		local n = select("#", ...)
		local args = { ... }
		if not validate(h.schema, args, n) then
			strikes[player] = (strikes[player] or 0) + 1
			if strikes[player] > 40 then
				player:Kick("Too many invalid requests.")
			end
			return { ok = false, err = "invalid arguments" }
		end
		if not allow(player, action, h.rate, h.burst) then
			return { ok = false, err = "slow down!" }
		end
		local ok, result = pcall(h.fn, player, table.unpack(args, 1, n))
		if not ok then
			warn("[Net] handler error", action, result)
			return { ok = false, err = "server error" }
		end
		if type(result) ~= "table" then
			return { ok = result ~= false }
		end
		return result
	end
	Players.PlayerRemoving:Connect(function(p)
		buckets[p] = nil
		strikes[p] = nil
	end)
end

-- Generic per-player cooldown helper used by prompt handlers.
local cooldowns: { [Player]: { [string]: number } } = {}
function Net.Cooldown(player: Player, key: string, seconds: number): boolean
	local c = cooldowns[player]
	if not c then
		c = {}
		cooldowns[player] = c
	end
	local now = os.clock()
	if (c[key] or 0) > now then
		return false
	end
	c[key] = now + seconds
	return true
end
Players.PlayerRemoving:Connect(function(p)
	cooldowns[p] = nil
end)

return Net

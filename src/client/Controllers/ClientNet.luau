--!strict
-- Client side of networking: Action() calls the server, On() subscribes to pushes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local actionRF = remotes:WaitForChild("Action") :: RemoteFunction
local syncRE = remotes:WaitForChild("Sync") :: RemoteEvent

local ClientNet = {}
local listeners: { [string]: { (...any) -> () } } = {}

function ClientNet.Action(name: string, ...: any): any
	local args = table.pack(...)
	local ok, res = pcall(function()
		return actionRF:InvokeServer(name, table.unpack(args, 1, args.n))
	end)
	if not ok then
		return { ok = false, err = "Connection hiccup, try again." }
	end
	if type(res) ~= "table" then
		return { ok = res ~= false }
	end
	return res
end

function ClientNet.On(kind: string, fn: (...any) -> ())
	listeners[kind] = listeners[kind] or {}
	table.insert(listeners[kind], fn)
end

syncRE.OnClientEvent:Connect(function(kind: string, ...)
	local list = listeners[kind]
	if list then
		for _, fn in list do
			task.spawn(fn, ...)
		end
	end
end)

return ClientNet

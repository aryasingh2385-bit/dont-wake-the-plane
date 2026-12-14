--!strict
-- Resources, crafting and equipment. All costs are checked and deducted here,
-- on the server, atomically.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Resources = require(Shared.Config.Resources)
local Equipment = require(Shared.Config.Equipment)
local Machines = require(Shared.Config.Machines)
local Economy = require(Shared.Logic.Economy)

local InventoryService = {}
local S: any

function InventoryService.Init(services)
	S = services
end

-- Adds a resource, respecting backpack capacity. Returns amount added.
function InventoryService.Give(player: Player, resId: string, amount: number, source: string?): number
	local data = S.Data.Get(player)
	if not data or not Resources.Defs[resId] then
		return 0
	end
	local cap = S.Players.Stats(player).capacity
	local added = Economy.Add(data.resources, resId, amount, cap)
	if added > 0 then
		S.Net.Send(player, "Gain", resId, added, source)
		S.Missions.Track(player, "collect", resId, added)
		S.Data.Changed(player)
	elseif amount > 0 then
		S.Net.Send(player, "Notify", Resources.Defs[resId].name .. " is full! Craft a bigger Pack.", Color3.fromRGB(255, 180, 120))
	end
	return added
end

function InventoryService.GiveBundle(player: Player, bundle: { [string]: number }?, source: string?)
	if not bundle then
		return
	end
	for res, n in bundle do
		InventoryService.Give(player, res, n, source)
	end
end

function InventoryService.Spend(player: Player, cost: { [string]: number }): boolean
	local data = S.Data.Get(player)
	if not data then
		return false
	end
	if Economy.Deduct(data.resources, cost) then
		S.Data.Changed(player)
		return true
	end
	return false
end

local function craft(player: Player, id: string)
	local data = S.Data.Get(player)
	if not data then
		return { ok = false, err = "Data not loaded" }
	end
	local item = Equipment.Items[id]
	local mach = Machines.Defs[id]
	if not item and not mach then
		return { ok = false, err = "Unknown recipe" }
	end
	local reqLevel = if item then item.level else (mach :: any).level
	if data.level < reqLevel then
		return { ok = false, err = "Requires level " .. reqLevel }
	end
	if item then
		if data.equipment.owned[id] then
			return { ok = false, err = "Already owned" }
		end
		if not InventoryService.Spend(player, item.cost) then
			return { ok = false, err = "Not enough resources" }
		end
		data.equipment.owned[id] = true
		-- auto-equip if it's an upgrade over what's in the slot
		local cur = data.equipment.equipped[item.slot]
		local curDef = cur and Equipment.Items[cur]
		if not curDef or curDef.tier < item.tier then
			data.equipment.equipped[item.slot] = id
			S.Players.ApplyStats(player)
		end
		S.Net.SendAll("Announce", player.DisplayName .. " crafted " .. item.name, Color3.fromRGB(200, 230, 255))
	else
		local m = mach :: any
		if #data.machines >= Machines.MaxOwned then
			return { ok = false, err = "Machine storage full (" .. Machines.MaxOwned .. ")" }
		end
		if not InventoryService.Spend(player, m.cost) then
			return { ok = false, err = "Not enough resources" }
		end
		local uid = data.nextMachineId
		data.nextMachineId += 1
		local colorIdx = table.find(Machines.Order, id) or 1
		table.insert(data.machines, { uid = uid, kind = id, level = 1, color = colorIdx, name = "", socket = nil })
		S.Net.SendAll("Announce", player.DisplayName .. " built a " .. m.name .. "!", m.color)
	end
	S.Progression.Stat(player, "crafted", 1)
	S.Progression.AddXp(player, 25 + reqLevel * 10, "Crafting")
	S.Missions.Track(player, "craft", id, 1)
	S.Wake.Add(3, player)
	S.Data.Changed(player)
	return { ok = true }
end

local function equip(player: Player, id: string)
	local data = S.Data.Get(player)
	local item = Equipment.Items[id]
	if not data or not item or not data.equipment.owned[id] then
		return { ok = false, err = "You don't own that" }
	end
	data.equipment.equipped[item.slot] = id
	S.Players.ApplyStats(player)
	S.Data.Changed(player)
	return { ok = true }
end

local function unequip(player: Player, slot: string)
	local data = S.Data.Get(player)
	if not data or not table.find(Equipment.Slots, slot) then
		return { ok = false }
	end
	if Equipment.Defaults[slot] then
		data.equipment.equipped[slot] = Equipment.Defaults[slot]
	else
		data.equipment.equipped[slot] = nil
	end
	S.Players.ApplyStats(player)
	S.Data.Changed(player)
	return { ok = true }
end

function InventoryService.Start()
	S.Net.Handle("Craft", { "string" }, craft, 2, 4)
	S.Net.Handle("Equip", { "string" }, equip, 3, 5)
	S.Net.Handle("Unequip", { "string" }, unequip, 3, 5)
end

return InventoryService

--!strict
-- Pure economy helpers. No Roblox APIs, so they are unit-tested outside Studio.

local Economy = {}

export type Bag = { [string]: number }

function Economy.CanAfford(bag: Bag, cost: Bag): boolean
	for res, n in cost do
		if (bag[res] or 0) < n then
			return false
		end
	end
	return true
end

-- Deducts cost atomically. Returns false and changes nothing if unaffordable.
function Economy.Deduct(bag: Bag, cost: Bag): boolean
	if not Economy.CanAfford(bag, cost) then
		return false
	end
	for res, n in cost do
		bag[res] = (bag[res] or 0) - n
	end
	return true
end

-- Adds an amount, clamped to capacity. Returns how much was actually added.
function Economy.Add(bag: Bag, res: string, amount: number, capacity: number?): number
	amount = math.max(0, math.floor(amount))
	local have = bag[res] or 0
	local cap = capacity or math.huge
	local added = math.clamp(cap - have, 0, amount)
	bag[res] = have + added
	return added
end

-- Sanitises a stored bag against a list of valid ids (drops unknown keys, NaN, negatives).
function Economy.Sanitize(bag: any, validIds: { string }): Bag
	local out: Bag = {}
	for _, id in validIds do
		local v = if type(bag) == "table" then bag[id] else nil
		if type(v) == "number" and v == v and v >= 0 and v < 1e9 then
			out[id] = math.floor(v)
		else
			out[id] = 0
		end
	end
	return out
end

return Economy

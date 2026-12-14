--!strict
-- Pure mission progress logic shared by story, daily and co-op missions.

local MissionLogic = {}

-- progress is an array of numbers aligned with mission.objectives.
-- Returns true if any objective advanced.
function MissionLogic.Apply(mission: any, progress: { number }, action: string, key: string?, amount: number): boolean
	local changed = false
	for i, obj in mission.objectives do
		if obj.action == action and (obj.key == nil or obj.key == key) then
			local cur = progress[i] or 0
			if cur < obj.count then
				progress[i] = math.min(obj.count, cur + amount)
				changed = true
			end
		end
	end
	return changed
end

function MissionLogic.IsComplete(mission: any, progress: { number }): boolean
	for i, obj in mission.objectives do
		if (progress[i] or 0) < obj.count then
			return false
		end
	end
	return true
end

-- Deterministic daily pick: same missions for a player all day, new ones tomorrow.
function MissionLogic.PickDaily(pool: { any }, day: number, seed: number, count: number, level: number): { string }
	local eligible = {}
	for _, m in pool do
		if (m.level or 1) <= level then
			table.insert(eligible, m.id)
		end
	end
	-- simple LCG shuffle so the result doesn't depend on Random's implementation
	local state = (day * 7919 + seed * 104729) % 2147483647
	local function nextInt(n: number): number
		state = (state * 48271) % 2147483647
		return (state % n) + 1
	end
	for i = #eligible, 2, -1 do
		local j = nextInt(i)
		eligible[i], eligible[j] = eligible[j], eligible[i]
	end
	local out = {}
	for i = 1, math.min(count, #eligible) do
		out[i] = eligible[i]
	end
	return out
end

return MissionLogic

--!strict
local Progression = require(script.Parent.Parent.Config.Progression)

local Leveling = {}

-- Applies XP and returns the new level, the new XP remainder and levels gained.
function Leveling.AddXp(level: number, xp: number, amount: number): (number, number, number)
	local gained = 0
	xp += math.max(0, math.floor(amount))
	while level < Progression.MAX_LEVEL and xp >= Progression.XpForLevel(level) do
		xp -= Progression.XpForLevel(level)
		level += 1
		gained += 1
	end
	if level >= Progression.MAX_LEVEL then
		xp = math.min(xp, Progression.XpForLevel(level))
	end
	return level, xp, gained
end

function Leveling.CanAscend(level: number, lucidRank: number): boolean
	return level >= Progression.PRESTIGE_LEVEL and lucidRank < Progression.MAX_LUCID
end

return Leveling

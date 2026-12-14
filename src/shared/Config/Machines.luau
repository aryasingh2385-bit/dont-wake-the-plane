--!strict
-- Machines are crafted, then deployed into "Dream Pores" (sockets) scattered
-- across the planet. They tick on the server every TICK seconds.

export type MachineDef = {
	id: string,
	name: string,
	level: number, -- player level to craft
	cost: { [string]: number },
	description: string,
	produces: string?, -- resource id produced into storage
	rate: number, -- units per tick at machine level 1
	wake: number, -- wakefulness change per tick at level 1 (negative calms the planet)
	storage: number, -- storage cap at level 1
	color: Color3,
	minState: number?, -- only works at or above this planet state
	special: string,
}

local TICK = 5
local MAX_LEVEL = 5

local Machines: { [string]: MachineDef } = {
	DreamExtractor = {
		id = "DreamExtractor", name = "Dream Extractor", level = 2,
		cost = { DreamDust = 30, PillowWood = 20 },
		description = "Sticks a straw into the planet's dreams and slurps. Makes Dream Dust; slightly wakes the planet.",
		produces = "DreamDust", rate = 1, wake = 0.25, storage = 60,
		color = Color3.fromRGB(255, 160, 230),
		special = "Yield doubles during Dream Rain.",
	},
	SleepGenerator = {
		id = "SleepGenerator", name = "Sleep Generator", level = 4,
		cost = { PillowWood = 40, SleepCrystal = 12 },
		description = "Plays whale songs into the ground. Calms the planet and grows Sleep Crystals.",
		produces = "SleepCrystal", rate = 0.2, wake = -0.6, storage = 20,
		color = Color3.fromRGB(120, 190, 255),
		special = "Lowers global wakefulness. Can be damaged by tremors - anyone can repair it.",
	},
	GravityStabilizer = {
		id = "GravityStabilizer", name = "Gravity Stabilizer", level = 6,
		cost = { SleepCrystal = 20, CosmicGoo = 12 },
		description = "A gyroscope the size of a fridge. Players nearby ignore gravity events. Condenses Cosmic Goo.",
		produces = "CosmicGoo", rate = 0.15, wake = 0.1, storage = 15,
		color = Color3.fromRGB(130, 255, 200),
		special = "Players within 45 studs keep normal gravity during gravity events.",
	},
	CloudVacuum = {
		id = "CloudVacuum", name = "Cloud Vacuum", level = 5,
		cost = { PillowWood = 35, DreamDust = 50, SleepCrystal = 5 },
		description = "Hoovers clouds for loose dreams. Vacuums Dream Rain droplets for its owner.",
		produces = "DreamDust", rate = 0.6, wake = 0.15, storage = 80,
		color = Color3.fromRGB(235, 240, 255),
		special = "Collects Dream Rain droplets within 35 studs (+10 per level).",
	},
	NightmareCompressor = {
		id = "NightmareCompressor", name = "Nightmare Compressor", level = 10,
		cost = { SleepCrystal = 40, CosmicGoo = 20, NightmareFragment = 5 },
		description = "Squeezes bad dreams into tidy cubes. Only runs while the planet is Irritated or worse.",
		produces = "NightmareFragment", rate = 0.12, wake = 0.4, storage = 12,
		color = Color3.fromRGB(170, 70, 255),
		minState = 4,
		special = "Produces Nightmare Fragments when the planet is Irritated, Almost Awake or AWAKE.",
	},
}

local Order = { "DreamExtractor", "SleepGenerator", "CloudVacuum", "GravityStabilizer", "NightmareCompressor" }

-- Cost to upgrade a machine FROM level `lvl` to lvl+1.
local function upgradeCost(def: MachineDef, lvl: number): { [string]: number }
	local out = {}
	local mult = 0.6 + lvl * 0.55
	for res, n in def.cost do
		out[res] = math.ceil(n * mult)
	end
	return out
end

local Palette = {
	Color3.fromRGB(255, 160, 230), Color3.fromRGB(120, 190, 255), Color3.fromRGB(130, 255, 200),
	Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 130, 130), Color3.fromRGB(190, 140, 255),
	Color3.fromRGB(240, 240, 255), Color3.fromRGB(60, 60, 90),
}

return {
	Defs = Machines,
	Order = Order,
	TICK = TICK,
	MAX_LEVEL = MAX_LEVEL,
	UpgradeCost = upgradeCost,
	Palette = Palette,
	MaxDeployed = function(lucidRank: number): number
		return 3 + lucidRank
	end,
	MaxOwned = 12,
}

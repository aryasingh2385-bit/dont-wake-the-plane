--!strict
-- Equipment: four slots. Each item is crafted from resources and gives real stats
-- that the server applies (yield, speed, capacity, light).

export type EquipDef = {
	id: string,
	name: string,
	slot: string,
	tier: number,
	level: number, -- player level required
	cost: { [string]: number },
	description: string,
	stats: { [string]: number },
}

local Slots = { "Tool", "Boots", "Pack", "Lantern" }

local Items: { [string]: EquipDef } = {
	-- Harvesters ---------------------------------------------------------
	PillowScoop = {
		id = "PillowScoop", name = "Pillow Scoop", slot = "Tool", tier = 1, level = 1,
		cost = {},
		description = "A spoon, but for planets. Gathers Dream Dust and Pillow Wood.",
		stats = { tier = 1, yield = 1 },
	},
	DreamNet = {
		id = "DreamNet", name = "Dream Net", slot = "Tool", tier = 2, level = 3,
		cost = { DreamDust = 40, PillowWood = 25 },
		description = "Catches crystals mid-snore. Unlocks Sleep Crystals and Cosmic Goo.",
		stats = { tier = 2, yield = 1.25 },
	},
	LullabyHammer = {
		id = "LullabyHammer", name = "Lullaby Hammer", slot = "Tool", tier = 3, level = 8,
		cost = { PillowWood = 60, SleepCrystal = 30, CosmicGoo = 10 },
		description = "Taps rocks gently enough that nightmares fall out. Unlocks Nightmare Fragments.",
		stats = { tier = 3, yield = 1.5 },
	},
	VoidLadle = {
		id = "VoidLadle", name = "Void Ladle", slot = "Tool", tier = 4, level = 16,
		cost = { SleepCrystal = 80, CosmicGoo = 40, NightmareFragment = 20 },
		description = "Ladles reality itself. Double yield on everything.",
		stats = { tier = 4, yield = 2 },
	},
	-- Boots ----------------------------------------------------------------
	FluffySlippers = {
		id = "FluffySlippers", name = "Fluffy Slippers", slot = "Boots", tier = 1, level = 2,
		cost = { DreamDust = 25, PillowWood = 10 },
		description = "Quiet steps. +4 walk speed.",
		stats = { speed = 4, jump = 0 },
	},
	BouncySocks = {
		id = "BouncySocks", name = "Bouncy Socks", slot = "Boots", tier = 2, level = 6,
		cost = { PillowWood = 40, CosmicGoo = 8 },
		description = "Goo-lined socks. +6 speed, +15 jump.",
		stats = { speed = 6, jump = 15 },
	},
	MoonWalkers = {
		id = "MoonWalkers", name = "Moon Walkers", slot = "Boots", tier = 3, level = 12,
		cost = { SleepCrystal = 40, CosmicGoo = 25, NightmareFragment = 6 },
		description = "Walk like gravity is a suggestion. +10 speed, +30 jump.",
		stats = { speed = 10, jump = 30 },
	},
	-- Packs ----------------------------------------------------------------
	SleepSack = {
		id = "SleepSack", name = "Sleep Sack", slot = "Pack", tier = 1, level = 1,
		cost = {},
		description = "Holds 150 of each resource.",
		stats = { capacity = 150 },
	},
	DuvetBag = {
		id = "DuvetBag", name = "Duvet Bag", slot = "Pack", tier = 2, level = 4,
		cost = { DreamDust = 60, PillowWood = 40 },
		description = "Holds 400 of each resource.",
		stats = { capacity = 400 },
	},
	BlackHoleBlanket = {
		id = "BlackHoleBlanket", name = "Black Hole Blanket", slot = "Pack", tier = 3, level = 10,
		cost = { SleepCrystal = 50, CosmicGoo = 30 },
		description = "Folds space for storage. Holds 1500 of each resource.",
		stats = { capacity = 1500 },
	},
	-- Lanterns -------------------------------------------------------------
	GlowJar = {
		id = "GlowJar", name = "Glow Jar", slot = "Lantern", tier = 1, level = 3,
		cost = { DreamDust = 30, SleepCrystal = 3 },
		description = "A jar of sleepy fireflies. Lights caves (radius 24).",
		stats = { light = 24 },
	},
	NightLight = {
		id = "NightLight", name = "Night Light", slot = "Lantern", tier = 2, level = 9,
		cost = { SleepCrystal = 25, CosmicGoo = 10 },
		description = "Every child's best friend. Lights caves (radius 45) and reveals hidden crystals.",
		stats = { light = 45 },
	},
}

local Defaults = { Tool = "PillowScoop", Pack = "SleepSack" }

return {
	Slots = Slots,
	Items = Items,
	Defaults = Defaults,
}

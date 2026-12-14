--!strict
-- Resource definitions. Every resource has a rarity, a home biome, a minimum
-- harvester tier, and a minimum planet state at which it can spawn.

export type ResourceDef = {
	id: string,
	name: string,
	rarity: string,
	color: Color3,
	icon: string, -- short glyph used by the UI (no external image assets needed)
	description: string,
	biome: string,
	toolTier: number, -- harvester tier needed
	minState: number, -- planet state index needed for nodes to appear (1 = Deep Sleep)
	baseYield: number,
	xp: number,
	wake: number, -- wakefulness added per harvest
	respawn: number, -- seconds until a node regrows
	harvestTime: number, -- prompt hold duration
}

local Resources: { [string]: ResourceDef } = {
	DreamDust = {
		id = "DreamDust",
		name = "Dream Dust",
		rarity = "Common",
		color = Color3.fromRGB(255, 214, 250),
		icon = "✦",
		description = "Sparkly flakes shed by the planet while it dreams. Smells faintly of warm milk.",
		biome = "Dream Meadow",
		toolTier = 1,
		minState = 1,
		baseYield = 3,
		xp = 4,
		wake = 1,
		respawn = 20,
		harvestTime = 0.6,
	},
	PillowWood = {
		id = "PillowWood",
		name = "Pillow Wood",
		rarity = "Common",
		color = Color3.fromRGB(255, 236, 200),
		icon = "▤",
		description = "Squishy timber from pillow trees. Builds sturdy things that are also comfy.",
		biome = "Pillow Forest",
		toolTier = 1,
		minState = 1,
		baseYield = 2,
		xp = 5,
		wake = 1.5,
		respawn = 30,
		harvestTime = 1.0,
	},
	SleepCrystal = {
		id = "SleepCrystal",
		name = "Sleep Crystal",
		rarity = "Uncommon",
		color = Color3.fromRGB(130, 200, 255),
		icon = "◆",
		description = "Crystallised snores. Hums a lullaby if you hold it to your ear.",
		biome = "Glowing Caves",
		toolTier = 2,
		minState = 1,
		baseYield = 1,
		xp = 12,
		wake = 3,
		respawn = 45,
		harvestTime = 1.4,
	},
	CosmicGoo = {
		id = "CosmicGoo",
		name = "Cosmic Goo",
		rarity = "Rare",
		color = Color3.fromRGB(120, 255, 190),
		icon = "●",
		description = "Planet drool from the floating islands. Defies gravity, and good taste.",
		biome = "Floating Islands",
		toolTier = 2,
		minState = 2,
		baseYield = 1,
		xp = 20,
		wake = 4,
		respawn = 60,
		harvestTime = 1.6,
	},
	NightmareFragment = {
		id = "NightmareFragment",
		name = "Nightmare Fragment",
		rarity = "Epic",
		color = Color3.fromRGB(190, 60, 255),
		icon = "✖",
		description = "Splinters of a bad dream. Only surface when the planet gets cranky.",
		biome = "Nightmare Hollow",
		toolTier = 3,
		minState = 4,
		baseYield = 1,
		xp = 40,
		wake = 6,
		respawn = 75,
		harvestTime = 2.0,
	},
	StarYawn = {
		id = "StarYawn",
		name = "Star Yawn",
		rarity = "Legendary",
		color = Color3.fromRGB(255, 240, 120),
		icon = "★",
		description = "A yawn so big it condensed into a star. Appears only when the planet is AWAKE.",
		biome = "The Eyelid",
		toolTier = 3,
		minState = 6,
		baseYield = 1,
		xp = 120,
		wake = 0,
		respawn = 9999,
		harvestTime = 2.2,
	},
}

local Order = { "DreamDust", "PillowWood", "SleepCrystal", "CosmicGoo", "NightmareFragment", "StarYawn" }

local RarityColors = {
	Common = Color3.fromRGB(220, 220, 235),
	Uncommon = Color3.fromRGB(120, 230, 150),
	Rare = Color3.fromRGB(90, 170, 255),
	Epic = Color3.fromRGB(200, 100, 255),
	Legendary = Color3.fromRGB(255, 200, 60),
}

return {
	Defs = Resources,
	Order = Order,
	RarityColors = RarityColors,
}

--!strict
-- Modular missions. A mission is a list of objectives; each objective listens to
-- a tracked action ("collect", "craft", "build", "upgrade", "visit", "discover",
-- "event", "pet", "repair", "state", "lullaby", "boost") with an optional key.

export type Objective = { action: string, key: string?, count: number, text: string }
export type Mission = {
	id: string,
	name: string,
	description: string,
	objectives: { Objective },
	rewards: { xp: number, resources: { [string]: number }? },
	level: number?,
}

local Story: { Mission } = {
	{ id = "S1", name = "Shhh...", description = "Welcome to the surface. Scoop some Dream Dust from the meadow - quietly.",
		objectives = { { action = "collect", key = "DreamDust", count = 15, text = "Collect Dream Dust" } },
		rewards = { xp = 60, resources = { PillowWood = 5 } } },
	{ id = "S2", name = "Timber-ish", description = "Pillow trees grow to the north-west. Bring back some wood.",
		objectives = { { action = "collect", key = "PillowWood", count = 12, text = "Collect Pillow Wood" },
			{ action = "visit", key = "Forest", count = 1, text = "Visit the Pillow Forest" } },
		rewards = { xp = 90 } },
	{ id = "S3", name = "Soft Shoes", description = "Craft Fluffy Slippers so the planet can't hear you coming.",
		objectives = { { action = "craft", key = "FluffySlippers", count = 1, text = "Craft Fluffy Slippers" } },
		rewards = { xp = 100, resources = { DreamDust = 20 } } },
	{ id = "S4", name = "Your First Contraption", description = "Craft a Dream Extractor and deploy it into a glowing Dream Pore.",
		objectives = { { action = "craft", key = "DreamExtractor", count = 1, text = "Craft a Dream Extractor" },
			{ action = "build", key = "DreamExtractor", count = 1, text = "Deploy it into a Dream Pore" } },
		rewards = { xp = 150 } },
	{ id = "S5", name = "Something Glows Below", description = "Investigate the hum coming from the Glowing Caves.",
		objectives = { { action = "visit", key = "Caves", count = 1, text = "Enter the Glowing Caves" },
			{ action = "craft", key = "DreamNet", count = 1, text = "Craft a Dream Net" },
			{ action = "collect", key = "SleepCrystal", count = 8, text = "Collect Sleep Crystals" } },
		rewards = { xp = 220 } },
	{ id = "S6", name = "Pet Therapy", description = "Snoozlers keep the planet calm. Give a few of them a pat.",
		objectives = { { action = "pet", count = 3, text = "Pet Snoozlers" } },
		rewards = { xp = 140, resources = { DreamDust = 30 } } },
	{ id = "S7", name = "Lullaby Engineering", description = "The planet is getting restless. Build a Sleep Generator.",
		objectives = { { action = "craft", key = "SleepGenerator", count = 1, text = "Craft a Sleep Generator" },
			{ action = "build", key = "SleepGenerator", count = 1, text = "Deploy it" } },
		rewards = { xp = 300 }, level = 4 },
	{ id = "S8", name = "Island Hopping", description = "Bounce up to the Floating Islands and stabilise them with some Goo.",
		objectives = { { action = "visit", key = "Islands", count = 1, text = "Reach the Floating Islands" },
			{ action = "collect", key = "CosmicGoo", count = 6, text = "Collect Cosmic Goo" } },
		rewards = { xp = 350 } },
	{ id = "S9", name = "Weather Watcher", description = "Experience the planet's moods first-hand.",
		objectives = { { action = "event", count = 2, text = "Take part in planet events" } },
		rewards = { xp = 400 } },
	{ id = "S10", name = "Mysterious Sound", description = "Something is snoring very loudly in the west. Investigate the crater.",
		objectives = { { action = "visit", key = "Crater", count = 1, text = "Visit Snore Crater" },
			{ action = "discover", count = 6, text = "Make 6 discoveries" } },
		rewards = { xp = 450 } },
	{ id = "S11", name = "Upgrade Everything", description = "Bigger machines, bigger snores.",
		objectives = { { action = "upgrade", count = 3, text = "Upgrade machines 3 times" } },
		rewards = { xp = 500, resources = { CosmicGoo = 10 } } },
	{ id = "S12", name = "Bad Dreams", description = "Make the planet Irritated, then dig Nightmare Fragments in the Hollow.",
		objectives = { { action = "state", key = "Irritated", count = 1, text = "Witness the Irritated state" },
			{ action = "collect", key = "NightmareFragment", count = 5, text = "Collect Nightmare Fragments" } },
		rewards = { xp = 800 }, level = 8 },
	{ id = "S13", name = "Wake the Planet", description = "Do the one thing you were told not to do.",
		objectives = { { action = "state", key = "Awake", count = 1, text = "Witness the planet wake up" },
			{ action = "collect", key = "StarYawn", count = 1, text = "Catch a Star Yawn" } },
		rewards = { xp = 1500 } },
	{ id = "S14", name = "Sing It Back To Sleep", description = "Fluff the Great Pillow during the Lullaby Ritual.",
		objectives = { { action = "lullaby", count = 5, text = "Contribute to the Lullaby" } },
		rewards = { xp = 2000 } },
}

local DailyPool: { Mission } = {
	{ id = "D_dust", name = "Dust Bunny", description = "Collect Dream Dust.",
		objectives = { { action = "collect", key = "DreamDust", count = 60, text = "Collect Dream Dust" } },
		rewards = { xp = 200, resources = { PillowWood = 15 } } },
	{ id = "D_wood", name = "Lumber Lullaby", description = "Collect Pillow Wood.",
		objectives = { { action = "collect", key = "PillowWood", count = 40, text = "Collect Pillow Wood" } },
		rewards = { xp = 200, resources = { DreamDust = 25 } } },
	{ id = "D_crystal", name = "Crystal Clear", description = "Collect Sleep Crystals.",
		objectives = { { action = "collect", key = "SleepCrystal", count = 15, text = "Collect Sleep Crystals" } },
		rewards = { xp = 300, resources = { CosmicGoo = 3 } }, level = 3 },
	{ id = "D_pet", name = "Snoozler Whisperer", description = "Pet Snoozlers.",
		objectives = { { action = "pet", count = 5, text = "Pet Snoozlers" } },
		rewards = { xp = 180, resources = { DreamDust = 40 } } },
	{ id = "D_event", name = "Storm Chaser", description = "Join planet events.",
		objectives = { { action = "event", count = 3, text = "Join planet events" } },
		rewards = { xp = 350 } },
	{ id = "D_boost", name = "Good Neighbour", description = "Boost other players' machines.",
		objectives = { { action = "boost", count = 3, text = "Boost others' machines" } },
		rewards = { xp = 250, resources = { SleepCrystal = 4 } } },
	{ id = "D_repair", name = "Fix-It Fairy", description = "Repair damaged Sleep Generators.",
		objectives = { { action = "repair", count = 2, text = "Repair Sleep Generators" } },
		rewards = { xp = 300 } },
	{ id = "D_collectmachine", name = "Harvest Time", description = "Collect output from your machines.",
		objectives = { { action = "machinecollect", count = 5, text = "Collect from machines" } },
		rewards = { xp = 220 }, level = 2 },
	{ id = "D_goo", name = "Gooey Business", description = "Collect Cosmic Goo.",
		objectives = { { action = "collect", key = "CosmicGoo", count = 10, text = "Collect Cosmic Goo" } },
		rewards = { xp = 380 }, level = 4 },
	{ id = "D_explore", name = "Tourist", description = "Visit different regions.",
		objectives = { { action = "visit", count = 4, text = "Visit regions" } },
		rewards = { xp = 220 } },
}

-- Server-wide cooperative goals. Everyone contributes; everyone who contributed
-- at least `minShare` gets the reward when it completes.
local Coop: { Mission } = {
	{ id = "C_dust", name = "Fill the Dream Jar", description = "As a server, collect Dream Dust.",
		objectives = { { action = "collect", key = "DreamDust", count = 400, text = "Server Dream Dust" } },
		rewards = { xp = 300, resources = { SleepCrystal = 5 } } },
	{ id = "C_wood", name = "Build the Pillow Fort", description = "As a server, collect Pillow Wood.",
		objectives = { { action = "collect", key = "PillowWood", count = 250, text = "Server Pillow Wood" } },
		rewards = { xp = 300, resources = { CosmicGoo = 4 } } },
	{ id = "C_pet", name = "Snoozler Spa Day", description = "As a server, pet Snoozlers.",
		objectives = { { action = "pet", count = 30, text = "Server Snoozler pats" } },
		rewards = { xp = 250, resources = { DreamDust = 60 } } },
	{ id = "C_crystal", name = "Crystal Choir", description = "As a server, collect Sleep Crystals.",
		objectives = { { action = "collect", key = "SleepCrystal", count = 80, text = "Server Sleep Crystals" } },
		rewards = { xp = 400, resources = { CosmicGoo = 6 } } },
}

local function findMission(id: string): Mission?
	for _, list in { Story, DailyPool, Coop } do
		for _, m in list do
			if m.id == id then
				return m
			end
		end
	end
	return nil
end

return {
	Story = Story,
	DailyPool = DailyPool,
	Coop = Coop,
	DAILY_COUNT = 3,
	Find = findMission,
}

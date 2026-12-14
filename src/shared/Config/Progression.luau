--!strict
-- Levels, Lucid Ascension (prestige), achievements and discoveries.

local MAX_LEVEL = 30
local PRESTIGE_LEVEL = 20

local function xpForLevel(level: number): number
	-- XP needed to go from `level` to `level + 1`.
	return math.floor(100 * level ^ 1.45 + 0.5)
end

-- Lucid Ascension: resets level/XP/resources, keeps everything else, and grants
-- a new exploration ability per rank rather than a multiplier.
local LucidRanks = {
	{ rank = 1, name = "Lucid Sight", description = "See hidden Dream Platforms and enter the Dream Realm portal." },
	{ rank = 2, name = "Dream Walk", description = "Double jump in mid-air. Reach places nobody else can." },
	{ rank = 3, name = "Heart Diver", description = "Enter the Inner Dream at the planet's sleeping heart." },
	{ rank = 4, name = "Dream Glide", description = "Hold jump in the air to glide slowly down." },
	{ rank = 5, name = "Planet Whisperer", description = "Your actions wake the planet 30% less. Calm the giant." },
}

export type Achievement = { id: string, name: string, description: string, stat: string, goal: number, xp: number }

local Achievements: { Achievement } = {
	{ id = "A_harvest1", name = "Light Sleeper", description = "Harvest 50 times.", stat = "harvests", goal = 50, xp = 150 },
	{ id = "A_harvest2", name = "Heavy Scooper", description = "Harvest 500 times.", stat = "harvests", goal = 500, xp = 800 },
	{ id = "A_craft", name = "Tinkerer", description = "Craft 10 items.", stat = "crafted", goal = 10, xp = 300 },
	{ id = "A_build", name = "Machine Whisperer", description = "Deploy 5 machines.", stat = "built", goal = 5, xp = 300 },
	{ id = "A_upgrade", name = "Overengineer", description = "Upgrade machines 15 times.", stat = "upgrades", goal = 15, xp = 600 },
	{ id = "A_pet", name = "Snoozler Friend", description = "Pet 25 Snoozlers.", stat = "pets", goal = 25, xp = 300 },
	{ id = "A_event", name = "Storm Chaser", description = "Join 10 planet events.", stat = "events", goal = 10, xp = 500 },
	{ id = "A_wake1", name = "Oops.", description = "Witness the planet waking up.", stat = "wakesWitnessed", goal = 1, xp = 1000 },
	{ id = "A_wake5", name = "Serial Alarm Clock", description = "Witness 5 awakenings.", stat = "wakesWitnessed", goal = 5, xp = 2500 },
	{ id = "A_lullaby", name = "Lullaby Legend", description = "Contribute 50 times to Lullaby Rituals.", stat = "lullabies", goal = 50, xp = 1500 },
	{ id = "A_discover", name = "Cartographer of Dreams", description = "Make 12 discoveries.", stat = "discoveries", goal = 12, xp = 1000 },
	{ id = "A_repair", name = "Duct Tape Hero", description = "Repair 10 Sleep Generators.", stat = "repairs", goal = 10, xp = 600 },
	{ id = "A_star", name = "Star Catcher", description = "Catch 5 Star Yawns.", stat = "starYawns", goal = 5, xp = 1500 },
	{ id = "A_wakecontrib", name = "Rude Awakening", description = "Contribute 2,000 wakefulness.", stat = "wakeContributed", goal = 2000, xp = 1000 },
	{ id = "A_lucid", name = "Lucid Dreamer", description = "Reach Lucid Rank 1.", stat = "lucidRank", goal = 1, xp = 0 },
}

export type Discovery = { id: string, name: string, lore: string, xp: number, lucid: number? }

local Discoveries: { Discovery } = {
	{ id = "GreatPillow", name = "The Great Pillow", xp = 40,
		lore = "Someone placed a pillow under the planet's head. Who? Why? It is very fluffy." },
	{ id = "SnoozlerNest", name = "Snoozler Nest", xp = 80,
		lore = "Snoozlers sleep in piles. When one snores they all snore, in harmony." },
	{ id = "ElderTree", name = "The Elder Pillow Tree", xp = 120,
		lore = "Oldest tree in the forest. Its canopy is a king-size duvet." },
	{ id = "CrystalHeart", name = "Crystal Choir", xp = 150,
		lore = "Deep in the caves, crystals hum the same three notes over and over. Brahms would be proud." },
	{ id = "EchoHollow", name = "Hollow of Echoes", xp = 200,
		lore = "A secret chamber below the caves. If you whisper, the planet whispers back... in its sleep." },
	{ id = "HighIsland", name = "The Highest Island", xp = 200,
		lore = "Only reachable on the wind of the Great Snore. There is a tiny bench up here. Who put it here?" },
	{ id = "Nostril", name = "Inside the Nostril", xp = 150,
		lore = "Down inside Snore Crater. Smells like rain and old dreams. Do NOT tickle." },
	{ id = "Eyelash", name = "The Lash Grove", xp = 160,
		lore = "These aren't trees. They're eyelashes. Each is 90 studs tall." },
	{ id = "EyeSocket", name = "Behind the Eye", xp = 400,
		lore = "When the eye opened you slipped behind it. The planet dreams of... you?" },
	{ id = "HollowAltar", name = "Nightmare Altar", xp = 250,
		lore = "Every bad dream the planet ever had, filed alphabetically." },
	{ id = "RidgeTop", name = "Top of the Ridge", xp = 120,
		lore = "From up here you can see the planet's curve. It's breathing." },
	{ id = "LostCamp", name = "The First Camp", xp = 180,
		lore = "An abandoned camp. A note reads: 'Day 3. We woke it. Never again. Day 4: did it again.'" },
	{ id = "BenchView", name = "Sunset Bench", xp = 100,
		lore = "Best view on the planet. The sunset never ends because the planet never rotates while it sleeps." },
	{ id = "DreamRealm", name = "The Dream Realm", xp = 500, lucid = 1,
		lore = "You are inside the dream now. Everything is upside-down and politely confused." },
	{ id = "DreamSecret", name = "The Dreamer's Desk", xp = 400, lucid = 2,
		lore = "A desk floats here with a drawing of a tiny person holding a spoon. It's you." },
	{ id = "InnerHeart", name = "The Sleeping Heart", xp = 1000, lucid = 3,
		lore = "Ba-dum. ...Ba-dum. The heart of the planet beats once every minute. It is at peace." },
}

return {
	MAX_LEVEL = MAX_LEVEL,
	PRESTIGE_LEVEL = PRESTIGE_LEVEL,
	XpForLevel = xpForLevel,
	LucidRanks = LucidRanks,
	MAX_LUCID = #LucidRanks,
	Achievements = Achievements,
	Discoveries = Discoveries,
}

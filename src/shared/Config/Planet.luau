--!strict
-- Planet states, their thresholds, and the world modifiers each one applies.

export type StateDef = {
	index: number,
	id: string,
	name: string,
	threshold: number,
	color: Color3,
	gravity: number,
	breathRate: number, -- seconds per breath cycle
	breathDepth: number,
	fogColor: Color3,
	fogDensity: number,
	ambient: Color3,
	tint: Color3,
	tremorChance: number, -- per 10s
	flavor: string,
	effects: { string },
}

local MAX = 1000

local States: { StateDef } = {
	{
		index = 1, id = "DeepSleep", name = "Deep Sleep", threshold = 0,
		color = Color3.fromRGB(120, 140, 255), gravity = 196.2,
		breathRate = 9, breathDepth = 1,
		fogColor = Color3.fromRGB(190, 170, 255), fogDensity = 0.28,
		ambient = Color3.fromRGB(110, 100, 160), tint = Color3.fromRGB(255, 245, 255),
		tremorChance = 0,
		flavor = "zzz... the planet is out cold.",
		effects = { "Calm skies", "Normal gravity", "Common resources" },
	},
	{
		index = 2, id = "Dreaming", name = "Dreaming", threshold = 150,
		color = Color3.fromRGB(200, 130, 255), gravity = 180,
		breathRate = 7.5, breathDepth = 1.25,
		fogColor = Color3.fromRGB(230, 170, 255), fogDensity = 0.3,
		ambient = Color3.fromRGB(140, 100, 170), tint = Color3.fromRGB(255, 235, 255),
		tremorChance = 0.05,
		flavor = "The planet is dreaming. Dream bubbles drift up from the ground.",
		effects = { "Lighter gravity", "Cosmic Goo appears", "Dream Rain possible" },
	},
	{
		index = 3, id = "Twitching", name = "Twitching", threshold = 350,
		color = Color3.fromRGB(255, 170, 110), gravity = 170,
		breathRate = 6, breathDepth = 1.6,
		fogColor = Color3.fromRGB(255, 190, 170), fogDensity = 0.32,
		ambient = Color3.fromRGB(150, 110, 120), tint = Color3.fromRGB(255, 240, 230),
		tremorChance = 0.25,
		flavor = "Something twitched. The Restless Ridges have started to move.",
		effects = { "Tremors", "Moving terrain", "Island Migration", "The Great Snore" },
	},
	{
		index = 4, id = "Irritated", name = "Irritated", threshold = 550,
		color = Color3.fromRGB(255, 90, 110), gravity = 160,
		breathRate = 4.5, breathDepth = 2,
		fogColor = Color3.fromRGB(200, 90, 130), fogDensity = 0.36,
		ambient = Color3.fromRGB(160, 80, 110), tint = Color3.fromRGB(255, 220, 225),
		tremorChance = 0.4,
		flavor = "The planet is grumpy. Nightmares leak out of the Hollow.",
		effects = { "Nightmare Fragments", "Grumble Geysers", "Nightmare Storms" },
	},
	{
		index = 5, id = "AlmostAwake", name = "Almost Awake", threshold = 750,
		color = Color3.fromRGB(255, 60, 60), gravity = 120,
		breathRate = 3, breathDepth = 2.6,
		fogColor = Color3.fromRGB(255, 120, 90), fogDensity = 0.4,
		ambient = Color3.fromRGB(170, 90, 80), tint = Color3.fromRGB(255, 225, 210),
		tremorChance = 0.6,
		flavor = "An eyelid is fluttering. Gravity is getting weird.",
		effects = { "Low gravity", "Gravity Reversals", "Eyelid cracks open" },
	},
	{
		index = 6, id = "Awake", name = "AWAKE", threshold = MAX,
		color = Color3.fromRGB(255, 240, 90), gravity = 90,
		breathRate = 2, breathDepth = 3,
		fogColor = Color3.fromRGB(255, 220, 140), fogDensity = 0.3,
		ambient = Color3.fromRGB(200, 160, 110), tint = Color3.fromRGB(255, 250, 220),
		tremorChance = 0.8,
		flavor = "THE PLANET IS AWAKE. Sing it back to sleep!",
		effects = { "The Eye is open", "Star Yawns", "Lullaby Ritual" },
	},
}

local function stateForValue(v: number): StateDef
	local current = States[1]
	for _, s in States do
		if v >= s.threshold then
			current = s
		end
	end
	return current
end

return {
	MAX = MAX,
	States = States,
	StateForValue = stateForValue,
	DECAY_PER_SEC = 0.35, -- the planet slowly drifts back to sleep on its own
	AWAKE_DURATION = 240,
	LULLABY_PER_PLAYER = 120, -- lullaby points needed per player online
	POST_WAKE_VALUE = 0,
}

--!strict
-- Planet events. EventService picks one at random from those whose minState is
-- met, weighted by `weight`. Gameplay runs on the server; visuals on clients.

export type EventDef = {
	id: string,
	name: string,
	minState: number,
	maxState: number?,
	weight: number,
	duration: number,
	color: Color3,
	announce: string,
	hint: string,
	wake: number, -- wakefulness change when the event starts
}

local Events: { [string]: EventDef } = {
	DreamRain = {
		id = "DreamRain", name = "Dream Rain", minState = 2, weight = 4, duration = 45,
		color = Color3.fromRGB(255, 170, 255),
		announce = "Dream Rain is falling! Grab the glowing droplets.",
		hint = "Touch droplets for Dream Dust. Cloud Vacuums collect them too.",
		wake = 10,
	},
	GreatSnore = {
		id = "GreatSnore", name = "The Great Snore", minState = 3, weight = 3, duration = 30,
		color = Color3.fromRGB(180, 210, 255),
		announce = "The planet is inhaling... THE GREAT SNORE is coming!",
		hint = "Inhale pulls you to Snore Crater. The exhale launches you sky-high - ride it to the high islands!",
		wake = -25,
	},
	IslandMigration = {
		id = "IslandMigration", name = "Floating Island Migration", minState = 3, weight = 3, duration = 50,
		color = Color3.fromRGB(130, 255, 200),
		announce = "The Floating Islands are migrating! A Drifter island carries a Goo cache.",
		hint = "Find the Drifter island and crack its Goo cache before it floats away.",
		wake = 15,
	},
	NightmareStorm = {
		id = "NightmareStorm", name = "Nightmare Storm", minState = 4, weight = 3, duration = 60,
		color = Color3.fromRGB(170, 60, 255),
		announce = "A NIGHTMARE STORM rolls in! Seal the storm rifts together.",
		hint = "Nightmare Wisps drop fragments. Seal 3 rifts as a team for a big reward.",
		wake = 20,
	},
	GravityReversal = {
		id = "GravityReversal", name = "Gravity Reversal", minState = 5, weight = 3, duration = 30,
		color = Color3.fromRGB(255, 120, 90),
		announce = "GRAVITY REVERSAL! Everything is floating up!",
		hint = "Grab the Sky Crystals while you float. Stand near a Gravity Stabilizer to stay grounded.",
		wake = 15,
	},
	Tremor = {
		id = "Tremor", name = "Tremor", minState = 3, weight = 2, duration = 12,
		color = Color3.fromRGB(255, 190, 120),
		announce = "The ground shudders! Sleep Generators may be damaged.",
		hint = "Repair damaged Sleep Generators with Pillow Wood for XP.",
		wake = 5,
	},
	EyeOpens = {
		id = "EyeOpens", name = "The Planet's Eye Opens", minState = 6, weight = 0, duration = 240,
		color = Color3.fromRGB(255, 240, 90),
		announce = "THE PLANET'S EYE OPENS! IT IS AWAKE!",
		hint = "Gather Star Yawns at the Eyelid, then fluff the Great Pillow to sing the planet back to sleep.",
		wake = 0,
	},
}

return {
	Defs = Events,
	MIN_GAP = 50,
	MAX_GAP = 95,
}

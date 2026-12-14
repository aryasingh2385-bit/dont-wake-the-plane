--!strict
-- World layout shared by the world builder (server) and the world map (client).

export type Zone = {
	id: string,
	name: string,
	center: Vector3,
	radius: number,
	color: Color3,
	level: number, -- recommended level
	lucid: number?, -- Lucid rank needed
	hidden: boolean?, -- not shown on map until discovered
	blurb: string,
}

local Zones: { Zone } = {
	{ id = "Camp", name = "Lullaby Camp", center = Vector3.new(0, 0, 0), radius = 70,
		color = Color3.fromRGB(255, 220, 160), level = 1,
		blurb = "Home base, built on the Great Pillow. Crafting, leaderboards and the Lullaby Stones." },
	{ id = "Meadow", name = "Dream Meadow", center = Vector3.new(90, 0, 120), radius = 150,
		color = Color3.fromRGB(240, 170, 255), level = 1,
		blurb = "Soft lavender grass that sheds Dream Dust. Snoozlers graze here." },
	{ id = "Forest", name = "Pillow Forest", center = Vector3.new(-270, 0, -170), radius = 140,
		color = Color3.fromRGB(255, 200, 170), level = 1,
		blurb = "Trees with pillow canopies. Harvest Pillow Wood." },
	{ id = "Caves", name = "Glowing Caves", center = Vector3.new(330, 0, -140), radius = 120,
		color = Color3.fromRGB(120, 200, 255), level = 3,
		blurb = "Crystal grottos under the Snoring Hills. Bring a lantern." },
	{ id = "Islands", name = "Floating Islands", center = Vector3.new(40, 140, 360), radius = 140,
		color = Color3.fromRGB(130, 255, 200), level = 4,
		blurb = "Chunks of planet that drifted off in their sleep. Cosmic Goo drips here." },
	{ id = "Eyelid", name = "The Eyelid", center = Vector3.new(0, 0, -470), radius = 150,
		color = Color3.fromRGB(255, 240, 120), level = 6,
		blurb = "A closed eye the size of a mountain range. Please don't poke it." },
	{ id = "Crater", name = "Snore Crater", center = Vector3.new(-390, 0, 170), radius = 110,
		color = Color3.fromRGB(200, 220, 255), level = 2,
		blurb = "One of the planet's nostrils. Hold onto your hat during the Great Snore." },
	{ id = "Hollow", name = "Nightmare Hollow", center = Vector3.new(340, 0, 300), radius = 110,
		color = Color3.fromRGB(170, 70, 255), level = 8,
		blurb = "Where bad dreams pool. Nightmare Fragments surface when the planet is Irritated." },
	{ id = "Ridges", name = "Restless Ridges", center = Vector3.new(-200, 0, 390), radius = 110,
		color = Color3.fromRGB(255, 170, 110), level = 3,
		blurb = "Rock plates that rise and fall when the planet twitches." },
	{ id = "DreamRealm", name = "The Dream Realm", center = Vector3.new(0, 700, 0), radius = 120,
		color = Color3.fromRGB(255, 150, 255), level = 10, lucid = 1, hidden = true,
		blurb = "Inside the planet's dream. Reachable only by the Lucid." },
	{ id = "InnerDream", name = "The Inner Dream", center = Vector3.new(0, -220, 0), radius = 90,
		color = Color3.fromRGB(255, 255, 255), level = 15, lucid = 3, hidden = true,
		blurb = "The planet's sleeping heart." },
}

local ZoneById: { [string]: Zone } = {}
for _, z in Zones do
	ZoneById[z.id] = z
end

return {
	Zones = Zones,
	ZoneById = ZoneById,
	HALF_SIZE = 620, -- terrain extends from -HALF_SIZE..HALF_SIZE on X and Z
	PLANET_RADIUS = 5200, -- used for horizon curvature
	SPAWN = Vector3.new(0, 18, 28),
}

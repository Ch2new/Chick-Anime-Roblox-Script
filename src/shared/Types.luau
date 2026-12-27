--!strict
-- The shape of player data, as saved and as sent to the client.
-- Terms follow GLOSSARY.md here and in the design repository.

-- The two layer breeds (ไก่ไข่) that M1 hatches: ไก่คอล่อน and ไก่มังคุด.
export type Breed = "KhoLon" | "Mangosteen"
export type Rarity = "Common" | "Uncommon"
export type EggOrigin = "Farm" | "Shop"

export type Chicken = {
	breed: Breed,
	rarity: Rarity,
	secondsUntilEgg: number,
	uncollectedEggs: number,
}

export type Egg = {
	breed: Breed,
	rarity: Rarity,
	origin: EggOrigin,
}

export type Incubator = {
	egg: Egg?,
	-- Stays at 0 once the egg is ready, until the player opens it.
	secondsRemaining: number,
}

-- Every timer is stored as online seconds remaining, never as a finish time,
-- because nothing progresses while the player is offline (D05, D12).
export type PlayerData = {
	version: number,
	starterGranted: boolean,
	money: number,
	nextChickenId: number,
	-- Keyed by chicken ID as a string: DataStores reject numeric tables with gaps.
	chickens: { [string]: Chicken },
	-- Egg counts, as eggs[origin][breed][rarity]. A missing entry means 0.
	eggs: { [string]: { [string]: { [string]: number } } },
	incubators: { Incubator },
}

-- What the client gets: the breed of an unhatched egg stays on the server.
export type EggSnapshot = { rarity: Rarity, origin: EggOrigin }
export type IncubatorSnapshot = { egg: EggSnapshot?, secondsRemaining: number }

export type PlayerDataSnapshot = {
	money: number,
	chickens: { [string]: Chicken },
	-- Egg counts, as eggs[origin][rarity]. A missing entry means 0.
	eggs: { [string]: { [string]: number } },
	incubators: { IncubatorSnapshot },
}

export type Reply = { ok: boolean, reason: string? }

return nil

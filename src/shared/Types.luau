--!strict
-- The shape of player data, as saved and as sent to the client.
-- Terms follow GLOSSARY.md here and in the design repository.

-- The two layer breeds (ไก่ไข่) that M1 hatches: ไก่คอล่อน and ไก่มังคุด.
export type Breed = "KhoLon" | "Mangosteen"
export type Rarity = "Common" | "Uncommon"
export type EggOrigin = "Farm" | "Shop"

-- Matches the Crop attribute of the models in ReplicatedStorage.Vegetables.
export type CropName =
	"Lettuce"
	| "Basil"
	| "Kale"
	| "Chilli"
	| "Cabbage"
	| "Tomato"
	| "Cucumber"
	| "LongBean"
	| "Pumpkin"

export type Weather = "Sunny" | "Rain" | "Storm"

-- The threats (ศัตรู) of the MVP (D15).
export type ThreatKind = "Snake" | "Ghost"

export type WeaponName = "Stick" | "WaterGun" | "Flashlight"

export type Chicken = {
	breed: Breed,
	rarity: Rarity,
	secondsUntilEgg: number,
	uncollectedEggs: number,
	-- Whether its next egg was already sped up by petting. Missing means no, so saves from
	-- before petting need no migration.
	petted: boolean?,
	-- Online seconds until a dead chicken is alive again (D07). Missing means it is alive.
	secondsUntilRevival: number?,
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

export type PlantedCrop = {
	crop: CropName,
	-- Stays at 0 once the crop is ripe, until the player harvests it.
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
	starterSeedsGranted: boolean,
	-- Counts by crop name. A missing entry means 0.
	seeds: { [string]: number },
	vegetables: { [string]: number },
	fields: number, -- how many fields are unlocked, from the first
	bag: number, -- the bag's index in Config.bags
	-- Keyed by "<field>-<cell>". A missing entry is an empty cell.
	crops: { [string]: PlantedCrop },
	hasWaterGun: boolean,
	-- Revivals paid for with Robux when no chicken was dead any more, to use later.
	savedRevivals: number,
	-- The latest Robux purchases given to the player, so that none is given twice.
	purchaseIds: { string },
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
	seeds: { [string]: number },
	vegetables: { [string]: number },
	fields: number,
	bag: number,
	bagSlotsUsed: number,
	hasWaterGun: boolean,
	savedRevivals: number,
}

export type Reply = { ok: boolean, reason: string? }

return nil

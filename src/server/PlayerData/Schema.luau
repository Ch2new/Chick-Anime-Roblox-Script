--!strict
-- The shape of a player's save. Every timer is stored as online seconds remaining,
-- never as a finish time, because nothing progresses while the player is offline (D05, D12).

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

export type Data = {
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

local VERSION = 1

local STARTER_BREED: Breed = "KhoLon"
local STARTER_RARITY: Rarity = "Common"
local STARTER_SECONDS_UNTIL_EGG = 15

-- migrations[n] upgrades a version n save to version n + 1, in place.
-- New fields with a default only need adding to the template.
local migrations: { [number]: (data: any) -> () } = {}

local Schema = {}

function Schema.template(): Data
	return {
		version = VERSION,
		-- The starter chicken is granted in code. If it were in the template,
		-- Reconcile would give it back to players who no longer have it.
		starterGranted = false,
		money = 0,
		nextChickenId = 1,
		chickens = {},
		eggs = { Farm = {}, Shop = {} },
		incubators = { { secondsRemaining = 0 } },
	}
end

-- Errors if the save can't be upgraded, so pass a copy if the original must survive.
function Schema.migrate(data: any)
	if data.version > VERSION then
		error(`Save version {data.version} is newer than this server's version {VERSION}`)
	end

	while data.version < VERSION do
		local upgrade = migrations[data.version]
		if not upgrade then
			error(`No migration from save version {data.version}`)
		end
		upgrade(data)
		data.version += 1
	end
end

function Schema.addChicken(data: Data, breed: Breed, rarity: Rarity, secondsUntilEgg: number): string
	local id = tostring(data.nextChickenId)
	data.nextChickenId += 1
	data.chickens[id] = {
		breed = breed,
		rarity = rarity,
		secondsUntilEgg = secondsUntilEgg,
		uncollectedEggs = 0,
	}
	return id
end

function Schema.grantStarter(data: Data)
	if data.starterGranted then
		return
	end
	Schema.addChicken(data, STARTER_BREED, STARTER_RARITY, STARTER_SECONDS_UNTIL_EGG)
	data.starterGranted = true
end

return Schema

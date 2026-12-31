--!strict
-- Creates and upgrades saves. Their shape is in Shared.Types.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

export type Data = Types.PlayerData

local VERSION = 1

-- migrations[n] upgrades a version n save to version n + 1, in place.
-- A new field with a default only needs adding to the template, unless it is inside a
-- chicken or an incubator: Reconcile does not reach those, so they need a migration.
local migrations: { [number]: (data: any) -> () } = {}

local Schema = {}

-- Gives a save made with a lower Config.incubatorSlots its new slots, which Reconcile
-- does not do for arrays. Never removes a slot, since it may hold an egg.
function Schema.addMissingIncubators(data: Data)
	for slot = #data.incubators + 1, Config.incubatorSlots do
		data.incubators[slot] = { secondsRemaining = 0 }
	end
end

function Schema.template(): Data
	local data: Data = {
		version = VERSION,
		-- The starter chicken is granted in code. If it were in the template,
		-- Reconcile would give it back to players who no longer have it.
		starterGranted = false,
		money = Config.startingMoney,
		nextChickenId = 1,
		chickens = {},
		eggs = { Farm = {}, Shop = {} },
		incubators = {},
		starterSeedsGranted = false,
		seeds = {},
		vegetables = {},
		fields = 1,
		bag = 1,
		crops = {},
		hasWaterGun = false,
		savedRevivals = 0,
		purchaseIds = {},
	}
	Schema.addMissingIncubators(data)
	return data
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

function Schema.addChicken(data: Data, breed: Types.Breed, rarity: Types.Rarity, secondsUntilEgg: number): string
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
	if not data.starterGranted then
		local starter = Config.startingChicken
		Schema.addChicken(data, starter.breed, starter.rarity, Config.layEggSeconds)
		data.starterGranted = true
	end
	-- Separate, so that saves from before crops get them too.
	if not data.starterSeedsGranted then
		local starter = Config.starterSeeds
		data.seeds[starter.crop] = (data.seeds[starter.crop] or 0) + starter.amount
		data.starterSeedsGranted = true
	end
end

return Schema

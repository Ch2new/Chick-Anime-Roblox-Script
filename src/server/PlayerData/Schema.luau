--!strict
-- Creates and upgrades saves. Their shape is in Shared.Types.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

export type Data = Types.PlayerData

local VERSION = 1

-- migrations[n] upgrades a version n save to version n + 1, in place.
-- New fields with a default only need adding to the template.
local migrations: { [number]: (data: any) -> () } = {}

local Schema = {}

function Schema.template(): Data
	local incubators: { Types.Incubator } = {}
	for slot = 1, Config.incubatorSlots do
		incubators[slot] = { secondsRemaining = 0 }
	end

	return {
		version = VERSION,
		-- The starter chicken is granted in code. If it were in the template,
		-- Reconcile would give it back to players who no longer have it.
		starterGranted = false,
		money = Config.startingMoney,
		nextChickenId = 1,
		chickens = {},
		eggs = { Farm = {}, Shop = {} },
		incubators = incubators,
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
	if data.starterGranted then
		return
	end
	local starter = Config.startingChicken
	Schema.addChicken(data, starter.breed, starter.rarity, Config.layEggSeconds)
	data.starterGranted = true
end

return Schema

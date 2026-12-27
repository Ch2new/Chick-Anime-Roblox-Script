--!strict
-- Every balance number, from the table in issue #2. Adjustable after playtests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local rarityOutputMultiplier: { [Types.Rarity]: number } = { Common = 1, Uncommon = 1.5 }
local randomEggRarityChance: { [Types.Rarity]: number } = { Common = 0.8, Uncommon = 0.2 }
local randomEggBreedChance: { [Types.Breed]: number } = { KhoLon = 0.5, Mangosteen = 0.5 }
local hatchSeconds: { [Types.Rarity]: number } = { Common = 2 * 60, Uncommon = 5 * 60 }

-- Freezing Config does not freeze the tables inside it.
table.freeze(rarityOutputMultiplier)
table.freeze(randomEggRarityChance)
table.freeze(randomEggBreedChance)
table.freeze(hatchSeconds)

local Config = {
	maxPlayersPerServer = 6, -- one farm each

	-- A new player
	startingMoney = 0,
	startingChicken = table.freeze({ breed = "KhoLon" :: Types.Breed, rarity = "Common" :: Types.Rarity }),

	-- Income (one currency: money)
	layEggSeconds = 15, -- a Common layer
	rarityOutputMultiplier = rarityOutputMultiplier,
	eggSellPrice = 5,

	-- Random eggs and hatching
	randomEggPrice = 80,
	randomEggRarityChance = randomEggRarityChance,
	randomEggBreedChance = randomEggBreedChance,
	hatchSeconds = hatchSeconds,
	incubatorSlots = 1, -- eggs hatching at once; M1 has one incubator model

	maxChickens = 6,
}

return table.freeze(Config)

--!strict
-- Every balance number, from the tables in issues #2 and #16. Adjustable after playtests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local rarityOutputMultiplier: { [Types.Rarity]: number } = { Common = 1, Uncommon = 1.5 }
local randomEggRarityChance: { [Types.Rarity]: number } = { Common = 0.8, Uncommon = 0.2 }
local randomEggBreedChance: { [Types.Breed]: number } = { KhoLon = 0.5, Mangosteen = 0.5 }
local hatchSeconds: { [Types.Rarity]: number } = { Common = 2 * 60, Uncommon = 5 * 60 }

local reviveSeconds: { [Types.Rarity]: number } = { Common = 3 * 60, Uncommon = 5 * 60 }

local threats = {
	-- The first comes this long after nightfall, and the rest are spread over the night.
	firstSeconds = 15,
	betweenSeconds = 50,
	Snake = table.freeze({
		perNight = 2,
		speed = 5, -- studs a second
		health = 3, -- hits
		biteSeconds = 8, -- from when it reaches a chicken
	}),
	Ghost = table.freeze({
		perNight = 1,
		speed = 10,
		lightSeconds = 3, -- in the light, until it leaves
	}),
}
table.freeze(threats)

export type Crop = { seedPrice: number, sellPrice: number, growSeconds: number }
local crops: { [Types.CropName]: Crop } = {
	Lettuce = { seedPrice = 2, sellPrice = 4, growSeconds = 30 },
	Basil = { seedPrice = 4, sellPrice = 8, growSeconds = 1 * 60 },
	Kale = { seedPrice = 6, sellPrice = 13, growSeconds = 2 * 60 },
	Chilli = { seedPrice = 10, sellPrice = 20, growSeconds = 3 * 60 },
	Cabbage = { seedPrice = 14, sellPrice = 27, growSeconds = 4 * 60 },
	Tomato = { seedPrice = 18, sellPrice = 34, growSeconds = 5 * 60 },
	Cucumber = { seedPrice = 25, sellPrice = 49, growSeconds = 8 * 60 },
	LongBean = { seedPrice = 30, sellPrice = 60, growSeconds = 10 * 60 },
	Pumpkin = { seedPrice = 40, sellPrice = 85, growSeconds = 15 * 60 },
}
-- The order the shop and the seed bar list them in.
local cropOrder: { Types.CropName } = {
	"Lettuce",
	"Basil",
	"Kale",
	"Chilli",
	"Cabbage",
	"Tomato",
	"Cucumber",
	"LongBean",
	"Pumpkin",
}

-- Upgrades are bought in order, with money or Robux. `productId` is the Developer
-- Product from the Creator Dashboard; 0 means not made yet, which hides the Robux button.
export type Field = { price: number, productId: number }
export type Bag = { slots: number, price: number, productId: number }
local fields: { Field } = {
	{ price = 0, productId = 0 }, -- every player has the first
	{ price = 150, productId = 3756984989 },
	{ price = 400, productId = 3756985094 },
	{ price = 1000, productId = 3756985708 },
	{ price = 2500, productId = 3756985841 },
	{ price = 6000, productId = 3756985997 },
}
local bags: { Bag } = {
	{ slots = 4, price = 0, productId = 0 }, -- every player has the first
	{ slots = 8, price = 200, productId = 3756986343 },
	{ slots = 12, price = 800, productId = 3756986499 },
	{ slots = 16, price = 3000, productId = 3756986645 },
}

-- How fast crops grow in each weather, and how long it lasts. Good weather comes between rains.
export type WeatherConfig = { growthSpeed: number, minSeconds: number, maxSeconds: number }
local weather: { [Types.Weather]: WeatherConfig } = {
	Sunny = { growthSpeed = 1, minSeconds = 4 * 60, maxSeconds = 6 * 60 },
	Rain = { growthSpeed = 1.5, minSeconds = 90, maxSeconds = 150 },
	Storm = { growthSpeed = 2, minSeconds = 90, maxSeconds = 150 },
}

-- Freezing Config does not freeze the tables inside it.
table.freeze(rarityOutputMultiplier)
table.freeze(randomEggRarityChance)
table.freeze(randomEggBreedChance)
table.freeze(hatchSeconds)
table.freeze(reviveSeconds)
for _, list in { crops, cropOrder, fields, bags, weather } :: { any } do
	for _, item in list do
		if type(item) == "table" then
			table.freeze(item)
		end
	end
	table.freeze(list)
end

local Config = {
	maxPlayersPerServer = 6, -- one farm each

	-- A new player
	startingMoney = 0,
	startingChicken = table.freeze({ breed = "KhoLon" :: Types.Breed, rarity = "Common" :: Types.Rarity }),

	-- Income (one currency: money)
	layEggSeconds = 15, -- a Common layer
	rarityOutputMultiplier = rarityOutputMultiplier,
	eggSellPrice = 5,
	-- Petting (ลูบ) skips this much of the time a chicken takes per egg, once per egg.
	petTimeSkipped = 0.2,

	-- Random eggs and hatching
	randomEggPrice = 80,
	randomEggRarityChance = randomEggRarityChance,
	randomEggBreedChance = randomEggBreedChance,
	hatchSeconds = hatchSeconds,
	incubatorSlots = 1, -- eggs hatching at once; M1 has one incubator model

	maxChickens = 6,

	-- Threats (ศัตรู), which come to a farm at night. See server/Threat.
	threats = threats,
	-- Weapons. Half angles are degrees to each side of where the player faces.
	stick = table.freeze({ reach = 12, halfAngle = 180, cooldownSeconds = 0.5 }),
	waterGun = table.freeze({ reach = 45, halfAngle = 75, cooldownSeconds = 0.6, price = 300 }),
	flashlight = table.freeze({ reach = 40, halfAngle = 35 }),
	-- Reviving a dead chicken (D07): free after this long online, or at once with Robux.
	-- 0 means the Developer Product is not made yet, which hides the button.
	reviveSeconds = reviveSeconds,
	reviveProductId = 0,

	-- Crops
	crops = crops,
	cropOrder = cropOrder,
	starterSeeds = table.freeze({ crop = "Lettuce" :: Types.CropName, amount = 9 }),
	maxSeedsPerPurchase = 10,
	cellsPerField = 9,
	fields = fields,

	-- Day and night (D13), and the weather. Everyone in a server shares them.
	daySeconds = 8 * 60,
	nightSeconds = 3 * 60,
	weather = weather,
	stormChance = 0.25, -- when it starts to rain

	-- The bag holds seeds, vegetables and eggs. A slot holds one kind of item.
	bags = bags,
	itemsPerSlot = 10,
}

return table.freeze(Config)

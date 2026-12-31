--!strict
-- The eggs (ไข่) a player has: collected on the farm to sell, or bought to hatch. These change player data: call them inside
-- PlayerDataService.update.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Bag = require(script.Parent.Bag)

local EggStock = {}

local function add(byBreed: { [string]: { [string]: number } }, breed: Types.Breed, rarity: Types.Rarity)
	local byRarity = byBreed[breed] or {}
	byBreed[breed] = byRarity
	byRarity[rarity] = (byRarity[rarity] or 0) + 1
end

-- Picks a key of `chances`, whose values add up to 1. `roll` is from 0 to 1.
local function pick<K>(chances: { [K]: number }, roll: number): K
	local last: K
	for key, chance in chances do
		last = key :: any
		roll -= chance
		if roll < 0 then
			break
		end
	end
	return last -- also when rounding leaves a little of `roll`
end

-- Moves one egg from under a chicken to the player. False if there is none, or no room in
-- their bag.
function EggStock.collect(data: Types.PlayerData, chickenId: string): boolean
	local chicken = data.chickens[chickenId]
	if not chicken or chicken.uncollectedEggs < 1 or not Bag.hasRoomForEgg(data, chicken.rarity) then
		return false
	end
	chicken.uncollectedEggs -= 1
	add(data.eggs.Farm, chicken.breed, chicken.rarity)
	return true
end

-- Sells every egg collected on the farm, and returns how many. Eggs bought to hatch stay.
function EggStock.sellAll(data: Types.PlayerData): number
	local sold = 0
	for _, byRarity in data.eggs.Farm do
		for _, count in byRarity do
			sold += count
		end
	end
	data.eggs.Farm = {}
	data.money += sold * Config.eggSellPrice
	return sold
end

-- False and a reason if refused. `random` returns a number from 0 to 1.
function EggStock.buyRandom(data: Types.PlayerData, random: () -> number): (boolean, string?)
	if data.money < Config.randomEggPrice then
		return false, "NotEnoughMoney"
	end
	-- Every rarity must fit. Otherwise whether it is refused would depend on the roll, and
	-- a player could keep trying until they get the rarity that fits.
	for rarity in Config.randomEggRarityChance do
		if not Bag.hasRoomForEgg(data, rarity) then
			return false, "BagFull"
		end
	end
	data.money -= Config.randomEggPrice
	local rarity = pick(Config.randomEggRarityChance, random())
	local breed = pick(Config.randomEggBreedChance, random())
	add(data.eggs.Shop, breed, rarity)
	return true, nil
end

return EggStock

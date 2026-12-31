--!strict
-- What happens to an egg (ไข่) after it is laid. These change player data: call them inside
-- PlayerDataService.update.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local EggStock = {}

-- Moves one egg from under a chicken to the player. False if there is none.
function EggStock.collect(data: Types.PlayerData, chickenId: string): boolean
	local chicken = data.chickens[chickenId]
	if not chicken or chicken.uncollectedEggs < 1 then
		return false
	end
	chicken.uncollectedEggs -= 1

	local byBreed = data.eggs.Farm
	local byRarity = byBreed[chicken.breed] or {}
	byBreed[chicken.breed] = byRarity
	byRarity[chicken.rarity] = (byRarity[chicken.rarity] or 0) + 1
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

return EggStock

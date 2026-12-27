--!strict
-- How player data is made, changed and shown to the client. No state of its own:
-- PlayerDataService owns the data.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local PlayerData = {}

function PlayerData.new(newId: () -> string): Types.PlayerData
	return {
		coins = Config.startingCoins,
		produceEggs = 0,
		chickens = {
			{
				id = newId(),
				breed = Config.startingChicken.breed,
				rarity = Config.startingChicken.rarity,
			},
		},
		hatchEggs = {},
	}
end

function PlayerData.toSnapshot(data: Types.PlayerData): Types.PlayerDataSnapshot
	local chickens = {}
	for index, chicken in data.chickens do
		chickens[index] = table.clone(chicken)
	end

	-- Fields are listed one by one so that nothing added to an egg reaches the client by default.
	local hatchEggs = {}
	for index, egg in data.hatchEggs do
		hatchEggs[index] = { id = egg.id, rarity = egg.rarity, remainingSeconds = egg.remainingSeconds }
	end

	return {
		coins = data.coins,
		produceEggs = data.produceEggs,
		chickens = chickens,
		hatchEggs = hatchEggs,
	}
end

-- A negative amount takes coins away. Changes nothing and returns false if the
-- result would not be a whole number of coins, zero or more.
function PlayerData.addCoins(data: Types.PlayerData, amount: number): boolean
	local coins = data.coins + amount
	-- NaN and infinity give NaN here, which is not 0 either.
	if amount % 1 ~= 0 or coins < 0 then
		return false
	end
	data.coins = coins
	return true
end

return PlayerData

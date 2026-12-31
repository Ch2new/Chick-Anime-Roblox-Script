--!strict
-- Turns player data into what its owner's client may see. Fields are listed one by
-- one so that nothing added to the save reaches the client by default.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local Bag = require(script.Parent.Bag)

local PlayerSnapshot = {}

function PlayerSnapshot.from(data: Types.PlayerData): Types.PlayerDataSnapshot
	local chickens: { [string]: Types.Chicken } = {}
	for id, chicken in data.chickens do
		chickens[id] = {
			breed = chicken.breed,
			rarity = chicken.rarity,
			secondsUntilEgg = chicken.secondsUntilEgg,
			uncollectedEggs = chicken.uncollectedEggs,
		}
	end

	-- Adds the breeds together, which hides them.
	local eggs: { [string]: { [string]: number } } = {}
	for origin, byBreed in data.eggs do
		local byRarity: { [string]: number } = {}
		for _, counts in byBreed do
			for rarity, count in counts do
				byRarity[rarity] = (byRarity[rarity] or 0) + count
			end
		end
		eggs[origin] = byRarity
	end

	local incubators: { Types.IncubatorSnapshot } = {}
	for index, incubator in data.incubators do
		local egg = incubator.egg
		incubators[index] = {
			egg = if egg then { rarity = egg.rarity, origin = egg.origin } else nil,
			secondsRemaining = incubator.secondsRemaining,
		}
	end

	return {
		money = data.money,
		chickens = chickens,
		eggs = eggs,
		incubators = incubators,
		seeds = table.clone(data.seeds),
		vegetables = table.clone(data.vegetables),
		fields = data.fields,
		bag = data.bag,
		bagSlotsUsed = Bag.slotsUsed(data),
		hasWaterGun = data.hasWaterGun,
		savedRevivals = data.savedRevivals,
	}
end

return PlayerSnapshot

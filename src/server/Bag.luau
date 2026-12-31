--!strict
-- Counts the slots of a player's bag (กระเป๋า). Seeds, vegetables and eggs take space;
-- a slot holds up to Config.itemsPerSlot items of one kind.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local Bag = {}

local function slotsFor(count: number): number
	return math.ceil(count / Config.itemsPerSlot)
end

-- Eggs stack by rarity only: the player can't see an egg's breed, and its origin does not
-- make it a different item.
local function countEggs(data: Types.PlayerData): { [string]: number }
	local eggs: { [string]: number } = {}
	for _, byBreed in data.eggs do
		for _, byRarity in byBreed do
			for rarity, count in byRarity do
				eggs[rarity] = (eggs[rarity] or 0) + count
			end
		end
	end
	return eggs
end

function Bag.slotsUsed(data: Types.PlayerData): number
	local slots = 0
	for _, counts in { data.seeds, data.vegetables } do
		for _, count in counts do
			slots += slotsFor(count)
		end
	end

	for _, count in countEggs(data) do
		slots += slotsFor(count)
	end
	return slots
end

-- Adds to `counts`, which is data.seeds or data.vegetables. Returns false and changes
-- nothing if that needs a slot the bag does not have.
function Bag.add(data: Types.PlayerData, counts: { [string]: number }, name: string, amount: number): boolean
	local had = counts[name] or 0
	local newSlots = slotsFor(had + amount) - slotsFor(had)
	if newSlots > 0 and Bag.slotsUsed(data) + newSlots > Config.bags[data.bag].slots then
		return false
	end
	counts[name] = had + amount
	return true
end

function Bag.hasRoomForEgg(data: Types.PlayerData, rarity: string): boolean
	local had = countEggs(data)[rarity] or 0
	return slotsFor(had + 1) == slotsFor(had) or Bag.slotsUsed(data) < Config.bags[data.bag].slots
end

return Bag

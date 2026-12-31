--!strict
-- The death and revival of chickens (D07, D08). Only a threat kills one. It stays in the
-- collection, but does nothing until it is revived. Only time online is passed in. These
-- change player data: call them inside PlayerDataService.update or advance.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local ChickenLife = {}

function ChickenLife.isAlive(chicken: Types.Chicken): boolean
	return chicken.secondsUntilRevival == nil
end

-- False, changing nothing, if there is no such living chicken, or it is the player's last:
-- without any, a new player would have no eggs to sell.
function ChickenLife.kill(data: Types.PlayerData, id: string): boolean
	local living = 0
	for _, chicken in data.chickens do
		if ChickenLife.isAlive(chicken) then
			living += 1
		end
	end
	local chicken = data.chickens[id]
	if not chicken or not ChickenLife.isAlive(chicken) or living < 2 then
		return false
	end
	chicken.secondsUntilRevival = Config.reviveSeconds[chicken.rarity]
	return true
end

-- Returns whether the chicken came back to life.
function ChickenLife.advanceRevival(chicken: Types.Chicken, seconds: number): boolean
	local left = chicken.secondsUntilRevival
	if not left then
		return false
	end
	chicken.secondsUntilRevival = if left > seconds then left - seconds else nil
	return left <= seconds
end

local function longestDead(data: Types.PlayerData): Types.Chicken?
	local longest: Types.Chicken? = nil
	for _, chicken in data.chickens do
		local left = chicken.secondsUntilRevival
		if left and (not longest or left > longest.secondsUntilRevival :: number) then
			longest = chicken
		end
	end
	return longest
end

-- For a purchase that went through. The chicken it was for may have come back by itself
-- while the Robux window was open; then another gets it, or it is saved for later.
function ChickenLife.givePaidRevival(data: Types.PlayerData, id: string?)
	local chosen = if id then data.chickens[id] else nil
	local dead = if chosen and not ChickenLife.isAlive(chosen) then chosen else longestDead(data)
	if dead then
		dead.secondsUntilRevival = nil
	else
		data.savedRevivals += 1
	end
end

function ChickenLife.useSavedRevival(data: Types.PlayerData, id: string): boolean
	local chicken = data.chickens[id]
	if data.savedRevivals < 1 or not chicken or ChickenLife.isAlive(chicken) then
		return false
	end
	data.savedRevivals -= 1
	chicken.secondsUntilRevival = nil
	return true
end

return ChickenLife

--!strict
-- When a layer (ไก่ไข่) lays. Only time online is passed in, so nothing is laid offline (D05).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Flocks = require(ReplicatedStorage.Shared.Flocks)
local Types = require(ReplicatedStorage.Shared.Types)
local ChickenLife = require(script.Parent.ChickenLife)

local EggLaying = {}

-- A rarer chicken lays more often, so its output is multiplied without half eggs (D20).
function EggLaying.secondsPerEgg(rarity: Types.Rarity): number
	return Config.layEggSeconds / Config.rarityOutputMultiplier[rarity]
end

-- Changes `chicken`, and returns how many eggs it laid.
function EggLaying.advance(chicken: Types.Chicken, seconds: number): number
	local laid = 0
	chicken.secondsUntilEgg -= seconds
	while chicken.secondsUntilEgg <= 0 do
		chicken.secondsUntilEgg += EggLaying.secondsPerEgg(chicken.rarity)
		laid += 1
	end
	chicken.uncollectedEggs += laid
	if laid > 0 then
		chicken.petted = nil
	end
	return laid
end

-- Time for the chicken to be happy and then sit down to lay.
local SECONDS_AFTER_PETTING = Flocks.happySeconds + Flocks.secondsBeforeEgg

-- False if it was already petted for its next egg, is about to lay it, or is dead.
function EggLaying.canPet(chicken: Types.Chicken): boolean
	return ChickenLife.isAlive(chicken) and not chicken.petted and chicken.secondsUntilEgg > SECONDS_AFTER_PETTING
end

-- Brings the next egg closer. False, changing nothing, if the chicken can't be petted.
function EggLaying.pet(chicken: Types.Chicken): boolean
	if not EggLaying.canPet(chicken) then
		return false
	end
	local skipped = EggLaying.secondsPerEgg(chicken.rarity) * Config.petTimeSkipped
	chicken.secondsUntilEgg = math.max(SECONDS_AFTER_PETTING, chicken.secondsUntilEgg - skipped)
	chicken.petted = true
	return true
end

return EggLaying

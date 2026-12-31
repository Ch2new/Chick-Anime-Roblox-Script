--!strict
-- When a layer (ไก่ไข่) lays. Only time online is passed in, so nothing is laid offline (D05).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Flocks = require(ReplicatedStorage.Shared.Flocks)
local Types = require(ReplicatedStorage.Shared.Types)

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

-- Brings the next egg closer. False, changing nothing, if the chicken was already petted
-- for this egg or is about to lay it.
function EggLaying.pet(chicken: Types.Chicken): boolean
	if chicken.petted or chicken.secondsUntilEgg <= Flocks.secondsBeforeEgg then
		return false
	end
	local skipped = EggLaying.secondsPerEgg(chicken.rarity) * Config.petTimeSkipped
	-- Leaves time for the LayEgg clip.
	chicken.secondsUntilEgg = math.max(Flocks.secondsBeforeEgg, chicken.secondsUntilEgg - skipped)
	chicken.petted = true
	return true
end

return EggLaying

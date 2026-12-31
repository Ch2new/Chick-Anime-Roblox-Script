--!strict
-- What time it is in the game, from the seconds since a morning began. Dawn and dusk are
-- only how the light looks at the edges of the day, not phases of their own.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local SUNRISE, SUNSET = 6, 18 -- hours
local HALF_DAY_HOURS = 12

export type Now = {
	isNight: boolean,
	clockTime: number, -- for Lighting.ClockTime
	secondsLeft: number, -- until the day or night ends
}

local DayCycle = {}

function DayCycle.at(seconds: number): Now
	local time = seconds % (Config.daySeconds + Config.nightSeconds)
	if time < Config.daySeconds then
		return {
			isNight = false,
			clockTime = SUNRISE + HALF_DAY_HOURS * time / Config.daySeconds,
			secondsLeft = Config.daySeconds - time,
		}
	end
	local night = time - Config.daySeconds
	return {
		isNight = true,
		clockTime = (SUNSET + HALF_DAY_HOURS * night / Config.nightSeconds) % 24,
		secondsLeft = Config.nightSeconds - night,
	}
end

return DayCycle

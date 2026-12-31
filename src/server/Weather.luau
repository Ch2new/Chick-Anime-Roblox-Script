--!strict
-- Which weather comes next, and when. No Roblox APIs beyond requiring modules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local Weather = {}
Weather.__index = Weather

type State = { kind: Types.Weather, secondsLeft: number, roll: () -> number }
export type Weather = typeof(setmetatable({} :: State, Weather))

-- `roll` returns a random number from 0 up to 1.
function Weather.new(roll: () -> number): Weather
	local self = setmetatable({ kind = "Sunny", secondsLeft = 0, roll = roll } :: State, Weather)
	self:set("Sunny")
	return self
end

function Weather.set(self: Weather, kind: Types.Weather)
	local config = Config.weather[kind]
	self.kind = kind
	self.secondsLeft = config.minSeconds + (config.maxSeconds - config.minSeconds) * self.roll()
end

-- Returns whether the weather changed.
function Weather.advance(self: Weather, seconds: number): boolean
	self.secondsLeft -= seconds
	if self.secondsLeft > 0 then
		return false
	end
	if self.kind ~= "Sunny" then
		self:set("Sunny")
	else
		self:set(if self.roll() < Config.stormChance then "Storm" else "Rain")
	end
	return true
end

return Weather

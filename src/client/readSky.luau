--!strict
-- The time of day and the weather now, from the attributes that SkyService sets.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local Types = require(ReplicatedStorage.Shared.Types)

return function(): (DayCycle.Now, Types.Weather)
	local morningAt = Workspace:GetAttribute("MorningAt") :: number? or Workspace:GetServerTimeNow()
	local weather = Workspace:GetAttribute("Weather") :: Types.Weather? or "Sunny"
	return DayCycle.at(Workspace:GetServerTimeNow() - morningAt), weather
end

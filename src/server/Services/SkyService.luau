--!strict
-- The time of day and the weather, which everyone in the server shares. Neither is saved: a
-- new server starts on a sunny morning.
--
-- They are attributes of Workspace, so that late joiners get them too:
--   MorningAt: when a morning began, in Workspace:GetServerTimeNow() time. See DayCycle.
--   IsNight, Weather: anything that starts at night or in the rain, such as the threats,
--     can listen with GetAttributeChangedSignal.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local Types = require(ReplicatedStorage.Shared.Types)
local Weather = require(script.Parent.Parent.Weather)

local TICK_SECONDS = 1

local SkyService = {}

local weather = Weather.new(math.random)
local morningAt = 0

function SkyService.now(): DayCycle.Now
	return DayCycle.at(Workspace:GetServerTimeNow() - morningAt)
end

local function show()
	Workspace:SetAttribute("MorningAt", morningAt)
	Workspace:SetAttribute("IsNight", SkyService.now().isNight)
	Workspace:SetAttribute("Weather", weather.kind)
end

function SkyService.getGrowthSpeed(): number
	return Config.weather[weather.kind].growthSpeed
end

-- For testing. The weather changes again by itself as usual.
function SkyService.setWeather(kind: Types.Weather)
	weather:set(kind)
	show()
end

-- For testing: goes to the start of the next night or day. Returns whether it is night.
function SkyService.skipToNextDayOrNight(): boolean
	morningAt -= SkyService.now().secondsLeft
	show()
	return SkyService.now().isNight
end

function SkyService.init()
	morningAt = Workspace:GetServerTimeNow()
	show()
end

function SkyService.start()
	task.spawn(function()
		while true do
			weather:advance(task.wait(TICK_SECONDS))
			show()
		end
	end)
end

return SkyService

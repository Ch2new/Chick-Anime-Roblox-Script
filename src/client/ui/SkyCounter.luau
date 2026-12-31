--!strict
-- The weather, how long the day or night still lasts, and what rain does for the crops.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Config = require(ReplicatedStorage.Shared.Config)
local readSky = require(script.Parent.Parent.readSky)
local Counter = require(script.Parent.Counter)
local theme = require(script.Parent.theme)

local REFRESH_SECONDS = 0.25

local function describe(): string
	local now, weather = readSky()
	local icon = if weather == "Storm" then "⛈️" elseif weather == "Rain" then "🌧️" elseif now.isNight then "🌙" else "☀️"
	local left = math.ceil(now.secondsLeft)
	local text = string.format("%s %s %d:%02d", icon, if now.isNight then "กลางคืน" else "กลางวัน", left // 60, left % 60)
	local speed = Config.weather[weather].growthSpeed
	return if speed > 1 then `{text}  ผักโต ×{speed}` else text
end

local function SkyCounter(props: { order: number })
	local text, setText = React.useBinding(describe())
	React.useEffect(function()
		local thread = task.spawn(function()
			while true do
				setText(describe())
				task.wait(REFRESH_SECONDS)
			end
		end)
		return function()
			task.cancel(thread)
		end
	end, {})

	return React.createElement(Counter, { order = props.order, text = text, color = theme.sky })
end

return SkyCounter

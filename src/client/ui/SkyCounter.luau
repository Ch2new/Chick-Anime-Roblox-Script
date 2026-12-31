--!strict
-- The weather, how long the day or night still lasts, and what rain does for the crops.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Config = require(ReplicatedStorage.Shared.Config)
local formatTime = require(script.Parent.Parent.formatTime)
local readSky = require(script.Parent.Parent.readSky)
local Counter = require(script.Parent.Counter)
local theme = require(script.Parent.theme)

local REFRESH_SECONDS = 0.25
local RAIN_ICONS: { [string]: string } = { Rain = "🌧️", Storm = "⛈️" }

local function describe(): string
	local now, weather = readSky()
	local icon = RAIN_ICONS[weather] or (if now.isNight then "🌙" else "☀️")
	local name = if now.isNight then "กลางคืน" else "กลางวัน"
	local text = `{icon} {name} {formatTime(now.secondsLeft)}`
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

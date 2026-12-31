--!strict
-- How the time of day and the weather look and sound. A sunny day looks as the place file has
-- it; the rest is mixed in from there.

local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Rain = require(script.Parent.Rain)
local playUiSound = require(script.Parent.playUiSound)
local readSky = require(script.Parent.readSky)
local sounds = require(script.Parent.sounds)

local REFRESH_SECONDS = 0.1
local CHANGE_SECONDS = 6 -- for the weather to change completely
local RAIN_VOLUME = 0.35

-- How overcast it is, and how hard it rains, from 0 to 1.
local LOOKS = {
	Sunny = { gloom = 0, rain = 0 },
	Rain = { gloom = 0.75, rain = 0.5 },
	Storm = { gloom = 1, rain = 1 },
}
-- What the sky becomes when it is completely overcast.
local GLOOM_BRIGHTNESS = 0.4 -- of the usual
local GLOOM_DENSITY = 0.42
local GLOOM_COLOR = Color3.fromRGB(150, 160, 172)
local NIGHT_AMBIENT = Color3.fromRGB(78, 88, 128) -- moonlight, bright enough to farm by

-- Soft and seldom, for players who are sensitive to flashes.
local FLASH_BRIGHTNESS = 0.18
local FLASH_SECONDS = 0.7
local MIN_LIGHTNING_SECONDS, MAX_LIGHTNING_SECONDS = 8, 18

local SkyController = {}

local function approach(value: number, goal: number, step: number): number
	return if value < goal then math.min(goal, value + step) else math.max(goal, value - step)
end

-- 0 by day and 1 by night, with an hour of dawn and dusk around 6:00 and 18:00.
local function darkness(clockTime: number): number
	return math.clamp(math.abs(clockTime - 12) - 5.5, 0, 1)
end

local function lightning(flash: ColorCorrectionEffect)
	flash.Brightness = FLASH_BRIGHTNESS
	TweenService:Create(flash, TweenInfo.new(FLASH_SECONDS), { Brightness = 0 }):Play()
	task.delay(0.5 + math.random() * 1.5, playUiSound, sounds.thunder, 0.5, 0.8 + math.random() * 0.2)
end

local function run()
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local dayBrightness, dayAmbient = Lighting.Brightness, Lighting.OutdoorAmbient
	local clearDensity = if atmosphere then atmosphere.Density else 0
	local clearColor = if atmosphere then atmosphere.Color else GLOOM_COLOR

	local flash = Instance.new("ColorCorrectionEffect")
	flash.Name = "Lightning"
	flash.Parent = Lighting

	local clouds = Instance.new("Clouds")
	clouds.Color = GLOOM_COLOR
	clouds.Parent = Workspace.Terrain

	local rainSound = Instance.new("Sound")
	rainSound.Name = "Rain"
	rainSound.SoundId = sounds.rain
	rainSound.Looped = true
	rainSound.Volume = 0
	rainSound.Parent = SoundService

	local rain = Rain.new()
	local gloom, wetness = 0, 0
	local untilLightning = MIN_LIGHTNING_SECONDS
	local elapsed = CHANGE_SECONDS -- a player who joins in the rain sees it at once
	while true do
		local now, weather = readSky()
		local look = LOOKS[weather]
		gloom = approach(gloom, look.gloom, elapsed / CHANGE_SECONDS)
		wetness = approach(wetness, look.rain, elapsed / CHANGE_SECONDS)

		Lighting.ClockTime = now.clockTime
		Lighting.Brightness = dayBrightness * (1 + (GLOOM_BRIGHTNESS - 1) * gloom)
		Lighting.OutdoorAmbient = dayAmbient:Lerp(NIGHT_AMBIENT, darkness(now.clockTime))
		if atmosphere then
			atmosphere.Density = clearDensity + (GLOOM_DENSITY - clearDensity) * gloom
			atmosphere.Color = clearColor:Lerp(GLOOM_COLOR, gloom)
		end
		clouds.Enabled = gloom > 0
		clouds.Cover = math.min(1, 0.5 + 0.7 * gloom)
		clouds.Density = gloom

		rain:update(wetness)
		rainSound.Volume = RAIN_VOLUME * wetness
		if rainSound.Playing ~= (wetness > 0) then
			rainSound.Playing = wetness > 0
		end

		if weather == "Storm" then
			untilLightning -= elapsed
			if untilLightning <= 0 then
				untilLightning = math.random(MIN_LIGHTNING_SECONDS, MAX_LIGHTNING_SECONDS)
				lightning(flash)
			end
		end
		elapsed = task.wait(REFRESH_SECONDS)
	end
end

function SkyController.start()
	task.spawn(run)
end

return SkyController

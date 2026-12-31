--!strict
-- The sounds a chicken makes. They fade with distance, and only a few play at once.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Flocks = require(ReplicatedStorage.Shared.Flocks)
local sounds = require(script.Parent.sounds)

local CLUCK_CHANCE = 0.25 -- each time a chicken starts to walk, eat or stand
local NEAR, FAR = 10, 50 -- studs: full volume, and silence
local MAX_SECONDS = 5 -- also cleans up a sound that never loads
-- A step this old was not just started: the player joined during it.
local FRESH_SECONDS = 0.5
-- A sound does not play if this many already do. Being petted is always answered.
local CLUCK_LIMIT, LAY_LIMIT = 2, 4

local ChickenVoice = {}
ChickenVoice.__index = ChickenVoice

type State = { body: Instance, pitch: number, step: number }
export type Voice = typeof(setmetatable({} :: State, ChickenVoice))

local playing = 0

function ChickenVoice.new(body: Instance): Voice
	-- Each chicken sounds a little different.
	return setmetatable({ body = body, pitch = 1 + math.random() * 0.25, step = 0 } :: State, ChickenVoice)
end

local function play(self: Voice, id: string, volume: number, pitch: number, limit: number)
	if playing >= limit then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = self.pitch * pitch
	sound.RollOffMode = Enum.RollOffMode.Linear
	sound.RollOffMinDistance = NEAR
	sound.RollOffMaxDistance = FAR
	playing += 1
	-- Also fires when the chicken leaves.
	sound.Destroying:Once(function()
		playing -= 1
	end)
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound.Parent = self.body
	sound:Play()
	task.delay(MAX_SECONDS, sound.Destroy, sound)
end

-- Call when the chicken starts a step, which began `elapsed` seconds ago.
function ChickenVoice.startStep(self: Voice, action: string, elapsed: number)
	self.step += 1
	if elapsed > FRESH_SECONDS then
		return
	end
	if action == "Happy" then
		play(self, sounds.happy, 0.5, 1.2, math.huge)
	elseif action == "LayEgg" then
		local step = self.step
		task.delay(Flocks.secondsBeforeEgg - elapsed, function()
			if self.step == step and self.body.Parent then
				play(self, sounds.lay, 0.5, 1, LAY_LIMIT)
			end
		end)
	elseif math.random() < CLUCK_CHANCE then
		play(self, sounds.clucks[math.random(#sounds.clucks)], 0.35, 1.05, CLUCK_LIMIT)
	end
end

return ChickenVoice

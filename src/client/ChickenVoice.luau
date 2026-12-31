--!strict
-- The sounds a chicken makes. They fade with distance, and only a few play at once.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Flocks = require(ReplicatedStorage.Shared.Flocks)
local sounds = require(script.Parent.sounds)

local CLUCK_CHANCE = 0.3 -- each time a chicken starts to walk or eat
local NEAR, FAR = 10, 50 -- studs: full volume, and silence
local MAX_SECONDS = 5 -- also cleans up a sound that never loads
-- A sound does not play if this many already do, so the ones that matter more get more room.
local CLUCK_LIMIT, LAY_LIMIT, HAPPY_LIMIT = 2, 4, 6

local ChickenVoice = {}
ChickenVoice.__index = ChickenVoice

type State = { body: BasePart, pitch: number, step: number }
export type Voice = typeof(setmetatable({} :: State, ChickenVoice))

local playing = 0

function ChickenVoice.new(body: BasePart): Voice
	-- Each chicken sounds a little different.
	return setmetatable({ body = body, pitch = 1 + math.random() * 0.25, step = 0 } :: State, ChickenVoice)
end

local function play(self: Voice, id: string, volume: number, pitch: number, limit: number)
	-- One too far to hear must not take the place of one that is near.
	local camera = Workspace.CurrentCamera
	if playing >= limit or not camera or (camera.CFrame.Position - self.body.Position).Magnitude > FAR then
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
	if action == "Happy" then
		play(self, sounds.happy, 0.5, 1.2, HAPPY_LIMIT)
	elseif action == "LayEgg" then
		local step = self.step
		task.delay(Flocks.secondsBeforeEgg - elapsed, function()
			if self.step == step and self.body.Parent then
				play(self, sounds.lay, 0.5, 1, LAY_LIMIT)
			end
		end)
	elseif action ~= "Idle" and action ~= "Dead" and math.random() < CLUCK_CHANCE then
		play(self, sounds.clucks[math.random(#sounds.clucks)], 0.35, 1.05, CLUCK_LIMIT)
	end
end

return ChickenVoice

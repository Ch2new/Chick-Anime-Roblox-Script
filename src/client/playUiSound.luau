--!strict
-- Plays a sound that comes from no place in the world.

local SoundService = game:GetService("SoundService")

local MAX_SECONDS = 5 -- also cleans up a sound that never loads

return function(id: string, volume: number, pitch: number)
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = pitch
	sound.Parent = SoundService
	sound:Play()
	task.delay(MAX_SECONDS, sound.Destroy, sound)
end

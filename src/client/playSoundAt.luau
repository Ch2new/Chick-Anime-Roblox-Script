--!strict
-- Plays a sound that comes from a part, and fades with distance.

local NEAR, FAR = 15, 90 -- studs: full volume, and silence
local MAX_SECONDS = 5 -- also cleans up a sound that never loads

return function(part: BasePart, id: string, volume: number, pitch: number)
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = pitch
	sound.RollOffMode = Enum.RollOffMode.Linear
	sound.RollOffMinDistance = NEAR
	sound.RollOffMaxDistance = FAR
	sound.Parent = part
	sound:Play()
	task.delay(MAX_SECONDS, sound.Destroy, sound)
end

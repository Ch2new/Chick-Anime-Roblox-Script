--!strict
-- The pitch of the pop for each egg picked up: eggs in a row climb a scale. No Roblox APIs.

local PAUSE_SECONDS = 1.5 -- after which the next egg starts again from the bottom
local SEMITONES = { 0, 2, 4, 7, 9, 12 } -- a pentatonic scale, on which any run sounds right

return function(): (now: number) -> number
	local step = 0
	local lastAt = -math.huge
	return function(now: number): number
		step = if now - lastAt > PAUSE_SECONDS then 1 else math.min(step + 1, #SEMITONES)
		lastAt = now
		return 2 ^ (SEMITONES[step] / 12)
	end
end

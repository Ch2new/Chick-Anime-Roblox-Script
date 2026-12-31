--!strict
-- Which seed the Plant button uses. Until the player chooses, it is the first they have.
-- Running out of the chosen seed gives nil, not another seed: a player tapping quickly
-- could otherwise plant an expensive one by mistake.
return function(chosen: string?, seeds: { [string]: number }, order: { string }): string?
	if chosen then
		return if (seeds[chosen] or 0) > 0 then chosen else nil
	end
	for _, crop in order do
		if (seeds[crop] or 0) > 0 then
			return crop
		end
	end
	return nil
end

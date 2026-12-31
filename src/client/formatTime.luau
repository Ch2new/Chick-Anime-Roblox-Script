--!strict
-- Seconds as minutes and seconds, rounded up: 90 is "1:30".

return function(seconds: number): string
	local whole = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

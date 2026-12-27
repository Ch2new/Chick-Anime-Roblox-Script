--!strict
-- Runs `callback` in its own thread and stops it if it yields. Returns true and its
-- results, or false and a message with a traceback if it yielded or errored.
local function runWithoutYield(callback: (...any) -> ...any, ...: any): (boolean, ...any)
	local thread = coroutine.create(callback)
	local results = table.pack(coroutine.resume(thread, ...))
	if not results[1] then
		return false, `{results[2]}\n{debug.traceback(thread)}`
	end
	if coroutine.status(thread) ~= "dead" then
		local trace = debug.traceback(thread)
		coroutine.close(thread)
		return false, `yielded and was stopped\n{trace}`
	end
	return table.unpack(results, 1, results.n)
end

return runWithoutYield

--!strict
-- The checks every client request passes before its handler runs. No Roblox APIs
-- beyond requiring the shared types; RequestService supplies them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

type Reply = Types.Reply
export type Handler = (player: any, ...any) -> (boolean, string?)

type Options = {
	isLoaded: (player: any) -> boolean,
	now: () -> number,
	burst: number, -- requests a player can send at once
	perSecond: number, -- how fast the allowance refills
	warn: (message: string) -> (),
}

type Bucket = { tokens: number, updatedAt: number }

local RequestGate = {}
RequestGate.__index = RequestGate

export type RequestGate = typeof(setmetatable({} :: { options: Options, buckets: { [any]: Bucket } }, RequestGate))

local function fail(reason: string): Reply
	return { ok = false, reason = reason }
end

function RequestGate.new(options: Options): RequestGate
	return setmetatable({ options = options, buckets = {} :: { [any]: Bucket } }, RequestGate)
end

local function takeToken(self: RequestGate, player: any): boolean
	local options = self.options
	local now = options.now()
	local bucket = self.buckets[player]
	if not bucket then
		bucket = { tokens = options.burst, updatedAt = now }
		self.buckets[player] = bucket
	end

	bucket.tokens = math.min(options.burst, bucket.tokens + (now - bucket.updatedAt) * options.perSecond)
	bucket.updatedAt = now

	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

local function argumentsMatch(argTypes: { string }, ...: any): boolean
	if select("#", ...) ~= #argTypes then
		return false
	end

	for index, expected in argTypes do
		local value = select(index, ...)
		if typeof(value) ~= expected then
			return false
		end
		-- NaN and infinities are numbers, but break any sum they reach.
		if expected == "number" and (value ~= value or math.abs(value) == math.huge) then
			return false
		end
	end

	return true
end

function RequestGate.run(
	self: RequestGate,
	player: any,
	argTypes: { string },
	handler: Handler,
	...: any
): Reply
	-- Checked first, so a player who has left does not get a new rate limit bucket.
	if not self.options.isLoaded(player) then
		return fail("NotLoaded")
	end
	if not takeToken(self, player) then
		return fail("RateLimited")
	end
	if not argumentsMatch(argTypes, ...) then
		return fail("BadArguments")
	end

	-- A handler that yields could be entered again before it finishes (and spend the
	-- same coins twice), so it runs in its own thread and is stopped if it yields.
	local thread = coroutine.create(handler)
	local resumed, ok, reason = coroutine.resume(thread, player, ...)
	if not resumed then
		self.options.warn(`Request handler error: {ok}\n{debug.traceback(thread)}`)
		return fail("ServerError")
	end
	if coroutine.status(thread) ~= "dead" then
		self.options.warn(`Request handler yielded and was stopped\n{debug.traceback(thread)}`)
		coroutine.close(thread)
		return fail("ServerError")
	end

	return { ok = ok == true, reason = reason :: any }
end

function RequestGate.forget(self: RequestGate, player: any)
	self.buckets[player] = nil
end

return RequestGate

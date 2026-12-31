--!strict
-- What a chicken does on its farm, one step at a time. No Roblox APIs beyond requiring modules: ChickenService
-- turns x and z into places in the yard.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Flocks = require(ReplicatedStorage.Shared.Flocks)

export type Action = "Idle" | "Eat" | "Walk" | "LayEgg" | "Happy" | "Scared" | "Dead"
export type Area = { minX: number, maxX: number, minZ: number, maxZ: number }
export type Step = {
	action: Action,
	-- The same place unless the chicken walks.
	fromX: number,
	fromZ: number,
	toX: number,
	toZ: number,
	startedAt: number,
	endsAt: number,
}

local WALK_SPEED = 2 -- studs per second
local MIN_WALK = 3 -- studs; a shorter walk looks like a twitch
local EAT_SECONDS = 3.2 -- one round of the Eat clip
local LAY_SECONDS = 4 -- the whole LayEgg clip
local UNTIL_TOLD_SECONDS = 3600

local ChickenBehavior = {}

local function stay(action: Action, x: number, z: number, now: number, seconds: number): Step
	return { action = action, fromX = x, fromZ = z, toX = x, toZ = z, startedAt = now, endsAt = now + seconds }
end

-- `random` returns a number from 0 to 1, here and below.
function ChickenBehavior.randomPlace(area: Area, random: () -> number): (number, number)
	return area.minX + random() * (area.maxX - area.minX), area.minZ + random() * (area.maxZ - area.minZ)
end

local function rest(x: number, z: number, now: number, random: () -> number): Step
	if random() < 0.5 then
		return stay("Eat", x, z, now, EAT_SECONDS * (if random() < 0.5 then 1 else 2))
	end
	return stay("Idle", x, z, now, 2 + random() * 3)
end

function ChickenBehavior.position(step: Step, now: number): (number, number)
	local alpha = math.clamp((now - step.startedAt) / (step.endsAt - step.startedAt), 0, 1)
	return step.fromX + (step.toX - step.fromX) * alpha, step.fromZ + (step.toZ - step.fromZ) * alpha
end

function ChickenBehavior.first(area: Area, random: () -> number, now: number): Step
	local x, z = ChickenBehavior.randomPlace(area, random)
	return rest(x, z, now, random)
end

function ChickenBehavior.next(step: Step, now: number, area: Area, random: () -> number): Step
	local x, z = ChickenBehavior.position(step, now)
	if step.action ~= "Idle" and step.action ~= "Eat" then
		return rest(x, z, now, random)
	end

	local toX, toZ = ChickenBehavior.randomPlace(area, random)
	local distance = math.sqrt((toX - x) ^ 2 + (toZ - z) ^ 2)
	if distance < MIN_WALK then
		return rest(x, z, now, random)
	end
	return {
		action = "Walk",
		fromX = x,
		fromZ = z,
		toX = toX,
		toZ = toZ,
		startedAt = now,
		endsAt = now + distance / WALK_SPEED,
	}
end

function ChickenBehavior.layEgg(step: Step, now: number): Step
	local x, z = ChickenBehavior.position(step, now)
	return stay("LayEgg", x, z, now, LAY_SECONDS)
end

-- Until the caller ends it.
function ChickenBehavior.scared(step: Step, now: number): Step
	local x, z = ChickenBehavior.position(step, now)
	return stay("Scared", x, z, now, UNTIL_TOLD_SECONDS)
end

function ChickenBehavior.dead(step: Step, now: number, seconds: number): Step
	local x, z = ChickenBehavior.position(step, now)
	return stay("Dead", x, z, now, seconds)
end

function ChickenBehavior.happy(step: Step, now: number): Step
	local x, z = ChickenBehavior.position(step, now)
	return stay("Happy", x, z, now, Flocks.happySeconds)
end

return ChickenBehavior

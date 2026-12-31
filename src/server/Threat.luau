--!strict
-- What a threat (ศัตรู) does on its visit to a farm, and which ones visit in a night. A snake
-- crawls to a chicken and kills it unless it is hit in time. A ghost scares the chickens until
-- it is lit up. No Roblox APIs beyond requiring modules: ThreatService says where the target is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local STOP_STUDS = 3 -- from its target
local LEAVE_SPEED = 20 -- studs a second

-- Come, then Coil (a snake about to bite) or Haunt (a ghost), then Leave, then Gone.
export type State = "Come" | "Coil" | "Haunt" | "Leave" | "Gone"
export type Visit = { kind: Types.ThreatKind, at: number }

local Threat = {}
Threat.__index = Threat

type Fields = {
	kind: Types.ThreatKind,
	state: State,
	x: number,
	z: number,
	homeX: number,
	homeZ: number,
	health: number, -- hits a snake still takes
	untilBite: number, -- seconds, once it coils
	lit: number, -- seconds a ghost has been in the light
}
export type Threat = typeof(setmetatable({} :: Fields, Threat))

-- In order, with `at` in seconds after nightfall. `roll` returns a random number from 0 up to 1.
function Threat.planNight(roll: () -> number): { Visit }
	local kinds: { Types.ThreatKind } = {}
	for _ = 1, Config.threats.Snake.perNight do
		table.insert(kinds, "Snake")
	end
	for _ = 1, Config.threats.Ghost.perNight do
		table.insert(kinds, math.floor(roll() * (#kinds + 1)) + 1, "Ghost")
	end
	local plan: { Visit } = {}
	for index, kind in kinds do
		plan[index] = { kind = kind, at = Config.threats.firstSeconds + (index - 1) * Config.threats.betweenSeconds }
	end
	return plan
end

-- It leaves to where it came from, which is x and z.
function Threat.new(kind: Types.ThreatKind, x: number, z: number): Threat
	return setmetatable({
		kind = kind,
		state = "Come",
		x = x,
		z = z,
		homeX = x,
		homeZ = z,
		health = Config.threats.Snake.health,
		untilBite = Config.threats.Snake.biteSeconds,
		lit = 0,
	} :: Fields, Threat)
end

-- Goes towards a place, and returns whether it is within `stop` studs of it.
local function approach(self: Threat, x: number, z: number, step: number, stop: number): boolean
	local dx, dz = x - self.x, z - self.z
	local distance = math.sqrt(dx * dx + dz * dz)
	local left = distance - stop
	if left > 0 then
		local part = math.min(step, left) / distance
		self.x += dx * part
		self.z += dz * part
	end
	return left <= step
end

-- Call often, with where its target is now, or without if there is none. Returns "Bite" at
-- the moment a snake bites.
function Threat.advance(self: Threat, seconds: number, targetX: number?, targetZ: number?): "Bite"?
	if self.state == "Leave" then
		if approach(self, self.homeX, self.homeZ, LEAVE_SPEED * seconds, 0) then
			self.state = "Gone"
		end
	elseif self.state == "Gone" then
		return nil
	elseif not targetX or not targetZ then
		self.state = "Leave"
	elseif self.state == "Come" then
		if approach(self, targetX, targetZ, Config.threats[self.kind].speed * seconds, STOP_STUDS) then
			self.state = if self.kind == "Snake" then "Coil" else "Haunt"
		end
	elseif self.state == "Coil" then
		self.untilBite -= seconds
		if self.untilBite <= 0 then
			self.state = "Leave"
			return "Bite"
		end
	end
	return nil
end

function Threat.leave(self: Threat)
	if self.state ~= "Gone" then
		self.state = "Leave"
	end
end

-- Whether it is still a danger, and not on its way out.
function Threat.isActive(self: Threat): boolean
	return self.state ~= "Leave" and self.state ~= "Gone"
end

function Threat.isHaunting(self: Threat): boolean
	return self.state == "Haunt"
end

-- With a weapon. Returns false if that does nothing to it.
function Threat.hit(self: Threat): boolean
	if self.kind ~= "Snake" or not self:isActive() then
		return false
	end
	self.health -= 1
	if self.health <= 0 then
		self:leave()
	end
	return true
end

function Threat.shine(self: Threat, seconds: number)
	if self.kind ~= "Ghost" or not self:isActive() then
		return
	end
	self.lit += seconds
	if self.lit >= Config.threats.Ghost.lightSeconds then
		self:leave()
	end
end

return Threat

--!strict
-- A snake made of a head and a chain of body pieces. It trails behind its head as it crawls,
-- and curls up with its head raised when it is about to bite.

local PIECES = 14
local NECK = 3 -- pieces that hold the head up when it is coiled
local SPACING = 0.8 -- studs between the thickest pieces
local HEAD_HEIGHT, BODY_HEIGHT = 0.75, 0.5 -- above the ground
local RAISED_HEIGHT = 2.7
local COIL_RADIUS = 1.45
local COIL_SECONDS = 0.6
local WIGGLE_STUDS, WIGGLE_SPEED, WIGGLE_PER_PIECE = 0.45, 7, 0.75

local SnakeModel = {}
SnakeModel.__index = SnakeModel

type State = {
	model: Model,
	head: BasePart,
	pieces: { BasePart },
	trail: { Vector3 }, -- where each piece lies on the ground when it crawls
	facing: Vector3,
	coil: number, -- from 0, crawling, to 1, curled up
	time: number,
}
export type SnakeModel = typeof(setmetatable({} :: State, SnakeModel))

local function thickness(index: number): number
	local toTail = index / PIECES
	return if toTail < 0.25 then 0.85 else 1.05 - 0.8 * math.max(0, toTail - 0.4) / 0.6
end

-- `models` has SnakeHead and SnakeBody.
function SnakeModel.new(models: Instance, position: Vector3, facing: Vector3): SnakeModel
	local model = Instance.new("Model")
	model.Name = "Snake"
	local head = (models:WaitForChild("SnakeHead") :: BasePart):Clone()
	head.Parent = model
	local pieces: { BasePart }, trail: { Vector3 } = {}, {}
	local behind = 0
	for index = 1, PIECES do
		local piece = (models:WaitForChild("SnakeBody") :: BasePart):Clone()
		piece.Size *= thickness(index)
		piece.Parent = model
		pieces[index] = piece
		behind += SPACING * thickness(index)
		trail[index] = position - facing * behind
	end
	model.PrimaryPart = head
	return setmetatable({
		model = model,
		head = head,
		pieces = pieces,
		trail = trail,
		facing = facing,
		coil = 0,
		time = 0,
	} :: State, SnakeModel)
end

-- Where a piece is when the snake is curled up around `center`: a ring, and then up to the head.
local function coiled(index: number, center: Vector3, facing: Vector3): Vector3
	if index <= NECK then
		local down = index / (NECK + 1)
		local height = RAISED_HEIGHT + (BODY_HEIGHT - RAISED_HEIGHT) * down
		return center + facing * (0.5 - math.sin(down * math.pi) * 0.9) + Vector3.new(0, height, 0)
	end
	local angle = (index - NECK) / (PIECES - NECK) * 2 * math.pi
	local side = facing:Cross(Vector3.yAxis)
	return center
		+ (facing * -math.cos(angle) + side * math.sin(angle)) * COIL_RADIUS
		+ Vector3.new(0, BODY_HEIGHT * thickness(index), 0)
end

-- `position` is where its head is, on the ground.
function SnakeModel.draw(self: SnakeModel, position: Vector3, facing: Vector3, isCoiled: boolean, seconds: number)
	self.time += seconds
	self.facing = facing
	local change = seconds / COIL_SECONDS
	self.coil = math.clamp(self.coil + (if isCoiled then change else -change), 0, 1)
	local blend = self.coil * self.coil * (3 - 2 * self.coil)

	local sway = facing:Cross(Vector3.yAxis) * math.sin(self.time * 3) * 0.2 * blend
	local headAt = position + Vector3.new(0, HEAD_HEIGHT + (RAISED_HEIGHT + 0.3 - HEAD_HEIGHT) * blend, 0) + sway
	self.head:PivotTo(CFrame.lookAlong(headAt + facing * 0.5 * blend, facing))

	local ahead, aheadDrawn = position, headAt
	for index, piece in self.pieces do
		local offset = self.trail[index] - ahead
		-- Each piece is pulled along by the one ahead of it.
		local along = if offset.Magnitude > 0.01 then offset.Unit else -facing
		local spacing = SPACING * thickness(index)
		if offset.Magnitude > spacing then
			self.trail[index] = ahead + along * spacing
		end
		ahead = self.trail[index]

		local wave = math.sin(self.time * WIGGLE_SPEED - index * WIGGLE_PER_PIECE) * WIGGLE_STUDS
		local crawling = ahead
			+ along:Cross(Vector3.yAxis) * wave * math.min(1, index / 3)
			+ Vector3.new(0, BODY_HEIGHT * thickness(index), 0)
		local at = crawling:Lerp(coiled(index, position, facing), blend)
		local toward = aheadDrawn - at
		piece:PivotTo(if toward.Magnitude > 0.05 then CFrame.lookAlong(at, toward.Unit) else CFrame.new(at))
		aheadDrawn = at
	end
end

return SnakeModel

--!strict
-- Plays a chicken's clips by moving its bones from code. Roblox only plays an uploaded
-- animation in experiences owned by the account that uploaded it, so the clips are data
-- here instead. They are made in Blender: see art/kho-lon/export_roblox.py.

local EncodingService = game:GetService("EncodingService")

local source = require(script.KhoLonClips)

export type ClipName = "Idle" | "Walk" | "Eat" | "LayEgg" | "Happy" | "Sleep"
-- frames[frame][bone], evenly spaced over `seconds`.
type Clip = { seconds: number, looped: boolean, frames: { { CFrame } } }

local FADE_SECONDS = 0.2
local CHANNELS = 6 -- per bone: position, then the x, y and z of a quaternion

local function decode(raw: any): Clip
	local keys = EncodingService:Base64Decode(buffer.fromstring(raw.keys))
	local frames: { { CFrame } } = {}
	local offset = 0
	for frame = 1, raw.frames do
		local values = table.create(#source.bones * CHANNELS, 0)
		for _, channel in raw.channels do
			values[channel + 1] = buffer.readi16(keys, offset)
			offset += 2
		end
		local pose: { CFrame } = {}
		for bone = 1, #source.bones do
			local at = (bone - 1) * CHANNELS
			local x = values[at + 4] * source.rotationUnit
			local y = values[at + 5] * source.rotationUnit
			local z = values[at + 6] * source.rotationUnit
			pose[bone] = CFrame.new(
				values[at + 1] * source.positionUnit,
				values[at + 2] * source.positionUnit,
				values[at + 3] * source.positionUnit,
				x,
				y,
				z,
				math.sqrt(math.max(0, 1 - x * x - y * y - z * z))
			)
		end
		frames[frame] = pose
	end
	return { seconds = raw.seconds, looped = raw.looped, frames = frames }
end

local clips: { [string]: Clip } = {}
for name, raw in source.clips :: { [string]: any } do
	clips[name] = decode(raw)
end

local ChickenAnimations = {}
ChickenAnimations.__index = ChickenAnimations

type State = { bones: { Bone }, clip: Clip, time: number, rate: number, fadeFrom: { CFrame }, fade: number }
export type Animator = typeof(setmetatable({} :: State, ChickenAnimations))

-- `model` needs the bones of the Kho Lon rig.
function ChickenAnimations.new(model: Instance): Animator
	local bones = table.create(#source.bones)
	for index, name in source.bones do
		bones[index] = model:FindFirstChild(name, true) :: Bone
	end
	return setmetatable(
		{ bones = bones, clip = clips.Idle, time = 0, rate = 1, fadeFrom = {}, fade = 1 } :: State,
		ChickenAnimations
	)
end

-- Fades from the current pose. `time` is where in the clip to start.
function ChickenAnimations.play(self: Animator, name: ClipName, rate: number, time: number)
	for index, bone in self.bones do
		self.fadeFrom[index] = bone.Transform
	end
	self.clip = clips[name]
	self.time = time
	self.rate = rate
	self.fade = 0
end

function ChickenAnimations.step(self: Animator, seconds: number)
	local clip = self.clip
	self.time += seconds * self.rate
	self.fade = math.min(1, self.fade + seconds / FADE_SECONDS)

	local time = if clip.looped then self.time % clip.seconds else math.min(self.time, clip.seconds)
	local position = time / clip.seconds * (#clip.frames - 1)
	local index = math.min(math.floor(position), #clip.frames - 2)
	local before, after, alpha = clip.frames[index + 1], clip.frames[index + 2], position - index
	for bone, instance in self.bones do
		local pose = before[bone]:Lerp(after[bone], alpha)
		instance.Transform = if self.fade < 1 then self.fadeFrom[bone]:Lerp(pose, self.fade) else pose
	end
end

return ChickenAnimations

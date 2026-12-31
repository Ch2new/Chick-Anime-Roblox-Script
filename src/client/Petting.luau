--!strict
-- The button to pet (ลูบ) one of the player's own chickens, and the hearts that everyone
-- sees when a chicken is petted.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local HEART = "rbxassetid://136113897649617" -- art/ui/heart.png
local HEARTS = 6
local REACH_STUDS = 8

local Petting = {}

-- `marker` is the server's chicken (see Shared.Flocks), `body` the model drawn for it.
function Petting.addPrompt(marker: Instance, body: Instance, name: string)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "ลูบ"
	prompt.ObjectText = name
	prompt.MaxActivationDistance = REACH_STUDS
	prompt.RequiresLineOfSight = false

	local function refresh()
		prompt.Enabled = not marker:GetAttribute("Petted") and marker:GetAttribute("Action") ~= "LayEgg"
	end
	local changed = marker.AttributeChanged:Connect(refresh)
	prompt.Destroying:Once(function()
		changed:Disconnect()
	end)
	prompt.Triggered:Connect(function()
		-- A refusal needs no message: the chicken began to lay, or walked off.
		Remotes.invoke("PetChicken", marker.Name)
	end)
	refresh()
	prompt.Parent = body
end

function Petting.newHearts(body: BasePart): ParticleEmitter
	local top = Instance.new("Attachment")
	top.Name = "Hearts"
	top.Position = Vector3.new(0, body.Size.Y / 2, 0)

	local hearts = Instance.new("ParticleEmitter")
	hearts.Enabled = false
	hearts.Texture = HEART
	hearts.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.2, 0.8),
		NumberSequenceKeypoint.new(1, 0.6),
	})
	hearts.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	hearts.Lifetime = NumberRange.new(0.9, 1.4)
	hearts.Speed = NumberRange.new(2.5, 4)
	hearts.SpreadAngle = Vector2.new(35, 35)
	hearts.Rotation = NumberRange.new(-15, 15)
	hearts.LightInfluence = 0
	hearts.Parent = top
	top.Parent = body
	return hearts
end

function Petting.showHearts(hearts: ParticleEmitter)
	hearts:Emit(HEARTS)
end

return Petting

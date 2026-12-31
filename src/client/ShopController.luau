--!strict
-- Opens the shop when the player uses the prompt at their own counter, and hides the
-- prompt on other players' farms (D17).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopPrompt = require(ReplicatedStorage.Shared.ShopPrompt)

local LEAVE_DISTANCE = 20 -- studs from the counter at which the shop closes

type Listener = (isOpen: boolean) -> ()

local ShopController = {}

local listeners: { [Listener]: true } = {}
local openAt: Attachment? = nil

local function setOpenAt(attachment: Attachment?)
	openAt = attachment
	for listener in listeners do
		task.spawn(listener, attachment ~= nil)
	end
end

local function isNear(attachment: Attachment): boolean
	local character = Players.LocalPlayer.Character
	local body = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return body ~= nil
		and attachment:IsDescendantOf(workspace)
		and (body.Position - attachment.WorldPosition).Magnitude <= LEAVE_DISTANCE
end

-- Yields until the shop closes.
local function open(attachment: Attachment)
	if openAt then
		return
	end
	setOpenAt(attachment)
	while openAt == attachment do
		task.wait(0.25)
		if openAt == attachment and not isNear(attachment) then
			setOpenAt(nil)
		end
	end
end

local function add(instance: Instance)
	local prompt = instance :: ProximityPrompt
	local isMine = prompt:GetAttribute(ShopPrompt.ownerAttribute) == Players.LocalPlayer.UserId
	prompt.Enabled = isMine
	if isMine then
		prompt.Triggered:Connect(function()
			open(prompt.Parent :: Attachment)
		end)
	end
end

-- Calls `listener` now, and when the shop opens or closes. Returns a function that unsubscribes.
function ShopController.subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	task.spawn(listener, openAt ~= nil)
	return function()
		listeners[listener] = nil
	end
end

function ShopController.close()
	setOpenAt(nil)
end

function ShopController.start()
	CollectionService:GetInstanceAddedSignal(ShopPrompt.tag):Connect(add)
	for _, prompt in CollectionService:GetTagged(ShopPrompt.tag) do
		add(prompt)
	end
end

return ShopController

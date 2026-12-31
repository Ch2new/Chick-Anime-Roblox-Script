--!strict
-- The buttons on the player's own shop counter and on the sign of their next field, and
-- whether the shop window is open.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.PlayerDataController)
local request = require(script.Parent.request)
local watchOwnParts = require(script.Parent.watchOwnParts)

type Listener = (open: boolean) -> ()

local listeners: { [Listener]: true } = {}
local open = false
local fieldsUnlocked = 0
local buttons: { [BasePart]: ProximityPrompt } = {}

local ShopController = {}

function ShopController.setOpen(value: boolean)
	open = value
	for listener in listeners do
		task.spawn(listener, value)
	end
end

function ShopController.subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	task.spawn(listener, open)
	return function()
		listeners[listener] = nil
	end
end

local function newButton(part: BasePart, action: string, object: string): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	buttons[part] = prompt
	return prompt
end

local function removeButton(part: BasePart)
	local prompt = buttons[part]
	if prompt then
		buttons[part] = nil
		prompt:Destroy()
	end
end

local function isNext(sign: BasePart): boolean
	return sign:GetAttribute("Field") == fieldsUnlocked + 1
end

function ShopController.start()
	watchOwnParts("ShopCounter", function(counter)
		newButton(counter, "เปิดร้าน", "ร้านค้า").Triggered:Connect(function()
			ShopController.setOpen(true)
		end)
	end, removeButton)

	watchOwnParts("FieldSign", function(sign)
		local field = sign:GetAttribute("Field") :: number
		local prompt = newButton(sign, "ปลดล็อก", `แปลงที่ {field} ราคา {Config.fields[field].price}`)
		prompt.HoldDuration = 0.5 -- it costs a lot, so not by accident
		prompt.Enabled = isNext(sign)
		prompt.Triggered:Connect(function()
			request("BuyField", field)
		end)
	end, removeButton)

	PlayerDataController.subscribe(function(data: Types.PlayerDataSnapshot)
		fieldsUnlocked = data.fields
		for part, prompt in buttons do
			if part:GetAttribute("Field") then
				prompt.Enabled = isNext(part)
			end
		end
	end)
end

return ShopController

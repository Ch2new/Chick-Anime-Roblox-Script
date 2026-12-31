--!strict
-- The button on the sign of the player's next locked field.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.PlayerDataController)
local request = require(script.Parent.request)
local watchOwnParts = require(script.Parent.watchOwnParts)

local fieldsUnlocked = 0
local buttons: { [BasePart]: ProximityPrompt } = {}

local FieldController = {}

local function isNext(sign: BasePart): boolean
	return sign:GetAttribute("Field") == fieldsUnlocked + 1
end

function FieldController.start()
	watchOwnParts("FieldSign", function(sign)
		local field = sign:GetAttribute("Field") :: number
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "ปลดล็อก"
		prompt.ObjectText = `แปลงที่ {field} ราคา {Config.fields[field].price} เหรียญ`
		prompt.HoldDuration = 0.5 -- it costs a lot, so not by accident
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Enabled = isNext(sign)
		prompt.Triggered:Connect(function()
			request("BuyField", field)
		end)
		prompt.Parent = sign
		buttons[sign] = prompt
	end, function(sign)
		buttons[sign]:Destroy()
		buttons[sign] = nil
	end)

	PlayerDataController.subscribe(function(data: Types.PlayerDataSnapshot)
		fieldsUnlocked = data.fields
		for sign, prompt in buttons do
			prompt.Enabled = isNext(sign)
		end
	end)
end

return FieldController

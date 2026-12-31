--!strict
-- The buttons on the sign of the player's next locked field: money, and Robux.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.PlayerDataController)
local request = require(script.Parent.request)
local robuxUpgrade = require(script.Parent.robuxUpgrade)
local watchOwnParts = require(script.Parent.watchOwnParts)

-- The Robux prompt has its own key and gamepad button, because Roblox shows only one
-- prompt per key, and sits above or below the money one so that both can be tapped.
local ROBUX_KEY = Enum.KeyCode.F
local ROBUX_GAMEPAD_KEY = Enum.KeyCode.ButtonY
local ROBUX_OFFSET = Vector2.new(0, -80) -- pixels; a prompt is about 72 high

local latest: Types.PlayerDataSnapshot? = nil
local buttons: { [BasePart]: { ProximityPrompt } } = {}

local FieldController = {}

local function isNext(sign: BasePart): boolean
	return latest ~= nil and sign:GetAttribute("Field") == latest.fields + 1
end

local function newPrompt(sign: BasePart, actionText: string, objectText: string): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Enabled = isNext(sign)
	return prompt
end

function FieldController.start()
	watchOwnParts("FieldSign", function(sign)
		local field = sign:GetAttribute("Field") :: number
		local config = Config.fields[field]
		local money = newPrompt(sign, "ปลดล็อก", `แปลงที่ {field} ราคา {config.price} เหรียญ`)
		money.HoldDuration = 0.5 -- it costs a lot, so not by accident
		money.Triggered:Connect(function()
			request("BuyField", field)
		end)
		money.Parent = sign
		buttons[sign] = { money }

		-- No hold or price: Roblox's window shows the price and asks first.
		if config.productId ~= 0 then
			local robux = newPrompt(sign, "ซื้อด้วย Robux", `แปลงที่ {field}`)
			robux.KeyboardKeyCode = ROBUX_KEY
			robux.GamepadKeyCode = ROBUX_GAMEPAD_KEY
			robux.UIOffset = ROBUX_OFFSET
			robux.Triggered:Connect(function()
				if latest then
					robuxUpgrade.prompt(latest, "fields")
				end
			end)
			robux.Parent = sign
			table.insert(buttons[sign], robux)
		end
	end, function(sign)
		for _, prompt in buttons[sign] do
			prompt:Destroy()
		end
		buttons[sign] = nil
	end)

	PlayerDataController.subscribe(function(data: Types.PlayerDataSnapshot)
		latest = data
		for sign, prompts in buttons do
			for _, prompt in prompts do
				prompt.Enabled = isNext(sign)
			end
		end
	end)
end

return FieldController

--!strict
-- Hides the sell prompt on other players' farms (D17; the server refuses them anyway), and
-- keeps the player's own saying how many eggs it would sell.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SellPrompt = require(ReplicatedStorage.Shared.SellPrompt)
local PlayerDataController = require(script.Parent.PlayerDataController)

local ShopController = {}

local eggs = 0

local function update(instance: Instance)
	local prompt = instance :: ProximityPrompt
	prompt.Enabled = prompt:GetAttribute(SellPrompt.ownerAttribute) == Players.LocalPlayer.UserId
	prompt.ActionText = if eggs > 0 then `ขายไข่ {eggs} ฟอง` else "ไปเก็บไข่มาก่อนนะ"
end

function ShopController.start()
	CollectionService:GetInstanceAddedSignal(SellPrompt.tag):Connect(update)
	PlayerDataController.subscribe(function(data)
		eggs = PlayerDataController.countFarmEggs(data)
		for _, prompt in CollectionService:GetTagged(SellPrompt.tag) do
			update(prompt)
		end
	end)
	for _, prompt in CollectionService:GetTagged(SellPrompt.tag) do
		update(prompt)
	end
end

return ShopController

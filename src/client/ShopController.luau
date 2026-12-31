--!strict
-- Hides the sell prompt on other players' farms (D17). The server refuses them anyway.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EggShop = require(ReplicatedStorage.Shared.EggShop)

local ShopController = {}

local function update(prompt: Instance)
	local isMine = prompt:GetAttribute(EggShop.ownerAttribute) == Players.LocalPlayer.UserId;
	(prompt :: ProximityPrompt).Enabled = isMine
end

function ShopController.start()
	CollectionService:GetInstanceAddedSignal(EggShop.promptTag):Connect(update)
	for _, prompt in CollectionService:GetTagged(EggShop.promptTag) do
		update(prompt)
	end
end

return ShopController

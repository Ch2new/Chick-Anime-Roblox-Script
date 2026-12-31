--!strict
-- Gives players what they buy with Robux. Roblox calls ProcessReceipt again, even in a
-- later session, until it returns PurchaseGranted; so that is returned only once the
-- purchase is in the DataStore, and its ID is saved with it so it is given only once.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local ChickenLife = require(script.Parent.Parent.ChickenLife)
local PlayerData = require(script.Parent.Parent.PlayerData)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)

-- Only unconfirmed purchases need remembering, so this is far more than enough.
local MAX_PURCHASE_IDS = 100

local PurchaseService = {}

type Goods = "fields" | "bag" | "revival"

local goodsOf: { [number]: Goods } = {}
-- The chicken each player last opened the Robux window for: a receipt does not say.
local toRevive: { [Player]: string } = {}

-- Gives a revival, or the next field or bag, whichever number the product was for: the player may have
-- bought that one with money while the Robux window was open. Returns false if there is
-- no next one. Never give money instead: it buys random eggs, and Roblox restricts
-- random items that can be paid for with Robux.
local function give(player: Player, data: Types.PlayerData, goods: Goods): boolean
	if goods == "revival" then
		ChickenLife.givePaidRevival(data, toRevive[player])
	elseif goods == "fields" then
		if data.fields >= #Config.fields then
			return false
		end
		data.fields += 1
	else
		if data.bag >= #Config.bags then
			return false
		end
		data.bag += 1
	end
	return true
end

local function process(receipt: { PlayerId: number, ProductId: number, PurchaseId: string }): boolean
	local goods = goodsOf[receipt.ProductId]
	if not goods then
		warn(`Nothing in Config has product {receipt.ProductId}`)
		return false
	end

	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	-- A receipt from an earlier session can come before the data has loaded.
	while player and player.Parent == Players and not PlayerDataService.isLoaded(player) do
		task.wait(1)
	end
	local data = player and PlayerData.get(player)
	if not player or not data then
		return false
	end

	local id = receipt.PurchaseId
	if not table.find(data.purchaseIds, id) then
		local given = PlayerDataService.update(player, function(draft: Types.PlayerData)
			if not give(player, draft, goods) then
				return false
			end
			table.insert(draft.purchaseIds, id)
			while #draft.purchaseIds > MAX_PURCHASE_IDS do
				table.remove(draft.purchaseIds, 1)
			end
			return true
		end)
		if not given then
			warn(`{player.Name} already has every upgrade that product {receipt.ProductId} could give`)
			return false
		end
	end

	return PlayerData.waitUntilSaved(player, function(saved: any)
		return saved.purchaseIds ~= nil and table.find(saved.purchaseIds, id) ~= nil
	end)
end

local function reviveChicken(player: Player, id: string): (boolean, string?)
	local data = PlayerData.get(player)
	local chicken = data and data.chickens[id]
	if not chicken or ChickenLife.isAlive(chicken) then
		return false, "NotDead"
	end
	local revived = PlayerDataService.update(player, function(draft: Types.PlayerData)
		return ChickenLife.useSavedRevival(draft, id)
	end)
	if revived then
		return true, nil
	end
	if Config.reviveProductId == 0 then
		return false, "NotForSale"
	end
	toRevive[player] = id
	MarketplaceService:PromptProductPurchase(player, Config.reviveProductId)
	return true, nil
end

function PurchaseService.init()
	RequestService.handle("ReviveChicken", reviveChicken)
	if Config.reviveProductId ~= 0 then
		goodsOf[Config.reviveProductId] = "revival"
	end
	for _, field in Config.fields do
		if field.productId ~= 0 then
			goodsOf[field.productId] = "fields"
		end
	end
	for _, bag in Config.bags do
		if bag.productId ~= 0 then
			goodsOf[bag.productId] = "bag"
		end
	end
end

function PurchaseService.start()
	Players.PlayerRemoving:Connect(function(player)
		toRevive[player] = nil
	end)
	MarketplaceService.ProcessReceipt = function(receipt)
		return if process(receipt)
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end
end

return PurchaseService

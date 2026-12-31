--!strict
-- The shop on each farm, where its owner sells the eggs they collected.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SellPrompt = require(ReplicatedStorage.Shared.SellPrompt)
local EggStock = require(script.Parent.Parent.EggStock)
local FarmService = require(script.Parent.FarmService)
local PlayerDataService = require(script.Parent.PlayerDataService)

local COUNTER_NAME = "CounterTrim" -- the front edge of the shop's counter
local PROMPT_DISTANCE = 12 -- studs

local ShopService = {}

local function addPrompt(owner: Player, build: Model)
	local shop = build:FindFirstChild("Shop")
	local counter = shop and shop:FindFirstChild(COUNTER_NAME, true)
	if not counter then
		warn(`FarmBuild.Shop has no {COUNTER_NAME}: eggs cannot be sold`)
		return
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "ขายไข่ทั้งหมด"
	prompt.ObjectText = `ฟองละ {Config.eggSellPrice} เหรียญ`
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute(SellPrompt.ownerAttribute, owner.UserId)
	CollectionService:AddTag(prompt, SellPrompt.tag)
	prompt.Triggered:Connect(function(player: Player)
		-- Visitors may not touch anything (D17). Their client hides the prompt, but could lie.
		if player ~= owner then
			return
		end
		PlayerDataService.update(player, function(data)
			return EggStock.sellAll(data) > 0
		end)
	end)

	-- On an attachment, so the prompt sits at the middle of the counter.
	local attachment = Instance.new("Attachment")
	attachment.Name = "SellEggs"
	prompt.Parent = attachment
	attachment.Parent = counter
end

function ShopService.init()
	FarmService.onBuilt(addPrompt)
end

function ShopService.start() end

return ShopService

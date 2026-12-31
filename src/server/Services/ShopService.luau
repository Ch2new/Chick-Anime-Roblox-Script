--!strict
-- The shop on each farm, where its owner sells eggs and buys random ones (ไข่สุ่ม).
-- The window is the client's; it asks for a sale or a purchase with a request.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopPrompt = require(ReplicatedStorage.Shared.ShopPrompt)
local EggStock = require(script.Parent.Parent.EggStock)
local FarmService = require(script.Parent.FarmService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)

local COUNTER_NAME = "CounterTrim" -- the front edge of the shop's counter
local PROMPT_DISTANCE = 12 -- studs

local ShopService = {}

local random = Random.new()

local function nextRandom(): number
	return random:NextNumber()
end

local function addPrompt(owner: Player, build: Model)
	local shop = build:FindFirstChild("Shop")
	local counter = shop and shop:FindFirstChild(COUNTER_NAME, true)
	if not counter then
		warn(`FarmBuild.Shop has no {COUNTER_NAME}: the shop cannot be opened`)
		return
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "เปิดร้าน"
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute(ShopPrompt.ownerAttribute, owner.UserId)
	CollectionService:AddTag(prompt, ShopPrompt.tag)

	-- On an attachment, so the prompt sits at the middle of the counter.
	local attachment = Instance.new("Attachment")
	attachment.Name = "Shop"
	prompt.Parent = attachment
	attachment.Parent = counter
end

-- Both only touch the data of the player who asks, so there is no farm to check (D17).
local function sellEggs(player: Player): (boolean, string?)
	local sold = PlayerDataService.update(player, function(data)
		return EggStock.sellAll(data) > 0
	end)
	return sold, if sold then nil else "NoEggs"
end

local function buyRandomEgg(player: Player): (boolean, string?)
	local reason: string? = nil
	local bought = PlayerDataService.update(player, function(data)
		local ok, problem = EggStock.buyRandom(data, nextRandom)
		reason = problem
		return ok
	end)
	return bought, reason
end

function ShopService.init()
	FarmService.onBuilt(addPrompt)
	RequestService.handle("SellEggs", sellEggs)
	RequestService.handle("BuyRandomEgg", buyRandomEgg)
end

function ShopService.start() end

return ShopService

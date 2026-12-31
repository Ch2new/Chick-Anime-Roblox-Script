--!strict
-- Opens Roblox's purchase window for the next field or bag. The shop and the field sign
-- both sell upgrades, so they decide which product here. The server gives it.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

-- The window takes a moment to appear, so a double tap must not ask for it twice. A time
-- limit, unlike waiting for the window to close, can never leave the button stuck.
local COOLDOWN_SECONDS = 1

local openedAt = -math.huge

local robuxUpgrade = {}

-- Nil if every step is owned, or the next one has no Developer Product yet.
function robuxUpgrade.productFor(data: Types.PlayerDataSnapshot, upgrade: "fields" | "bag"): number?
	local nextStep: { productId: number }? = if upgrade == "fields"
		then Config.fields[data.fields + 1]
		else Config.bags[data.bag + 1]
	return if nextStep and nextStep.productId ~= 0 then nextStep.productId else nil
end

function robuxUpgrade.prompt(data: Types.PlayerDataSnapshot, upgrade: "fields" | "bag")
	local productId = robuxUpgrade.productFor(data, upgrade)
	if not productId or os.clock() - openedAt < COOLDOWN_SECONDS then
		return
	end
	openedAt = os.clock()
	MarketplaceService:PromptProductPurchase(Players.LocalPlayer, productId)
end

return robuxUpgrade

--!strict
-- Starts the services: every init() first, then every start(), in this order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

type Service = { init: () -> (), start: () -> () }

local services: { Service } = {
	require(script.Services.PlayerDataService),
	require(script.Services.FarmService),
	require(script.Services.SkyService),
	require(script.Services.ChickenService),
	require(script.Services.ShopService),
	require(script.Services.RequestService),
	require(script.Services.ThreatService),
	require(script.Services.WeaponService),
	require(script.Services.CropService),
	require(script.Services.PurchaseService),
	require(script.Services.CmdrService),
	require(script.Services.DebugService),
}

Remotes.setup()

for _, service in services do
	service.init()
end
for _, service in services do
	service.start()
end

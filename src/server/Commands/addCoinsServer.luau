--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Types = require(ReplicatedStorage.Shared.Types)
local PlayerData = require(ServerScriptService.Server.PlayerData)
local PlayerDataService = require(ServerScriptService.Server.Services.PlayerDataService)

return function(_context: any, player: Player, amount: number): string
	local added = PlayerDataService.update(player, function(data: Types.PlayerData)
		return PlayerData.addCoins(data, amount)
	end)
	if not added then
		return `Could not add {amount} coins to {player.Name}.`
	end
	return `Added {amount} coins to {player.Name}.`
end

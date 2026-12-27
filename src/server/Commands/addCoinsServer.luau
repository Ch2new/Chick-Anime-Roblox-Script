--!strict
local ServerScriptService = game:GetService("ServerScriptService")

local PlayerDataService = require(ServerScriptService.Server.Services.PlayerDataService)

return function(_context: any, player: Player, amount: number): string
	if not PlayerDataService.addCoins(player, amount) then
		return `Could not add {amount} coins to {player.Name}.`
	end
	return `Added {amount} coins to {player.Name}.`
end

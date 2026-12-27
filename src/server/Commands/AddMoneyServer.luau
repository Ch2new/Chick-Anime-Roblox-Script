local ServerScriptService = game:GetService("ServerScriptService")

local PlayerDataService = require(ServerScriptService.Server.Services.PlayerDataService)

return function(_context, player: Player, amount: number)
	if not PlayerDataService.addMoney(player, amount) then
		return `Could not add {amount} money to {player.Name}.`
	end
	return `Added {amount} money to {player.Name}.`
end

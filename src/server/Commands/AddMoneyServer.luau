local ServerScriptService = game:GetService("ServerScriptService")

local PlayerData = require(ServerScriptService.Server.PlayerData)

return function(_context, player: Player, amount: number)
	local data = PlayerData.get(player)
	if not data then
		return `{player.Name}'s data is not loaded.`
	end
	data.money += amount
	return `{player.Name} now has {data.money}.`
end

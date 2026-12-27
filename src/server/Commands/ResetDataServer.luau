local ServerScriptService = game:GetService("ServerScriptService")

local PlayerData = require(ServerScriptService.Server.PlayerData)

return function(_context, player: Player)
	if not PlayerData.reset(player) then
		return `{player.Name}'s data is not loaded.`
	end
	return `Reset {player.Name}'s data.`
end

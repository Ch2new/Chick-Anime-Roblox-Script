local HttpService = game:GetService("HttpService")
local ServerScriptService = game:GetService("ServerScriptService")

local PlayerData = require(ServerScriptService.Server.PlayerData)

return function(_context, player: Player)
	local data = PlayerData.get(player)
	if not data then
		return `{player.Name}'s data is not loaded.`
	end
	return HttpService:JSONEncode(data)
end

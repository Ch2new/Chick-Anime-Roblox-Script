local ServerScriptService = game:GetService("ServerScriptService")

local SkyService = require(ServerScriptService.Server.Services.SkyService)

return function()
	return if SkyService.skipToNextDayOrNight() then "It is now night." else "It is now day."
end

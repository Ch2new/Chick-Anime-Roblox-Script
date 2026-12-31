local ServerScriptService = game:GetService("ServerScriptService")

local ThreatService = require(ServerScriptService.Server.Services.ThreatService)

return function(context, kind: string)
	if kind ~= "Snake" and kind ~= "Ghost" then
		return `There is no threat called {kind}. Use Snake or Ghost.`
	end
	if not ThreatService.send(context.Executor, kind) then
		return "You have no farm."
	end
	return `Sent a {kind}.`
end

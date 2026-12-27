local ServerScriptService = game:GetService("ServerScriptService")

local Cmdr = require(ServerScriptService.ServerPackages.Cmdr)
local PlayerData = require(script.PlayerData)
local adminUserIds = require(script.AdminUserIds)

PlayerData.start()

Cmdr.Registry:RegisterHook("BeforeRun", function(context)
	if not adminUserIds[context.Executor.UserId] then
		return "You do not have permission to run commands."
	end
end)

Cmdr.Registry:RegisterDefaultCommands()
Cmdr.Registry:RegisterCommandsIn(script.Commands)

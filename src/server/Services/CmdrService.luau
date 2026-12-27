--!strict
-- The developer and admin console.

local ServerScriptService = game:GetService("ServerScriptService")

-- Untyped: Cmdr's own types do not pass strict checks.
local Cmdr = require(ServerScriptService.ServerPackages.Cmdr) :: any
local adminUserIds = require(script.Parent.Parent.AdminUserIds)

local CmdrService = {}

function CmdrService.init()
	Cmdr.Registry:RegisterHook("BeforeRun", function(context): string?
		if not adminUserIds[context.Executor.UserId] then
			return "You do not have permission to run commands."
		end
		return nil
	end)

	Cmdr.Registry:RegisterDefaultCommands()
	Cmdr.Registry:RegisterCommandsIn(script.Parent.Parent.Commands)
end

function CmdrService.start() end

return CmdrService

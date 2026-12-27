--!strict
-- Temporary proof that a request is checked and its result reaches the client
-- (issue #4). From the client command bar in a Studio playtest:
--   print(require(game.ReplicatedStorage.Shared.Remotes).invoke("DebugAddMoney", 10))

local RunService = game:GetService("RunService")

local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)

local DebugService = {}

function DebugService.init()
	RequestService.handle("DebugAddMoney", function(player: Player, amount: number): (boolean, string?)
		if not RunService:IsStudio() then
			return false, "StudioOnly"
		end
		if not PlayerDataService.addMoney(player, amount) then
			return false, "BadAmount"
		end
		return true, nil
	end)
end

function DebugService.start() end

return DebugService

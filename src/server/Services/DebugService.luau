--!strict
-- Temporary proof that a request is checked and its result reaches the client
-- (issue #4). From the client command bar in a Studio playtest:
--   print(require(game.ReplicatedStorage.Shared.Remotes).invoke("DebugAddCoins", 10))

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Types = require(ReplicatedStorage.Shared.Types)
local PlayerData = require(script.Parent.Parent.PlayerData)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)

local DebugService = {}

function DebugService.init()
	RequestService.handle("DebugAddCoins", function(player: Player, amount: number)
		if not RunService:IsStudio() then
			return false, "StudioOnly"
		end
		local added = PlayerDataService.update(player, function(data: Types.PlayerData)
			return PlayerData.addCoins(data, amount)
		end)
		if not added then
			return false, "BadAmount"
		end
		return true
	end)
end

function DebugService.start() end

return DebugService

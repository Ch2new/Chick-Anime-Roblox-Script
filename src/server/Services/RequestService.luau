--!strict
-- The one door for client requests: every handler goes through RequestGate.
-- The exception is a ProximityPrompt, which has no remote: its handler checks who triggered it.
-- Game rules (enough money, ownership) belong to the service that handles it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RequestGate = require(script.Parent.Parent.RequestGate)
local PlayerDataService = require(script.Parent.PlayerDataService)

-- Per player, shared by all requests.
local BURST = 10
local PER_SECOND = 5

local gate = RequestGate.new({
	isLoaded = PlayerDataService.isLoaded,
	now = os.clock,
	burst = BURST,
	perSecond = PER_SECOND,
	warn = function(message: string)
		warn(message)
	end,
})

local RequestService = {}

-- `name` must be declared in Remotes. The handler must not yield, and should check
-- everything first, then change player data in one PlayerDataService.update.
function RequestService.handle(name: Remotes.RequestName, handler: RequestGate.Handler)
	local declaration = assert(Remotes.requests[name], `Undeclared request {name}`)
	Remotes.onRequest(name, function(player: Player, ...: any)
		return gate:run(player, declaration.args, handler, ...)
	end)
end

function RequestService.init() end

function RequestService.start()
	Players.PlayerRemoving:Connect(function(player)
		gate:forget(player)
	end)
end

return RequestService

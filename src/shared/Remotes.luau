--!strict
-- Every remote in the game is declared here, with a thin wrapper around it.
--   Requests: client asks, server replies { ok, reason } (RemoteFunction).
--   Events: server tells a client (RemoteEvent).
-- The server never calls InvokeClient.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Types = require(ReplicatedStorage.Shared.Types)

local FOLDER_NAME = "Remotes"

export type RequestName =
	"DebugAddMoney"
	| "SellEggs"
	| "BuyRandomEgg"
	| "BuySeeds"
	| "SellSeeds"
	| "SellVegetables"
	| "Plant"
	| "Harvest"
	| "BuyField"
	| "BuyBag"
	| "PetChicken"
	| "BuyWaterGun"
	| "ReviveChicken"
export type EventName = "PlayerData" | "EggsCollected" | "BagFull"

-- `args` lists the typeof() of each argument; RequestService rejects anything else.
local requests: { [RequestName]: { args: { string } } } = {
	DebugAddMoney = { args = { "number" } }, -- works in Studio only
	SellEggs = { args = {} }, -- all eggs collected on the farm
	BuyRandomEgg = { args = {} },
	BuySeeds = { args = { "string", "number" } }, -- (crop, amount)
	SellSeeds = { args = { "string" } }, -- (crop): all of them
	SellVegetables = { args = {} }, -- all of them
	Plant = { args = { "number", "number", "string" } }, -- (field, cell, crop)
	Harvest = { args = { "number", "number" } }, -- (field, cell)
	-- The number is the upgrade the player saw, so a double tap can't buy two.
	BuyField = { args = { "number" } },
	BuyBag = { args = { "number" } },
	PetChicken = { args = { "string" } }, -- (chicken ID)
	BuyWaterGun = { args = {} },
	-- (chicken ID): with a saved revival, or else opens the Robux window
	ReviveChicken = { args = { "string" } },
}

local events: { [EventName]: true } = {
	PlayerData = true, -- (snapshot: Types.PlayerDataSnapshot)
	EggsCollected = true, -- (positions: { Vector3 }): where each egg was picked up
	BagFull = true, -- (): there are eggs at the player's feet, but no room for them
}

local Remotes = {}
Remotes.requests = requests

local function find(name: string): Instance
	return ReplicatedStorage:WaitForChild(FOLDER_NAME):WaitForChild(name)
end

-- Server: call once before using any remote.
function Remotes.setup()
	assert(RunService:IsServer(), "Remotes.setup is server only")

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for name in requests do
		local remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = folder
	end
	for name in events do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
end

-- Server. Use RequestService.handle, which checks the request first.
function Remotes.onRequest(name: RequestName, callback: (player: Player, ...any) -> Types.Reply)
	assert(requests[name], `Undeclared request {name}`)
	local remote = find(name) :: RemoteFunction
	remote.OnServerInvoke = callback
end

-- Server
function Remotes.fireClient(name: EventName, player: Player, ...: any)
	assert(events[name], `Undeclared event {name}`)
	local remote = find(name) :: RemoteEvent
	remote:FireClient(player, ...)
end

-- Client. Yields until the server replies.
function Remotes.invoke(name: RequestName, ...: any): Types.Reply
	assert(requests[name], `Undeclared request {name}`)
	local remote = find(name) :: RemoteFunction
	local sent, reply = pcall(remote.InvokeServer, remote, ...)
	if not sent then
		return { ok = false, reason = "RequestFailed" }
	end
	return reply
end

-- Client
function Remotes.onEvent(name: EventName, callback: (...any) -> ()): RBXScriptConnection
	assert(events[name], `Undeclared event {name}`)
	local remote = find(name) :: RemoteEvent
	return remote.OnClientEvent:Connect(callback)
end

return Remotes

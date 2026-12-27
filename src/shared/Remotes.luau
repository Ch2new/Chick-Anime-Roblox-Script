--!strict
-- Every remote in the game is declared here, with a thin wrapper around it.
--   Requests: client asks, server replies { ok, reason } (RemoteFunction).
--   Events: server tells a client (RemoteEvent).
-- The server never calls InvokeClient.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Types = require(ReplicatedStorage.Shared.Types)

local FOLDER_NAME = "Remotes"

-- `args` lists the typeof() of each argument; RequestService rejects anything else.
local requests: { [string]: { args: { string } } } = {
	SyncPlayerData = { args = {} }, -- ask for the player data event to be sent again
	DebugAddCoins = { args = { "number" } }, -- works in Studio only
}

local events = {
	"PlayerData", -- (snapshot: Types.PlayerDataSnapshot)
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
	for _, name in events do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
end

-- Server. Use RequestService.handle, which checks the request first.
function Remotes.onRequest(name: string, callback: (player: Player, ...any) -> Types.Reply)
	assert(requests[name], `Undeclared request {name}`)
	local remote = find(name) :: RemoteFunction
	remote.OnServerInvoke = callback
end

-- Server
function Remotes.fireClient(name: string, player: Player, ...: any)
	local remote = find(name) :: RemoteEvent
	remote:FireClient(player, ...)
end

-- Client. Yields until the server replies.
function Remotes.invoke(name: string, ...: any): Types.Reply
	assert(requests[name], `Undeclared request {name}`)
	local remote = find(name) :: RemoteFunction
	local sent, reply = pcall(remote.InvokeServer, remote, ...)
	if not sent then
		return { ok = false, reason = "RequestFailed" }
	end
	return reply
end

-- Client
function Remotes.onEvent(name: string, callback: (...any) -> ()): RBXScriptConnection
	local remote = find(name) :: RemoteEvent
	return remote.OnClientEvent:Connect(callback)
end

return Remotes

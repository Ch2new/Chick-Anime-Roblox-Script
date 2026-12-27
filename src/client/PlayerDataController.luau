--!strict
-- Keeps the latest player data from the server, so that code subscribing late
-- still gets it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

type Listener = (snapshot: Types.PlayerDataSnapshot) -> ()

local latest: Types.PlayerDataSnapshot? = nil
local listeners: { [Listener]: true } = {}

local PlayerDataController = {}

function PlayerDataController.start()
	Remotes.onEvent("PlayerData", function(snapshot: Types.PlayerDataSnapshot)
		latest = snapshot
		for listener in listeners do
			task.spawn(listener, snapshot)
		end
	end)
	-- In case the data was sent before this client was listening. If it is not
	-- loaded yet, the server sends it when it is.
	task.spawn(Remotes.invoke, "SyncPlayerData")
end

-- Calls `listener` with the current data, if any, and on every change.
-- Returns a function that unsubscribes.
function PlayerDataController.subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	if latest then
		task.spawn(listener, latest)
	end
	return function()
		listeners[listener] = nil
	end
end

return PlayerDataController

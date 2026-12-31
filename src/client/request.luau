--!strict
-- Asks the server for something, and tells the player why if it is refused. Yields.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Notices = require(script.Parent.Notices)

return function(name: Remotes.RequestName, ...: any): boolean
	local reply = Remotes.invoke(name, ...)
	if not reply.ok then
		Notices.showReason(reply.reason)
	end
	return reply.ok
end

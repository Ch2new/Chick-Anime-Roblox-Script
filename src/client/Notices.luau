--!strict
-- Short messages to the player, such as why a request was refused.

local problemText = require(script.Parent.problemText)

local SHOW_SECONDS = 2.5

type Listener = (text: string?) -> ()

local listeners: { [Listener]: true } = {}
local shown = 0

local Notices = {}

local function send(text: string?)
	for listener in listeners do
		task.spawn(listener, text)
	end
end

-- `reason` is the one in a server reply.
function Notices.showReason(reason: string?)
	shown += 1
	local this = shown
	send(problemText(reason))
	task.delay(SHOW_SECONDS, function()
		if shown == this then
			send(nil)
		end
	end)
end

function Notices.subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	return function()
		listeners[listener] = nil
	end
end

return Notices

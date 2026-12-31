--!strict
-- Short messages to the player, such as why a request was refused, or that a threat came.

local problemText = require(script.Parent.problemText)

local SHOW_SECONDS = 2.5

type Listener = (text: string?, isGood: boolean) -> ()

local listeners: { [Listener]: true } = {}
local shown = 0

local Notices = {}

local function send(text: string?, isGood: boolean)
	for listener in listeners do
		task.spawn(listener, text, isGood)
	end
end

-- `isGood` is for good news. The rest are problems.
function Notices.show(text: string, isGood: boolean?)
	shown += 1
	local this = shown
	send(text, isGood == true)
	task.delay(SHOW_SECONDS, function()
		if shown == this then
			send(nil, false)
		end
	end)
end

-- `reason` is the one in a server reply.
function Notices.showReason(reason: string?)
	Notices.show(problemText(reason))
end

function Notices.subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	return function()
		listeners[listener] = nil
	end
end

return Notices

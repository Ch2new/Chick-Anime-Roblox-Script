--!strict
-- Short messages to the player, such as why a request was refused.

local SHOW_SECONDS = 2.5

local texts: { [string]: string } = {
	BagFull = "กระเป๋าเต็มแล้ว",
	NoSeeds = "ไม่มีเมล็ดแล้ว",
	NotEnoughMoney = "เงินไม่พอ",
	NotLoaded = "กำลังโหลดข้อมูล รอสักครู่นะ",
	RateLimited = "กดเร็วไปนิด ลองใหม่อีกครั้งนะ",
}
local OTHER = "ทำไม่สำเร็จ ลองใหม่อีกครั้งนะ"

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
	send(texts[reason or ""] or OTHER)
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

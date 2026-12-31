--!strict
-- What to tell the player about the reason in a server reply.

local texts: { [string]: string } = {
	AlreadyOwned = "มีอยู่แล้ว",
	BagFull = "กระเป๋าเต็มแล้ว",
	NoEggs = "ยังไม่มีไข่ให้ขาย",
	NoSeeds = "ไม่มีเมล็ดแล้ว",
	NotEnoughMoney = "เงินไม่พอ",
	NothingToSell = "ยังไม่มีของให้ขาย",
	NotLoaded = "กำลังโหลดข้อมูล รอสักครู่นะ",
	RateLimited = "กดเร็วไปนิด ลองใหม่อีกครั้งนะ",
}

return function(reason: string?): string
	return texts[reason or ""] or "ไม่สำเร็จ ลองใหม่อีกครั้งนะ"
end

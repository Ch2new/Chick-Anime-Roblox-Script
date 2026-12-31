--!strict
-- What players see each weapon called.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local weaponNames: { [Types.WeaponName]: string } = {
	Stick = "🏏 ไม้",
	Flashlight = "🔦 ไฟฉาย",
	WaterGun = "💦 ปืนฉีดน้ำ",
}

return table.freeze(weaponNames) :: { [string]: string }

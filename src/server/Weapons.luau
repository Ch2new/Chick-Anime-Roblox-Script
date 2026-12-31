--!strict
-- Which weapons (อาวุธ) a player has. The ones that drive every threat away are free: nobody
-- has to pay to defend their farm.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local Weapons = {}

function Weapons.owned(data: Types.PlayerData): { Types.WeaponName }
	return if data.hasWaterGun then { "Stick", "Flashlight", "WaterGun" } else { "Stick", "Flashlight" }
end

-- Changes `data`. Returns true, or false and a reason.
function Weapons.buyWaterGun(data: Types.PlayerData): (boolean, string?)
	if data.hasWaterGun then
		return false, "AlreadyOwned"
	end
	if data.money < Config.waterGun.price then
		return false, "NotEnoughMoney"
	end
	data.money -= Config.waterGun.price
	data.hasWaterGun = true
	return true, nil
end

return Weapons

--!strict
-- The shop's tab for weapons (อาวุธ): what the player has against each threat, and the water gun.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local React = require(ReplicatedStorage.Packages.React)
local weaponNames = require(script.Parent.Parent.weaponNames)
local Button = require(script.Parent.Button)
local ShopList = require(script.Parent.ShopList)
local theme = require(script.Parent.theme)

local e = React.createElement

local function WeaponTab(props: ShopList.TabProps)
	local data = props.data
	local missing = Config.waterGun.price - data.money
	return e(ShopList.List, {
		rows = {
			WaterGun = e(ShopList.Row, {
				order = 1,
				text = `{weaponNames.WaterGun}\nไล่งูได้จากไกล ๆ`,
				buttons = {
					Buy = e(Button, {
						disabled = data.hasWaterGun or missing > 0,
						size = UDim2.fromOffset(230, theme.tapSize),
						text = if data.hasWaterGun
							then "มีแล้ว"
							elseif missing > 0 then `{Config.waterGun.price} ขาดอีก {missing}`
							else `ซื้อ {Config.waterGun.price} เหรียญ`,
						onPress = function()
							props.request("BuyWaterGun", function()
								props.say("ได้ปืนฉีดน้ำแล้ว!")
							end)
						end,
					}),
				},
			}),
			Stick = e(ShopList.Row, { order = 2, text = `{weaponNames.Stick}  มีแล้ว\nไล่งูที่อยู่ใกล้` }),
			Flashlight = e(ShopList.Row, { order = 3, text = `{weaponNames.Flashlight}  มีแล้ว\nส่องผีตานีจนมันหนีไป` }),
		},
	})
end

return WeaponTab

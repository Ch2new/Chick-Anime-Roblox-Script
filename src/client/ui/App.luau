--!strict
-- The whole UI: the player's money, eggs and next goal, the time of day and weather, their seeds
-- and bag, their weapons, and the shop while it is open.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.Parent.PlayerDataController)
local ShopController = require(script.Parent.Parent.ShopController)
local Counter = require(script.Parent.Counter)
local MoneyCounter = require(script.Parent.MoneyCounter)
local NoticeLabel = require(script.Parent.NoticeLabel)
local RandomEggGoal = require(script.Parent.RandomEggGoal)
local SeedBar = require(script.Parent.SeedBar)
local ShopWindow = require(script.Parent.ShopWindow)
local SkyCounter = require(script.Parent.SkyCounter)
local WeaponBar = require(script.Parent.WeaponBar)
local theme = require(script.Parent.theme)

local e = React.createElement

local function App()
	local data, setData = React.useState(nil :: Types.PlayerDataSnapshot?)
	local shopIsOpen, setShopIsOpen = React.useState(false)

	React.useEffect(function()
		return PlayerDataController.subscribe(setData)
	end, {})
	React.useEffect(function()
		return ShopController.subscribe(setShopIsOpen)
	end, {})

	if not data then
		return nil
	end
	local counters = e("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Money = e(MoneyCounter, { order = 1, value = data.money }),
		Eggs = e(Counter, {
			order = 2,
			text = `ไข่ {PlayerDataController.countFarmEggs(data)}`,
			color = theme.egg,
		}),
		Sky = e(SkyCounter, { order = 3 }),
	})
	return e(React.Fragment, nil, {
		Counters = counters,
		Goal = if shopIsOpen then nil else e(RandomEggGoal, { money = data.money }),
		Seeds = if shopIsOpen then nil else e(SeedBar, { data = data }),
		Weapons = if shopIsOpen then nil else e(WeaponBar, { data = data }),
		Shop = if shopIsOpen then e(ShopWindow, { data = data }) else nil,
		Notice = e(NoticeLabel),
	})
end

return App

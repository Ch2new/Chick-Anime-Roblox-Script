--!strict
-- Everything on screen. The readout of money, eggs and chickens is temporary, until the
-- real UI replaces it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.Parent.PlayerDataController)
local ShopController = require(script.Parent.Parent.ShopController)
local NoticeLabel = require(script.Parent.NoticeLabel)
local SeedBar = require(script.Parent.SeedBar)
local Shop = require(script.Parent.Shop)

local function countEggs(data: Types.PlayerDataSnapshot): number
	local total = 0
	for _, byRarity in data.eggs do
		for _, count in byRarity do
			total += count
		end
	end
	return total
end

local function countChickens(data: Types.PlayerDataSnapshot): number
	local total = 0
	for _ in data.chickens do
		total += 1
	end
	return total
end

local function App()
	local data, setData = React.useState(nil :: Types.PlayerDataSnapshot?)

	React.useEffect(function()
		return PlayerDataController.subscribe(setData)
	end, {})
	local shopOpen, setShopOpen = React.useState(false)
	React.useEffect(function()
		return ShopController.subscribe(setShopOpen)
	end, {})

	local readout = React.createElement("TextLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.4, 0),
		Size = UDim2.fromOffset(200, 90),
		Text = if data
			then `Money: {data.money}\nEggs: {countEggs(data)}\nChickens: {countChickens(data)}`
			else "Loading...",
		TextSize = 24,
	})

	return React.createElement(React.Fragment, nil, {
		Readout = readout,
		SeedBar = if data and not shopOpen then React.createElement(SeedBar, { data = data }) else nil,
		Shop = if data and shopOpen then React.createElement(Shop, { data = data }) else nil,
		Notice = React.createElement(NoticeLabel),
	})
end

return App

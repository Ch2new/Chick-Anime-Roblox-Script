--!strict
-- The whole UI: the player's money and eggs, their seeds and bag, and the shop while it
-- is open.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.Parent.PlayerDataController)
local ShopController = require(script.Parent.Parent.ShopController)
local NoticeLabel = require(script.Parent.NoticeLabel)
local SeedBar = require(script.Parent.SeedBar)
local ShopWindow = require(script.Parent.ShopWindow)
local theme = require(script.Parent.theme)

local e = React.createElement

local function Counter(props: { order: number, label: string, value: number, color: Color3 })
	return e("TextLabel", {
		LayoutOrder = props.order,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		BackgroundColor3 = theme.panel,
		BackgroundTransparency = 0.15,
		Font = theme.font,
		Text = `{props.label} {props.value}`,
		TextColor3 = props.color,
		TextSize = 24,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18) }),
	})
end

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
		Money = e(Counter, {
			order = 1,
			label = "เหรียญ",
			value = data.money,
			color = theme.money,
		}),
		Eggs = e(Counter, {
			order = 2,
			label = "ไข่",
			value = PlayerDataController.countFarmEggs(data),
			color = theme.egg,
		}),
	})
	return e(React.Fragment, nil, {
		Counters = counters,
		Seeds = if shopIsOpen then nil else e(SeedBar, { data = data }),
		Shop = if shopIsOpen then e(ShopWindow, { data = data }) else nil,
		Notice = e(NoticeLabel),
	})
end

return App

--!strict
-- Shows the player's money and eggs. Simple until the team agrees on a UI style (issue #6).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.Parent.PlayerDataController)

local e = React.createElement

-- Only eggs from the farm: those are the ones the shop buys.
local function countFarmEggs(data: Types.PlayerDataSnapshot): number
	local total = 0
	for _, count in data.eggs.Farm or {} do
		total += count
	end
	return total
end

local function Counter(props: { order: number, label: string, value: number, color: Color3 })
	return e("TextLabel", {
		LayoutOrder = props.order,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		BackgroundColor3 = Color3.fromRGB(74, 44, 28),
		BackgroundTransparency = 0.15,
		Font = Enum.Font.BuilderSansBold,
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

	React.useEffect(function()
		return PlayerDataController.subscribe(setData)
	end, {})

	if not data then
		return nil
	end
	return e("Frame", {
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
			color = Color3.fromRGB(255, 214, 92),
		}),
		Eggs = e(Counter, {
			order = 2,
			label = "ไข่",
			value = countFarmEggs(data),
			color = Color3.fromRGB(255, 240, 214),
		}),
	})
end

return App

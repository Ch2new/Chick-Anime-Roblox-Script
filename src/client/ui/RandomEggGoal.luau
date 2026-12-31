--!strict
-- How close the player is to buying the next random egg (ไข่สุ่ม).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local React = require(ReplicatedStorage.Packages.React)
local theme = require(script.Parent.theme)

local e = React.createElement

local function RandomEggGoal(props: { money: number })
	local price = Config.randomEggPrice
	local isEnough = props.money >= price
	return e("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 52),
		Size = UDim2.fromOffset(230, 24),
		BackgroundColor3 = theme.panel,
		BackgroundTransparency = 0.15,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Fill = e("Frame", {
			Size = UDim2.fromScale(math.clamp(props.money / price, 0, 1), 1),
			-- A bar shorter than it is high would not be round.
			Visible = props.money >= price / 10,
			BackgroundColor3 = if isEnough then theme.action else theme.coinEdge,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		}),
		Label = e("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = theme.font,
			Text = if isEnough then "ซื้อไข่สุ่มได้แล้ว!" else `ไข่สุ่มใบต่อไป {props.money}/{price}`,
			TextColor3 = theme.white,
			TextSize = 16,
			ZIndex = 2,
		}),
	})
end

return RandomEggGoal

--!strict
-- What the shop's tabs have in common: their props, and the rows of goods they show.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local theme = require(script.Parent.theme)

local e = React.createElement

-- What every tab gets.
export type TabProps = {
	data: Types.PlayerDataSnapshot,
	-- Sends a request with the arguments after `onDone`, and says why if it failed.
	-- Ignored right after another one.
	request: (name: Remotes.RequestName, onDone: (() -> ())?, ...any) -> (),
	say: (message: string) -> (),
}

local ShopList = {}

function ShopList.Row(props: { order: number, text: string, buttons: any? })
	return e("Frame", {
		LayoutOrder = props.order,
		Size = UDim2.new(1, -8, 0, 54),
		BackgroundColor3 = theme.card,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 10) }),
		Text = e("TextLabel", {
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -20, 1, 0),
			BackgroundTransparency = 1,
			Font = theme.font,
			TextColor3 = theme.ink,
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = props.text,
		}),
		Buttons = e("Frame", {
			Size = UDim2.new(1, -4, 1, 0),
			BackgroundTransparency = 1,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
			Items = e(React.Fragment, nil, props.buttons),
		}),
	})
end

-- A list that scrolls, above the window's message line.
function ShopList.List(props: { rows: { [string]: any } })
	return e("ScrollingFrame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 1, -26),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = theme.ink,
	}, {
		Layout = e("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
		Rows = e(React.Fragment, nil, props.rows),
	})
end

return ShopList

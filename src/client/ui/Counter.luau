--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local theme = require(script.Parent.theme)

local e = React.createElement

-- `text` is a string, or a binding to one. `labelRef` gets the TextLabel.
local function Counter(props: { order: number, text: any, color: Color3, labelRef: any? })
	return e("TextLabel", {
		ref = props.labelRef,
		LayoutOrder = props.order,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		BackgroundColor3 = theme.panel,
		BackgroundTransparency = 0.15,
		Font = theme.font,
		Text = props.text,
		TextColor3 = props.color,
		TextSize = 24,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(1, 0) }),
		Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18) }),
	})
end

return Counter

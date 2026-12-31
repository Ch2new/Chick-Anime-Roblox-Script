--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local theme = require(script.Parent.theme)

export type Props = {
	text: string,
	onPress: () -> (),
	disabled: boolean?,
	color: Color3?,
	textColor: Color3?,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	order: number?,
}

local function Button(props: Props)
	return React.createElement("TextButton", {
		Active = not props.disabled,
		AnchorPoint = props.anchor,
		AutoButtonColor = not props.disabled,
		BackgroundColor3 = if props.disabled then theme.disabled else props.color or theme.action,
		Font = theme.font,
		LayoutOrder = props.order,
		Position = props.position,
		Size = props.size or UDim2.new(1, 0, 0, theme.tapSize),
		Text = props.text,
		TextColor3 = props.textColor or theme.white,
		TextSize = 22,
		[React.Event.Activated] = if props.disabled then nil else props.onPress,
	}, {
		Corner = React.createElement("UICorner", { CornerRadius = UDim.new(0, 12) }),
	})
end

return Button

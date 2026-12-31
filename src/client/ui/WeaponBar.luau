--!strict
-- The player's weapons, along the right side of the screen. Tap one to hold it, and tap
-- anywhere to use it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponController = require(script.Parent.Parent.WeaponController)
local weaponNames = require(script.Parent.Parent.weaponNames)
local theme = require(script.Parent.theme)

local e = React.createElement

local function WeaponBar(props: { data: Types.PlayerDataSnapshot })
	local held, setHeld = React.useState(nil :: string?)
	React.useEffect(function()
		return WeaponController.subscribe(setHeld)
	end, {})

	local buttons: { [string]: any } = {
		Layout = e("UIListLayout", {
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	}
	for index, name in WeaponController.order do
		if name ~= "WaterGun" or props.data.hasWaterGun then
			buttons[name] = e("TextButton", {
				BackgroundColor3 = if held == name then theme.action else theme.panel,
				BackgroundTransparency = 0.15,
				Font = theme.font,
				LayoutOrder = index,
				Size = UDim2.fromOffset(96, theme.tapSize),
				Text = weaponNames[name],
				TextColor3 = theme.white,
				TextSize = 16,
				[React.Event.Activated] = function()
					WeaponController.toggle(name)
				end,
			}, { Corner = e("UICorner") })
		end
	end
	return e("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		-- Above the jump button, also on a phone.
		Position = UDim2.new(1, -8, 0.5, -28),
		Size = UDim2.fromOffset(96, 3 * theme.tapSize + 12),
	}, buttons)
end

return WeaponBar

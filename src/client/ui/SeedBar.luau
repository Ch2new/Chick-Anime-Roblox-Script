--!strict
-- The seeds the player has, along the bottom of the screen, and how full the bag is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local React = require(ReplicatedStorage.Packages.React)
local Types = require(ReplicatedStorage.Shared.Types)
local SeedSelection = require(script.Parent.Parent.SeedSelection)
local cropNames = require(script.Parent.Parent.cropNames)
local theme = require(script.Parent.theme)

local e = React.createElement

local function SeedBar(props: { data: Types.PlayerDataSnapshot })
	local data = props.data
	local slots = Config.bags[data.bag].slots
	local selected, setSelected = React.useState(nil :: string?)
	React.useEffect(function()
		return SeedSelection.subscribe(setSelected)
	end, {})

	local buttons: { [string]: any } = {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	}
	for index, crop in Config.cropOrder do
		local count = data.seeds[crop] or 0
		if count > 0 then
			buttons[crop] = e("TextButton", {
				LayoutOrder = index,
				Size = UDim2.fromOffset(92, 56),
				BackgroundColor3 = if selected == crop then theme.action else theme.panel,
				BackgroundTransparency = 0.15,
				Font = theme.font,
				TextColor3 = theme.white,
				TextSize = 16,
				Text = `{cropNames[crop]}\nx{count}`,
				[React.Event.Activated] = function()
					SeedSelection.choose(crop)
				end,
			}, { Corner = e("UICorner") })
		end
	end

	return e("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		-- Leaves the corners to the thumbstick and the jump button.
		Size = UDim2.new(0.5, 0, 0, 90),
		BackgroundTransparency = 1,
	}, {
		Bag = e("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(170, 26),
			BackgroundColor3 = if data.bagSlotsUsed >= slots then theme.close else theme.panel,
			BackgroundTransparency = 0.15,
			Font = theme.font,
			TextColor3 = theme.white,
			TextSize = 16,
			Text = `กระเป๋า {data.bagSlotsUsed}/{slots} ช่อง`,
		}, { Corner = e("UICorner") }),
		Seeds = e("ScrollingFrame", {
			Position = UDim2.fromOffset(0, 32),
			Size = UDim2.new(1, 0, 0, 58),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.X,
			ScrollingDirection = Enum.ScrollingDirection.X,
			ScrollBarThickness = 2,
		}, buttons),
	})
end

return SeedBar

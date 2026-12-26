local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)

local function App()
	local clicks, setClicks = React.useState(0)

	return React.createElement("TextButton", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -100),
		Size = UDim2.fromOffset(200, 50),
		Text = `Clicks: {clicks}`,
		TextSize = 24,
		[React.Event.Activated] = function()
			setClicks(function(count)
				return count + 1
			end)
		end,
	})
end

return App

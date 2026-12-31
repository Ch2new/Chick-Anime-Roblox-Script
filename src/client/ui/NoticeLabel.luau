--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Notices = require(script.Parent.Parent.Notices)
local theme = require(script.Parent.theme)

local function NoticeLabel()
	local notice, setNotice = React.useState({} :: { text: string?, isGood: boolean? })
	React.useEffect(function()
		return Notices.subscribe(function(text, isGood)
			setNotice({ text = text, isGood = isGood })
		end)
	end, {})

	return React.createElement("TextLabel", {
		Visible = notice.text ~= nil,
		ZIndex = 10, -- over the shop
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.12, 42), -- below the goal, also on a phone
		Size = UDim2.fromOffset(340, 44),
		BackgroundColor3 = if notice.isGood then theme.action else Color3.fromRGB(150, 50, 40),
		BackgroundTransparency = 0.1,
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 20,
		Text = notice.text or "",
	}, { Corner = React.createElement("UICorner") })
end

return NoticeLabel

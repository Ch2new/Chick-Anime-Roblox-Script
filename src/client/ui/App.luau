--!strict
-- Temporary readout of the player data, until the real UI replaces it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.Parent.PlayerDataController)

local function countEggs(data: Types.PlayerDataSnapshot): number
	local total = 0
	for _, byRarity in data.eggs do
		for _, count in byRarity do
			total += count
		end
	end
	return total
end

local function countChickens(data: Types.PlayerDataSnapshot): number
	local total = 0
	for _ in data.chickens do
		total += 1
	end
	return total
end

local function App()
	local data, setData = React.useState(nil :: Types.PlayerDataSnapshot?)

	React.useEffect(function()
		return PlayerDataController.subscribe(setData)
	end, {})

	return React.createElement("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -100),
		Size = UDim2.fromOffset(200, 90),
		Text = if data
			then `Money: {data.money}\nEggs: {countEggs(data)}\nChickens: {countChickens(data)}`
			else "Loading...",
		TextSize = 24,
	})
end

return App

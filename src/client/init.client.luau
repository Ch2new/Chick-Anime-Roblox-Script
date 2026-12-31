--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)

local CropController = require(script.CropController)
local PlayerDataController = require(script.PlayerDataController)
local SeedSelection = require(script.SeedSelection)
local ShopController = require(script.ShopController)
local App = require(script.ui.App)

PlayerDataController.start()
SeedSelection.start()
CropController.start()
ShopController.start()

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

-- The root renders into a detached folder; the portal puts the ScreenGui in PlayerGui
-- without React taking over PlayerGui's other children.
local root = ReactRoblox.createRoot(Instance.new("Folder"))

root:render(ReactRoblox.createPortal(
	React.createElement("ScreenGui", { ResetOnSpawn = false }, {
		App = React.createElement(App),
	}),
	playerGui
))

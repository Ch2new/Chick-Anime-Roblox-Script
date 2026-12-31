--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)

local PlayerDataController = require(script.PlayerDataController)
local ChickenController = require(script.ChickenController)
local EggController = require(script.EggController)
local CropController = require(script.CropController)
local FieldController = require(script.FieldController)
local SeedSelection = require(script.SeedSelection)
local ShopController = require(script.ShopController)
local SkyController = require(script.SkyController)
local ThreatController = require(script.ThreatController)
local WeaponController = require(script.WeaponController)
local App = require(script.ui.App)

PlayerDataController.start()
ChickenController.start()
EggController.start()
SeedSelection.start()
CropController.start()
FieldController.start()
ShopController.start()
SkyController.start()
ThreatController.start()
WeaponController.start()

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

-- The root renders into a detached folder; the portal puts the ScreenGui in PlayerGui
-- without React taking over PlayerGui's other children.
local root = ReactRoblox.createRoot(Instance.new("Folder"))

root:render(ReactRoblox.createPortal(
	React.createElement("ScreenGui", {
		ResetOnSpawn = false,
		DisplayOrder = 10, -- above the touch controls, which would take taps on the left side
	}, {
		App = React.createElement(App),
	}),
	playerGui
))

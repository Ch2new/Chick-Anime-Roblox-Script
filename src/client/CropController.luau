--!strict
-- The buttons on the player's own cells, and the time left on the growing one nearest to
-- them. CropService tags the cells and describes the attributes.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local SeedSelection = require(script.Parent.SeedSelection)
local cropNames = require(script.Parent.cropNames)
local formatTime = require(script.Parent.formatTime)
local request = require(script.Parent.request)
local watchOwnParts = require(script.Parent.watchOwnParts)

local RIPE_STAGE = 3
-- Cells are 7.4 studs apart.
local REACH_STUDS = 8
local LABEL_REFRESH_SECONDS = 0.25

type Cell = { prompt: ProximityPrompt, changed: RBXScriptConnection, busy: boolean }

local localPlayer = Players.LocalPlayer
local cells: { [BasePart]: Cell } = {}

local CropController = {}

local function refresh(soil: BasePart, cell: Cell)
	local prompt = cell.prompt
	local crop = soil:GetAttribute("Crop") :: string?
	local seed = SeedSelection.get()
	if crop then
		prompt.ActionText = "เก็บเกี่ยว"
		prompt.ObjectText = cropNames[crop] or crop
		prompt.Enabled = soil:GetAttribute("Stage") == RIPE_STAGE
	else
		prompt.ActionText = "ปลูก"
		prompt.ObjectText = if seed then cropNames[seed] or seed else ""
		prompt.Enabled = seed ~= nil
	end
end

local function use(soil: BasePart, cell: Cell)
	if cell.busy then
		return
	end
	local field, number = soil:GetAttribute("Field"), soil:GetAttribute("Cell")
	local seed = SeedSelection.get()
	local planted = soil:GetAttribute("Crop") ~= nil
	if not planted and not seed then
		return
	end

	cell.busy = true
	if planted then
		request("Harvest", field, number)
	else
		request("Plant", field, number, seed)
	end
	cell.busy = false
end

local function add(soil: BasePart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.MaxActivationDistance = REACH_STUDS
	prompt.RequiresLineOfSight = false -- tall plants stand in the way
	local cell: Cell = {
		prompt = prompt,
		changed = soil.AttributeChanged:Connect(function()
			refresh(soil, cells[soil])
		end),
		busy = false,
	}
	cells[soil] = cell
	prompt.Triggered:Connect(function()
		use(soil, cell)
	end)
	refresh(soil, cell)
	prompt.Parent = soil
end

local function remove(soil: BasePart)
	local cell = cells[soil]
	if cell then
		cells[soil] = nil
		cell.changed:Disconnect()
		cell.prompt:Destroy()
	end
end

local function nearestGrowing(): BasePart?
	local character = localPlayer.Character
	local root = character and character.PrimaryPart
	if not root then
		return nil
	end
	local nearest: BasePart? = nil
	local nearestDistance = REACH_STUDS
	for soil in cells do
		if soil:GetAttribute("Crop") and soil:GetAttribute("Stage") ~= RIPE_STAGE then
			local distance = (soil.Position - root.Position).Magnitude
			if distance < nearestDistance then
				nearest, nearestDistance = soil, distance
			end
		end
	end
	return nearest
end

local function newTimeLabel(): (BillboardGui, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "CropTimeLeft"
	gui.ResetOnSpawn = false
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(210, 34)
	gui.Enabled = false

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(40, 30, 20)
	label.BackgroundTransparency = 0.25
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextSize = 18
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.Parent = label

	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	return gui, label
end

local function showTimeLeft()
	local gui, label = newTimeLabel()
	while true do
		local soil = nearestGrowing()
		if soil then
			local crop = soil:GetAttribute("Crop") :: string
			local ripeAt = soil:GetAttribute("RipeAt") :: number? or 0
			-- In the rain the time runs down faster, instead of jumping when the rain starts
			-- and ends.
			local speed = soil:GetAttribute("GrowthSpeed") :: number? or 1
			local left = formatTime((ripeAt - Workspace:GetServerTimeNow()) * speed)
			local name = cropNames[crop] or crop
			label.Text = if speed > 1 then `{name} {left} (×{speed})` else `{name} {left}`
			local stage = soil:GetAttribute("Stage")
			local plant = (soil.Parent :: Instance):FindFirstChild(`Veg_{crop}_S{stage}`) :: BasePart?
			gui.StudsOffsetWorldSpace = Vector3.new(0, (if plant then plant.Size.Y else 0) + 2, 0)
			gui.Adornee = soil
		end
		gui.Enabled = soil ~= nil
		task.wait(LABEL_REFRESH_SECONDS)
	end
end

function CropController.start()
	watchOwnParts("CropCell", add, remove)
	SeedSelection.subscribe(function()
		for soil, cell in cells do
			refresh(soil, cell)
		end
	end)
	task.spawn(showTimeLeft)
end

return CropController

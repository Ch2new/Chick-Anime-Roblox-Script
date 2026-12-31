--!strict
-- Grows and shows each player's crops in the Crop Area of their farm (see the README for
-- what it expects of ServerStorage.FarmBuild). The rules are in Crops.
--
-- The parts a player can use get a tag and attributes, from which the owner's client
-- makes the buttons:
--   CropCell: Owner, Field, Cell; and while planted, Crop, Stage, GrowthSpeed (from the
--     weather) and RipeAt, which is in Workspace:GetServerTimeNow() time and moves when the
--     speed changes.
--   FieldSign: Owner, Field. Only on the signs of locked fields.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Crops = require(script.Parent.Parent.Crops)
local PlayerData = require(script.Parent.Parent.PlayerData)
local FarmService = require(script.Parent.FarmService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)
local SkyService = require(script.Parent.SkyService)

local TICK_SECONDS = 1

type CellView = { soil: BasePart, plant: BasePart?, crop: string?, stage: number?, speed: number? }
type View = {
	build: Model,
	fields: { Instance },
	opened: number, -- how many fields are shown as unlocked
	cells: { [string]: CellView },
}

local CropService = {}

local views: { [Player]: View } = {}
local models: { [string]: BasePart } = {}
local failed: { [Player]: true } = {} -- already warned about

local function modelName(crop: string, stage: number): string
	return `Veg_{crop}_S{stage}`
end

local function tag(player: Player, part: Instance, name: string)
	part:SetAttribute("Owner", player.UserId)
	CollectionService:AddTag(part, name)
end

local function showPrice(sign: Instance, price: number)
	for _, label in sign:GetDescendants() do
		if label:IsA("TextLabel") and label.Name == "Action" then
			label.TextScaled = true -- the longer prices do not fit otherwise
			label.Text = `ปลดล็อก {price}`
		end
	end
end

-- Finds the parts of a new farm, and removes the vegetables that decorate it in Studio.
local function newView(player: Player, build: Model): View
	local view: View = { build = build, fields = {}, opened = 0, cells = {} }

	local area = build:FindFirstChild("CropArea")
	for index, config in Config.fields do
		local name = string.format("Step%02d_Field%02d", index, index)
		local field = area and area:FindFirstChild(name)
		if not field then
			warn(`FarmBuild.CropArea.{name} is missing`)
			break
		end
		view.fields[index] = field
		for _, item in field:GetDescendants() do
			if item.Name == "Plant" then
				item:Destroy()
			end
		end
		local sign = field:FindFirstChild("SignBoard", true)
		if sign then
			showPrice(sign, config.price)
			sign:SetAttribute("Field", index)
			tag(player, sign, "FieldSign")
		end
	end

	return view
end

local function openField(player: Player, view: View, index: number)
	local field = view.fields[index]
	local locked = field:FindFirstChild("Locked")
	if locked then
		locked:Destroy()
	end
	local cells = field:FindFirstChild("Cells")
	for number = 1, Config.cellsPerField do
		local cell = cells and cells:FindFirstChild(string.format("Cell%02d", number))
		local soil = cell and cell:FindFirstChild("Soil") :: BasePart?
		if soil then
			view.cells[Crops.key(index, number)] = { soil = soil }
			soil:SetAttribute("Field", index)
			soil:SetAttribute("Cell", number)
			tag(player, soil, "CropCell")
		else
			warn(`{field.Name} has no Cell{number} with Soil`)
		end
	end
end

-- `speed` is how fast crops grow now.
local function showCell(cell: CellView, planted: Types.PlantedCrop?, speed: number)
	local crop = if planted then planted.crop else nil
	local stage = if planted then Crops.stage(planted) else nil
	if planted and (cell.crop ~= crop or cell.speed ~= speed) then
		cell.speed = speed
		cell.soil:SetAttribute("GrowthSpeed", speed)
		cell.soil:SetAttribute("RipeAt", Workspace:GetServerTimeNow() + planted.secondsRemaining / speed)
	end
	if cell.crop == crop and cell.stage == stage then
		return
	end
	if cell.plant then
		cell.plant:Destroy()
		cell.plant = nil
	end

	local soil = cell.soil
	if planted and crop and stage then
		local model = models[modelName(crop, stage)]
		local point = soil:FindFirstChildWhichIsA("Attachment")
		if model then
			local plant = model:Clone()
			plant:PivotTo(if point then point.WorldCFrame else soil.CFrame * CFrame.new(0, soil.Size.Y / 2, 0))
			plant.Parent = soil.Parent
			cell.plant = plant
		end
	else
		soil:SetAttribute("RipeAt", nil)
		soil:SetAttribute("GrowthSpeed", nil)
	end
	soil:SetAttribute("Crop", crop)
	soil:SetAttribute("Stage", stage)
	cell.crop = crop
	cell.stage = stage
end

-- Makes the farm match the data. Does nothing until the player has both.
local function show(player: Player)
	local data = PlayerData.get(player)
	local build = FarmService.getBuild(player)
	if not data or not build then
		return
	end
	local view = views[player]
	if not view or view.build ~= build then
		view = newView(player, build)
		views[player] = view
	end
	for index = view.opened + 1, math.min(data.fields, #view.fields) do
		openField(player, view, index)
		view.opened = index
	end
	for key, cell in view.cells do
		showCell(cell, data.crops[key], SkyService.getGrowthSpeed())
	end
end

local function tickPlayer(player: Player, seconds: number)
	-- The client counts down by itself, so there is nothing to send.
	PlayerDataService.advance(player, function(data)
		Crops.grow(data, seconds * SkyService.getGrowthSpeed())
		return false
	end)
	show(player)
end

-- Handles a request with one of the changes in Crops.
local function handle(name: any, change: (data: Types.PlayerData, ...any) -> (boolean, string?))
	RequestService.handle(name, function(player: Player, ...: any): (boolean, string?)
		local arguments = table.pack(...)
		local reason: string? = nil
		local changed = PlayerDataService.update(player, function(data: Types.PlayerData)
			local ok, problem = change(data, table.unpack(arguments, 1, arguments.n))
			reason = problem
			return ok
		end)
		if changed then
			show(player)
		end
		return changed, reason
	end)
end

function CropService.init()
	local folder = ReplicatedStorage:FindFirstChild("Vegetables")
	for crop in Config.crops do
		for stage = 1, 3 do
			local name = modelName(crop, stage)
			local model = folder and folder:FindFirstChild(name)
			if model then
				models[name] = model :: BasePart
			else
				warn(`ReplicatedStorage.Vegetables.{name} is missing`)
			end
		end
	end

	handle("BuySeeds", Crops.buySeeds)
	handle("SellSeeds", Crops.sellSeeds)
	handle("SellVegetables", Crops.sellVegetables)
	handle("Plant", Crops.plant)
	handle("Harvest", Crops.harvest)
	handle("BuyField", Crops.buyField)
	handle("BuyBag", Crops.buyBag)
end

function CropService.start()
	Players.PlayerRemoving:Connect(function(player)
		views[player] = nil
		failed[player] = nil
	end)

	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(TICK_SECONDS)
			local now = os.clock()
			local elapsed = now - last
			last = now
			for _, player in Players:GetPlayers() do
				-- One player's broken data must not stop everyone's crops.
				local ok, problem = pcall(tickPlayer, player, elapsed)
				if not ok and not failed[player] then
					failed[player] = true
					warn(`Crops of {player.Name} failed: {problem}`)
				end
			end
		end
	end)
end

return CropService

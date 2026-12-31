--!strict
-- The rules of the crop system (พืชผล), as changes to player data. No Roblox APIs beyond
-- requiring modules. Each change returns true, or false and a reason; it may leave the
-- data half changed when it returns false, so run it in PlayerDataService.update.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Bag = require(script.Parent.Bag)

type Data = Types.PlayerData

local Crops = {}

local function isWhole(value: number, min: number, max: number): boolean
	return value % 1 == 0 and value >= min and value <= max
end

local function pay(data: Data, price: number): boolean
	if data.money < price then
		return false
	end
	data.money -= price
	return true
end

-- The key of a cell in data.crops.
function Crops.key(field: number, cell: number): string
	-- %d, so that 1 and 1.0 can never give two keys.
	return string.format("%d-%d", field, cell)
end

function Crops.buySeeds(data: Data, crop: string, amount: number): (boolean, string?)
	local config = (Config.crops :: { [string]: Config.Crop })[crop]
	if not config or not isWhole(amount, 1, Config.maxSeedsPerPurchase) then
		return false, "BadArguments"
	end
	if not pay(data, config.seedPrice * amount) then
		return false, "NotEnoughMoney"
	end
	if not Bag.add(data, data.seeds, crop, amount) then
		return false, "BagFull"
	end
	return true, nil
end

-- At the price they cost. A bag full of seeds would otherwise trap a player whose cells
-- are all ripe: no space to harvest, and no empty cell to plant in.
function Crops.sellSeeds(data: Data, crop: string): (boolean, string?)
	local config = (Config.crops :: { [string]: Config.Crop })[crop]
	local count = data.seeds[crop]
	if not config or not count then
		return false, "NothingToSell"
	end
	data.seeds[crop] = nil
	data.money += config.seedPrice * count
	return true, nil
end

function Crops.sellVegetables(data: Data): (boolean, string?)
	local income = 0
	for name, count in data.vegetables do
		income += (Config.crops :: { [string]: Config.Crop })[name].sellPrice * count
	end
	if income == 0 then
		return false, "NothingToSell"
	end
	data.vegetables = {}
	data.money += income
	return true, nil
end

local function isUnlockedCell(data: Data, field: number, cell: number): boolean
	return isWhole(field, 1, data.fields) and isWhole(cell, 1, Config.cellsPerField)
end

function Crops.plant(data: Data, field: number, cell: number, crop: string): (boolean, string?)
	local config = (Config.crops :: { [string]: Config.Crop })[crop]
	if not config or not isUnlockedCell(data, field, cell) then
		return false, "BadArguments"
	end
	local key = Crops.key(field, cell)
	if data.crops[key] then
		return false, "CellTaken"
	end
	local seeds = data.seeds[crop] or 0
	if seeds < 1 then
		return false, "NoSeeds"
	end
	data.seeds[crop] = if seeds > 1 then seeds - 1 else nil
	data.crops[key] = { crop = crop :: Types.CropName, secondsRemaining = config.growSeconds }
	return true, nil
end

function Crops.harvest(data: Data, field: number, cell: number): (boolean, string?)
	if not isUnlockedCell(data, field, cell) then
		return false, "BadArguments"
	end
	local key = Crops.key(field, cell)
	local planted = data.crops[key]
	if not planted or planted.secondsRemaining > 0 then
		return false, "NotRipe"
	end
	if not Bag.add(data, data.vegetables, planted.crop, 1) then
		return false, "BagFull"
	end
	data.crops[key] = nil
	return true, nil
end

function Crops.grow(data: Data, seconds: number)
	for _, planted in data.crops do
		planted.secondsRemaining = math.max(0, planted.secondsRemaining - seconds)
	end
end

-- Which of the three models to show. The last one means ripe.
function Crops.stage(planted: Types.PlantedCrop): number
	if planted.secondsRemaining <= 0 then
		return 3
	end
	return if planted.secondsRemaining > Config.crops[planted.crop].growSeconds / 2 then 1 else 2
end

-- `field` must be the next locked one.
function Crops.buyField(data: Data, field: number): (boolean, string?)
	local config = Config.fields[field]
	if not config or field ~= data.fields + 1 then
		return false, "NotNext"
	end
	if not pay(data, config.price) then
		return false, "NotEnoughMoney"
	end
	data.fields = field
	return true, nil
end

-- `bag` must be the one after the player's.
function Crops.buyBag(data: Data, bag: number): (boolean, string?)
	local config = Config.bags[bag]
	if not config or bag ~= data.bag + 1 then
		return false, "NotNext"
	end
	if not pay(data, config.price) then
		return false, "NotEnoughMoney"
	end
	data.bag = bag
	return true, nil
end

return Crops

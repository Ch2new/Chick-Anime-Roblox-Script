--!strict
-- What players see each crop called.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local cropNames: { [Types.CropName]: string } = {
	Lettuce = "ผักกาดหอม",
	Basil = "โหระพา",
	Kale = "คะน้า",
	Chilli = "พริก",
	Cabbage = "กะหล่ำปลี",
	Tomato = "มะเขือเทศ",
	Cucumber = "แตงกวา",
	LongBean = "ถั่วฝักยาว",
	Pumpkin = "ฟักทอง",
}

return table.freeze(cropNames) :: { [string]: string }

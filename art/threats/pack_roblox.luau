-- Packs the JSON files in out/ into ThreatsImport.rbxm for import_roblox.luau, since Studio
-- can't read local files. Run from this folder: lune run pack_roblox.luau
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local CHUNK = 190000 -- a string property holds at most 200,000 characters

local root = roblox.Instance.new("Folder")
root.Name = "ThreatsImport"
for _, name in { "palette", "SnakeHead", "SnakeBody", "Ghost", "Stick", "WaterGun", "Flashlight" } do
	local file = roblox.Instance.new("Folder")
	file.Name = name
	file.Parent = root
	local text = fs.readFile(`out/{name}.json`)
	for start = 1, #text, CHUNK do
		local value = roblox.Instance.new("StringValue") :: any
		value.Name = tostring((start - 1) // CHUNK + 1)
		value.Value = text:sub(start, start + CHUNK - 1)
		value.Parent = file
	end
end
fs.writeFile("out/ThreatsImport.rbxm", roblox.serializeModel({ root }))

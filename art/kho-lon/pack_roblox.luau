-- Packs out/roblox/ into KhoLonImport.rbxm for import_roblox.luau, since Studio can't read
-- local files. Run from this folder: lune run pack_roblox.luau
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local CHUNK = 190000 -- a string property holds at most 200,000 characters
local ALPHABET = buffer.fromstring("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")

local function base64(text: string): string
	local padding = (3 - #text % 3) % 3
	local source = buffer.fromstring(text .. ("\0"):rep(padding))
	local count = buffer.len(source) // 3
	local out = buffer.create(count * 4)
	for i = 0, count - 1 do
		local bits = buffer.readu8(source, i * 3) * 65536
			+ buffer.readu8(source, i * 3 + 1) * 256
			+ buffer.readu8(source, i * 3 + 2)
		for j = 0, 3 do
			local digit = bit32.extract(bits, 18 - j * 6, 6)
			buffer.writeu8(out, i * 4 + j, buffer.readu8(ALPHABET, digit))
		end
	end
	return buffer.tostring(out):sub(1, count * 4 - padding) .. ("="):rep(padding)
end

local root = roblox.Instance.new("Folder")
root.Name = "KhoLonImport"
for _, name in { "KhoLon.json", "KhoLon.rgba", "Egg.json" } do
	local file = roblox.Instance.new("Folder")
	file.Name = name
	file.Parent = root
	local text = base64(fs.readFile(`out/roblox/{name}`))
	for start = 1, #text, CHUNK do
		local value = roblox.Instance.new("StringValue") :: any
		value.Name = tostring((start - 1) // CHUNK + 1)
		value.Value = text:sub(start, start + CHUNK - 1)
		value.Parent = file
	end
	print(name, #text, "characters")
end
fs.writeFile("out/roblox/KhoLonImport.rbxm", roblox.serializeModel({ root }))

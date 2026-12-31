-- Uploads the models build.py made, and puts the threats in ReplicatedStorage.Threats and the
-- weapons in ServerStorage.Weapons.
-- 1. Run build.py, then pack_roblox.luau.
-- 2. Insert out/ThreatsImport.rbxm into ServerStorage.
-- 3. Run this in the Studio command bar. Assets go to the account Studio is logged in as.
local AssetService = game:GetService("AssetService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local CELL = 8 -- pixels
local COLUMNS, ROWS = 8, 4 -- of the palette, as in build.py

local packed = ServerStorage.ThreatsImport

local function read(name)
	local chunks = {}
	for i = 1, #packed[name]:GetChildren() do
		chunks[i] = packed[name][tostring(i)].Value
	end
	return HttpService:JSONDecode(table.concat(chunks))
end

local function upload(object, assetType, name)
	local result, id = AssetService:CreateAssetAsync(object, assetType, { Name = name })
	assert(result == Enum.CreateAssetResult.Success, `{name}: {result} {id}`)
	return `rbxassetid://{id}`
end

local function vectors(list)
	local out = table.create(#list)
	for i, v in list do
		out[i] = Vector3.new(v[1], v[2], v[3])
	end
	return out
end

local function pick(ids, faces)
	local out = table.create(#faces)
	for i, f in faces do
		out[i] = { ids[f[1]], ids[f[2]], ids[f[3]] }
	end
	return out
end

local function uploadPalette()
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(COLUMNS * CELL, ROWS * CELL) })
	for i, rgb in read("palette") do
		local at = Vector2.new((i - 1) % COLUMNS, (i - 1) // COLUMNS) * CELL
		local color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		image:DrawRectangle(at, Vector2.one * CELL, color, 0, Enum.ImageCombineType.Overwrite)
	end
	return upload(image, Enum.AssetType.Image, "ThreatsPalette")
end

local paletteId = uploadPalette()

local function import(name, folder)
	local data = read(name)
	local mesh = AssetService:CreateEditableMesh()
	local points = vectors(data.vertices)
	local vertices = mesh:BatchAdd(Enum.MeshAttribute.Vertex, points)
	local normals = mesh:BatchAdd(Enum.MeshAttribute.Normal, vectors(data.normals))
	local faces = mesh:BatchAdd(Enum.MeshAttribute.Face, pick(vertices, data.faces))
	mesh:BatchSetFaceAttributes(faces, pick(normals, data.faceNormals))
	local corners = {}
	for i, uv in data.uvs do
		corners[i] = Vector2.new(uv[1], uv[2])
	end
	local cells = mesh:BatchAdd(Enum.MeshAttribute.UV, corners)
	local faceCells = {}
	for i, color in data.colors do
		faceCells[i] = { cells[color], cells[color], cells[color] }
	end
	mesh:BatchSetFaceAttributes(faces, faceCells)

	local id = upload(mesh, Enum.AssetType.Mesh, name)
	local part = AssetService:CreateMeshPartAsync(Content.fromUri(id), {
		CollisionFidelity = Enum.CollisionFidelity.Box,
	})
	part.Name = name
	part.TextureID = paletteId
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	-- MeshParts sit at the centre of their mesh: this puts the pivot at the mesh's own origin.
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, point in points do
		low, high = low:Min(point), high:Max(point)
	end
	part.PivotOffset = CFrame.new(-(low + high) / 2)

	local old = folder:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	part.Parent = folder
	return `{name} {id} {part.Size}`
end

local function getFolder(parent, name)
	local folder = parent:FindFirstChild(name) or Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local threats, weapons = getFolder(ReplicatedStorage, "Threats"), getFolder(ServerStorage, "Weapons")
local made = { paletteId }
for _, name in { "SnakeHead", "SnakeBody", "Ghost" } do
	table.insert(made, import(name, threats))
end
for _, name in { "Stick", "WaterGun", "Flashlight" } do
	table.insert(made, import(name, weapons))
end
packed:Destroy()
return table.concat(made, "\n")

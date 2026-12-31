-- Uploads the files export_roblox.py wrote and puts the models in ReplicatedStorage.Chickens.
-- 1. Run export_roblox.py, then pack_roblox.luau.
-- 2. Insert out/roblox/KhoLonImport.rbxm into ServerStorage.
-- 3. Run this in the Studio command bar. Assets go to the account Studio is logged in as.
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local packed = ServerStorage.KhoLonImport

local function read(name)
	local chunks = {}
	for i = 1, #packed[name]:GetChildren() do
		chunks[i] = packed[name][tostring(i)].Value
	end
	return EncodingService:Base64Decode(buffer.fromstring(table.concat(chunks)))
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

local function upload(object, assetType, name)
	local result, id = AssetService:CreateAssetAsync(object, assetType, { Name = name })
	assert(result == Enum.CreateAssetResult.Success, `{name}: {result} {id}`)
	return `rbxassetid://{id}`
end

local function uploadMesh(name)
	local data = HttpService:JSONDecode(buffer.tostring(read(`{name}.json`)))
	local mesh = AssetService:CreateEditableMesh()
	local vertices = mesh:BatchAdd(Enum.MeshAttribute.Vertex, vectors(data.vertices))
	local normals = mesh:BatchAdd(Enum.MeshAttribute.Normal, vectors(data.normals))
	local faces = mesh:BatchAdd(Enum.MeshAttribute.Face, pick(vertices, data.faces))
	mesh:BatchSetFaceAttributes(faces, pick(normals, data.faceNormals))
	if #data.uvs > 0 then
		local uvs = table.create(#data.uvs)
		for i, uv in data.uvs do
			uvs[i] = Vector2.new(uv[1], uv[2])
		end
		mesh:BatchSetFaceAttributes(faces, pick(mesh:BatchAdd(Enum.MeshAttribute.UV, uvs), data.faceUVs))
	end
	local bones = {}
	for i, bone in data.bones do
		bones[i] = mesh:AddBone({
			Name = bone.name,
			ParentId = bones[bone.parent],
			CFrame = CFrame.new(bone.position[1], bone.position[2], bone.position[3]),
			Virtual = false,
		})
	end
	for i, skin in data.skin do
		local ids = {}
		for j, bone in skin[1] do
			ids[j] = bones[bone]
		end
		mesh:SetVertexBones(vertices[i], ids)
		mesh:SetVertexBoneWeights(vertices[i], skin[2])
	end
	return upload(mesh, Enum.AssetType.Mesh, name), data
end

local function uploadImage(name, size)
	local image = AssetService:CreateEditableImage({ Size = Vector2.new(size, size) })
	image:WritePixelsBuffer(Vector2.zero, image.Size, read(`{name}.rgba`))
	return upload(image, Enum.AssetType.Image, `{name}_Color`)
end

local function part(name, meshId)
	local mesh = AssetService:CreateMeshPartAsync(Content.fromUri(meshId), {
		CollisionFidelity = Enum.CollisionFidelity.Box,
	})
	mesh.Name = name
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanTouch = false
	mesh.Material = Enum.Material.SmoothPlastic
	return mesh
end

-- MeshParts sit at the centre of their mesh: this puts the pivot at the mesh's own origin,
-- which is on the ground between the feet.
local function pivotAtOrigin(mesh, vertices)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, v in vectors(vertices) do
		low, high = low:Min(v), high:Max(v)
	end
	mesh.PivotOffset = CFrame.new(-(low + high) / 2)
end

local function addBones(mesh, bones)
	local made = {}
	for i, bone in bones do
		local at = Vector3.new(bone.position[1], bone.position[2], bone.position[3])
		local parent = bones[bone.parent]
		local instance = Instance.new("Bone")
		instance.Name = bone.name
		instance.CFrame = if parent
			then CFrame.new(at - Vector3.new(parent.position[1], parent.position[2], parent.position[3]))
			else mesh.PivotOffset * CFrame.new(at)
		instance.Parent = made[bone.parent] or mesh
		made[i] = instance
	end
end

local meshId, chicken = uploadMesh("KhoLon")
local imageId = uploadImage("KhoLon", 1024)
local eggId, egg = uploadMesh("Egg")

local folder = ReplicatedStorage:FindFirstChild("Chickens") or Instance.new("Folder")
folder.Name = "Chickens"

local function replace(model)
	local old = folder:FindFirstChild(model.Name)
	if old then
		old:Destroy()
	end
	model.Parent = folder
end

local khoLon = part("KhoLon", meshId)
khoLon.TextureID = imageId
pivotAtOrigin(khoLon, chicken.vertices)
addBones(khoLon, chicken.bones)
replace(khoLon)

-- Remove this once ไก่มังคุด has its own model. That one needs the same bones to use the
-- same clips.
local mangosteen = khoLon:Clone()
mangosteen.Name = "Mangosteen"
local tint = Instance.new("SurfaceAppearance")
tint.ColorMap = imageId
tint.Color = Color3.fromRGB(150, 95, 255)
tint.Parent = mangosteen
replace(mangosteen)

local eggPart = part("Egg", eggId)
eggPart.Color = Color3.fromRGB(255, 217, 166)
eggPart.PivotOffset = CFrame.new(0, -eggPart.Size.Y / 2, 0)
replace(eggPart)

folder.Parent = ReplicatedStorage
packed:Destroy()
return { mesh = meshId, image = imageId, egg = eggId, size = tostring(khoLon.Size), eggSize = tostring(eggPart.Size) }

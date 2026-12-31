--!strict
-- Rain around the camera. It falls from a grid of tiles, and each tile's drops live just long
-- enough to reach what is below it, so that it does not rain through roofs.

local Workspace = game:GetService("Workspace")

local TILE_STUDS = 10
local TILES = 7 -- along each side of the grid
local HEIGHT = 35 -- above the camera
local REACH = 120 -- how far down to look for something to land on
local SPEED = 90 -- studs a second
local DROPS_PER_SECOND = 45 -- from each tile, in the hardest rain

local Rain = {}
Rain.__index = Rain

type Tile = { part: BasePart, drops: ParticleEmitter, x: number, z: number }
type State = { folder: Folder, tiles: { Tile } }
export type Rain = typeof(setmetatable({} :: State, Rain))

local function newTile(x: number, z: number): Tile
	local part = Instance.new("Part")
	part.Name = "RainTile"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(TILE_STUDS, 1, TILE_STUDS)

	local drops = Instance.new("ParticleEmitter")
	drops.Texture = "rbxasset://textures/particles/smoke_main.dds"
	drops.EmissionDirection = Enum.NormalId.Bottom
	drops.Orientation = Enum.ParticleOrientation.VelocityParallel
	drops.Speed = NumberRange.new(SPEED)
	drops.Size = NumberSequence.new(0.5)
	drops.Squash = NumberSequence.new(-3) -- into a streak along its path
	drops.Transparency = NumberSequence.new(0.35)
	drops.Color = ColorSequence.new(Color3.fromRGB(200, 220, 240))
	drops.LightInfluence = 0.7
	drops.Rate = 0
	drops.Parent = part
	return { part = part, drops = drops, x = x, z = z }
end

function Rain.new(): Rain
	local self = setmetatable({ folder = Instance.new("Folder"), tiles = {} } :: State, Rain)
	self.folder.Name = "Rain"
	local edge = (TILES - 1) / 2
	for x = -edge, edge do
		for z = -edge, edge do
			local tile = newTile(x, z)
			tile.part.Parent = self.folder
			table.insert(self.tiles, tile)
		end
	end
	return self
end

-- Call often, to follow the camera. `amount` is from 0, for no rain, to 1.
function Rain.update(self: Rain, amount: number)
	local camera = Workspace.CurrentCamera
	if amount <= 0 or not camera then
		self.folder.Parent = nil
		return
	end
	self.folder.Parent = Workspace

	local center = camera.CFrame.Position
	local column, row = math.round(center.X / TILE_STUDS), math.round(center.Z / TILE_STUDS)
	for _, tile in self.tiles do
		local top = Vector3.new((column + tile.x) * TILE_STUDS, center.Y + HEIGHT, (row + tile.z) * TILE_STUDS)
		tile.part.Position = top
		local hit = Workspace:Raycast(top, Vector3.new(0, -REACH, 0))
		tile.drops.Lifetime = NumberRange.new((if hit then hit.Distance else REACH) / SPEED)
		tile.drops.Rate = DROPS_PER_SECOND * amount
	end
end

return Rain

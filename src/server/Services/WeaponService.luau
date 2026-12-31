--!strict
-- Gives each player their weapons (อาวุธ) as Tools, and decides what they hit. The stick and the
-- water gun find the nearest snake in front by themselves, so that they are easy to use on a phone (D06).
-- The flashlight works while it is held: see ThreatService.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerData = require(script.Parent.Parent.PlayerData)
local Weapons = require(script.Parent.Parent.Weapons)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)
local ThreatService = require(script.Parent.ThreatService)

local MODEL_FOLDER = "Weapons" -- in ServerStorage; made in Blender (see art/threats)
local JET_SECONDS = 0.18
local WATER_COLOR = Color3.fromRGB(138, 222, 250)

local WeaponService = {}

local readyAt: { [Player]: number } = {}

local function newAttachment(parent: Instance, position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Position = position
	attachment.Parent = parent
	return attachment
end

-- The point of a weapon that is furthest from the hand.
local function tipOf(handle: BasePart): Vector3
	return Vector3.new(0, 0, -handle.Size.Z / 2)
end

local function showJet(handle: BasePart, target: Vector3)
	local from = newAttachment(handle, tipOf(handle))
	local to = newAttachment(Workspace.Terrain, target)
	local jet = Instance.new("Beam")
	jet.Attachment0 = from
	jet.Attachment1 = to
	jet.Color = ColorSequence.new(WATER_COLOR)
	jet.Transparency = NumberSequence.new(0.2)
	jet.LightInfluence = 0.3
	jet.Width0, jet.Width1 = 0.25, 0.7
	jet.FaceCamera = true
	jet.Parent = from
	Debris:AddItem(from, JET_SECONDS)
	Debris:AddItem(to, JET_SECONDS)
end

local function swing(tool: Tool)
	-- The character's Animate script plays its slash when it sees this.
	local animation = Instance.new("StringValue")
	animation.Name = "toolanim"
	animation.Value = "Slash"
	animation.Parent = tool
	Debris:AddItem(animation, 1)
end

local function use(player: Player, tool: Tool, name: Types.WeaponName)
	if name == "Flashlight" then
		return
	end
	local config = if name == "Stick" then Config.stick else Config.waterGun
	local now = os.clock()
	if now < (readyAt[player] or 0) then
		return
	end
	readyAt[player] = now + config.cooldownSeconds

	local struck = ThreatService.strike(player, config.reach, config.halfAngle)
	local handle = tool:FindFirstChild("Handle") :: BasePart
	if name == "Stick" then
		swing(tool)
	else
		showJet(handle, struck or (handle.CFrame * CFrame.new(0, 0, -config.reach / 2)).Position)
	end
	-- Everyone's client plays the sound.
	tool:SetAttribute("UsedAt", Workspace:GetServerTimeNow())
end

local function newTool(player: Player, name: Types.WeaponName): Tool?
	local models = ServerStorage:FindFirstChild(MODEL_FOLDER)
	local model = models and models:FindFirstChild(name) :: BasePart?
	if not model then
		warn(`ServerStorage.{MODEL_FOLDER}.{name} is missing: nobody gets it`)
		return nil
	end
	local tool = Instance.new("Tool")
	tool.Name = name
	CollectionService:AddTag(tool, "Weapon")
	tool.CanBeDropped = false
	-- The model's pivot is where the hand holds it.
	tool.Grip = model.PivotOffset

	local handle = model:Clone()
	handle.Name = "Handle"
	handle.Anchored = false
	handle.Massless = true
	handle.Parent = tool
	if name == "Flashlight" then
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Angle = Config.flashlight.halfAngle * 2
		light.Range = Config.flashlight.reach
		light.Brightness = 4
		light.Color = Color3.fromRGB(255, 244, 200)
		light.Parent = handle
	end
	tool.Activated:Connect(function()
		use(player, tool, name)
	end)
	return tool
end

-- Gives the weapons the player owns but does not carry. Needs their data and a character.
local function equip(player: Player)
	local data = PlayerData.get(player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local character = player.Character
	if not data or not backpack or not character then
		return
	end
	for _, name in Weapons.owned(data) do
		if not backpack:FindFirstChild(name) and not character:FindFirstChild(name) then
			local tool = newTool(player, name)
			if tool then
				tool.Parent = backpack
			end
		end
	end
end

local function buyWaterGun(player: Player): (boolean, string?)
	local reason: string? = nil
	local bought = PlayerDataService.update(player, function(data)
		local ok, problem = Weapons.buyWaterGun(data)
		reason = problem
		return ok
	end)
	if bought then
		equip(player)
	end
	return bought, reason
end

function WeaponService.init()
	RequestService.handle("BuyWaterGun", buyWaterGun)
	PlayerData.loaded:Connect(equip)
end

function WeaponService.start()
	local function watch(player: Player)
		-- Roblox empties the backpack before each new character.
		player.CharacterAdded:Connect(function()
			equip(player)
		end)
		equip(player)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
	end)
end

return WeaponService

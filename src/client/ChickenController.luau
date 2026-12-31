--!strict
-- Draws every player's chickens, and gives them a voice, from what the server says they do
-- (see Shared.Flocks).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Flocks = require(ReplicatedStorage.Shared.Flocks)
local ChickenAnimations = require(script.Parent.ChickenAnimations)
local ChickenVoice = require(script.Parent.ChickenVoice)
local Petting = require(script.Parent.Petting)
local Reviving = require(script.Parent.Reviving)
local formatTime = require(script.Parent.formatTime)

local BREED_NAMES: { [string]: string } = { KhoLon = "ไก่คอล่อน", Mangosteen = "ไก่มังคุด" }

local LABEL_DISTANCE = 25 -- studs
local ANIMATE_DISTANCE = 150 -- studs; chickens further away hold still
local STRIDE_SPEED = 1 -- studs per second the Walk clip covers at rate 1
-- An older step was not just started: the player joined or came near during it.
local FRESH_SECONDS = 0.5
-- What a chicken with no clip of its own for an action plays instead.
local CLIPS: { [string]: ChickenAnimations.ClipName } = { Scared = "Walk", Dead = "Sleep" }
local SCARED_RATE = 2.5 -- it runs on the spot
local TURN_RATE = 8 -- higher turns faster
local CATCH_UP_RATE = 6 -- higher corrects the position faster

type Chicken = {
	marker: Instance,
	model: PVInstance,
	label: TextLabel,
	animator: ChickenAnimations.Animator,
	voice: ChickenVoice.Voice,
	hearts: ParticleEmitter,
	playing: number?, -- StartedAt of the step whose clip is playing
	facing: Vector3,
	step: number?, -- StartedAt of the step being drawn
	position: Vector3, -- where it was last drawn
	offset: Vector3, -- how far that is from where the server has it; shrinks to zero
}

local ChickenController = {}

local chickens: { [Instance]: Chicken } = {}

local function breedName(marker: Instance): string
	local breed = marker:GetAttribute("Breed") :: string
	return BREED_NAMES[breed] or breed
end

local function isMine(marker: Instance): boolean
	local flock = marker:FindFirstAncestorWhichIsA("Folder")
	local owner = flock and flock.Parent
	return owner ~= nil and owner.Name == tostring(Players.LocalPlayer.UserId)
end

local function describe(marker: Instance, now: number): string
	local revivesAt = marker:GetAttribute("RevivesAt") :: number?
	if revivesAt then
		return `{breedName(marker)}\n💤 กลับมาใน {formatTime(revivesAt - now)}`
	end
	return `{breedName(marker)}\n{marker:GetAttribute("Rarity")}`
end

local function addLabel(model: Instance): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromOffset(200, 50)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0)
	gui.MaxDistance = LABEL_DISTANCE

	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.BuilderSansBold
	text.TextSize = 22
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.3
	text.Parent = gui
	gui.Parent = model
	return text
end

local function add(marker: Instance)
	if not marker:IsA("Configuration") or chickens[marker] then
		return
	end
	local models = ReplicatedStorage:WaitForChild(Flocks.modelFolderName)
	local breed = marker:GetAttribute("Breed") :: string
	local template = models:WaitForChild(breed, 10)
	if not template then
		warn(`ReplicatedStorage.{Flocks.modelFolderName}.{breed} is missing: the chicken will not show`)
		return
	end
	-- It may have left during the waits.
	if not marker:IsDescendantOf(Workspace) then
		return
	end

	local model = template:Clone() :: BasePart
	local label = addLabel(model)
	if isMine(marker) then
		Petting.addPrompt(marker, model, breedName(marker))
		Reviving.addPrompt(marker, model, breedName(marker))
	end
	local facing = marker:GetAttribute("Facing") :: Vector3
	model:PivotTo(CFrame.lookAlong(marker:GetAttribute("From") :: Vector3, facing))
	model.Parent = Workspace
	chickens[marker] = {
		marker = marker,
		model = model,
		label = label,
		animator = ChickenAnimations.new(model),
		voice = ChickenVoice.new(model),
		hearts = Petting.newHearts(model),
		playing = nil,
		facing = facing,
		step = nil,
		position = marker:GetAttribute("From") :: Vector3,
		offset = Vector3.zero,
	}
end

local function remove(marker: Instance)
	local chicken = chickens[marker]
	if chicken then
		chickens[marker] = nil
		chicken.model:Destroy()
	end
end

local function draw(chicken: Chicken, now: number, seconds: number, camera: Vector3)
	local marker = chicken.marker
	local from = marker:GetAttribute("From") :: Vector3
	local to = marker:GetAttribute("To") :: Vector3
	local startedAt = marker:GetAttribute("StartedAt") :: number
	local duration = (marker:GetAttribute("EndsAt") :: number) - startedAt

	-- News of a step arrives a moment after it began, so the chicken is drawn slightly off
	-- from where it should be: glide there instead of jumping.
	local position = from:Lerp(to, math.clamp((now - startedAt) / duration, 0, 1))
	if chicken.step ~= startedAt then
		chicken.offset = if chicken.step then chicken.position - position else Vector3.zero
		chicken.step = startedAt
	end
	chicken.offset *= math.exp(-CATCH_UP_RATE * seconds)
	position += chicken.offset
	chicken.position = position

	local turn = 1 - math.exp(-TURN_RATE * seconds)
	local target = marker:GetAttribute("Facing") :: Vector3
	local facing = chicken.facing:Lerp(target, turn)
	-- Halfway through turning right around, there is no direction left to look in.
	chicken.facing = if facing.Magnitude > 0.05 then facing.Unit else Vector3.new(-target.Z, 0, target.X)
	chicken.model:PivotTo(CFrame.lookAlong(position, chicken.facing))

	if (camera - position).Magnitude > ANIMATE_DISTANCE then
		return
	end
	chicken.label.Text = describe(marker, now)
	if chicken.playing ~= startedAt then
		chicken.playing = startedAt
		local action = marker:GetAttribute("Action") :: string
		local rate = if action == "Walk"
			then (to - from).Magnitude / duration / STRIDE_SPEED
			elseif action == "Scared" then SCARED_RATE
			else 1
		local elapsed = math.max(0, now - startedAt)
		chicken.animator:play(CLIPS[action] or action :: any, rate, elapsed)
		if elapsed <= FRESH_SECONDS then
			chicken.voice:startStep(action, elapsed)
			if action == "Happy" then
				Petting.showHearts(chicken.hearts)
			end
		end
	end
	chicken.animator:step(seconds)
end

function ChickenController.start()
	task.spawn(function()
		local root = Workspace:WaitForChild(Flocks.folderName)
		root.DescendantAdded:Connect(add)
		root.DescendantRemoving:Connect(remove)
		for _, marker in root:GetDescendants() do
			task.spawn(add, marker)
		end
	end)

	RunService.PreSimulation:Connect(function(seconds)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local now = Workspace:GetServerTimeNow()
		for _, chicken in chickens do
			draw(chicken, now, seconds, camera.CFrame.Position)
		end
	end)
end

return ChickenController

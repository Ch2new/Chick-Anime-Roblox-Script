--!strict
-- Shows the eggs the player picks up flying to them, and says when the bag is full. The
-- server has already removed the eggs: these are copies, only for looks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Flocks = require(ReplicatedStorage.Shared.Flocks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Notices = require(script.Parent.Notices)
local newEggPopPitch = require(script.Parent.newEggPopPitch)
local playUiSound = require(script.Parent.playUiSound)
local sounds = require(script.Parent.sounds)
local theme = require(script.Parent.ui.theme)

local FLY_SECONDS = 0.35
local ARC_STUDS = 3
local BETWEEN_SECONDS = 0.07 -- between eggs picked up together, so that each pop is heard
local END_SCALE = 0.35
local LABEL_SECONDS = 0.7

local EggController = {}

local popPitch = newEggPopPitch()

local function getBody(): BasePart?
	local character = Players.LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function showPlusOne(body: BasePart)
	local gui = Instance.new("BillboardGui")
	gui.Name = "PlusOne"
	gui.Adornee = body
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromOffset(70, 36)
	gui.StudsOffsetWorldSpace = Vector3.new((math.random() - 0.5) * 3, 3, 0)

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = theme.font
	label.Text = "+1"
	label.TextColor3 = theme.egg
	label.TextSize = 30
	label.TextStrokeColor3 = theme.ink
	label.TextStrokeTransparency = 0
	label.Parent = gui
	gui.Parent = body

	local info = TweenInfo.new(LABEL_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffsetWorldSpace = gui.StudsOffsetWorldSpace + Vector3.yAxis * 2 }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(LABEL_SECONDS, gui.Destroy, gui)
end

-- Yields until the egg reaches the player.
local function fly(template: BasePart, from: Vector3)
	local egg = template:Clone()
	egg.Anchored = true
	egg.CanCollide = false
	egg.CanTouch = false
	egg.CanQuery = false
	egg:PivotTo(CFrame.new(from))
	egg.Parent = Workspace

	local startedAt = os.clock()
	local body = getBody()
	while body do
		local alpha = (os.clock() - startedAt) / FLY_SECONDS
		if alpha >= 1 then
			break
		end
		-- Speeds up, as if pulled in.
		local place = from:Lerp(body.Position, alpha * alpha) + Vector3.yAxis * ARC_STUDS * math.sin(alpha * math.pi)
		egg.Size = template.Size * (1 + (END_SCALE - 1) * alpha)
		egg:PivotTo(CFrame.new(place) * CFrame.Angles(alpha * 6, alpha * 4, 0))
		RunService.PreSimulation:Wait()
		body = getBody()
	end
	egg:Destroy()

	if body then
		playUiSound(sounds.pop, 0.6, popPitch(os.clock()))
		showPlusOne(body)
	end
end

function EggController.start()
	Remotes.onEvent("EggsCollected", function(positions: { Vector3 })
		local models = ReplicatedStorage:FindFirstChild(Flocks.modelFolderName)
		local template = models and models:FindFirstChild(Flocks.eggModelName) :: BasePart?
		if not template then
			return
		end
		for index, position in positions do
			task.delay((index - 1) * BETWEEN_SECONDS, fly, template, position)
		end
	end)
	Remotes.onEvent("BagFull", function()
		Notices.showReason("BagFull")
	end)
end

return EggController

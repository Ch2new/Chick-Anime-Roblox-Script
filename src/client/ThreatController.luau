--!strict
-- Draws the threats (ศัตรู) on every farm from what the server says they do (see Shared.Raids),
-- and warns the player about the ones on their own.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Raids = require(ReplicatedStorage.Shared.Raids)
local Notices = require(script.Parent.Notices)
local ScreenMarker = require(script.Parent.ScreenMarker)
local SnakeModel = require(script.Parent.SnakeModel)
local playSoundAt = require(script.Parent.playSoundAt)
local sounds = require(script.Parent.sounds)
local theme = require(script.Parent.ui.theme)

local NAMES: { [string]: string } = { Snake = "งู", Ghost = "ผีตานี" }
local WARNINGS: { [string]: string } = {
	Snake = "งูบุกลานไก่! ใช้ไม้ไล่มันเร็ว",
	Ghost = "ผีตานีมาหลอกไก่! ส่องไฟฉายใส่มัน",
}

local FOLLOW_RATE = 5 -- higher keeps closer to the position from the server
local TURN_RATE = 6
local LABEL_STUDS = 60 -- how near to see the label of a threat on someone else's farm
local ABOVE_STUDS = 1.2 -- from the top of a threat to its label
local FLASH_SECONDS = 0.2
local GHOST_HEIGHT, GHOST_BOB = 1.3, 0.35 -- studs above the ground
local LEAVING_TRANSPARENCY = 0.6

type Shown = {
	marker: Instance,
	isMine: boolean,
	position: Vector3,
	facing: Vector3,
	snake: SnakeModel.SnakeModel?,
	body: BasePart, -- the snake's head, or the ghost
	model: Instance,
	-- The player can find one on their own farm from anywhere.
	screenMarker: ScreenMarker.ScreenMarker?,
	label: TextLabel?,
	health: number,
	hurtUntil: number,
	highlight: Highlight,
	time: number,
}

local ThreatController = {}

local shown: { [Instance]: Shown } = {}

local function newLabel(body: BasePart): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, 50)
	gui.StudsOffsetWorldSpace = Vector3.new(0, body.Size.Y / 2 + ABOVE_STUDS, 0)
	gui.MaxDistance = LABEL_STUDS

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = theme.font
	label.TextSize = 22
	label.TextColor3 = theme.white
	label.TextStrokeTransparency = 0.2
	label.Parent = gui
	gui.Parent = body
	return label
end

local function describe(threat: Shown, now: number): string
	local marker = threat.marker
	local name = NAMES[marker:GetAttribute("Kind") :: string]
	local state = marker:GetAttribute("State")
	if state == "Leave" then
		return name
	elseif threat.snake then
		local hearts = ("❤️"):rep(threat.health)
		if state == "Coil" then
			local left = math.max(0, math.ceil((marker:GetAttribute("BitesAt") :: number) - now))
			return `{hearts}\nกัดไก่ใน {left}!`
		end
		return `{hearts}\n{name}`
	end
	local lit = marker:GetAttribute("Lit") :: number
	return if lit > 0 then `{name}\n🔦 {math.floor(lit * 100)}%` else name
end

local function add(marker: Instance)
	if not marker:IsA("Configuration") or shown[marker] then
		return
	end
	local kind = marker:GetAttribute("Kind") :: string
	local models = ReplicatedStorage:WaitForChild(Raids.modelFolderName, 10)
	if not models then
		warn(`ReplicatedStorage.{Raids.modelFolderName} is missing: threats will not show`)
		return
	end
	local position = marker:GetAttribute("Position") :: Vector3
	local facing = Vector3.zAxis
	local snake = if kind == "Snake" then SnakeModel.new(models, position, facing) else nil
	local body: BasePart = if snake then snake.head else (models:WaitForChild("Ghost") :: BasePart):Clone()
	local folder = marker.Parent
	-- It may have left during the waits.
	if not folder or not marker:IsDescendantOf(Workspace) then
		return
	end

	local isMine = folder.Name == tostring(Players.LocalPlayer.UserId)
	local model: Instance = if snake then snake.model else body
	local highlight = Instance.new("Highlight")
	highlight.FillColor = if snake then theme.close else theme.white
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.OutlineTransparency = 1
	highlight.Enabled = false
	highlight.Parent = model
	if not snake then
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(170, 240, 190)
		glow.Range = 14
		glow.Brightness = 0.8
		glow.Parent = body
	end
	shown[marker] = {
		marker = marker,
		isMine = isMine,
		position = position,
		facing = facing,
		snake = snake,
		body = body,
		model = model,
		screenMarker = if isMine then ScreenMarker.new() else nil,
		label = if isMine then nil else newLabel(body),
		health = marker:GetAttribute("Health") :: number,
		hurtUntil = 0,
		highlight = highlight,
		time = 0,
	}
	model.Parent = Workspace
	playSoundAt(body, if snake then sounds.hiss else sounds.ghost, 0.5, 1.2)
	if isMine then
		Notices.show(WARNINGS[kind])
	end
end

local function remove(marker: Instance)
	local threat = shown[marker]
	if not threat then
		return
	end
	shown[marker] = nil
	threat.model:Destroy()
	if threat.screenMarker then
		threat.screenMarker:destroy()
	end
end

local function noticeHits(threat: Shown, now: number)
	local health = threat.marker:GetAttribute("Health") :: number
	if health < threat.health then
		threat.hurtUntil = now + FLASH_SECONDS
		playSoundAt(threat.body, sounds.hit, 0.6, 1)
		if health == 0 and threat.isMine then
			Notices.show("ไล่งูไปได้แล้ว!", true)
		end
	end
	threat.health = health
	threat.highlight.Enabled = now < threat.hurtUntil
end

local function drawGhost(threat: Shown)
	local lit = threat.marker:GetAttribute("Lit") :: number
	local isLeaving = threat.marker:GetAttribute("State") == "Leave"
	-- Solid until it leaves: its face does not draw well when it is see-through.
	threat.body.Transparency = if isLeaving then LEAVING_TRANSPARENCY else 0
	-- It pales and shivers in the light.
	threat.highlight.Enabled = lit > 0 and not isLeaving
	threat.highlight.FillTransparency = 1 - 0.6 * lit
	local shiver = if isLeaving then 0 else math.sin(threat.time * 45) * 0.12 * lit
	local height = GHOST_HEIGHT + math.sin(threat.time * 2) * GHOST_BOB
	local at = threat.position + Vector3.new(0, height, 0)
	threat.body:PivotTo(
		CFrame.lookAlong(at, threat.facing)
			* CFrame.new(shiver, 0, 0)
			* CFrame.Angles(0, 0, math.sin(threat.time * 1.5) * 0.12)
	)
end

-- Where it looks: the way it goes, or for a ghost that has arrived, at the player.
local function findFacing(threat: Shown, ahead: Vector3): Vector3?
	local to = ahead
	if threat.marker:GetAttribute("State") == "Haunt" then
		local character = Players.LocalPlayer.Character
		if character then
			to = character:GetPivot().Position - threat.position
		end
	end
	to *= Vector3.new(1, 0, 1)
	return if to.Magnitude > 0.3 then to.Unit else nil
end

local function draw(threat: Shown, now: number, seconds: number)
	threat.time += seconds
	local ahead = (threat.marker:GetAttribute("Position") :: Vector3) - threat.position
	threat.position += ahead * (1 - math.exp(-FOLLOW_RATE * seconds))

	local target = findFacing(threat, ahead)
	if target then
		local facing = threat.facing:Lerp(target, 1 - math.exp(-TURN_RATE * seconds))
		-- Halfway through turning right around, there is no direction left to look in.
		threat.facing = if facing.Magnitude > 0.05 then facing.Unit else Vector3.new(-target.Z, 0, target.X)
	end

	if threat.snake then
		noticeHits(threat, now)
		threat.snake:draw(threat.position, threat.facing, threat.marker:GetAttribute("State") == "Coil", seconds)
	else
		drawGhost(threat)
	end

	local text = describe(threat, now)
	if threat.screenMarker then
		local top = threat.body.Position + Vector3.new(0, threat.body.Size.Y / 2 + ABOVE_STUDS, 0)
		threat.screenMarker:show(top, text)
	elseif threat.label then
		threat.label.Text = text
	end
end

local function watchGhost(marker: Instance)
	marker:GetAttributeChangedSignal("Lit"):Connect(function()
		local threat = shown[marker]
		if threat and threat.isMine and marker:GetAttribute("Lit") == 1 then
			Notices.show("ผีตานีกลัวแสง หนีไปแล้ว!", true)
		end
	end)
end

function ThreatController.start()
	-- Otherwise the first ones show up without their colors.
	task.spawn(function()
		local models = ReplicatedStorage:WaitForChild(Raids.modelFolderName, 10)
		if models then
			ContentProvider:PreloadAsync(models:GetChildren())
		end
	end)
	task.spawn(function()
		local root = Workspace:WaitForChild(Raids.folderName)
		local function watch(marker: Instance)
			if marker:GetAttribute("Kind") == "Ghost" then
				watchGhost(marker)
			end
			add(marker)
		end
		root.DescendantAdded:Connect(watch)
		root.DescendantRemoving:Connect(remove)
		for _, marker in root:GetDescendants() do
			task.spawn(watch, marker)
		end
	end)
	RunService.PreSimulation:Connect(function(seconds)
		local now = Workspace:GetServerTimeNow()
		for _, threat in shown do
			draw(threat, now, seconds)
		end
	end)
end

return ThreatController

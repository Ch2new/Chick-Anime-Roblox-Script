--!strict
-- Sends threats (ศัตรู) to each player's farm at night, while they are online (D05), and drives
-- them off when the player fights back. A threat belongs to one farm, and only its owner can
-- do anything about it (D17). The rules are in Threat, and Shared.Raids is how clients see them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Raids = require(ReplicatedStorage.Shared.Raids)
local Types = require(ReplicatedStorage.Shared.Types)
local ChickenLife = require(script.Parent.Parent.ChickenLife)
local Threat = require(script.Parent.Parent.Threat)
local ChickenService = require(script.Parent.ChickenService)
local FarmService = require(script.Parent.FarmService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local SkyService = require(script.Parent.SkyService)

local TICK_SECONDS = 0.25
local OUTSIDE_STUDS = 4 -- from the edge of the yard, where snakes come from
local GHOST_HOME = "BananaClumps" -- in FarmBuild: ผีตานี lives in a banana clump

type Visitor = { threat: Threat.Threat, marker: Configuration, prey: string? }
type Raid = {
	folder: Folder,
	plan: { Threat.Visit }?, -- what is still to come tonight; nil by day
	visitors: { Visitor },
}

local ThreatService = {}

local root: Folder
local raids: { [Player]: Raid } = {}
local failed: { [Player]: true } = {} -- already warned about

local function groundHeight(yard: BasePart): number
	return yard.Position.Y + yard.Size.Y / 2
end

local function show(visitor: Visitor, yard: BasePart, now: number)
	local threat, marker = visitor.threat, visitor.marker
	marker:SetAttribute("Position", Vector3.new(threat.x, groundHeight(yard), threat.z))
	marker:SetAttribute("Health", threat.health)
	marker:SetAttribute("Lit", math.min(1, threat.lit / Config.threats.Ghost.lightSeconds))
	if threat.state == "Coil" and marker:GetAttribute("State") ~= "Coil" then
		marker:SetAttribute("BitesAt", now + threat.untilBite)
	end
	marker:SetAttribute("State", threat.state)
end

local function getRaid(player: Player): Raid
	local raid = raids[player]
	if not raid then
		local folder = Instance.new("Folder")
		folder.Name = tostring(player.UserId)
		folder.Parent = root
		raid = { folder = folder, visitors = {} }
		raids[player] = raid
	end
	return raid
end

local function pickPrey(player: Player): string?
	local ids: { string } = {}
	for id in ChickenService.findLiving(player) do
		table.insert(ids, id)
	end
	return if #ids > 0 then ids[math.random(#ids)] else nil
end

local function findHome(player: Player, yard: BasePart, kind: Types.ThreatKind): Vector3
	if kind == "Ghost" then
		local build = FarmService.getBuild(player)
		local clumps = build and build:FindFirstChild(GHOST_HOME, true) :: PVInstance?
		if clumps then
			return clumps:GetPivot().Position
		end
	end
	local along = (math.random() - 0.5) * yard.Size.Z * 0.6
	return yard.CFrame * Vector3.new(yard.Size.X / 2 + OUTSIDE_STUDS, 0, along)
end

-- Returns false if the player has no farm yet.
function ThreatService.send(player: Player, kind: Types.ThreatKind): boolean
	local yard = ChickenService.getYard(player)
	if not yard then
		return false
	end
	local raid = getRaid(player)
	local home = findHome(player, yard, kind)
	local marker = Instance.new("Configuration")
	marker.Name = kind
	marker:SetAttribute("Kind", kind)
	local visitor: Visitor = {
		threat = Threat.new(kind, home.X, home.Z),
		marker = marker,
		prey = if kind == "Snake" then pickPrey(player) else nil,
	}
	show(visitor, yard, Workspace:GetServerTimeNow())
	marker.Parent = raid.folder
	table.insert(raid.visitors, visitor)
	return true
end

-- Sends the visits that are due tonight. A player who joins during the night misses the ones
-- before.
local function followPlan(player: Player, raid: Raid)
	local sky = SkyService.now()
	if not sky.isNight then
		raid.plan = nil
		for _, visitor in raid.visitors do
			visitor.threat:leave()
		end
		return
	end
	local sinceDusk = Config.nightSeconds - sky.secondsLeft
	local plan = raid.plan
	if not plan then
		plan = {}
		for _, visit in Threat.planNight(math.random) do
			if visit.at >= sinceDusk then
				table.insert(plan, visit)
			end
		end
		raid.plan = plan
	end
	while plan[1] and plan[1].at <= sinceDusk do
		ThreatService.send(player, table.remove(plan, 1).kind)
	end
end

local function getEquipped(player: Player): Tool?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Tool")
end

local function getBody(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Whether the player's flashlight shines on a place. Height does not matter, since a player
-- can only turn, not aim up or down.
local function isLighting(player: Player, x: number, z: number): boolean
	local tool, body = getEquipped(player), getBody(player)
	if not tool or tool.Name ~= "Flashlight" or not body then
		return false
	end
	local to = Vector3.new(x - body.Position.X, 0, z - body.Position.Z)
	if to.Magnitude > Config.flashlight.reach then
		return false
	end
	local look = body.CFrame.LookVector * Vector3.new(1, 0, 1)
	return to.Magnitude < 3 or math.deg(look:Angle(to)) <= Config.flashlight.halfAngle
end

local function moveVisitor(player: Player, visitor: Visitor, yard: BasePart, living: { [string]: Vector3 }, seconds: number)
	local threat = visitor.threat
	local target: Vector3? = nil
	if threat.kind == "Ghost" then
		target = yard.Position
		if isLighting(player, threat.x, threat.z) then
			threat:shine(seconds)
		end
	else
		-- Another snake may have got there first.
		if threat.state == "Come" and not (visitor.prey and living[visitor.prey]) then
			visitor.prey = pickPrey(player)
		end
		target = if visitor.prey then living[visitor.prey] else nil
	end
	local event = if target then threat:advance(seconds, target.X, target.Z) else threat:advance(seconds)
	if event == "Bite" then
		PlayerDataService.update(player, function(data)
			return ChickenLife.kill(data, visitor.prey :: string)
		end)
	end
end

local function tickPlayer(player: Player, seconds: number)
	local yard = ChickenService.getYard(player)
	if not yard or not PlayerDataService.isLoaded(player) then
		return
	end
	local raid = getRaid(player)
	followPlan(player, raid)

	local now = Workspace:GetServerTimeNow()
	local living = ChickenService.findLiving(player)
	local scared: { [string]: true } = {}
	for index = #raid.visitors, 1, -1 do
		local visitor = raid.visitors[index]
		moveVisitor(player, visitor, yard, living, seconds)
		if visitor.threat.state == "Gone" then
			visitor.marker:Destroy()
			table.remove(raid.visitors, index)
			continue
		end
		show(visitor, yard, now)
		if visitor.threat.state == "Coil" and visitor.prey then
			scared[visitor.prey] = true
		elseif visitor.threat:isHaunting() then
			for id in living do
				scared[id] = true
			end
		end
	end
	ChickenService.setScared(player, scared)
end

-- Hits the nearest snake on the player's own farm. Returns where it is, or nil if none is
-- within reach.
function ThreatService.strike(player: Player, reach: number): Vector3?
	local raid, body = raids[player], getBody(player)
	if not raid or not body then
		return nil
	end
	local nearest: Visitor? = nil
	local nearestDistance = reach
	for _, visitor in raid.visitors do
		local threat = visitor.threat
		if threat.kind == "Snake" and threat:isActive() then
			local distance = ((visitor.marker:GetAttribute("Position") :: Vector3) - body.Position).Magnitude
			if distance <= nearestDistance then
				nearest, nearestDistance = visitor, distance
			end
		end
	end
	if not nearest or not nearest.threat:hit() then
		return nil
	end
	nearest.marker:SetAttribute("Health", nearest.threat.health)
	return nearest.marker:GetAttribute("Position") :: Vector3
end

function ThreatService.init()
	root = Instance.new("Folder")
	root.Name = Raids.folderName
	root.Parent = Workspace
end

function ThreatService.start()
	Players.PlayerRemoving:Connect(function(player)
		failed[player] = nil
		local raid = raids[player]
		if raid then
			raids[player] = nil
			raid.folder:Destroy()
		end
	end)
	task.spawn(function()
		while true do
			local seconds = task.wait(TICK_SECONDS)
			for _, player in Players:GetPlayers() do
				-- One player's broken data must not stop everyone's threats.
				local ok, problem = pcall(tickPlayer, player, seconds)
				if not ok and not failed[player] then
					failed[player] = true
					warn(`Threats of {player.Name} failed: {problem}`)
				end
			end
		end
	end)
end

return ThreatService

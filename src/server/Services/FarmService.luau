--!strict
-- Gives each player one farm (ฟาร์ม) for as long as they are in the server.
-- The map is made in Studio, not synced by Rojo: Workspace.Farms holds one empty farm
-- per child, each with a SpawnLocation somewhere inside, and ServerStorage.FarmBuild
-- is built on a farm while a player has it (see the README).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local FarmService = {}

local farms: { Instance } = {}
local spawnOf: { [Instance]: SpawnLocation } = {}
local farmOf: { [Player]: Instance } = {}
local taken: { [Instance]: boolean } = {}
local buildOf: { [Player]: Model } = {}
local farmBuild: Model? = nil
local builtListeners: { (player: Player, build: Model) -> () } = {}

-- Puts a copy of FarmBuild on the farm, matching the two models' pivots.
local function build(player: Player, farm: Instance)
	if not farmBuild then
		return
	end
	local copy = farmBuild:Clone()
	copy:PivotTo((farm :: Model):GetPivot())
	copy.Parent = farm
	buildOf[player] = copy
	for _, listener in builtListeners do
		listener(player, copy)
	end
end

-- Calls `listener` with each player's own copy of FarmBuild once it is on their farm.
-- Connect in init(): farms built before that are not replayed.
function FarmService.onBuilt(listener: (player: Player, build: Model) -> ())
	table.insert(builtListeners, listener)
end

-- Nil if the player has no farm.
function FarmService.get(player: Player): Instance?
	return farmOf[player]
end

-- The copy of FarmBuild on the player's farm. Nil if there is none.
function FarmService.getBuild(player: Player): Model?
	return buildOf[player]
end

local function assign(player: Player)
	if farmOf[player] then
		return
	end
	for _, farm in farms do
		if not taken[farm] then
			taken[farm] = true
			farmOf[player] = farm
			player.RespawnLocation = spawnOf[farm]
			build(player, farm)
			-- The character can spawn before this runs: move it to the farm.
			if player.Character then
				task.spawn(player.LoadCharacterAsync, player)
			end
			return
		end
	end
	warn(`No free farm for {player.Name}`)
end

local function release(player: Player)
	local farm = farmOf[player]
	if farm then
		farmOf[player] = nil
		taken[farm] = nil
	end
	local copy = buildOf[player]
	if copy then
		buildOf[player] = nil
		copy:Destroy()
	end
end

function FarmService.init()
	farmBuild = ServerStorage:FindFirstChild("FarmBuild") :: Model?
	if not farmBuild then
		warn("ServerStorage.FarmBuild is missing: farms will stay empty")
	end

	local folder = Workspace:FindFirstChild("Farms")
	for _, farm in if folder then folder:GetChildren() else {} do
		local spawn = farm:FindFirstChildWhichIsA("SpawnLocation", true) :: SpawnLocation?
		if spawn then
			table.insert(farms, farm)
			spawnOf[farm] = spawn
			-- Roblox ignores RespawnLocation for such a spawn, without an error.
			if not spawn.Neutral or not spawn.Enabled then
				warn(`Workspace.Farms.{farm.Name}: the SpawnLocation needs Neutral and Enabled on`)
			end
		else
			warn(`Workspace.Farms.{farm.Name} has no SpawnLocation`)
		end
	end
	table.sort(farms, function(a: Instance, b: Instance)
		return a.Name < b.Name
	end)
	if #farms < Config.maxPlayersPerServer then
		warn(`Workspace.Farms has {#farms} farms, need {Config.maxPlayersPerServer}`)
	end
end

function FarmService.start()
	Players.PlayerAdded:Connect(assign)
	Players.PlayerRemoving:Connect(release)
	for _, player in Players:GetPlayers() do
		assign(player)
	end
end

return FarmService

--!strict
-- Gives each player one farm (ฟาร์ม) for as long as they are in the server.
-- The farms are built in Studio, not synced by Rojo: Workspace.Farms holds one child
-- per farm, each with a SpawnLocation somewhere inside (see the README).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local FarmService = {}

local farms: { Instance } = {}
local spawnOf: { [Instance]: SpawnLocation } = {}
local farmOf: { [Player]: Instance } = {}
local taken: { [Instance]: boolean } = {}

-- Nil if the player has no farm.
function FarmService.get(player: Player): Instance?
	return farmOf[player]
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
end

function FarmService.init()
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

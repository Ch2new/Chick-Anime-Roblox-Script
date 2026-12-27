--!strict
-- The only owner of player data. It is held in memory; issue #3 saves it by
-- replacing loadData and releaseData with ProfileStore.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerData = require(script.Parent.Parent.PlayerData)

local records: { [Player]: Types.PlayerData } = {}

local function newId(): string
	return HttpService:GenerateGUID(false)
end

local function loadData(_player: Player): Types.PlayerData
	return PlayerData.new(newId)
end

local function releaseData(_player: Player, _data: Types.PlayerData) end

local PlayerDataService = {}

function PlayerDataService.isLoaded(player: Player): boolean
	return records[player] ~= nil
end

function PlayerDataService.send(player: Player)
	local data = records[player]
	if data then
		Remotes.fireClient("PlayerData", player, PlayerData.toSnapshot(data))
	end
end

-- `change` must not yield, and returns false if it changed nothing. Returns false
-- in that case, or if the player's data is not loaded.
function PlayerDataService.update(player: Player, change: (data: Types.PlayerData) -> boolean): boolean
	local data = records[player]
	if not data or not change(data) then
		return false
	end
	PlayerDataService.send(player)
	return true
end

-- Returns false if the amount was rejected or the data is not loaded.
function PlayerDataService.addCoins(player: Player, amount: number): boolean
	return PlayerDataService.update(player, function(data: Types.PlayerData)
		return PlayerData.addCoins(data, amount)
	end)
end

local function onPlayerAdded(player: Player)
	local data = loadData(player)
	-- Loading may yield once it reads a DataStore; the player can leave meanwhile.
	if player.Parent ~= Players then
		releaseData(player, data)
		return
	end
	records[player] = data
	PlayerDataService.send(player)
end

local function onPlayerRemoving(player: Player)
	local data = records[player]
	if data then
		records[player] = nil
		releaseData(player, data)
	end
end

function PlayerDataService.init() end

function PlayerDataService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return PlayerDataService

--!strict
-- How services read and change player data. PlayerData owns loading and saving; this
-- adds all-or-nothing changes and tells the client about them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerData = require(script.Parent.Parent.PlayerData)
local PlayerSnapshot = require(script.Parent.Parent.PlayerSnapshot)
local deepCopy = require(script.Parent.Parent.deepCopy)
local runWithoutYield = require(script.Parent.Parent.runWithoutYield)

local PlayerDataService = {}

-- False before the data loads and as soon as the save session ends, even if the
-- player is still in the game.
function PlayerDataService.isLoaded(player: Player): boolean
	return PlayerData.get(player) ~= nil
end

local function send(player: Player, data: Types.PlayerData)
	Remotes.fireClient("PlayerData", player, PlayerSnapshot.from(data))
end

-- Runs `change` on a copy. Returns nil if the data is not loaded, and errors if
-- `change` errors or yields.
local function draftChange(player: Player, change: (data: Types.PlayerData) -> boolean): (Types.PlayerData?, any, boolean)
	local data = PlayerData.get(player)
	if not data then
		return nil, nil, false
	end
	local draft: Types.PlayerData = deepCopy(data)
	local finished, result = runWithoutYield(change, draft)
	if not finished then
		error(`Player data change failed: {result}`)
	end
	return data, draft, result == true
end

-- In place, because the save session holds this table.
local function keep(data: any, draft: any)
	table.clear(data)
	for key, value in draft do
		data[key] = value
	end
end

-- Applies `change` to a copy, and keeps the result only if it returns true. If it
-- returns false, nothing changes and this returns false; it also returns false if the
-- data is not loaded. If it errors or yields, nothing changes and this errors.
-- Put everything that must happen together (take money, add an egg) in one `change`,
-- and do not call update for the same player inside it.
function PlayerDataService.update(player: Player, change: (data: Types.PlayerData) -> boolean): boolean
	local data, draft, accepted = draftChange(player, change)
	if not data or not accepted then
		return false
	end
	keep(data, draft)
	send(player, data)
	return true
end

-- For timers, which change several times a second: always keeps the result, and sends it
-- to the client only if `change` returns true. Otherwise the same as update.
function PlayerDataService.advance(player: Player, change: (data: Types.PlayerData) -> boolean): boolean
	local data, draft, tell = draftChange(player, change)
	if not data then
		return false
	end
	keep(data, draft)
	if tell then
		send(player, data)
	end
	return true
end

-- Only adds: returns false if the amount is not a whole number above zero, or the
-- data is not loaded.
function PlayerDataService.addMoney(player: Player, amount: number): boolean
	-- NaN and infinity give NaN here, which is not 0 either.
	if amount % 1 ~= 0 or amount <= 0 then
		return false
	end
	return PlayerDataService.update(player, function(data: Types.PlayerData)
		data.money += amount
		return true
	end)
end

function PlayerDataService.init()
	PlayerData.loaded:Connect(send)
end

function PlayerDataService.start()
	PlayerData.start()
end

return PlayerDataService

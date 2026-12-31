--!strict
-- How services read and change player data. PlayerData owns loading and saving; this
-- adds all-or-nothing changes and keeps the client up to date.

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

-- Applies `change` to a copy, and keeps the result only if it returns true. If it
-- returns false, nothing changes and this returns false; it also returns false if the
-- data is not loaded. If it errors or yields, nothing changes and this errors.
-- Put everything that must happen together (take money, add an egg) in one `change`,
-- and do not call update for the same player inside it.
function PlayerDataService.update(player: Player, change: (data: Types.PlayerData) -> boolean): boolean
	local data = PlayerData.get(player)
	if not data then
		return false
	end

	local draft: Types.PlayerData = deepCopy(data)
	local finished, result = runWithoutYield(change, draft)
	if not finished then
		error(`Player data change failed: {result}`)
	end
	if result ~= true then
		return false
	end

	-- In place, because the save session holds this table.
	local target = data :: any
	table.clear(target)
	for key, value in draft :: any do
		target[key] = value
	end
	send(player, data)
	return true
end

-- For timers that count down many times a minute: `advance` changes the saved data
-- directly, and the client is not told. It must not yield or error halfway.
function PlayerDataService.advanceTimers(player: Player, advance: (data: Types.PlayerData) -> ())
	local data = PlayerData.get(player)
	if data then
		advance(data)
	end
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

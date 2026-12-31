--!strict
-- Loads, saves and hands out player data. Other services change it through
-- PlayerDataService (update, or advance for timers), which also tells the client; ProfileStore saves it every 300 seconds, on leave and on shutdown.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore)
local Signal = require(ReplicatedStorage.Packages.Signal)
local Schema = require(script.Schema)
local deepCopy = require(script.Parent.deepCopy)

export type Data = Schema.Data

local LIVE_STORE = "PlayerData"
local DEV_STORE = "PlayerDataDev"
-- Set this attribute to true on ServerScriptService to keep saves between Studio tests.
local DEV_STORE_ATTRIBUTE = "UseDevDataStore"

-- ProfileStore drops its own time limit when given a Cancel function, so load() sets one.
local LOAD_TIMEOUT_SECONDS = 120

local SAVE_RETRY_SECONDS = 10

local LOAD_FAILED_MESSAGE = "โหลดข้อมูลฟาร์มไม่สำเร็จ ลองเข้าเกมใหม่อีกครั้งนะ"
local SESSION_ENDED_MESSAGE = "การเชื่อมต่อข้อมูลฟาร์มหลุด ลองเข้าเกมใหม่อีกครั้งนะ"
local RESET_MESSAGE = "รีเซ็ตข้อมูลแล้ว เข้าเกมใหม่ได้เลย"

local PlayerData = {}

-- Fires with (player, data) once a player's data is ready. Players who loaded before
-- you connected are not replayed; use get() for those.
PlayerData.loaded = Signal.new()

local started = false
local profiles: { [Player]: any } = {}

local function openStore(): any
	if not RunService:IsStudio() then
		return ProfileStore.New(LIVE_STORE, Schema.template() :: any)
	end
	local store = ProfileStore.New(DEV_STORE, Schema.template() :: any)
	if ServerScriptService:GetAttribute(DEV_STORE_ATTRIBUTE) == true then
		return store
	end
	return store.Mock
end

local function isInGame(player: Player): boolean
	return player.Parent == Players
end

local function load(store: any, player: Player)
	local deadline = os.clock() + LOAD_TIMEOUT_SECONDS
	local profile = store:StartSessionAsync(tostring(player.UserId), {
		Cancel = function()
			return not isInGame(player) or os.clock() >= deadline
		end,
	})

	if not profile then
		player:Kick(LOAD_FAILED_MESSAGE)
		return
	end

	-- Migrate a copy: ending the session saves profile.Data, which must stay intact on failure.
	local data = deepCopy(profile.Data)
	local migrated, problem = pcall(Schema.migrate, data)
	if not migrated then
		warn(`[PlayerData] Could not migrate {player.UserId}: {problem}`)
		profile:EndSession()
		player:Kick(LOAD_FAILED_MESSAGE)
		return
	end

	profile.Data = data
	profile:Reconcile()
	Schema.addMissingIncubators(data)
	profile:AddUserId(player.UserId)
	Schema.grantStarter(data)

	if not isInGame(player) then
		profile:EndSession()
		return
	end

	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick(SESSION_ENDED_MESSAGE)
	end)

	-- The session may have been taken by another server before the line above connected.
	if not profile:IsActive() then
		player:Kick(SESSION_ENDED_MESSAGE)
		return
	end

	profiles[player] = profile
	PlayerData.loaded:Fire(player, data)
end

function PlayerData.start()
	assert(not started, "PlayerData.start was already called")
	started = true

	local store = openStore()

	Players.PlayerAdded:Connect(function(player)
		load(store, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if profile then
			profile:EndSession()
		end
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(load, store, player)
	end
end

-- Returns nil before the data has loaded and after the session ends. For reading:
-- change data through PlayerDataService. Call this again after any yield.
function PlayerData.get(player: Player): Data?
	local profile = profiles[player]
	if profile and profile:IsActive() then
		return profile.Data
	end
	return nil
end

-- Yields until a save that passes `isSaved` has reached the DataStore. Returns false if
-- the session ends first.
function PlayerData.waitUntilSaved(player: Player, isSaved: (saved: any) -> boolean): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	if isSaved(profile.LastSavedData) then
		return true
	end
	while profile:IsActive() do
		local before = profile.LastSavedData
		profile:Save()
		if profile.LastSavedData == before then
			profile.OnAfterSave:Wait()
		end
		if isSaved(profile.LastSavedData) then
			return true
		end
		if profile:IsActive() then
			task.wait(SAVE_RETRY_SECONDS)
		end
	end
	return false
end

-- Wipes the save and kicks the player, so every service starts over from the new data.
function PlayerData.reset(player: Player): boolean
	local data = PlayerData.get(player)
	if not data then
		return false
	end
	local fresh = Schema.template()
	Schema.grantStarter(fresh)
	profiles[player].Data = fresh
	player:Kick(RESET_MESSAGE)
	return true
end

return PlayerData

-- Run from the repo root: lune run tests/run.luau

local process = require("@lune/process")
local task = require("@lune/task")
local newLoader = require("./load")

local failures = 0

local function test(name: string, body: () -> ())
	local passed, problem = pcall(body)
	if not passed then
		failures += 1
	end
	print(if passed then `ok    {name}` else `FAIL  {name}\n      {problem}`)
end

local function equal(actual: any, expected: any)
	if actual ~= expected then
		error(`expected {expected}, got {actual}`, 2)
	end
end

local load = newLoader()
local RequestGate = load("src/server/RequestGate")
local PlayerSnapshot = load("src/server/PlayerSnapshot")
local Schema = load("src/server/PlayerData/Schema")
local Config = load("src/shared/Config")

-- RequestGate

local function newGate()
	local state = { loaded = true, now = 0, warnings = {} :: { string } }
	local gate = RequestGate.new({
		isLoaded = function()
			return state.loaded
		end,
		now = function()
			return state.now
		end,
		burst = 2,
		perSecond = 1,
		warn = function(message)
			table.insert(state.warnings, message)
		end,
	})
	return gate, state
end

local function accept()
	return true
end

test("gate passes the player and arguments, and returns the handler's reply", function()
	local gate = newGate()
	local reply = gate:run("player", { "number", "string" }, function(player, amount, name)
		return false, `{player} {amount} {name}`
	end, 5, "egg")
	equal(reply.ok, false)
	equal(reply.reason, "player 5 egg")
end)

test("gate rejects before the data is loaded, without using the allowance", function()
	local gate, state = newGate()
	state.loaded = false
	for _ = 1, 5 do
		equal(gate:run("player", {}, accept).reason, "NotLoaded")
	end
	state.loaded = true
	equal(gate:run("player", {}, accept).ok, true)
end)

test("gate limits the rate per player and refills up to the burst", function()
	local gate, state = newGate()
	equal(gate:run("a", {}, accept).ok, true)
	equal(gate:run("a", {}, accept).ok, true)
	equal(gate:run("a", {}, accept).reason, "RateLimited")
	equal(gate:run("b", {}, accept).ok, true)
	state.now = 1
	equal(gate:run("a", {}, accept).ok, true)
	equal(gate:run("a", {}, accept).reason, "RateLimited")
	state.now = 100
	equal(gate:run("a", {}, accept).ok, true)
	equal(gate:run("a", {}, accept).ok, true)
	equal(gate:run("a", {}, accept).reason, "RateLimited")
end)

test("gate rejects bad arguments without calling the handler", function()
	local cases: { { n: number, [number]: any } } = {
		table.pack(),
		table.pack(nil),
		table.pack("1"),
		table.pack(1, 2),
		table.pack(1, nil),
		table.pack(0 / 0),
		table.pack(math.huge),
		table.pack(-math.huge),
	}
	for index, case in cases do
		local gate = newGate()
		local called = false
		local reply = gate:run("player", { "number" }, function()
			called = true
			return true
		end, table.unpack(case, 1, case.n))
		if reply.reason ~= "BadArguments" or called then
			error(`case {index} was accepted`)
		end
	end
end)

test("gate reports a handler that errors", function()
	local gate, state = newGate()
	local reply = gate:run("player", {}, function()
		error("broken")
	end)
	equal(reply.reason, "ServerError")
	equal(#state.warnings, 1)
	assert(state.warnings[1]:find("broken"), "the warning should include the error")
end)

test("gate stops a handler that yields", function()
	local gate, state = newGate()
	local resumed = false
	local reply = gate:run("player", {}, function()
		coroutine.yield()
		resumed = true
		return true
	end)
	equal(reply.reason, "ServerError")
	equal(#state.warnings, 1)
	task.wait()
	equal(resumed, false)
end)

-- Schema

test("a new save has the starter once, with numbers from Config", function()
	local data = Schema.template()
	Schema.grantStarter(data)
	Schema.grantStarter(data)
	equal(data.money, Config.startingMoney)
	equal(#data.incubators, Config.incubatorSlots)
	equal(data.chickens["1"].breed, Config.startingChicken.breed)
	equal(data.chickens["1"].secondsUntilEgg, Config.layEggSeconds)
	equal(data.chickens["2"], nil)
end)

test("an old save gets the incubators added to Config, and keeps the rest", function()
	local raised = table.clone(Config)
	raised.incubatorSlots = 3
	local NewSchema = newLoader({ ["src/shared/Config"] = raised })("src/server/PlayerData/Schema")
	local data = Schema.template()
	local egg = { breed = "KhoLon", rarity = "Common", origin = "Shop" }
	data.incubators = { { egg = egg, secondsRemaining = 9 } }
	NewSchema.addMissingIncubators(data)
	equal(#data.incubators, 3)
	equal(data.incubators[1].egg, egg)
	equal(data.incubators[1].secondsRemaining, 9)
	equal(data.incubators[3].secondsRemaining, 0)
	-- Back to fewer slots: nothing is removed.
	Schema.addMissingIncubators(data)
	equal(#data.incubators, 3)
end)

-- PlayerData

local function newSignal()
	local listeners = {}
	return {
		Connect = function(_, listener)
			table.insert(listeners, listener)
		end,
		Fire = function(_, ...)
			for _, listener in listeners do
				listener(...)
			end
		end,
	}
end

local function newProfile(data: any)
	local profile = { Data = data, active = true, OnSessionEnd = newSignal() }
	function profile.IsActive(self)
		return self.active
	end
	function profile.EndSession(self)
		if self.active then
			self.active = false
			self.OnSessionEnd:Fire()
		end
	end
	function profile.Reconcile() end
	function profile.AddUserId() end
	return profile
end

-- Starts PlayerData with one player in the game. `startSession` stands in for
-- ProfileStore's StartSessionAsync.
local function joinGame(startSession: (cancel: () -> boolean, state: any) -> any)
	local Players = { PlayerAdded = newSignal(), PlayerRemoving = newSignal() }
	local state = { now = 0, kicks = 0, loaded = 0, Players = Players }
	local player = { UserId = 1, Parent = Players :: any }
	function player.Kick()
		state.kicks += 1
	end
	function Players.GetPlayers()
		return { player }
	end

	local store = {
		StartSessionAsync = function(_, _key, params)
			return startSession(params.Cancel, state)
		end,
	}
	local PlayerData = newLoader({
		["ServerPackages/ProfileStore"] = {
			New = function()
				return store
			end,
		},
		["Packages/Signal"] = { new = newSignal },
	}, {
		Players = Players,
		RunService = {
			IsStudio = function()
				return false
			end,
		},
	}, function()
		return state.now
	end)("src/server/PlayerData")
	PlayerData.loaded:Connect(function()
		state.loaded += 1
	end)
	PlayerData.start()
	return PlayerData, player, state
end

test("a load that keeps failing stops after two minutes and kicks the player", function()
	local PlayerData, player, state = joinGame(function(cancel, state)
		while not cancel() do
			state.now += 1
			assert(state.now < 1000, "the load never gives up")
		end
		return nil
	end)
	equal(state.now, 120)
	equal(state.kicks, 1)
	equal(state.loaded, 0)
	equal(PlayerData.get(player), nil)
end)

test("a load is cancelled when the player leaves", function()
	local cancelled = false
	joinGame(function(cancel, state)
		equal(cancel(), false)
		state.Players.GetPlayers()[1].Parent = nil
		cancelled = cancel()
		return nil
	end)
	equal(cancelled, true)
end)

test("a loaded player gets the starter, and is kicked when the session ends", function()
	local profile = newProfile(Schema.template())
	local PlayerData, player, state = joinGame(function()
		return profile
	end)
	equal(state.loaded, 1)
	equal(state.kicks, 0)
	equal(PlayerData.get(player).chickens["1"].breed, Config.startingChicken.breed)
	profile:EndSession()
	equal(PlayerData.get(player), nil)
	equal(state.kicks, 1)
end)

test("loading adds missing incubators", function()
	local data = Schema.template()
	data.incubators = {}
	local PlayerData, player = joinGame(function()
		return newProfile(data)
	end)
	equal(#PlayerData.get(player).incubators, Config.incubatorSlots)
end)

test("a save that can't be migrated is left as it was, and the player is kicked", function()
	local data = Schema.template()
	data.version = 999
	local profile = newProfile(data)
	local PlayerData, player, state = joinGame(function()
		return profile
	end)
	equal(profile.Data, data)
	equal(data.starterGranted, false)
	equal(profile.active, false)
	equal(state.kicks, 1)
	equal(PlayerData.get(player), nil)
end)

test("a session lost before loading finishes kicks the player", function()
	local profile = newProfile(Schema.template())
	profile.active = false
	local PlayerData, player, state = joinGame(function()
		return profile
	end)
	equal(state.kicks, 1)
	equal(state.loaded, 0)
	equal(PlayerData.get(player), nil)
end)

test("reset replaces the save with a new one and kicks the player", function()
	local data = Schema.template()
	data.money = 50
	local profile = newProfile(data)
	local PlayerData, player, state = joinGame(function()
		return profile
	end)
	equal(PlayerData.reset(player), true)
	equal(profile.Data.money, Config.startingMoney)
	equal(profile.Data.starterGranted, true)
	equal(state.kicks, 1)
end)

-- PlayerSnapshot

test("snapshot adds breeds together and hides them", function()
	local data = Schema.template()
	data.eggs.Shop = { KhoLon = { Common = 2 }, Mangosteen = { Common = 1, Uncommon = 4 } }
	data.incubators[1] = {
		egg = { breed = "Mangosteen", rarity = "Uncommon", origin = "Shop" },
		secondsRemaining = 9,
	}
	local snapshot = PlayerSnapshot.from(data)
	equal(snapshot.eggs.Shop.Common, 3)
	equal(snapshot.eggs.Shop.Uncommon, 4)
	equal(snapshot.eggs.Shop.Mangosteen, nil)
	equal(snapshot.incubators[1].egg.rarity, "Uncommon")
	equal(snapshot.incubators[1].egg.breed, nil)
	equal(snapshot.incubators[1].secondsRemaining, 9)
end)

-- PlayerDataService

local function newService()
	local state = { data = Schema.template(), sent = {} :: { any } }
	local service = newLoader({
		["src/server/PlayerData"] = {
			get = function()
				return state.data
			end,
		},
		["src/shared/Remotes"] = {
			fireClient = function(_name, _player, snapshot)
				table.insert(state.sent, snapshot)
			end,
		},
	})("src/server/Services/PlayerDataService")
	return service, state
end

test("update keeps the saved table and sends the result", function()
	local service, state = newService()
	local saved = state.data
	equal(service.update("player", function(data)
		data.money = 7
		data.eggs.Shop.KhoLon = { Common = 1 }
		return true
	end), true)
	equal(state.data, saved)
	equal(saved.money, 7)
	equal(saved.eggs.Shop.KhoLon.Common, 1)
	equal(#state.sent, 1)
	equal(state.sent[1].money, 7)
end)

test("update changes nothing if the change is refused, errors or yields", function()
	local endings: { [string]: () -> boolean } = {
		refused = function()
			return false
		end,
		errors = function()
			error("broken")
		end,
		yields = function()
			coroutine.yield()
			return true
		end,
	}
	for name, ending in endings do
		local service, state = newService()
		local finished, result = pcall(service.update, "player", function(data)
			data.money = 7
			data.eggs.Shop.KhoLon = { Common = 1 }
			return ending()
		end)
		equal(finished, name == "refused")
		if finished then
			equal(result, false)
		end
		equal(state.data.money, Config.startingMoney)
		equal(state.data.eggs.Shop.KhoLon, nil)
		equal(#state.sent, 0)
	end
end)

test("changes are refused once the save session has ended", function()
	local service, state = newService()
	state.data = nil :: any
	equal(service.isLoaded("player"), false)
	equal(service.addMoney("player", 5), false)
	equal(#state.sent, 0)
end)

test("addMoney only accepts whole numbers above zero", function()
	local service, state = newService()
	for _, amount in { 0, -1, 1.5, 0 / 0, math.huge, -math.huge } do
		equal(service.addMoney("player", amount), false)
	end
	equal(#state.sent, 0)
	equal(service.addMoney("player", 10), true)
	equal(state.data.money, Config.startingMoney + 10)
end)

test("advance applies every change, but sends only when told to", function()
	local service, state = newService()
	local function add(money: number, tell: boolean)
		return service.advance("player", function(data)
			data.money += money
			return tell
		end)
	end
	equal(add(3, false), true)
	equal(state.data.money, Config.startingMoney + 3)
	equal(#state.sent, 0)
	equal(add(4, true), true)
	equal(state.sent[1].money, Config.startingMoney + 7)
	state.data = nil :: any
	equal(add(1, true), false)
end)

-- EggLaying

local EggLaying = load("src/server/EggLaying")

local function newChicken(rarity: string, secondsUntilEgg: number)
	return { breed = "KhoLon", rarity = rarity, secondsUntilEgg = secondsUntilEgg, uncollectedEggs = 0 }
end

test("in a minute online a Common chicken lays 4 eggs and an Uncommon one lays 6", function()
	local common, uncommon = newChicken("Common", 15), newChicken("Uncommon", 10)
	for _ = 1, 60 * 4 do
		EggLaying.advance(common, 0.25)
		EggLaying.advance(uncommon, 0.25)
	end
	equal(common.uncollectedEggs, 4)
	equal(uncommon.uncollectedEggs, 6)
end)

test("laying carries on from the saved time, and keeps what is left over", function()
	local chicken = newChicken("Common", 3)
	equal(EggLaying.advance(chicken, 2), 0)
	equal(chicken.secondsUntilEgg, 1)
	equal(EggLaying.advance(chicken, 2), 1)
	equal(chicken.secondsUntilEgg, 14)
	equal(EggLaying.advance(chicken, 31), 2)
	equal(chicken.uncollectedEggs, 3)
	equal(chicken.secondsUntilEgg, 13)
end)

-- EggStock

local EggStock = load("src/server/EggStock")

local function newStock()
	local data = Schema.template()
	data.chickens["1"] = newChicken("Common", 15)
	data.chickens["2"] = newChicken("Uncommon", 10)
	data.chickens["2"].breed = "Mangosteen"
	return data
end

test("collecting moves one egg from the chicken to the player, with its breed and rarity", function()
	local data = newStock()
	data.chickens["1"].uncollectedEggs = 2
	data.chickens["2"].uncollectedEggs = 1
	equal(EggStock.collect(data, "1"), true)
	equal(EggStock.collect(data, "1"), true)
	equal(EggStock.collect(data, "2"), true)
	equal(data.chickens["1"].uncollectedEggs, 0)
	equal(data.eggs.Farm.KhoLon.Common, 2)
	equal(data.eggs.Farm.Mangosteen.Uncommon, 1)
end)

test("an egg that is not there cannot be collected", function()
	local data = newStock()
	equal(EggStock.collect(data, "1"), false)
	equal(EggStock.collect(data, "99"), false)
	equal(next(data.eggs.Farm), nil)
end)

test("selling pays 5 for each collected egg, and leaves bought eggs alone", function()
	local data = newStock()
	data.money = 10
	data.eggs.Farm = { KhoLon = { Common = 2 }, Mangosteen = { Common = 1, Uncommon = 4 } }
	data.eggs.Shop = { KhoLon = { Common = 3 } }
	equal(EggStock.sellAll(data), 7)
	equal(data.money, 45)
	equal(data.eggs.Shop.KhoLon.Common, 3)
	equal(EggStock.sellAll(data), 0)
	equal(data.money, 45)
end)

-- Returns each number in turn, as Random:NextNumber() would.
local function rolls(...: number): () -> number
	local values, index = { ... }, 0
	return function()
		index += 1
		return values[index]
	end
end

test("a random egg costs 80 and is kept apart from farm eggs", function()
	local data = newStock()
	data.money = 100
	equal(EggStock.buyRandom(data, rolls(0, 0)), true)
	equal(data.money, 20)
	local total = 0
	for _, byRarity in data.eggs.Shop do
		for _, count in byRarity do
			total += count
		end
	end
	equal(total, 1)
	equal(next(data.eggs.Farm), nil)
end)

test("a random egg can be bought with exactly 80, but not with 79", function()
	local data = newStock()
	data.money = 79
	equal(EggStock.buyRandom(data, rolls(0, 0)), false)
	equal(data.money, 79)
	equal(next(data.eggs.Shop), nil)
	data.money = 80
	equal(EggStock.buyRandom(data, rolls(0, 0)), true)
	equal(data.money, 0)
end)

test("random eggs are 80% Common and 20% Uncommon, with each breed as likely", function()
	local data = newStock()
	data.money = 80 * 100 * 10
	for rarity = 0, 99 do
		for breed = 0, 9 do
			EggStock.buyRandom(data, rolls((rarity + 0.5) / 100, (breed + 0.5) / 10))
		end
	end
	equal(data.eggs.Shop.KhoLon.Common, 400)
	equal(data.eggs.Shop.Mangosteen.Common, 400)
	equal(data.eggs.Shop.KhoLon.Uncommon, 100)
	equal(data.eggs.Shop.Mangosteen.Uncommon, 100)
end)

-- ChickenBehavior

local ChickenBehavior = load("src/server/ChickenBehavior")
local area = { minX = -10, maxX = 10, minZ = -5, maxZ = 5 }

test("a chicken wanders without jumping or leaving its area, and does everything", function()
	local seed = 7
	local function random()
		seed = (seed * 16807) % 2147483647
		return seed / 2147483647
	end
	local step = ChickenBehavior.first(area, random, 0)
	local seen = {}
	for _ = 1, 500 do
		seen[step.action] = true
		assert(step.endsAt > step.startedAt, "every step takes time")
		local x, z = ChickenBehavior.position(step, step.endsAt)
		assert(math.abs(x) <= 10 and math.abs(z) <= 5, "left the area")
		local following = ChickenBehavior.next(step, step.endsAt, area, random)
		equal(following.fromX, x)
		equal(following.fromZ, z)
		step = following
	end
	equal(seen.Idle, true)
	equal(seen.Eat, true)
	equal(seen.Walk, true)
	equal(seen.LayEgg, nil)
end)

test("a chicken stops where it is to lay", function()
	local walk = { action = "Walk", fromX = 0, fromZ = 0, toX = 8, toZ = 4, startedAt = 10, endsAt = 14 }
	local x, z = ChickenBehavior.position(walk, 11)
	equal(x, 2)
	equal(z, 1)
	local lay = ChickenBehavior.layEgg(walk, 11)
	equal(lay.action, "LayEgg")
	equal(lay.toX, 2)
	equal(lay.toZ, 1)
	equal(lay.endsAt, 15)
end)

-- FarmService

-- A farm in the map: a model with a SpawnLocation somewhere inside.
local function newFarm(name: string)
	local spawn = { farm = name, Neutral = true, Enabled = true }
	return {
		Name = name,
		spawn = spawn,
		GetPivot = function()
			return `pivot of {name}`
		end,
		FindFirstChildWhichIsA = function(_, className: string, recursive: boolean?)
			return if className == "SpawnLocation" and recursive then spawn else nil
		end,
	}
end

-- ServerStorage.FarmBuild: what gets built on a farm. Records each copy made.
local function newFarmBuild()
	local copies = {} :: { any }
	local template = {
		Clone = function()
			local copy = { destroyed = false } :: any
			function copy.PivotTo(self, pivot)
				self.pivot = pivot
			end
			function copy.Destroy(self)
				self.destroyed = true
			end
			table.insert(copies, copy)
			return copy
		end,
	}
	return template, copies
end

-- Starts FarmService on a map with these farms; nil means no Farms folder.
local function startFarms(farms: { any }?, playersAlreadyIn: { any }?, farmBuild: any?, onBuilt: any?)
	local Players = { PlayerAdded = newSignal(), PlayerRemoving = newSignal() }
	function Players.GetPlayers()
		return playersAlreadyIn or {}
	end
	local folder = farms and {
		GetChildren = function()
			return table.clone(farms)
		end,
	}
	local service = newLoader(nil, {
		Players = Players,
		ServerStorage = {
			FindFirstChild = function(_, name: string)
				return if name == "FarmBuild" then farmBuild else nil
			end,
		},
		Workspace = {
			FindFirstChild = function(_, name: string)
				return if name == "Farms" then folder else nil
			end,
		},
	})("src/server/Services/FarmService")
	service.init()
	if onBuilt then
		service.onBuilt(onBuilt)
	end
	service.start()
	return service, Players
end

local function sixFarms()
	local farms = {}
	-- Out of order, as GetChildren may be.
	for _, index in { 4, 1, 6, 2, 5, 3 } do
		table.insert(farms, newFarm(`Farm{index}`))
	end
	return farms
end

test("six players each get their own farm and spawn there", function()
	local service, Players = startFarms(sixFarms())
	local taken = {}
	for index = 1, 6 do
		local player = { Name = `player{index}` } :: any
		Players.PlayerAdded:Fire(player)
		local farm = service.get(player)
		equal(farm.Name, `Farm{index}`)
		equal(player.RespawnLocation, farm.spawn)
		equal(taken[farm], nil)
		taken[farm] = true
	end
end)

test("a leaver's farm goes to the next player", function()
	local service, Players = startFarms(sixFarms())
	local players = {}
	for index = 1, 6 do
		players[index] = { Name = `player{index}` } :: any
		Players.PlayerAdded:Fire(players[index])
	end
	Players.PlayerRemoving:Fire(players[3])
	equal(service.get(players[3]), nil)

	local newcomer = { Name = "newcomer" } :: any
	Players.PlayerAdded:Fire(newcomer)
	equal(service.get(newcomer).Name, "Farm3")
end)

test("a farm is built when a player gets it, and cleared when they leave", function()
	local template, copies = newFarmBuild()
	local farms = sixFarms()
	local service, Players = startFarms(farms, nil, template)
	equal(#copies, 0)

	local player = { Name = "player" } :: any
	Players.PlayerAdded:Fire(player)
	equal(#copies, 1)
	equal(copies[1].Parent, service.get(player))
	equal(copies[1].pivot, "pivot of Farm1")

	Players.PlayerRemoving:Fire(player)
	equal(copies[1].destroyed, true)

	Players.PlayerAdded:Fire({ Name = "newcomer" } :: any)
	equal(#copies, 2)
	equal(copies[2].destroyed, false)
end)

test("others hear about each farm that is built, with its owner", function()
	local template, copies = newFarmBuild()
	local early, late = { Name = "early" } :: any, { Name = "late" } :: any
	local heard = {}
	local _, Players = startFarms(sixFarms(), { early }, template, function(player, build)
		table.insert(heard, { player = player, build = build })
	end)
	Players.PlayerAdded:Fire(late)
	equal(#heard, 2)
	equal(heard[1].player, early)
	equal(heard[1].build, copies[1])
	equal(heard[2].player, late)
	equal(heard[2].build, copies[2])
end)

test("a player beyond the farms gets none", function()
	local service, Players = startFarms({ newFarm("Farm1") })
	local first, second = { Name = "first" } :: any, { Name = "second" } :: any
	Players.PlayerAdded:Fire(first)
	Players.PlayerAdded:Fire(second)
	equal(service.get(second), nil)
	equal(second.RespawnLocation, nil)
	Players.PlayerRemoving:Fire(second)
	equal(service.get(first).Name, "Farm1")
end)

test("a player already in the game gets a farm, and respawns there if already spawned", function()
	local respawns = 0
	local player = {
		Name = "early",
		Character = {},
		LoadCharacterAsync = function()
			respawns += 1
		end,
	} :: any
	local service = startFarms(sixFarms(), { player })
	equal(service.get(player).Name, "Farm1")
	equal(respawns, 1)
end)

test("a map without farms assigns nothing", function()
	local service, Players = startFarms(nil)
	local player = { Name = "player" } :: any
	Players.PlayerAdded:Fire(player)
	equal(service.get(player), nil)
end)

if failures > 0 then
	print(`{failures} failed`)
	process.exit(1)
end

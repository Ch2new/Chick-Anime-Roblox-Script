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
local Bag = load("src/server/Bag")
local Crops = load("src/server/Crops")
local pickSeed = load("src/client/pickSeed")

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
local function startFarms(farms: { any }?, playersAlreadyIn: { any }?, farmBuild: any?)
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

-- Crops

-- A save as a player first gets it: one field and the starter seeds.
local function newCropData()
	local data = Schema.template()
	Schema.grantStarter(data)
	return data
end

local function refused(reason: string, ok: boolean, actual: string?)
	equal(ok, false)
	equal(actual, reason)
end

test("saves from before crops get the starter seeds, once", function()
	local data = Schema.template()
	data.starterGranted = true
	Schema.grantStarter(data)
	Schema.grantStarter(data)
	equal(data.seeds.Lettuce, 9)
	equal(next(data.chickens), nil)
end)

test("planting uses one seed and starts the timer", function()
	local data = newCropData()
	equal(Crops.plant(data, 1, 9, "Lettuce"), true)
	equal(data.seeds.Lettuce, 8)
	equal(data.crops["1-9"].crop, "Lettuce")
	equal(data.crops["1-9"].secondsRemaining, Config.crops.Lettuce.growSeconds)
end)

test("planting is refused in locked, taken or unknown cells, and without seeds", function()
	local data = newCropData()
	refused("BadArguments", Crops.plant(data, 2, 1, "Lettuce"))
	for _, cell in { 0, 10, 1.5, -1 } do
		refused("BadArguments", Crops.plant(data, 1, cell, "Lettuce"))
	end
	refused("BadArguments", Crops.plant(data, 1, 1, "Rice"))
	refused("NoSeeds", Crops.plant(data, 1, 1, "Kale"))
	equal(Crops.plant(data, 1, 1, "Lettuce"), true)
	refused("CellTaken", Crops.plant(data, 1, 1, "Lettuce"))
	equal(data.seeds.Lettuce, 8)
end)

test("the last seed leaves no empty stack in the bag", function()
	local data = newCropData()
	for cell = 1, 9 do
		equal(Crops.plant(data, 1, cell, "Lettuce"), true)
	end
	equal(data.seeds.Lettuce, nil)
	equal(Bag.slotsUsed(data), 0)
end)

test("a crop goes through its stages, and stays ripe", function()
	local data = newCropData()
	Crops.plant(data, 1, 1, "Lettuce")
	local planted = data.crops["1-1"]
	local half = Config.crops.Lettuce.growSeconds / 2
	equal(Crops.stage(planted), 1)
	Crops.grow(data, half)
	equal(Crops.stage(planted), 2)
	Crops.grow(data, half - 0.5)
	equal(Crops.stage(planted), 2)
	Crops.grow(data, 1)
	equal(Crops.stage(planted), 3)
	Crops.grow(data, 1e6)
	equal(planted.secondsRemaining, 0)
end)

test("only a ripe crop can be harvested, once", function()
	local data = newCropData()
	refused("NotRipe", Crops.harvest(data, 1, 1))
	Crops.plant(data, 1, 1, "Lettuce")
	refused("NotRipe", Crops.harvest(data, 1, 1))
	Crops.grow(data, Config.crops.Lettuce.growSeconds)
	equal(Crops.harvest(data, 1, 1), true)
	equal(data.vegetables.Lettuce, 1)
	equal(data.crops["1-1"], nil)
	refused("NotRipe", Crops.harvest(data, 1, 1))
	equal(data.vegetables.Lettuce, 1)
end)

test("a full bag refuses a harvest and keeps the crop, unless its stack has room", function()
	local data = newCropData()
	local perSlot = Config.itemsPerSlot
	Crops.plant(data, 1, 1, "Lettuce")
	Crops.grow(data, Config.crops.Lettuce.growSeconds)
	data.seeds = { Kale = perSlot * Config.bags[1].slots }
	refused("BagFull", Crops.harvest(data, 1, 1))
	equal(data.crops["1-1"].secondsRemaining, 0)
	equal(data.vegetables.Lettuce, nil)

	data.seeds = { Kale = perSlot * (Config.bags[1].slots - 1) }
	data.vegetables = { Lettuce = perSlot - 1 }
	equal(Crops.harvest(data, 1, 1), true)
	equal(data.vegetables.Lettuce, perSlot)
end)

test("bag slots count seeds, vegetables and eggs, with eggs stacked by rarity", function()
	local data = Schema.template()
	data.seeds = { Lettuce = 11, Kale = 1 } -- 2 + 1
	data.vegetables = { Lettuce = 10 } -- 1
	data.eggs = {
		Farm = { KhoLon = { Common = 4 } },
		Shop = { Mangosteen = { Common = 6, Uncommon = 1 } }, -- 10 Common + 1 Uncommon: 2
	}
	equal(Bag.slotsUsed(data), 6)
	equal(PlayerSnapshot.from(data).bagSlotsUsed, 6)
end)

test("the seed bar starts on the first seed, and never switches by itself", function()
	local order = { "Lettuce", "Kale" }
	equal(pickSeed(nil, { Kale = 1 }, order), "Kale")
	equal(pickSeed("Kale", { Lettuce = 1, Kale = 1 }, order), "Kale")
	equal(pickSeed("Kale", { Lettuce = 1 }, order), nil)
	equal(pickSeed(nil, {}, order), nil)
end)

test("buying seeds takes the money, and refuses bad amounts", function()
	local data = Schema.template()
	data.money = 25
	equal(Crops.buySeeds(data, "Lettuce", 10), true)
	equal(data.money, 5)
	equal(data.seeds.Lettuce, 10)
	refused("NotEnoughMoney", Crops.buySeeds(data, "Kale", 1))
	refused("BadArguments", Crops.buySeeds(data, "Rice", 1))
	for _, amount in { 0, -1, 1.5, 11 } do
		refused("BadArguments", Crops.buySeeds(data, "Lettuce", amount))
	end
end)

test("a refused purchase keeps the money when the bag is full", function()
	local service, state = newService()
	state.data.money = 100
	state.data.seeds = { Kale = Config.itemsPerSlot * Config.bags[1].slots }
	local reason
	equal(service.update("player", function(data)
		local ok, problem = Crops.buySeeds(data, "Lettuce", 1)
		reason = problem
		return ok
	end), false)
	equal(reason, "BagFull")
	equal(state.data.money, 100)
	equal(state.data.seeds.Lettuce, nil)
end)

test("selling vegetables leaves seeds and eggs", function()
	local data = newCropData()
	refused("NothingToSell", Crops.sellVegetables(data))
	data.vegetables = { Lettuce = 3, Pumpkin = 2 }
	data.eggs.Farm = { KhoLon = { Common = 1 } }
	equal(Crops.sellVegetables(data), true)
	equal(data.money, 3 * 4 + 2 * 85)
	equal(next(data.vegetables), nil)
	equal(data.seeds.Lettuce, 9)
	equal(data.eggs.Farm.KhoLon.Common, 1)
end)

test("seeds sell back at the price they cost, one kind at a time", function()
	local data = Schema.template()
	data.seeds = { Lettuce = 9, Kale = 2 }
	equal(Crops.sellSeeds(data, "Kale"), true)
	equal(data.money, 12)
	equal(data.seeds.Kale, nil)
	equal(data.seeds.Lettuce, 9)
	refused("NothingToSell", Crops.sellSeeds(data, "Kale"))
	refused("NothingToSell", Crops.sellSeeds(data, "Rice"))
end)

test("fields and bags are bought in order, and a double tap buys one", function()
	for _, case in {
		{ buy = Crops.buyField, key = "fields", list = Config.fields },
		{ buy = Crops.buyBag, key = "bag", list = Config.bags },
	} :: { any } do
		local data = Schema.template() :: any
		data.money = case.list[2].price - 1
		refused("NotEnoughMoney", case.buy(data, 2))
		data.money = 1e6
		refused("NotNext", case.buy(data, 3))
		equal(case.buy(data, 2), true)
		refused("NotNext", case.buy(data, 2))
		equal(data[case.key], 2)
		equal(data.money, 1e6 - case.list[2].price)
		for index = 3, #case.list do
			equal(case.buy(data, index), true)
		end
		refused("NotNext", case.buy(data, #case.list + 1))
	end
end)

test("an unlocked field can be planted", function()
	local data = newCropData()
	data.money = Config.fields[2].price
	equal(Crops.buyField(data, 2), true)
	equal(Crops.plant(data, 2, 1, "Lettuce"), true)
end)

if failures > 0 then
	print(`{failures} failed`)
	process.exit(1)
end

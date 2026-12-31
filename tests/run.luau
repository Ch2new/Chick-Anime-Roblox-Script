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

local function countEggs(chicken: any, minutes: number, pet: boolean): number
	for _ = 1, minutes * 60 * 4 do
		if pet then
			EggLaying.pet(chicken)
		end
		EggLaying.advance(chicken, 0.25)
	end
	return chicken.uncollectedEggs
end

test("petting for every egg gives a quarter more eggs, whatever the rarity", function()
	equal(countEggs(newChicken("Common", 15), 1, true), 5)
	equal(countEggs(newChicken("Uncommon", 10), 2, true), 15)
end)

test("a chicken can be petted once per egg", function()
	local chicken = newChicken("Common", 15)
	equal(EggLaying.pet(chicken), true)
	equal(chicken.secondsUntilEgg, 12)
	equal(EggLaying.pet(chicken), false)
	equal(chicken.secondsUntilEgg, 12)
	EggLaying.advance(chicken, 12)
	equal(EggLaying.pet(chicken), true)
	equal(chicken.secondsUntilEgg, 12)
end)

test("petting leaves time to be happy (2.4 s) and then sit down to lay (2.2 s)", function()
	local soon, tooLate = newChicken("Common", 6), newChicken("Common", 4.5)
	equal(EggLaying.pet(soon), true)
	assert(math.abs(soon.secondsUntilEgg - 4.6) < 1e-6, "the egg waits for both")
	equal(EggLaying.canPet(tooLate), false)
	equal(EggLaying.pet(tooLate), false)
	equal(tooLate.secondsUntilEgg, 4.5)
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
	local bought: { [string]: number } = {}
	for rarity = 0, 99 do
		for breed = 0, 9 do
			-- Into an empty bag each time, which could not hold them all.
			data.eggs.Shop = {}
			equal(EggStock.buyRandom(data, rolls((rarity + 0.5) / 100, (breed + 0.5) / 10)), true)
			for gotBreed, byRarity in data.eggs.Shop do
				for gotRarity, count in byRarity do
					local key = `{gotBreed} {gotRarity}`
					bought[key] = (bought[key] or 0) + count
				end
			end
		end
	end
	equal(bought["KhoLon Common"], 400)
	equal(bought["Mangosteen Common"], 400)
	equal(bought["KhoLon Uncommon"], 100)
	equal(bought["Mangosteen Uncommon"], 100)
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

-- newEggPopPitch

test("eggs picked up in a row pop higher and higher, up to an octave, until a pause", function()
	local popPitch = load("src/client/newEggPopPitch")()
	equal(popPitch(10), 1)
	local last = 1
	for egg = 1, 5 do
		local pitch = popPitch(10 + egg * 0.5)
		assert(pitch > last, "each pop is higher")
		last = pitch
	end
	equal(last, 2)
	equal(popPitch(13), 2)
	equal(popPitch(20), 1)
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

test("a full bag refuses eggs, unless their stack has room", function()
	local data = newStock()
	local full = Config.itemsPerSlot * Config.bags[1].slots
	data.money = 1000
	data.chickens["1"].uncollectedEggs = 2
	data.seeds = { Kale = full }
	equal(EggStock.collect(data, "1"), false)
	equal(data.chickens["1"].uncollectedEggs, 2)
	refused("BagFull", EggStock.buyRandom(data, rolls(0, 0)))
	equal(data.money, 1000)

	-- One slot left, which holds 9 Common eggs.
	data.seeds = { Kale = full - Config.itemsPerSlot }
	data.eggs.Farm = { KhoLon = { Common = 9 } }
	-- Common would fit but Uncommon would not, whatever the roll.
	refused("BagFull", EggStock.buyRandom(data, rolls(0, 0)))
	equal(EggStock.collect(data, "1"), true)
	equal(EggStock.collect(data, "1"), false)
	equal(data.eggs.Farm.KhoLon.Common, 10)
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

-- Day and night

test("a day is 8 minutes from 6:00 to 18:00, and a night is 3 minutes", function()
	local DayCycle = load("src/shared/DayCycle")
	for _, case in {
		{ at = 0, isNight = false, clockTime = 6, left = 480 },
		{ at = 240, isNight = false, clockTime = 12, left = 240 },
		{ at = 480, isNight = true, clockTime = 18, left = 180 },
		{ at = 570, isNight = true, clockTime = 0, left = 90 },
		{ at = 660, isNight = false, clockTime = 6, left = 480 },
		{ at = 6600 + 645, isNight = true, clockTime = 5, left = 15 },
	} do
		local now = DayCycle.at(case.at)
		equal(now.isNight, case.isNight)
		equal(now.clockTime, case.clockTime)
		equal(now.secondsLeft, case.left)
	end
end)

-- Weather

-- Returns each weather in order, with how long it lasted to the second.
local function watchWeather(roll: () -> number, changes: number): { { kind: string, seconds: number } }
	local Weather = load("src/server/Weather")
	local weather = Weather.new(roll)
	local seen = {}
	local kind, seconds = weather.kind, 0
	while #seen < changes do
		seconds += 1
		if weather:advance(1) then
			table.insert(seen, { kind = kind, seconds = seconds })
			kind, seconds = weather.kind, 0
		end
	end
	return seen
end

test("a server starts sunny, and it is always sunny between rains", function()
	for index, weather in watchWeather(math.random, 200) do
		equal(weather.kind == "Sunny", index % 2 == 1)
	end
end)

test("the sun lasts 4 to 6 minutes, and rain 1.5 to 2.5", function()
	local shortest = watchWeather(function()
		return 0
	end, 2)
	equal(shortest[1].seconds, 240)
	equal(shortest[2].seconds, 90)
	for _, weather in watchWeather(math.random, 200) do
		local min, max = 90, 150
		if weather.kind == "Sunny" then
			min, max = 240, 360
		end
		equal(weather.seconds >= min and weather.seconds <= max, true)
	end
end)

test("one rain in four is a storm", function()
	local storms = 0
	for _, weather in watchWeather(math.random, 4000) do
		storms += if weather.kind == "Storm" then 1 else 0
	end
	equal(storms > 400 and storms < 600, true)
end)

test("rain can be started by hand, and ends as usual", function()
	local weather = load("src/server/Weather").new(function()
		return 0
	end)
	weather:set("Storm")
	equal(weather.kind, "Storm")
	equal(weather:advance(89), false)
	equal(weather:advance(1), true)
	equal(weather.kind, "Sunny")
end)

-- ChickenLife

local ChickenLife = load("src/server/ChickenLife")

test("a chicken that a threat gets stops laying until it has rested, 3 minutes for a Common one", function()
	local data = newStock()
	equal(ChickenLife.kill(data, "1"), true)
	local chicken = data.chickens["1"]
	equal(ChickenLife.isAlive(chicken), false)
	equal(ChickenLife.advanceRevival(chicken, 179), false)
	equal(ChickenLife.isAlive(chicken), false)
	equal(ChickenLife.advanceRevival(chicken, 1), true)
	equal(ChickenLife.isAlive(chicken), true)
	equal(ChickenLife.advanceRevival(chicken, 1), false)
end)

test("a rarer chicken rests longer", function()
	local data = newStock()
	data.chickens["3"] = newChicken("Common", 15)
	ChickenLife.kill(data, "2")
	equal(ChickenLife.advanceRevival(data.chickens["2"], 299), false)
	equal(ChickenLife.advanceRevival(data.chickens["2"], 1), true)
end)

test("the last living chicken, a dead one and a missing one cannot be killed", function()
	local data = newStock()
	equal(ChickenLife.kill(data, "99"), false)
	equal(ChickenLife.kill(data, "1"), true)
	equal(ChickenLife.kill(data, "1"), false)
	equal(ChickenLife.kill(data, "2"), false)
	equal(ChickenLife.isAlive(data.chickens["2"]), true)
end)

test("a dead chicken cannot be petted", function()
	local data = newStock()
	ChickenLife.kill(data, "1")
	equal(EggLaying.canPet(data.chickens["1"]), false)
end)

test("a paid revival brings back the chosen chicken", function()
	local data = newStock()
	data.chickens["3"] = newChicken("Common", 15)
	ChickenLife.kill(data, "1")
	ChickenLife.kill(data, "2")
	ChickenLife.givePaidRevival(data, "1")
	equal(ChickenLife.isAlive(data.chickens["1"]), true)
	equal(ChickenLife.isAlive(data.chickens["2"]), false)
	equal(data.savedRevivals, 0)
end)

test("a paid revival is never lost: it takes another dead chicken, or is saved for the next", function()
	local data = newStock()
	ChickenLife.kill(data, "2")
	ChickenLife.givePaidRevival(data, "1")
	equal(ChickenLife.isAlive(data.chickens["2"]), true)

	ChickenLife.givePaidRevival(data, nil)
	equal(data.savedRevivals, 1)
	equal(ChickenLife.useSavedRevival(data, "1"), false)
	equal(data.savedRevivals, 1)
	ChickenLife.kill(data, "1")
	equal(ChickenLife.useSavedRevival(data, "1"), true)
	equal(ChickenLife.isAlive(data.chickens["1"]), true)
	equal(data.savedRevivals, 0)
	ChickenLife.kill(data, "1")
	equal(ChickenLife.useSavedRevival(data, "1"), false)
end)

-- Threats

local Threat = load("src/server/Threat")

-- Moves the threat until it stops doing what it does now, and returns the seconds and event.
local function untilChange(threat: any, x: number, z: number): (number, string?)
	local state, seconds = threat.state, 0
	while threat.state == state and seconds < 600 do
		local event = threat:advance(0.25, x, z)
		seconds += 0.25
		if event then
			return seconds, event
		end
	end
	return seconds, nil
end

test("a night brings two snakes and a ghost, spread out, with the first after 15 seconds", function()
	for _ = 1, 50 do
		local plan = Threat.planNight(math.random)
		local kinds = {}
		for index, visit in plan do
			kinds[visit.kind] = (kinds[visit.kind] or 0) + 1
			equal(visit.at, ({ 15, 65, 115 })[index])
		end
		equal(#plan, 3)
		equal(kinds.Snake, 2)
		equal(kinds.Ghost, 1)
	end
end)

test("the ghost can come in any place of the night's order", function()
	local seen = {}
	for _ = 1, 500 do
		for index, visit in Threat.planNight(math.random) do
			if visit.kind == "Ghost" then
				seen[index] = true
			end
		end
	end
	equal(#seen, 3)
end)

test("a snake crawls to its chicken at 5 studs a second, bites after 8 seconds, and leaves", function()
	local snake = Threat.new("Snake", 0, 0)
	local seconds, event = untilChange(snake, 53, 0)
	equal(snake.state, "Coil")
	equal(event, nil)
	equal(seconds, 10) -- it stops 3 studs short
	seconds, event = untilChange(snake, 53, 0)
	equal(event, "Bite")
	equal(seconds, 8)
	equal(snake.state, "Leave")
	untilChange(snake, 53, 0)
	equal(snake.state, "Gone")
	equal(snake.x, 0)
end)

test("a snake follows a chicken that walks away", function()
	local snake = Threat.new("Snake", 0, 0)
	for _ = 1, 20 do
		snake:advance(0.25, 100, 0)
	end
	equal(snake.x, 25)
	untilChange(snake, 25, -40)
	equal(snake.x, 25)
	equal(snake.z, -37)
end)

test("three hits drive a snake away before it bites, and more do nothing", function()
	local snake = Threat.new("Snake", 0, 0)
	untilChange(snake, 10, 0)
	equal(snake:hit(), true)
	equal(snake:hit(), true)
	equal(snake.state, "Coil")
	equal(snake:hit(), true)
	equal(snake.state, "Leave")
	equal(snake:hit(), false)
	local _, event = untilChange(snake, 10, 0)
	equal(event, nil)
	equal(snake.state, "Gone")
end)

test("a snake with nothing left to hunt leaves", function()
	local snake = Threat.new("Snake", 0, 0)
	snake:advance(1, 50, 0)
	snake:advance(1)
	equal(snake.state, "Leave")
end)

test("a ghost haunts the yard until it has been in the light for 3 seconds", function()
	local ghost = Threat.new("Ghost", 0, 0)
	equal(ghost:isHaunting(), false)
	untilChange(ghost, 30, 0)
	equal(ghost.state, "Haunt")
	equal(ghost:isHaunting(), true)
	for _ = 1, 1000 do
		equal(ghost:advance(0.25, 30, 0), nil)
	end
	ghost:shine(2)
	equal(ghost:isHaunting(), true)
	ghost:shine(1)
	equal(ghost.state, "Leave")
	equal(ghost:isHaunting(), false)
end)

test("light does nothing to a snake, and hits do nothing to a ghost", function()
	local snake, ghost = Threat.new("Snake", 0, 0), Threat.new("Ghost", 0, 0)
	snake:shine(100)
	equal(snake.state, "Come")
	for _ = 1, 10 do
		equal(ghost:hit(), false)
	end
	equal(ghost.state, "Come")
end)

test("both leave at dawn", function()
	for _, kind in { "Snake", "Ghost" } do
		local threat = Threat.new(kind, 0, 0)
		untilChange(threat, 20, 0)
		threat:leave()
		untilChange(threat, 20, 0)
		equal(threat.state, "Gone")
	end
end)

-- Weapons

test("the stick and flashlight are free, and the water gun costs 300, once", function()
	local Weapons = load("src/server/Weapons")
	local data = Schema.template()
	equal(table.concat(Weapons.owned(data), " "), "Stick Flashlight")
	data.money = 299
	local _, reason = Weapons.buyWaterGun(data)
	equal(reason, "NotEnoughMoney")
	data.money = 700
	equal(Weapons.buyWaterGun(data), true)
	equal(data.money, 400)
	equal(table.concat(Weapons.owned(data), " "), "Stick Flashlight WaterGun")
	_, reason = Weapons.buyWaterGun(data)
	equal(reason, "AlreadyOwned")
	equal(data.money, 400)
end)

if failures > 0 then
	print(`{failures} failed`)
	process.exit(1)
end

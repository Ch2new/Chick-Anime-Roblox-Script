--!strict
-- Runs each player's chickens while they are online: they lay on time, and walk around
-- the yard of their farm. The player picks up their own eggs by walking up to them, and can
-- pet (ลูบ) their chickens to get the next egg sooner.
-- See Shared.Flocks for how clients get to see the chickens.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Flocks = require(ReplicatedStorage.Shared.Flocks)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local ChickenBehavior = require(script.Parent.Parent.ChickenBehavior)
local ChickenLife = require(script.Parent.Parent.ChickenLife)
local EggLaying = require(script.Parent.Parent.EggLaying)
local EggStock = require(script.Parent.Parent.EggStock)
local PlayerData = require(script.Parent.Parent.PlayerData)
local FarmService = require(script.Parent.FarmService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RequestService = require(script.Parent.RequestService)

local TICK_SECONDS = 0.25
-- Only this many eggs per chicken are shown, to spare phones. All of them count.
local MAX_SHOWN_EGGS = 10
local YARD_NAME = "YardGround"
-- The front of the yard, from its centre: the hatchery, trough and tub are at the back.
local AREA: ChickenBehavior.Area = { minX = -26, maxX = 26, minZ = -11, maxZ = 32 }
local COLLECT_DISTANCE = 5 -- studs; a running player covers 4 between ticks
-- Further than the client's prompt reaches, since the chicken and the player both move.
local PET_DISTANCE = 16 -- studs
local BAG_FULL_SECONDS = 5 -- between reminders that the bag is full
local EGG_DISTANCE = 1.7 -- studs behind the chicken, just clear of its tail

type Bird = { marker: Configuration, step: ChickenBehavior.Step, facing: Vector3, eggs: { PVInstance } }
type Flock = {
	yard: BasePart,
	folder: Folder,
	chickens: Folder,
	eggs: Folder,
	birds: { [string]: Bird },
	scared: { [string]: true }, -- by a threat
	toldBagFullAt: number,
}

local ChickenService = {}

local root: Folder
local eggModel: PVInstance? = nil
local flocks: { [Player]: Flock } = {}
local failed: { [Player]: true } = {} -- already warned about
local random = Random.new()

local function nextRandom(): number
	return random:NextNumber()
end

local function newFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- Nil until the player has a farm with a yard.
local function getFlock(player: Player): Flock?
	if flocks[player] then
		return flocks[player]
	end
	local farm = FarmService.get(player)
	local yard = farm and farm:FindFirstChild(YARD_NAME, true) :: BasePart?
	if not yard then
		return nil
	end
	local folder = newFolder(tostring(player.UserId), root)
	local flock: Flock = {
		yard = yard,
		folder = folder,
		chickens = newFolder("Chickens", folder),
		eggs = newFolder("Eggs", folder),
		birds = {},
		scared = {},
		toldBagFullAt = -math.huge,
	}
	flocks[player] = flock
	return flock
end

local function onGround(flock: Flock, x: number, z: number): Vector3
	return flock.yard.CFrame * Vector3.new(x, flock.yard.Size.Y / 2, z)
end

local function setStep(flock: Flock, bird: Bird, step: ChickenBehavior.Step)
	bird.step = step
	local from, to = onGround(flock, step.fromX, step.fromZ), onGround(flock, step.toX, step.toZ)
	if step.action == "Walk" then
		bird.facing = (to - from).Unit
	end
	local marker = bird.marker
	marker:SetAttribute("Action", step.action)
	marker:SetAttribute("From", from)
	marker:SetAttribute("To", to)
	marker:SetAttribute("Facing", bird.facing)
	marker:SetAttribute("StartedAt", step.startedAt)
	marker:SetAttribute("EndsAt", step.endsAt)
end

local function addBird(flock: Flock, id: string, chicken: Types.Chicken, now: number): Bird
	local marker = Instance.new("Configuration")
	marker.Name = id
	marker:SetAttribute("Breed", chicken.breed)
	marker:SetAttribute("Rarity", chicken.rarity)
	local angle = nextRandom() * 2 * math.pi
	local bird: Bird = {
		marker = marker,
		step = ChickenBehavior.first(AREA, nextRandom, now),
		facing = Vector3.new(math.cos(angle), 0, math.sin(angle)),
		eggs = {},
	}
	setStep(flock, bird, bird.step)
	marker.Parent = flock.chickens
	flock.birds[id] = bird
	return bird
end

local function showEgg(flock: Flock, bird: Bird, position: Vector3)
	if not eggModel then
		return
	end
	local egg = eggModel:Clone()
	egg:PivotTo(CFrame.new(position) * CFrame.Angles(0, nextRandom() * 2 * math.pi, 0))
	egg.Parent = flock.eggs
	table.insert(bird.eggs, egg)
end

-- Shows as many eggs as the chicken has uncollected. Only one `justLaid` has a place: the
-- save has none, so eggs from before the player joined, and those over the limit, are
-- scattered around the yard.
local function matchEggs(flock: Flock, bird: Bird, chicken: Types.Chicken, justLaid: boolean, now: number)
	local wanted = math.min(chicken.uncollectedEggs, MAX_SHOWN_EGGS)
	while #bird.eggs > wanted do
		(table.remove(bird.eggs) :: PVInstance):Destroy()
	end
	while eggModel and #bird.eggs < wanted do
		if justLaid then
			justLaid = false
			local x, z = ChickenBehavior.position(bird.step, now)
			showEgg(flock, bird, onGround(flock, x, z) - bird.facing * EGG_DISTANCE)
		else
			showEgg(flock, bird, onGround(flock, ChickenBehavior.randomPlace(AREA, nextRandom)))
		end
	end
end

local function removeBird(flock: Flock, id: string)
	local bird = flock.birds[id]
	flock.birds[id] = nil
	bird.marker:Destroy()
	for _, egg in bird.eggs do
		egg:Destroy()
	end
end

-- Returns the IDs of the chickens that laid. A dead one rests instead, and a scared one waits.
local function layEggs(player: Player, seconds: number): { [string]: true }
	local laid: { [string]: true } = {}
	local flock = flocks[player]
	PlayerDataService.advance(player, function(data)
		for id, chicken in data.chickens do
			if not ChickenLife.isAlive(chicken) then
				ChickenLife.advanceRevival(chicken, seconds)
			elseif flock and flock.scared[id] then
				continue
			elseif EggLaying.advance(chicken, seconds) > 0 then
				laid[id] = true
			end
		end
		return next(laid) ~= nil
	end)
	return laid
end

local function moveFlock(player: Player, data: Types.PlayerData, laid: { [string]: true }, now: number)
	local flock = getFlock(player)
	if not flock then
		return
	end
	for id in flock.birds do
		if not data.chickens[id] then
			removeBird(flock, id)
		end
	end
	for id, chicken in data.chickens do
		local bird = flock.birds[id] or addBird(flock, id, chicken, now)
		matchEggs(flock, bird, chicken, laid[id] == true, now)
		local left = chicken.secondsUntilRevival
		local scared = flock.scared[id] ~= nil
		bird.marker:SetAttribute("CanPet", EggLaying.canPet(chicken) and not scared)
		if left then
			if bird.step.action ~= "Dead" then
				bird.marker:SetAttribute("RevivesAt", now + left)
				setStep(flock, bird, ChickenBehavior.dead(bird.step, now, left))
			end
		elseif scared then
			if bird.step.action ~= "Scared" then
				setStep(flock, bird, ChickenBehavior.scared(bird.step, now))
			end
		elseif bird.step.action == "Dead" or bird.step.action == "Scared" then
			bird.marker:SetAttribute("RevivesAt", nil)
			setStep(flock, bird, ChickenBehavior.next(bird.step, now, AREA, nextRandom))
		elseif bird.step.action ~= "LayEgg" and chicken.secondsUntilEgg <= Flocks.secondsBeforeEgg then
			setStep(flock, bird, ChickenBehavior.layEgg(bird.step, now))
		elseif now >= bird.step.endsAt then
			setStep(flock, bird, ChickenBehavior.next(bird.step, now, AREA, nextRandom))
		end
	end
end

local function getBody(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Only looks at the player's own flock, so nobody can take someone else's eggs (D17).
local function collectEggs(player: Player, now: number)
	local flock = flocks[player]
	local body = getBody(player)
	if not flock or not body then
		return
	end

	local near: { { id: string, bird: Bird, egg: PVInstance } } = {}
	for id, bird in flock.birds do
		for _, egg in bird.eggs do
			if (egg:GetPivot().Position - body.Position).Magnitude <= COLLECT_DISTANCE then
				table.insert(near, { id = id, bird = bird, egg = egg })
			end
		end
	end
	if #near == 0 then
		return
	end

	-- The bag may have room for only some of them.
	local taken: typeof(near) = {}
	local collected = PlayerDataService.update(player, function(data)
		for _, found in near do
			if EggStock.collect(data, found.id) then
				table.insert(taken, found)
			end
		end
		return #taken > 0
	end)
	if collected then
		local positions: { Vector3 } = {}
		for _, found in taken do
			table.insert(positions, found.egg:GetPivot().Position)
			table.remove(found.bird.eggs, table.find(found.bird.eggs, found.egg))
			found.egg:Destroy()
		end
		Remotes.fireClient("EggsCollected", player, positions)
	end
	if #taken < #near and now - flock.toldBagFullAt >= BAG_FULL_SECONDS then
		flock.toldBagFullAt = now
		Remotes.fireClient("BagFull", player)
	end
end

-- Only finds chickens of the player's own flock, so nobody can pet someone else's (D17).
local function petChicken(player: Player, id: string): (boolean, string?)
	local flock = flocks[player]
	local bird = flock and flock.birds[id]
	local body = getBody(player)
	if not flock or not bird or not body then
		return false, "NoChicken"
	end
	if flock.scared[id] then
		return false, "CannotPet"
	end
	local now = Workspace:GetServerTimeNow()
	local place = onGround(flock, ChickenBehavior.position(bird.step, now))
	if (place - body.Position).Magnitude > PET_DISTANCE then
		return false, "TooFar"
	end
	local petted = PlayerDataService.update(player, function(data)
		local chicken = data.chickens[id]
		return chicken ~= nil and EggLaying.pet(chicken)
	end)
	if not petted then
		return false, "CannotPet"
	end
	bird.marker:SetAttribute("CanPet", false)
	setStep(flock, bird, ChickenBehavior.happy(bird.step, now))
	return true, nil
end

-- The part named YardGround on the player's farm. Nil until they have a farm.
function ChickenService.getYard(player: Player): BasePart?
	local flock = getFlock(player)
	return flock and flock.yard
end

-- Where each living chicken of the player is.
function ChickenService.findLiving(player: Player): { [string]: Vector3 }
	local places: { [string]: Vector3 } = {}
	local flock, data = flocks[player], PlayerData.get(player)
	if flock and data then
		local now = Workspace:GetServerTimeNow()
		for id, bird in flock.birds do
			local chicken = data.chickens[id]
			if chicken and ChickenLife.isAlive(chicken) then
				places[id] = onGround(flock, ChickenBehavior.position(bird.step, now))
			end
		end
	end
	return places
end

-- Scared chickens stand still and do not lay. Replaces the ones scared before.
function ChickenService.setScared(player: Player, ids: { [string]: true })
	local flock = flocks[player]
	if flock then
		flock.scared = ids
	end
end

local function tickPlayer(player: Player, seconds: number, now: number)
	local laid = layEggs(player, seconds)
	local data = PlayerData.get(player)
	if data then
		moveFlock(player, data, laid, now)
		collectEggs(player, now)
	end
end

local function tick(seconds: number)
	local now = Workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		-- One player's broken data must not stop everyone's chickens.
		local ok, problem = pcall(tickPlayer, player, seconds, now)
		if not ok and not failed[player] then
			failed[player] = true
			warn(`Chickens of {player.Name} failed: {problem}`)
		end
	end
end

function ChickenService.init()
	RequestService.handle("PetChicken", petChicken)
	root = newFolder(Flocks.folderName, Workspace)
	local models = ReplicatedStorage:FindFirstChild(Flocks.modelFolderName)
	eggModel = models and models:FindFirstChild(Flocks.eggModelName) :: PVInstance?
	if not eggModel then
		warn("ReplicatedStorage.Chickens.Egg is missing: laid eggs will not show")
	end
end

function ChickenService.start()
	Players.PlayerRemoving:Connect(function(player)
		failed[player] = nil
		local flock = flocks[player]
		if flock then
			flocks[player] = nil
			flock.folder:Destroy()
		end
	end)
	task.spawn(function()
		while true do
			tick(task.wait(TICK_SECONDS))
		end
	end)
end

return ChickenService

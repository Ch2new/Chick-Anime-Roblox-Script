--!strict
-- The seed picked in the seed bar, shared by the bar and the buttons on the cells.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.PlayerDataController)
local pickSeed = require(script.Parent.pickSeed)

type Listener = (crop: string?) -> ()

local chosen: string? = nil
local current: string? = nil
local seeds: { [string]: number } = {}
local listeners: { [Listener]: true } = {}

local SeedSelection = {}

local function update()
	local picked = pickSeed(chosen, seeds, Config.cropOrder :: { string })
	if picked ~= current then
		current = picked
		for listener in listeners do
			task.spawn(listener, picked)
		end
	end
end

function SeedSelection.start()
	PlayerDataController.subscribe(function(data: Types.PlayerDataSnapshot)
		seeds = data.seeds
		update()
	end)
end

function SeedSelection.get(): string?
	return current
end

function SeedSelection.choose(crop: string)
	chosen = crop
	update()
end

-- Calls `listener` now and on every change. Returns a function that unsubscribes.
function SeedSelection.subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	task.spawn(listener, current)
	return function()
		listeners[listener] = nil
	end
end

return SeedSelection

--!strict
-- Which weapon the player holds, and the sounds weapons make. The game's own buttons
-- (ui/WeaponBar) replace Roblox's, which would cover the seeds.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Types = require(ReplicatedStorage.Shared.Types)
local playSoundAt = require(script.Parent.playSoundAt)
local sounds = require(script.Parent.sounds)

local ORDER: { Types.WeaponName } = { "Stick", "Flashlight", "WaterGun" }
local KEYS: { [Enum.KeyCode]: Types.WeaponName } = {
	[Enum.KeyCode.One] = "Stick",
	[Enum.KeyCode.Two] = "Flashlight",
	[Enum.KeyCode.Three] = "WaterGun",
}

type Listener = (held: string?) -> ()

local localPlayer = Players.LocalPlayer
local held: string? = nil
local listeners: { [Listener]: true } = {}

local WeaponController = {}
WeaponController.order = ORDER

local function setHeld(name: string?)
	held = name
	for listener in listeners do
		task.spawn(listener, name)
	end
end

local function watchCharacter(character: Model)
	local function refresh()
		local tool = character:FindFirstChildOfClass("Tool")
		setHeld(if tool then tool.Name else nil)
	end
	character.ChildAdded:Connect(refresh)
	character.ChildRemoved:Connect(refresh)
	refresh()
end

-- Takes the weapon in hand, or puts it away if it is already there.
function WeaponController.toggle(name: string)
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local backpack = localPlayer:FindFirstChildOfClass("Backpack")
	if not humanoid or not backpack then
		return
	end
	local tool = backpack:FindFirstChild(name)
	if held == name then
		humanoid:UnequipTools()
	elseif tool then
		humanoid:EquipTool(tool :: Tool)
	end
end

-- Calls `listener` with the weapon in hand now, and on every change. Returns a function that
-- unsubscribes.
function WeaponController.subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	task.spawn(listener, held)
	return function()
		listeners[listener] = nil
	end
end

local function addSounds(tool: Instance)
	tool:GetAttributeChangedSignal("UsedAt"):Connect(function()
		local handle = tool:FindFirstChild("Handle")
		if handle and tool.Name == "WaterGun" then
			playSoundAt(handle :: BasePart, sounds.squirt, 0.5, 1.3)
		end
	end)
end

function WeaponController.start()
	-- Roblox may not be ready for this yet when the game starts.
	task.spawn(function()
		while not pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, false) do
			task.wait(0.5)
		end
	end)
	localPlayer.CharacterAdded:Connect(watchCharacter)
	if localPlayer.Character then
		watchCharacter(localPlayer.Character)
	end
	UserInputService.InputBegan:Connect(function(input, wasHandled)
		local name = KEYS[input.KeyCode]
		if name and not wasHandled then
			WeaponController.toggle(name)
		end
	end)
	CollectionService:GetInstanceAddedSignal("Weapon"):Connect(addSounds)
	for _, tool in CollectionService:GetTagged("Weapon") do
		addSounds(tool)
	end
end

return WeaponController

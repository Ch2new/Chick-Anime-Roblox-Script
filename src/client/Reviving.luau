--!strict
-- Tells the player when a chicken of theirs dies, and gives it a button to revive (ชุบ) it at
-- once: for Robux, or free with a revival they paid for but did not need then.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Notices = require(script.Parent.Notices)
local PlayerDataController = require(script.Parent.PlayerDataController)
local request = require(script.Parent.request)

local REACH_STUDS = 8

local Reviving = {}

-- `marker` is the server's chicken (see Shared.Flocks), `body` the model drawn for it.
function Reviving.addPrompt(marker: Instance, body: Instance, name: string)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = name
	prompt.MaxActivationDistance = REACH_STUDS
	prompt.RequiresLineOfSight = false

	local savedRevivals = 0
	local wasDead = marker:GetAttribute("RevivesAt") ~= nil
	local function refresh()
		local isDead = marker:GetAttribute("RevivesAt") ~= nil
		if isDead and not wasDead then
			Notices.show(`{name}โดนงูกัด รอครบเวลาแล้วจะกลับมาเอง`)
		end
		wasDead = isDead
		prompt.ActionText = if savedRevivals > 0 then `ชุบฟรี (เหลือ {savedRevivals})` else "ชุบทันที"
		prompt.Enabled = isDead and (savedRevivals > 0 or Config.reviveProductId ~= 0)
	end
	local changed = marker:GetAttributeChangedSignal("RevivesAt"):Connect(refresh)
	local unsubscribe = PlayerDataController.subscribe(function(data: Types.PlayerDataSnapshot)
		savedRevivals = data.savedRevivals
		refresh()
	end)
	prompt.Destroying:Once(function()
		changed:Disconnect()
		unsubscribe()
	end)
	prompt.Triggered:Connect(function()
		request("ReviveChicken", marker.Name)
	end)
	refresh()
	prompt.Parent = body
end

return Reviving

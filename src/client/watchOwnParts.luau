--!strict
-- Calls `added` for each part with this tag on the player's own farm, now and later, and
-- `removed` when one goes away. CropService sets the tags and the Owner attribute.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

return function(tag: string, added: (part: BasePart) -> (), removed: (part: BasePart) -> ())
	local own: { [Instance]: true } = {}

	local function add(part: Instance)
		if not own[part] and part:GetAttribute("Owner") == Players.LocalPlayer.UserId then
			own[part] = true
			added(part :: BasePart)
		end
	end

	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(part)
		if own[part] then
			own[part] = nil
			removed(part :: BasePart)
		end
	end)
	for _, part in CollectionService:GetTagged(tag) do
		add(part)
	end
end

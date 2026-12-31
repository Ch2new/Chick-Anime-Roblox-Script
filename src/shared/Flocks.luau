--!strict
-- How the server tells every client what the chickens do. Workspace.Flocks has a folder
-- per player, named by user ID, with their chickens in Chickens and laid eggs in Eggs.
-- A chicken is a Configuration with these attributes, which each client draws from:
--   Breed, Rarity
--   Action            Idle, Eat, Walk or LayEgg
--   From, To          Vector3 on the ground; the same place unless it walks
--   Facing            Vector3, the way it looks
--   StartedAt, EndsAt in Workspace:GetServerTimeNow() time

return table.freeze({
	folderName = "Flocks",
	-- Models by breed, and the egg. Made in Studio, not synced by Rojo.
	modelFolderName = "Chickens",
	eggModelName = "Egg",
})

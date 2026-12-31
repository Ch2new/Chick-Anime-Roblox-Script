--!strict
-- How the server tells every client about the threats (ศัตรู) on the farms. Workspace.Raids has
-- a folder per player, named by user ID. A threat in it is a Configuration with these
-- attributes, which each client draws from:
--   Kind      Snake or Ghost
--   State     Come, Coil, Haunt or Leave (see server/Threat)
--   Position  Vector3 on the ground, a few times a second
--   Health    hits a snake still takes
--   BitesAt   when a coiled snake bites, in Workspace:GetServerTimeNow() time
--   Lit       how much of the light it takes to drive a ghost away it has had, from 0 to 1

return table.freeze({
	folderName = "Raids",
	-- Made in Blender (see art/threats), not synced by Rojo.
	modelFolderName = "Threats",
})

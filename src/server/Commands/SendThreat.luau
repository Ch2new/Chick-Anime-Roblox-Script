return {
	Name = "sendthreat",
	Aliases = {},
	Description = "Sends a threat to your farm, for testing. By day it leaves again at once.",
	Group = "Admin",
	Args = {
		{ Type = "string", Name = "kind", Description = "Snake or Ghost" },
	},
}

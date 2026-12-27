return {
	Name = "resetdata",
	Aliases = {},
	Description = "Wipes a player's save data and kicks them so they start over.",
	Group = "Admin",
	Args = {
		{ Type = "player", Name = "player", Description = "The player to reset" },
	},
}

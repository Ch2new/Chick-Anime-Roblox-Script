return {
	Name = "addmoney",
	Aliases = {},
	Description = "Adds money to a player, for testing.",
	Group = "Admin",
	Args = {
		{ Type = "player", Name = "player", Description = "The player to give money to" },
		{ Type = "positiveInteger", Name = "amount", Description = "How much to add" },
	},
}

--!strict
return {
	Name = "add-coins",
	Aliases = {},
	Description = "Adds test coins to a player.",
	Group = "Admin",
	Args = {
		{
			Type = "player",
			Name = "player",
			Description = "Who gets the coins.",
		},
		{
			Type = "integer",
			Name = "amount",
			Description = "How many coins, at least 1.",
		},
	},
}

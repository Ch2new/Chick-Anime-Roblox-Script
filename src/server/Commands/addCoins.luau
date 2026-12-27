--!strict
return {
	Name = "add-coins",
	Aliases = {},
	Description = "Adds coins to a player. A negative amount takes them away.",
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
			Description = "How many coins.",
		},
	},
}

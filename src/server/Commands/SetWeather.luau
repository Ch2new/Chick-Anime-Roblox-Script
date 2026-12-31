return {
	Name = "setweather",
	Aliases = {},
	Description = "Changes the weather for everyone, for testing.",
	Group = "Admin",
	Args = {
		{ Type = "string", Name = "weather", Description = "Sunny, Rain or Storm" },
	},
}

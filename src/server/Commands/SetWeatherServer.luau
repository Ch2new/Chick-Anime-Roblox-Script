local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local SkyService = require(ServerScriptService.Server.Services.SkyService)

return function(_context, weather: string)
	if not Config.weather[weather] then
		return `There is no weather called {weather}. Use Sunny, Rain or Storm.`
	end
	SkyService.setWeather(weather)
	return `The weather is now {weather}.`
end

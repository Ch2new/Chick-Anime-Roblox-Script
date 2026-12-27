-- Loads game modules outside Roblox. `game`, `script` and `require` are replaced, so
-- the paths in the source resolve to files under src/.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local task = require("@lune/task")

local ROOTS = {
	ReplicatedStorage = { Shared = "src/shared", Packages = "Packages" },
	ServerScriptService = { Server = "src/server", ServerPackages = "ServerPackages" },
}

local pathOf: { [any]: string } = setmetatable({}, { __mode = "k" }) :: any

local function node(path: string): any
	local proxy = setmetatable({}, {
		__index = function(_, name: string)
			if name == "Parent" then
				return node((path:gsub("/[^/]+$", "")))
			end
			return node(`{path}/{name}`)
		end,
	})
	pathOf[proxy] = path
	return proxy
end

-- Returns a function that loads a module by path without its extension. Modules are
-- cached per loader. `fakes` maps such paths to what to return instead, `services` maps
-- service names to fakes, and `clock` replaces os.clock.
return function(
	fakes: { [string]: any }?,
	services: { [string]: any }?,
	clock: (() -> number)?
): (path: string) -> any
	local cache: { [string]: { value: any } } = {}

	local game = {
		GetService = function(_, name: string)
			if services and services[name] then
				return services[name]
			end
			local service = {}
			for child, path in ROOTS[name] or {} do
				service[child] = node(path)
			end
			return service
		end,
	}

	local function load(path: string): any
		if fakes and fakes[path] ~= nil then
			return fakes[path]
		end
		if not cache[path] then
			local file = if fs.isFile(`{path}.luau`) then `{path}.luau` else `{path}/init.luau`
			local chunk = luau.load(fs.readFile(file), {
				debugName = file,
				environment = {
					game = game,
					task = task,
					os = { clock = clock or os.clock, time = os.time },
					script = node(path),
					require = function(target: any)
						return load(pathOf[target])
					end,
				} :: any,
			})
			cache[path] = { value = chunk() }
		end
		return cache[path].value
	end

	return load
end

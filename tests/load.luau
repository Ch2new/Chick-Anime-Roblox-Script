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
-- service names to fakes, `clock` replaces os.clock, and `globals` replaces other globals.
return function(
	fakes: { [string]: any }?,
	services: { [string]: any }?,
	clock: (() -> number)?,
	globals: { [string]: any }?
): (path: string) -> any
	local cache: { [string]: { value: any } } = {}

	local game = {
		GetService = function(_, name: string)
			-- A faked service still leads to the source files under it.
			local service = services and services[name] or {}
			for child, path in ROOTS[name] or {} do
				service[child] = service[child] or node(path)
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
			local environment: { [string]: any } = {
				game = game,
				task = task,
				Enum = {
					ProductPurchaseDecision = {
						PurchaseGranted = "PurchaseGranted",
						NotProcessedYet = "NotProcessedYet",
					},
				},
				os = { clock = clock or os.clock, time = os.time },
				script = node(path),
				require = function(target: any)
					return load(pathOf[target])
				end,
			}
			for global, value in globals or {} do
				environment[global] = value
			end
			local chunk = luau.load(fs.readFile(file), {
				debugName = file,
				environment = environment :: any,
			})
			cache[path] = { value = chunk() }
		end
		return cache[path].value
	end

	return load
end

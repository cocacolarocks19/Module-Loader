--!strict
local RunService = game:GetService("RunService")

local IS_SERVER = RunService:IsServer()
local DEFAULT_YIELD_WARN_SECONDS = 5

export type LoadOptions = {
	recursive: boolean?,
	initMethod: string?,
	startMethod: string?,
	runInit: boolean?,
	runStart: boolean?,
	logLoaded: boolean?,
	yieldWarnSeconds: number?,
}

export type ModuleEntry = {
	name: string,
	rawName: string,
	instance: ModuleScript,
	value: any,
}

type SideStore = {
	byKey: { [string]: any },
	byInstance: { [ModuleScript]: ModuleEntry },
}

local serverStore: SideStore = {
	byKey = {},
	byInstance = {},
}

local clientStore: SideStore = {
	byKey = {},
	byInstance = {},
}

local function normalizeName(name: string): string
	local noClient = string.gsub(name, "%.client$", "")
	local noServer = string.gsub(noClient, "%.server$", "")
	return noServer
end

local function getPriority(inst: Instance): number
	if local attr = inst:GetAttribute("Priority") then
		if typeof(attr) == "number" and attr == attr and math.abs(attr) ~= math.huge then
			return attr
		end
	end
	return 0
end

local function shouldSkip(moduleScript: ModuleScript, side: "server" | "client"): boolean
	local name = moduleScript.Name

	if string.sub(name, 1, 1) == "_" then
		return true
	end

	if moduleScript:GetAttribute("Disabled") == true then
		return true
	end

	if side == "server" then
		if moduleScript:GetAttribute("ClientOnly") == true or string.match(name, "%.client$") then
			return true
		end
	else
		if moduleScript:GetAttribute("ServerOnly") == true or string.match(name, "%.server$") then
			return true
		end
	end

	return false
end

local function collectModules(
	container: Instance,
	recursive: boolean,
	side: "server" | "client",
	out: { ModuleScript }
)
	local children = if recursive then container:GetDescendants() else container:GetChildren()
	for _, child in ipairs(children) do
		if child:IsA("ModuleScript") and not shouldSkip(child, side) then
			table.insert(out, child)
		end
	end
end

local function getDependencies(entry: ModuleEntry): { string }
	local deps: { string } = {}
	local seen: { [string]: boolean } = {}

	local function addDep(depName: any)
		if type(depName) == "string" and depName ~= "" then
			local norm = normalizeName(depName)
			if not seen[norm] then
				seen[norm] = true
				table.insert(deps, norm)
			end
		end
	end

	if local attr = entry.instance:GetAttribute("Dependencies") then
		if type(attr) == "string" then
			for part in string.gmatch(attr, "[^,%s]+") do
				addDep(part)
			end
		end
	end

	if type(entry.value) == "table" and type(entry.value.Dependencies) == "table" then
		for _, dep in ipairs(entry.value.Dependencies) do
			addDep(dep)
		end
	end

	return deps
end

local function callMethodSafe(
	side: "server" | "client",
	entry: ModuleEntry,
	methodName: string?,
	warnSeconds: number
)
	if not methodName or methodName == "" then
		return
	end
	if type(entry.value) ~= "table" then
		return
	end
	if local fn = entry.value[methodName] then
		if type(fn) ~= "function" then
			return
		end

		local finished = false
		local startClock = os.clock()

		task.delay(warnSeconds, function()
			if not finished then
				warn(
					`[Loader ({side})]: "{entry.name}:{methodName}()" has yielded for over {warnSeconds}s`
				)
			end
		end)

		local ok, err = pcall(fn, entry.value)
		finished = true
		local elapsedMs = (os.clock() - startClock) * 1000

		if not ok then
			warn(`[Loader ({side})]: "{entry.name}:{methodName}()" failed: {tostring(err)}`)
		elseif elapsedMs >= 100 then
			warn(
				`[Loader ({side})]: "{entry.name}:{methodName}()" took {string.format("%.1f", elapsedMs)}ms`
			)
		end
	end
end

local function requireWithWatchdog(
	side: "server" | "client",
	moduleScript: ModuleScript,
	warnSeconds: number
): (boolean, any, number)
	local finished = false
	local startClock = os.clock()

	task.delay(warnSeconds, function()
		if not finished then
			warn(
				`[Loader ({side})]: requiring "{moduleScript:GetFullName()}" has yielded for over {warnSeconds}s`
			)
		end
	end)

	local ok, result = pcall(require, moduleScript)
	finished = true
	local elapsedMs = (os.clock() - startClock) * 1000
	return ok, result, elapsedMs
end

local function runLifecyclePass(
	side: "server" | "client",
	store: SideStore,
	entries: { ModuleEntry },
	methodName: string?,
	warnSeconds: number
)
	if not methodName or methodName == "" then
		return
	end

	for _, entry in ipairs(entries) do
		local deps = getDependencies(entry)
		local missingDep: string? = nil

		for _, depName in ipairs(deps) do
			if store.byKey[depName] == nil then
				missingDep = depName
				break
			end
		end

		if missingDep then
			warn(
				`[Loader ({side})]: Skipping "{entry.name}:{methodName}()" — missing dependency "{missingDep}"`
			)
			continue
		end

		callMethodSafe(side, entry, methodName, warnSeconds)
	end
end

local function loadForSide(
	side: "server" | "client",
	store: SideStore,
	container: Instance,
	options: LoadOptions?
): { [string]: any }
	local recursive = if options and options.recursive ~= nil then options.recursive else true
	local runInit = if options and options.runInit ~= nil then options.runInit else true
	local runStart = if options and options.runStart ~= nil then options.runStart else true
	local initMethod = if options and options.initMethod ~= nil then options.initMethod else "Init"
	local startMethod = if options and options.startMethod ~= nil then options.startMethod else "Start"
	local logLoaded = if options and options.logLoaded ~= nil then options.logLoaded else false
	local warnSeconds = if options and options.yieldWarnSeconds then options.yieldWarnSeconds else DEFAULT_YIELD_WARN_SECONDS

	local candidates: { ModuleScript } = {}
	collectModules(container, recursive, side, candidates)

	table.sort(candidates, function(a: ModuleScript, b: ModuleScript): boolean
		local pa = getPriority(a)
		local pb = getPriority(b)
		if pa ~= pb then
			return pa < pb
		end
		return a:GetFullName() < b:GetFullName()
	end)

	local batchEntries: { ModuleEntry } = {}
	local loadedMap: { [string]: any } = {}

	for _, moduleScript in ipairs(candidates) do
		if local existingEntry = store.byInstance[moduleScript] then
			loadedMap[existingEntry.name] = existingEntry.value
			table.insert(batchEntries, existingEntry)
			continue
		end

		local ok, result, elapsedMs = requireWithWatchdog(side, moduleScript, warnSeconds)
		if not ok then
			warn(`[Loader ({side})]: Failed to require "{moduleScript:GetFullName()}": {tostring(result)}`)
			continue
		end

		local rawName = moduleScript.Name
		local cleanName = normalizeName(rawName)

		if store.byKey[cleanName] ~= nil then
			warn(`[Loader ({side})]: Duplicate module key "{cleanName}" from "{rawName}"; overwriting`)
		end

		local entry: ModuleEntry = {
			name = cleanName,
			rawName = rawName,
			instance = moduleScript,
			value = result,
		}

		store.byInstance[moduleScript] = entry
		store.byKey[cleanName] = result
		if rawName ~= cleanName then
			store.byKey[rawName] = result
		end

		loadedMap[cleanName] = result
		table.insert(batchEntries, entry)

		if logLoaded then
			print(`[Loader ({side})]: Required "{rawName}" as "{cleanName}" ({string.format("%.2f", elapsedMs)}ms)`)
		end
	end

	if runInit then
		runLifecyclePass(side, store, batchEntries, initMethod, warnSeconds)
	end

	if runStart then
		runLifecyclePass(side, store, batchEntries, startMethod, warnSeconds)
	end

	return loadedMap
end

local function lookupModule(store: SideStore, name: string): any
	if store.byKey[name] ~= nil then
		return store.byKey[name]
	end
	local clean = normalizeName(name)
	return store.byKey[clean]
end

local function snapshotModules(store: SideStore): { [string]: any }
	local out: { [string]: any } = {}
	for _, entry in pairs(store.byInstance) do
		out[entry.name] = entry.value
	end
	return out
end

-- SERVER API
export function serverLoad(container: Instance, options: LoadOptions?): { [string]: any }
	if not IS_SERVER then
		warn("[Loader]: Client called serverLoad")
		return {}
	end
	return loadForSide("server", serverStore, container, options)
end

export function serverGetModule(name: string): any
	if not IS_SERVER then
		warn("[Loader]: Client called serverGetModule")
		return nil
	end
	return lookupModule(serverStore, name)
end

export function serverGetModules(): { [string]: any }
	if not IS_SERVER then
		warn("[Loader]: Client called serverGetModules")
		return {}
	end
	return snapshotModules(serverStore)
end

export function serverClear()
	if not IS_SERVER then
		warn("[Loader]: Client called serverClear")
		return
	end
	table.clear(serverStore.byKey)
	table.clear(serverStore.byInstance)
end

-- CLIENT API
export function clientLoad(container: Instance, options: LoadOptions?): { [string]: any }
	if IS_SERVER then
		warn("[Loader]: Server called clientLoad")
		return {}
	end
	return loadForSide("client", clientStore, container, options)
end

export function clientGetModule(name: string): any
	if IS_SERVER then
		warn("[Loader]: Server called clientGetModule")
		return nil
	end
	return lookupModule(clientStore, name)
end

export function clientGetModules(): { [string]: any }
	if IS_SERVER then
		warn("[Loader]: Server called clientGetModules")
		return {}
	end
	return snapshotModules(clientStore)
end

export function clientClear()
	if IS_SERVER then
		warn("[Loader]: Server called clientClear")
		return
	end
	table.clear(clientStore.byKey)
	table.clear(clientStore.byInstance)
end

--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Loader = require(ReplicatedStorage:WaitForChild("ModuleLoader"))

Loader.serverClear()

local container = ReplicatedStorage:WaitForChild("TestModules")
local loaded = Loader.serverLoad(container, {
	recursive = true,
	initMethod = "Init",
	startMethod = "Start",
	logLoaded = true,
})

assert(next(loaded) ~= nil, "Expected serverLoad to return loaded modules")

local mod = Loader.serverGetModule("ExampleService")
local modBySuffix = Loader.serverGetModule("ExampleService.server")
assert(mod ~= nil and mod == modBySuffix, "Expected getModule to resolve exact and normalized names")

local all = Loader.serverGetModules()
assert(all["ExampleService"] == mod, "Expected getModules snapshot to include ExampleService")

print("[Server Test]: Loader tests passed")

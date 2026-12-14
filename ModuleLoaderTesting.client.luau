--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Loader = require(ReplicatedStorage:WaitForChild("ModuleLoader"))

Loader.clientClear()

local container = ReplicatedStorage:WaitForChild("TestModules")
local loaded = Loader.clientLoad(container, {
	recursive = true,
	initMethod = "Init",
	startMethod = "Start",
	logLoaded = true,
})

assert(next(loaded) ~= nil, "Expected clientLoad to return loaded modules")

local mod = Loader.clientGetModule("ExampleController")
local modBySuffix = Loader.clientGetModule("ExampleController.client")
assert(mod ~= nil and mod == modBySuffix, "Expected getModule to resolve exact and normalized names")

local all = Loader.clientGetModules()
assert(all["ExampleController"] == mod, "Expected getModules snapshot to include ExampleController")

print("[Client Test]: Loader tests passed")

# ModuleLoader

A lightweight, strict-typed Roblox Luau shared module loader for `ReplicatedStorage` with separate server and client stores, `.server` / `.client` filtering, two-pass lifecycle execution (`Init` and `Start`), dependency checks, and yield watchdogs.

## Features

* **Shared `ReplicatedStorage` loader with isolated side stores:** Uses separate internal stores for server and client (`serverStore` and `clientStore`) so server and client state never mix.
* **Modern Luau style:** Built with `--!strict`, `export function` declarations, and `if local` conditional bindings.
* **THIS IS USING ROBLOX'S NEW BETA FEATURE FOR SCRIPTING! https://devforum.roblox.com/t/studio-beta-luau-modularity-export-values-and-cyclic-requires/4988432?u=bacon_peter
* **Automatic environment filtering:** Skips modules with `.client` / `ClientOnly` on the server, skips `.server` / `ServerOnly` on the client, and ignores `_`-prefixed or `Disabled` modules.
* **Two-pass lifecycle hooks:** Runs a configurable `initMethod` (`"Init"` by default) across loaded modules first, followed by a `startMethod` (`"Start"` by default).
* **Smart name lookups:** `serverGetModule` and `clientGetModule` match both exact module names and normalized names (stripping `.server` and `.client` suffixes).
* **Dependency checks & yield watchdogs:** Checks `Dependencies` attributes or module tables before running lifecycle methods and warns if a `require` or lifecycle call yields too long.

## Installation

### Roblox Studio (Manual)
1. Create a `ModuleScript` inside `ReplicatedStorage` and name it `ModuleLoader`.
2. Paste your `ModuleLoader` code into it.
3. Require it from server scripts (`ServerScriptService`) and client scripts (`StarterPlayerScripts`):

```lua
--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ModuleLoader = require(ReplicatedStorage:WaitForChild("ModuleLoader"))
```

### Rojo
Place the module file in your `ReplicatedStorage` tree (for example `src/shared/ModuleLoader.luau`) and sync into Studio via Rojo.

## Usage Examples

### 1. Server Loading & Lookup
```lua
--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ModuleLoader = require(ReplicatedStorage:WaitForChild("ModuleLoader"))

ModuleLoader.serverClear()

local servicesContainer = ReplicatedStorage:WaitForChild("Services")
local loadedServices = ModuleLoader.serverLoad(servicesContainer, {
	recursive = true,
	initMethod = "Init",
	startMethod = "Start",
	logLoaded = true,
})

local exampleService = ModuleLoader.serverGetModule("ExampleService")
local sameBySuffix = ModuleLoader.serverGetModule("ExampleService.server")
local allServerModules = ModuleLoader.serverGetModules()

if exampleService and sameBySuffix and next(loadedServices) ~= nil then
	print("Loaded server modules:", allServerModules)
end
```

### 2. Client Loading & Lookup
```lua
--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ModuleLoader = require(ReplicatedStorage:WaitForChild("ModuleLoader"))

ModuleLoader.clientClear()

local controllersContainer = ReplicatedStorage:WaitForChild("Controllers")
local loadedControllers = ModuleLoader.clientLoad(controllersContainer, {
	recursive = true,
	initMethod = "Init",
	startMethod = "Start",
	logLoaded = true,
})

local exampleController = ModuleLoader.clientGetModule("ExampleController")
local sameBySuffix = ModuleLoader.clientGetModule("ExampleController.client")
local allClientModules = ModuleLoader.clientGetModules()

if exampleController and sameBySuffix and next(loadedControllers) ~= nil then
	print("Loaded client modules:", allClientModules)
end
```

### 3. Priority, Side Suffixes & Dependencies
* **Side suffixes / attributes:** Name server-only modules `*.server` (or set `ServerOnly = true`) and client-only modules `*.client` (or set `ClientOnly = true`).
* **Load order:** Set a numeric `Priority` attribute on a `ModuleScript` (lower numbers load earlier).
* **Dependencies:** Set a `Dependencies` string attribute (for example `"Remotes, DataService"`) or return `Dependencies = { "Remotes", "DataService" }` from the module table.

```lua
--!strict
local DataService = {}
DataService.Dependencies = { "Remotes" }

function DataService:Init()
	-- Setup state before Start runs
end

function DataService:Start()
	-- Begin active loops or listeners after all Init calls finish
end

return DataService
```

## API Reference

### Exported Types
* `LoadOptions`: `{ recursive: boolean?, initMethod: string?, startMethod: string?, runInit: boolean?, runStart: boolean?, logLoaded: boolean?, yieldWarnSeconds: number? }`
* `ModuleEntry`: `{ name: string, rawName: string, instance: ModuleScript, value: any }`

### Server Functions
* `serverLoad(container: Instance, options: LoadOptions?): { [string]: any }` — Loads eligible server modules from `container` and runs `initMethod` / `startMethod` passes.
* `serverGetModule(name: string): any` — Looks up a loaded server module by exact or normalized name.
* `serverGetModules(): { [string]: any }` — Returns a map of loaded server modules keyed by normalized name.
* `serverClear()` — Clears the internal server module store.

### Client Functions
* `clientLoad(container: Instance, options: LoadOptions?): { [string]: any }` — Loads eligible client modules from `container` and runs `initMethod` / `startMethod` passes.
* `clientGetModule(name: string): any` — Looks up a loaded client module by exact or normalized name.
* `clientGetModules(): { [string]: any }` — Returns a map of loaded client modules keyed by normalized name.
* `clientClear()` — Clears the internal client module store.

## License

MIT License

Copyright (c) 2026 cocacolarocks19

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

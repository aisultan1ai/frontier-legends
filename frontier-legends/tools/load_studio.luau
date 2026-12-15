--!nocheck
-- Rebuilds the code in the open place from tools/serve.py (no Rojo needed).
-- Run it in Studio in EDIT mode: paste it into execute_luau (Studio MCP) or the command bar.
-- Needs the HTTP allowlist entry 127.0.0.1:34877 and "Enable Studio Access to API Services".
--
-- Replaces exactly these four roots, mapped like default.project.json:
--   src/shared      -> ReplicatedStorage.Shared
--   src/server      -> ServerScriptService.Server
--   src/server-data -> ServerStorage.Data
--   src/client      -> StarterPlayer.StarterPlayerScripts.Client
-- Everything else (the map, ServerStorage.Assets models, settings) is left alone.
-- Every file's byte size is checked against /__manifest; any mismatch stops the load
-- before anything is replaced. Save the place afterwards (File > Save to Roblox).

local HttpService = game:GetService("HttpService")
local BASE = "http://127.0.0.1:34877/"

local manifest = HttpService:GetAsync(BASE .. "__manifest", true)
local FILES = {}
for path, size in manifest:gmatch("([^\t\n]+)\t(%d+)") do
	table.insert(FILES, { path, tonumber(size) })
end
assert(#FILES > 0, "empty manifest: is tools/serve.py running from the repo?")

local ROOTS = {
	{ "src/shared/", game:GetService("ReplicatedStorage"), "Shared" },
	{ "src/server/", game:GetService("ServerScriptService"), "Server" },
	{ "src/server-data/", game:GetService("ServerStorage"), "Data" },
	{ "src/client/", game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts"), "Client" },
}

-- Download everything first, so a failed or truncated download changes nothing.
local sources = {}
for _, f in ipairs(FILES) do
	local body = HttpService:GetAsync(BASE .. f[1]:gsub(" ", "%%20"), true)
	if #body ~= f[2] then
		error("size mismatch " .. f[1] .. " got " .. #body .. " want " .. f[2])
	end
	sources[f[1]] = body
end

-- Folders with an init.luau become ModuleScripts (Rojo convention).
local initDirs = {}
for _, f in ipairs(FILES) do
	local dir = f[1]:match("^(.*)/init%.luau$")
	if dir then
		initDirs[dir] = true
	end
end

local loaded = 0
for _, r in ipairs(ROOTS) do
	local prefix, parent, name = r[1], r[2], r[3]
	for _, c in ipairs(parent:GetChildren()) do
		if c.Name == name then
			c:Destroy()
		end
	end
	local rootDir = prefix:sub(1, -2)
	local root = initDirs[rootDir] and Instance.new("ModuleScript") or Instance.new("Folder")
	root.Name = name
	local nodes = { [rootDir] = root }
	local function getDir(dir)
		if nodes[dir] then
			return nodes[dir]
		end
		local parentDir, leaf = dir:match("^(.*)/([^/]+)$")
		local p = getDir(parentDir)
		local inst = initDirs[dir] and Instance.new("ModuleScript") or Instance.new("Folder")
		inst.Name = leaf
		inst.Parent = p
		nodes[dir] = inst
		return inst
	end
	for _, f in ipairs(FILES) do
		local path = f[1]
		if path:sub(1, #prefix) == prefix then
			local dir, file = path:match("^(.*)/([^/]+)$")
			if file == "init.luau" then
				getDir(dir).Source = sources[path]
			else
				local base, kind = file:match("^(.-)%.(%a+)%.luau$")
				local inst
				if kind == "server" then
					inst = Instance.new("Script")
				elseif kind == "client" then
					inst = Instance.new("LocalScript")
				else
					base = file:match("^(.-)%.luau$")
					inst = Instance.new("ModuleScript")
				end
				inst.Name = base
				inst.Source = sources[path]
				inst.Parent = getDir(dir)
			end
			loaded += 1
		end
	end
	root.Parent = parent
end

-- Place settings the game expects (see default.project.json).
game:GetService("Players").CharacterAutoLoads = false
workspace.StreamingEnabled = true

local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
return ("%d files loaded (%d in manifest); ServerStorage.Assets present: %s"):format(loaded, #FILES, tostring(assets ~= nil))

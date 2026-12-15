-- One network module for the whole game. The server creates the remotes, the client waits for them.
-- Server: Net.on, Net.fire, Net.fireAll, Net.fireNear. Client: Net.send, Net.listen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Definitions = require(script.Definitions)

local FOLDER_NAME = "Remotes"
local IS_SERVER = RunService:IsServer()

local Net = {}
local remotes = {}

if IS_SERVER then
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for name, def in Definitions do
		local remote = Instance.new(if def.Unreliable then "UnreliableRemoteEvent" else "RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		remotes[name] = remote
	end
	folder.Parent = ReplicatedStorage
else
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	for name in Definitions do
		remotes[name] = folder:WaitForChild(name)
	end
end

local function getRemote(name: string, direction: string)
	local def = Definitions[name]
	assert(def, "[Net] unknown remote: " .. tostring(name))
	assert(def.Direction == direction, "[Net] wrong direction for remote: " .. name)
	return remotes[name], def
end

-- Server side ------------------------------------------------------------

local buckets = {} -- [Player] = { [remoteName] = { tokens, last } }
local lastWarn = {} -- [Player] = os.clock() of last rate-limit warning

local function allow(player: Player, name: string, rate: number): boolean
	local perPlayer = buckets[player]
	if not perPlayer then
		perPlayer = {}
		buckets[player] = perPlayer
	end
	local now = os.clock()
	local bucket = perPlayer[name]
	if not bucket then
		bucket = { tokens = rate, last = now }
		perPlayer[name] = bucket
	end
	bucket.tokens = math.min(rate, bucket.tokens + (now - bucket.last) * rate)
	bucket.last = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

local function suspicious(player: Player, message: string)
	-- Logged for review; never an automatic ban (GDD 15.3, 18).
	local now = os.clock()
	if (lastWarn[player] or 0) + 1 < now then
		lastWarn[player] = now
		warn(("[Net] %s (%d): %s"):format(player.Name, player.UserId, message))
	end
end

if IS_SERVER then
	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
		lastWarn[player] = nil
	end)
end

function Net.on(name: string, handler: (Player, ...any) -> ())
	assert(IS_SERVER, "[Net] Net.on is server only")
	local remote, def = getRemote(name, "ToServer")
	remote.OnServerEvent:Connect(function(player, ...)
		if not allow(player, name, def.Rate) then
			suspicious(player, "rate limit on " .. name)
			return
		end
		if def.Validate and not def.Validate(...) then
			suspicious(player, "invalid arguments for " .. name)
			return
		end
		handler(player, ...)
	end)
end

function Net.fire(name: string, player: Player, ...: any)
	local remote = getRemote(name, "ToClient")
	remote:FireClient(player, ...)
end

function Net.fireAll(name: string, ...: any)
	local remote = getRemote(name, "ToClient")
	remote:FireAllClients(...)
end

-- Sends to every player whose character is within `radius` studs of `position`.
function Net.fireNear(name: string, position: Vector3, radius: number, ...: any)
	local remote = getRemote(name, "ToClient")
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and (root.Position - position).Magnitude <= radius then
			remote:FireClient(player, ...)
		end
	end
end

-- Client side ------------------------------------------------------------

function Net.send(name: string, ...: any)
	assert(not IS_SERVER, "[Net] Net.send is client only")
	local remote = getRemote(name, "ToServer")
	remote:FireServer(...)
end

function Net.listen(name: string, fn: (...any) -> ())
	assert(not IS_SERVER, "[Net] Net.listen is client only")
	local remote = getRemote(name, "ToClient")
	return remote.OnClientEvent:Connect(fn)
end

return Net

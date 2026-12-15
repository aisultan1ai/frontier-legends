-- Local copy of the player's profile: one Snapshot, then a Delta per changed top-level key.
-- Read-only on the client: every change is decided by the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

-- The server may not have loaded the profile yet when the first request arrives: ask again until it does.
local SNAPSHOT_RETRY = 5

local StateController = {}

StateController.Data = nil :: { [string]: any }?
StateController.Changed = Signal.new() -- (key) ; "*" after a snapshot
StateController.Loaded = Signal.new() -- (data) once, on the first snapshot

function StateController:Init(_registry)
	Net.listen("Snapshot", function(data)
		if typeof(data) ~= "table" then
			return
		end
		local first = self.Data == nil
		self.Data = data
		if first then
			self.Loaded:Fire(data)
		end
		self.Changed:Fire("*")
	end)

	Net.listen("Delta", function(key, value)
		if typeof(key) ~= "string" then
			return
		end
		local data = self.Data
		if not data then
			-- Before the snapshot: the snapshot that follows already contains this value.
			return
		end
		data[key] = value
		self.Changed:Fire(key)
	end)
end

function StateController:Start()
	while self.Data == nil do
		Net.send("RequestSnapshot")
		task.wait(SNAPSHOT_RETRY)
	end
end

-- Yields until the profile is known; returns it.
function StateController:WaitForData()
	if self.Data then
		return self.Data
	end
	return self.Loaded:Wait()
end

-- Data[key], or nil while the profile is not loaded.
function StateController:Get(key: string): any
	local data = self.Data
	return if data then data[key] else nil
end

-- Mastery level of a weapon school (1 until the profile arrives).
function StateController:GetMasteryLevel(school: string): number
	local mastery = self:Get("Mastery")
	local entry = if typeof(mastery) == "table" then mastery[school] else nil
	local level = if typeof(entry) == "table" then entry.Level else nil
	return if typeof(level) == "number" then level else 1
end

return StateController

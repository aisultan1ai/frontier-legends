-- Local player settings for audio and combat feel (SettingsPanel edits them; SoundController and HitFeel read them).
--   Music, Sfx: volume 0..1.
--   Shake: "Full" | "Reduced" | "Off" (camera shake and kick strength).
--   HitStop: boolean (the short freeze on hits).
-- Saved in the profile as Settings.Client (schema v6, A) through the ToServer remote
-- SetClientSettings(music, sfx, shake, hitStop) (coordinator, Net/Definitions). Bind(state) loads them from every
-- snapshot / "Settings" replication and sends changes back 1 s after the last edit. Until the remote and the key
-- exist, settings simply last for the session (the send is skipped, nothing errors).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Net = require(Shared:WaitForChild("Net"))
local Definitions = require(Shared:WaitForChild("Net"):WaitForChild("Definitions"))

local ClientSettings = {}

ClientSettings.Changed = Signal.new() -- (key, value)

local values: { [string]: any } = {
	Music = 0.6,
	Sfx = 0.8,
	Shake = "Full",
	HitStop = true,
}

local SHAKE_SCALE = { Full = 1, Reduced = 0.4, Off = 0 }

local function valid(key: string, value: any): boolean
	if key == "Music" or key == "Sfx" then
		return typeof(value) == "number" and value == value
	elseif key == "Shake" then
		return SHAKE_SCALE[value] ~= nil
	elseif key == "HitStop" then
		return typeof(value) == "boolean"
	end
	return false
end

function ClientSettings.Get(key: string): any
	return values[key]
end

function ClientSettings.Set(key: string, value: any)
	if not valid(key, value) then
		return
	end
	if key == "Music" or key == "Sfx" then
		value = math.clamp(value, 0, 1)
	end
	if values[key] == value then
		return
	end
	values[key] = value
	ClientSettings.Changed:Fire(key, value)
end

-- Fills every known key from a saved table (ignores unknown keys and bad values).
function ClientSettings.Load(saved: any)
	if typeof(saved) ~= "table" then
		return
	end
	for key in values do
		if saved[key] ~= nil then
			ClientSettings.Set(key, saved[key])
		end
	end
end

-- Profile sync -----------------------------------------------------------------------------------

local SAVE_DELAY = 1 -- seconds after the last change (a slider drag sends once)
local loading = false
local saveToken = 0
local bound = false

local function save()
	if not Definitions.SetClientSettings then
		return -- the remote has not landed yet: session-only settings
	end
	saveToken += 1
	local token = saveToken
	task.delay(SAVE_DELAY, function()
		if token ~= saveToken then
			return
		end
		Net.send("SetClientSettings", values.Music, values.Sfx, values.Shake, values.HitStop)
	end)
end

-- Loads Settings.Client from the profile now and after every snapshot or Settings replication; sends edits back.
function ClientSettings.Bind(state: any)
	if bound or typeof(state) ~= "table" then
		return
	end
	bound = true
	local function pull()
		local data = state.Data
		local settings = typeof(data) == "table" and data.Settings or nil
		local saved = typeof(settings) == "table" and settings.Client or nil
		if typeof(saved) == "table" then
			loading = true
			ClientSettings.Load(saved)
			loading = false
		end
	end
	if state.Changed then
		state.Changed:Connect(function(key)
			if key == "*" or key == "Settings" then
				pull()
			end
		end)
	end
	ClientSettings.Changed:Connect(function()
		if not loading then
			save()
		end
	end)
	pull()
end

-- Camera shake multiplier for the Shake setting (1, 0.4 or 0).
function ClientSettings.ShakeScale(): number
	return SHAKE_SCALE[values.Shake] or 1
end

return ClientSettings

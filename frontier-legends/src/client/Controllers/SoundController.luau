-- Sound layer (owner request, review plan item 2): one-shot effects and zone music. Ids live in SoundLibrary.
-- Not a bootstrap controller yet (ClientBootstrap is the coordinator's): EffectsController starts it in its Init and
-- puts it in the registry as registry.SoundController, so every controller and panel can reach it.
-- API:
--   SoundController:Play(name, at?)  at = Vector3 (3D, rolls off over MaxDistance), a BasePart/Attachment (follows
--                                    it), or nil (2D, for UI and the local player's own feedback).
--   SoundController:SetMusicOverride(track?)  forces a track ("Boss" during a cutscene, say); nil goes back to zones.
-- Volumes come from ClientSettings (Music, Sfx) through two SoundGroups.
-- Music zones, checked every second:
--   * the dungeon place: "Ruins"; "Boss" while a living Boss monster is within 70 studs;
--   * the hub: "Boss" while a world boss is up and within 140 studs (or any Boss monster within 70), "Town" inside a
--     SafeZone part, the Track attribute of a MusicZone-tagged part the player stands in (H can add "Forest",
--     "Ruins" zones), else "Meadow".
-- Budget: at most MAX_VOICES effects at once; the same effect at most once per REPEAT_GAP seconds.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Places = require(Shared:WaitForChild("Data"):WaitForChild("Places"))
local SoundLibrary = require(script.Parent:WaitForChild("SoundLibrary"))
local ClientSettings = require(script.Parent:WaitForChild("ClientSettings"))

local player = Players.LocalPlayer

local MAX_VOICES = 24
local REPEAT_GAP = 0.04
local DEFAULT_MAX_DISTANCE = 90
local MUSIC_FADE = 2
local ZONE_CHECK = 1

local SoundController = {}

local started = false
local sfxGroup: SoundGroup
local musicGroup: SoundGroup
local voices = 0
local lastPlayed: { [string]: number } = {}
local musicOverride: string? = nil
local currentTrack: string? = nil
local currentMusic: Sound? = nil

local function makeGroup(name: string, volume: number): SoundGroup
	local existing = SoundService:FindFirstChild(name)
	if existing and existing:IsA("SoundGroup") then
		existing.Volume = volume
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = volume
	group.Parent = SoundService
	return group
end

-- One-shot effects ------------------------------------------------------------------

function SoundController:Play(name: string, at: any?)
	if not started then
		return
	end
	local entry = (SoundLibrary.Sfx :: any)[name]
	if not entry or #entry.Ids == 0 then
		return
	end
	local now = os.clock()
	if (lastPlayed[name] or 0) + REPEAT_GAP > now or voices >= MAX_VOICES then
		return
	end
	lastPlayed[name] = now

	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = entry.Ids[math.random(1, #entry.Ids)]
	sound.Volume = entry.Volume or 0.5
	sound.SoundGroup = sfxGroup
	local pitch = entry.Pitch
	sound.PlaybackSpeed = if pitch then pitch[1] + math.random() * (pitch[2] - pitch[1]) else 1
	local region = entry.Region
	if region then
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(region[1], region[2])
	end
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = entry.MaxDistance or DEFAULT_MAX_DISTANCE

	local holder: Instance? = nil
	if typeof(at) == "Vector3" then
		local attachment = Instance.new("Attachment")
		attachment.Name = "Sfx"
		attachment.Position = at
		attachment.Parent = workspace.Terrain
		holder = attachment
		sound.Parent = attachment
	elseif typeof(at) == "Instance" and (at:IsA("BasePart") or at:IsA("Attachment")) then
		sound.Parent = at
	else
		sound.Parent = SoundService
	end

	voices += 1
	local finished = false
	local function done()
		if finished then
			return
		end
		finished = true
		voices -= 1
		sound:Destroy()
		if holder then
			holder:Destroy()
		end
	end
	sound.Ended:Connect(done)
	sound:Play()
	-- Safety net: the slice length (or 4 s) plus a margin, in case Ended never fires (asset failed to load).
	local length = if region then (region[2] - region[1]) / sound.PlaybackSpeed else 4
	task.delay(length + 0.5, done)
end

-- Music -------------------------------------------------------------------------------

local function insidePart(part: BasePart, position: Vector3): boolean
	local localPos = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y and math.abs(localPos.Z) <= half.Z
end

local function bossNearby(position: Vector3, worldRange: number, bossRange: number): boolean
	for _, inst in CollectionService:GetTagged("Monster") do
		if inst:IsA("Model") then
			local health = inst:GetAttribute("Health")
			if typeof(health) == "number" and health > 0 then
				local isWorld = inst:GetAttribute("WorldBoss") ~= nil
				local isBoss = isWorld or inst:GetAttribute("Boss") == true
				if isBoss then
					local root = inst:FindFirstChild("HumanoidRootPart") or inst.PrimaryPart
					if root and root:IsA("BasePart") then
						local hidden = inst:GetAttribute("UntargetableUntil")
						local dormant = typeof(hidden) == "number" and hidden - workspace:GetServerTimeNow() > 1000
						local range = if isWorld then worldRange else bossRange
						if not dormant and (root.Position - position).Magnitude <= range then
							return true
						end
					end
				end
			end
		end
	end
	return false
end

local function zoneTrack(): string?
	if musicOverride then
		return musicOverride
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return currentTrack
	end
	local position = root.Position
	if Places.Current() == "Dungeon" then
		return if bossNearby(position, 70, 70) then "Boss" else "Ruins"
	end
	if bossNearby(position, 140, 70) then
		return "Boss"
	end
	for _, part in CollectionService:GetTagged("SafeZone") do
		if part:IsA("BasePart") and insidePart(part, position) then
			return "Town"
		end
	end
	for _, part in CollectionService:GetTagged("MusicZone") do
		if part:IsA("BasePart") and insidePart(part, position) then
			local track = part:GetAttribute("Track")
			if typeof(track) == "string" and (SoundLibrary.Music :: any)[track] then
				return track
			end
		end
	end
	return "Meadow"
end

local function playTrack(track: string?)
	if track == currentTrack then
		return
	end
	currentTrack = track
	local old = currentMusic
	if old then
		local fade = TweenService:Create(old, TweenInfo.new(MUSIC_FADE), { Volume = 0 })
		fade:Play()
		Debris:AddItem(old, MUSIC_FADE + 0.1)
	end
	currentMusic = nil
	local entry = if track then (SoundLibrary.Music :: any)[track] else nil
	if not entry then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = "Music_" .. track
	sound.SoundId = entry.Id
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = musicGroup
	sound.Parent = SoundService
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(MUSIC_FADE), { Volume = entry.Volume or 0.3 }):Play()
	currentMusic = sound
end

function SoundController:SetMusicOverride(track: string?)
	musicOverride = track
	playTrack(zoneTrack())
end

-- Lifecycle -------------------------------------------------------------------------------

function SoundController:Start()
	if started then
		return
	end
	started = true
	sfxGroup = makeGroup("FrontierSfx", ClientSettings.Get("Sfx"))
	musicGroup = makeGroup("FrontierMusic", ClientSettings.Get("Music"))
	ClientSettings.Changed:Connect(function(key, value)
		if key == "Sfx" then
			sfxGroup.Volume = value
		elseif key == "Music" then
			musicGroup.Volume = value
		end
	end)

	-- Warm the cache for the short effects so the first hit is not silent.
	task.spawn(function()
		local list = {}
		for _, entry in SoundLibrary.Sfx do
			for _, assetId in entry.Ids do
				local sound = Instance.new("Sound")
				sound.SoundId = assetId
				table.insert(list, sound)
			end
		end
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
		for _, sound in list do
			sound:Destroy()
		end
	end)

	task.spawn(function()
		while true do
			playTrack(zoneTrack())
			task.wait(ZONE_CHECK)
		end
	end)
end

return SoundController

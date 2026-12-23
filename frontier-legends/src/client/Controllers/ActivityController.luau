-- Small games and events in the zones, client side (ActivityService; docs/dev-notes/sessions/I-activities.md).
-- Session I. Loaded by ClientBootstrap (optional). Everything is driven by Data/ZoneEvents.Activities and the map's
-- Activity roots; nothing here names a specific game.
--   * Notify "Activity": notes (a pitched sound plus a glow on the piece), Echo songs (played back on the pieces),
--     solved/wrong feedback, the well's blessing, the chute slide, the signal fire's horn, Defend and Escort lines.
--   * Prompts are the server's; this only changes them locally: an Echo game reads "Listen" until a song is playing
--     for you and then "Sing", and a paid Offering hides once today's blessing is used (no prompt does nothing).
--   * Launcher pads (bubble springs) swell on a shared clock (Period, Swell, the pad's Offset attribute); standing on
--     one while it swells throws you up (Power). Pure client physics: the character is yours.
--   * Defend: a small bar (time left, stores left) while you are inside a running event's Radius.
-- Sounds: SoundLibrary.Sfx entries named in the data (Sound, SolvedSound, HornSound, ...); a missing entry is silent.
-- Touch and gamepad: every input is a ProximityPrompt or walking onto a pad, so all devices work the same.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Net = require(Shared:WaitForChild("Net"))
local ZoneEvents = require(Data:WaitForChild("ZoneEvents")) :: any
local SoundLibrary = require(script.Parent:WaitForChild("SoundLibrary")) :: any

local player = Players.LocalPlayer

local PROMPT_NAME = "ActivityPrompt"
local GLOW_TIME = 0.45
local SLIDE_EXIT_SPEED = 30

local ActivityController = {}

local registry: { [string]: any } = {}
local blessedAt = "" -- the game that gave today's one blessing ("" = none yet)
local chestsOpened: { [string]: boolean } = {} -- world chests opened today, by ChestKey
local songUntil: { [string]: number } = {} -- Echo: os.clock() until which a song of yours is live
local singingUntil: { [string]: number } = {} -- Echo: os.clock() until which the frogs are still singing it
local doneDay = -1 -- the UTC day of the state below
local setLid: (BasePart, boolean) -> () -- defined with the chests below
local launched: { [BasePart]: number } = {} -- pad -> the swell index that already threw you
local sliding = false
local hinted: { [string]: boolean } = {} -- HintText shown this session
local launchedOnce: { [string]: boolean } = {} -- Launcher DoneText shown this session

local function defs(): { [string]: any }
	return if type(ZoneEvents.Activities) == "table" then ZoneEvents.Activities else {}
end

local function tagName(): string
	local s = ZoneEvents.ActivitySettings
	return if type(s) == "table" and type(s.Tag) == "string" then s.Tag else "MiniGame"
end

local function idAttribute(): string
	local s = ZoneEvents.ActivitySettings
	return if type(s) == "table" and type(s.IdAttribute) == "string" then s.IdAttribute else "GameId"
end

local function gameId(root: Instance): string?
	local id = root:GetAttribute(idAttribute())
	return if type(id) == "string" then id else nil
end

-- The game's points live beside the Root part, in its folder (ActivityService sets their Role attributes).
local function scopeOf(root: Instance): Instance
	local parent = root.Parent
	if root:IsA("BasePart") and parent and (parent:IsA("Folder") or parent:IsA("Model")) then
		return parent
	end
	return root
end

local function message(text: string)
	local ui = registry.UIController
	local toasts = ui and ui.Toasts
	if toasts and type(toasts.Message) == "function" then
		toasts:Message(text)
	end
end

-- The small caption (Toasts:Hint) for a game's first visit this session.
local function hint(text: string)
	local ui = registry.UIController
	local toasts = ui and ui.Toasts
	if toasts and type(toasts.Hint) == "function" then
		toasts:Hint(text)
	else
		message(text)
	end
end

local function doneText(def: { [string]: any })
	if type(def.DoneText) == "string" then
		message(def.DoneText)
	end
end

-- Sounds -------------------------------------------------------------------------------------------------------------

local function sfxGroup(): SoundGroup?
	local group = SoundService:FindFirstChild("FrontierSfx")
	return if group and group:IsA("SoundGroup") then group else nil
end

-- A one-shot of SoundLibrary.Sfx[name] at `at` (a part, an attachment, a position or nil = 2D) with a fixed pitch.
local function playSound(name: any, at: any, pitch: number?, volumeScale: number?)
	if type(name) ~= "string" then
		return
	end
	local entry = SoundLibrary.Sfx and SoundLibrary.Sfx[name]
	if type(entry) ~= "table" or type(entry.Ids) ~= "table" or #entry.Ids == 0 then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = entry.Ids[math.random(1, #entry.Ids)]
	sound.Volume = (entry.Volume or 0.5) * (volumeScale or 1)
	sound.PlaybackSpeed = pitch or (if entry.Pitch then entry.Pitch[1] else 1)
	sound.SoundGroup = sfxGroup()
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = entry.MaxDistance or 120
	if entry.Region then
		sound.PlaybackRegionsEnabled = true
		sound.PlaybackRegion = NumberRange.new(entry.Region[1], entry.Region[2])
	end
	local holder: Instance? = nil
	if typeof(at) == "Vector3" then
		local attachment = Instance.new("Attachment")
		attachment.WorldPosition = at
		attachment.Parent = workspace.Terrain
		holder = attachment
		sound.Parent = attachment
	elseif typeof(at) == "Instance" and (at:IsA("BasePart") or at:IsA("Attachment")) then
		sound.Parent = at
	else
		sound.Parent = SoundService
	end
	sound.Ended:Connect(function()
		sound:Destroy()
		if holder then
			holder:Destroy()
		end
	end)
	sound:Play()
	task.delay(10, function()
		if sound.Parent then
			sound:Destroy()
		end
		if holder and holder.Parent then
			holder:Destroy()
		end
	end)
end

-- Glow ---------------------------------------------------------------------------------------------------------------

-- H's points are invisible markers: light and outline the visible prop at the marker instead (cached per marker).
local propOf: { [BasePart]: Instance } = {}

local function visibleProp(marker: BasePart): Instance
	local cached = propOf[marker]
	if cached and cached.Parent ~= nil then
		return cached
	end
	local found: Instance = marker
	if marker.Transparency >= 0.95 then
		local scope = marker.Parent
		local best = 8 -- studs
		if scope then
			for _, child in scope:GetDescendants() do
				if child:IsA("BasePart") and child ~= marker and child.Transparency < 0.95
					and child:GetAttribute("Role") == nil then
					local d = (child.Position - marker.Position).Magnitude
					if d < best then
						best = d
						-- The whole prop: its top Model inside the game folder, else the part.
						local model = child:FindFirstAncestorWhichIsA("Model")
						found = if model and model:IsDescendantOf(scope) then model else child
					end
				end
			end
		end
	end
	propOf[marker] = found
	return found
end

local function glow(target: Instance?, color: Color3, seconds: number?)
	local part = if target and target:IsA("Attachment") then target.Parent else target
	if not part or not part:IsA("BasePart") then
		return
	end
	local adornee = visibleProp(part)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 12
	light.Brightness = 3
	light.Parent = part
	local highlight = Instance.new("Highlight")
	highlight.FillColor = color
	highlight.OutlineColor = color
	highlight.FillTransparency = 0.6
	highlight.OutlineTransparency = 0.2
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = adornee
	highlight.Parent = part
	local time = seconds or GLOW_TIME
	TweenService:Create(light, TweenInfo.new(time), { Brightness = 0 }):Play()
	TweenService:Create(highlight, TweenInfo.new(time), { FillTransparency = 1, OutlineTransparency = 1 }):Play()
	task.delay(time + 0.05, function()
		light:Destroy()
		highlight:Destroy()
	end)
end

-- The game's note sound, or SoundFallback while that library entry is still empty (NoteFrog).
local function soundOf(def: { [string]: any }): any
	local entry = SoundLibrary.Sfx and type(def.Sound) == "string" and SoundLibrary.Sfx[def.Sound]
	if type(entry) == "table" and type(entry.Ids) == "table" and #entry.Ids > 0 then
		return def.Sound
	end
	return def.SoundFallback
end

local function colorOf(def: { [string]: any }): Color3
	return if typeof(def.Color) == "Color3" then def.Color else Color3.fromRGB(255, 226, 140)
end

local function pitchOf(def: { [string]: any }, note: number): number
	local pitches = def.Pitches
	if type(pitches) == "table" and type(pitches[note]) == "number" then
		return pitches[note]
	end
	return 2 ^ ((note - 1) * 2 / 12) -- whole tones up from 1
end

-- World chests: the opened look is this player's only. A prop with a part named "Lid" swings it open around the
-- lid's back edge (its local +Z side); without a Lid only the prompt goes.
local lidHome: { [BasePart]: CFrame } = {}

setLid = function(marker: BasePart, open: boolean)
	local prop = visibleProp(marker)
	local lid = if prop ~= marker then prop:FindFirstChild("Lid", true) else nil
	if not lid or not lid:IsA("BasePart") then
		return
	end
	local home = lidHome[lid]
	if open and not home then
		lidHome[lid] = lid.CFrame
		local half = lid.Size / 2
		local hinge = lid.CFrame * CFrame.new(0, -half.Y, half.Z)
		local goal = hinge * CFrame.Angles(math.rad(-100), 0, 0) * hinge:ToObjectSpace(lid.CFrame)
		TweenService:Create(lid, TweenInfo.new(0.4, Enum.EasingStyle.Back), { CFrame = goal }):Play()
	elseif not open and home then
		lidHome[lid] = nil
		lid.CFrame = home
	end
end

-- Prompts ------------------------------------------------------------------------------------------------------------

local function refreshPrompt(prompt: ProximityPrompt)
	local id = prompt:GetAttribute("ActivityId")
	local def = if type(id) == "string" then defs()[id] else nil
	if type(def) ~= "table" then
		return
	end
	if def.Kind == "Sequence" and def.Order == "Echo" then
		local now = os.clock()
		local live = (songUntil[id] or 0) > now
		-- While the frogs sing, a press would do nothing: the prompts are off until the song ends.
		prompt.Enabled = (singingUntil[id] or 0) <= now
		prompt.ActionText = if live then tostring(def.Prompt or "Sing") else tostring(def.StartPrompt or "Listen")
	elseif def.Kind == "Offering" then
		prompt.Enabled = blessedAt == "" -- one blessing a day in all
	elseif def.Kind == "Chest" then
		local key = prompt.Parent and prompt.Parent:GetAttribute("ChestKey")
		local opened = type(key) == "string" and chestsOpened[key] == true
		prompt.Enabled = not opened
		local marker = prompt.Parent
		if marker and marker:IsA("BasePart") then
			setLid(marker, opened)
		end
	end
end

local function refreshPrompts(onlyId: string?)
	for _, root in CollectionService:GetTagged(tagName()) do
		if onlyId == nil or gameId(root) == onlyId then
			for _, child in scopeOf(root):GetDescendants() do
				if child.Name == PROMPT_NAME and child:IsA("ProximityPrompt") then
					refreshPrompt(child)
				end
			end
		end
	end
end

-- Slide --------------------------------------------------------------------------------------------------------------

local function slide(points: { Vector3 }, speed: number, onDone: (() -> ())?)
	if sliding or #points < 2 then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") or humanoid.Health <= 0 then
		return
	end
	sliding = true
	humanoid.PlatformStand = true
	local height = humanoid.HipHeight + root.Size.Y / 2
	local segment = 1
	local along = 0
	local finished = false
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt)
		if finished then
			return
		end
		if humanoid.Health <= 0 or root.Parent == nil then
			finished = true
			connection:Disconnect()
			sliding = false
			return
		end
		along += speed * dt
		while segment < #points and along >= (points[segment + 1] - points[segment]).Magnitude do
			along -= (points[segment + 1] - points[segment]).Magnitude
			segment += 1
		end
		if segment >= #points then
			finished = true
			connection:Disconnect()
			local last = points[#points]
			local dir = (points[#points] - points[#points - 1])
			local flat = Vector3.new(dir.X, 0, dir.Z)
			local look = if flat.Magnitude > 1e-3 then flat.Unit else root.CFrame.LookVector
			root.CFrame = CFrame.lookAt(last + Vector3.new(0, height, 0), last + Vector3.new(0, height, 0) + look)
			humanoid.PlatformStand = false
			root.AssemblyLinearVelocity = look * SLIDE_EXIT_SPEED
			sliding = false
			if onDone then
				onDone()
			end
			return
		end
		local a, b = points[segment], points[segment + 1]
		local dir = b - a
		local position = a + dir.Unit * along + Vector3.new(0, height, 0)
		-- Moved by something else (a teleport, a server correction): stop sliding, never drag them back.
		if (root.Position - position).Magnitude > 15 + speed * dt then
			finished = true
			connection:Disconnect()
			humanoid.PlatformStand = false
			sliding = false
			return
		end
		local flat = Vector3.new(dir.X, 0, dir.Z)
		local look = if flat.Magnitude > 1e-3 then flat.Unit else root.CFrame.LookVector
		root.CFrame = CFrame.lookAt(position, position + look)
		root.AssemblyLinearVelocity = dir.Unit * speed
	end)
end

-- Launcher pads ------------------------------------------------------------------------------------------------------

type PadInfo = { Id: string?, Def: { [string]: any }, Bubble: BasePart? }
local pads: { [BasePart]: PadInfo } = {}

local function watchRoot(root: Instance)
	local id = gameId(root)
	local def = if id then defs()[id] else nil
	if type(def) ~= "table" or def.Kind ~= "Launcher" then
		return
	end
	for _, child in scopeOf(root):GetDescendants() do
		if child:IsA("BasePart") and child:GetAttribute("Role") == "Pad" and not pads[child] then
			local bubble = Instance.new("Part")
			bubble.Name = "ActivityBubble"
			bubble.Shape = Enum.PartType.Ball
			bubble.Anchored = true
			bubble.CanCollide = false
			bubble.CanQuery = false
			bubble.CanTouch = false
			bubble.CastShadow = false
			bubble.Material = Enum.Material.Glass
			bubble.Color = colorOf(def)
			bubble.Transparency = 1
			bubble.Size = Vector3.one
			bubble.Parent = workspace.Terrain
			pads[child] = { Id = id, Def = def, Bubble = bubble }
		end
	end
end

local function padPhase(pad: BasePart, def: { [string]: any }): (boolean, number, number)
	local period = tonumber(def.Period) or 4
	local swell = tonumber(def.Swell) or 1.2
	local offset = tonumber(pad:GetAttribute("Offset")) or 0
	local t = workspace:GetServerTimeNow() + offset
	local index = math.floor(t / period)
	local into = t - index * period
	local swelling = into >= period - swell
	local amount = if swelling then (into - (period - swell)) / swell else 0
	return swelling, amount, index
end

-- A marker pad has attribute Size = its radius (H); a visible pad uses its own footprint.
local function padRadius(pad: BasePart): number
	local size = tonumber(pad:GetAttribute("Size"))
	return if size then size else math.max(pad.Size.X, pad.Size.Z) / 2
end

local function standingOn(pad: BasePart, root: BasePart): boolean
	local radius = tonumber(pad:GetAttribute("Size"))
	if radius then
		local offset = root.Position - pad.Position
		local flat = Vector3.new(offset.X, 0, offset.Z).Magnitude
		return flat <= radius + 0.5 and offset.Y >= -2 and offset.Y <= 8
	end
	local localPos = pad.CFrame:PointToObjectSpace(root.Position)
	local half = pad.Size / 2
	return math.abs(localPos.X) <= half.X + 0.5 and math.abs(localPos.Z) <= half.Z + 0.5
		and localPos.Y >= half.Y - 1 and localPos.Y <= half.Y + 6
end

local function stepPads()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	for pad, info in pads do
		if pad.Parent == nil then
			if info.Bubble then
				info.Bubble:Destroy()
			end
			pads[pad] = nil
			continue
		end
		local near = root and root:IsA("BasePart") and (root.Position - pad.Position).Magnitude < 150
		local bubble = info.Bubble
		if not near then
			if bubble and bubble.Transparency < 1 then
				bubble.Transparency = 1
			end
			continue
		end
		local swelling, amount, index = padPhase(pad, info.Def)
		if bubble then
			local width = padRadius(pad) * 2
			local size = if swelling then width * (0.3 + 0.7 * amount) else 0.1
			bubble.Size = Vector3.one * size
			bubble.CFrame = pad.CFrame * CFrame.new(0, pad.Size.Y / 2 + size * 0.3, 0)
			bubble.Transparency = if swelling then 0.55 else 1
		end
		if swelling and amount > 0.5 and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0
			and not sliding and launched[pad] ~= index and standingOn(pad, root)
			and (character :: Model):GetAttribute("Mounted") == nil then -- springs don't throw riders
			launched[pad] = index
			local power = tonumber(pad:GetAttribute("Power")) or tonumber(info.Def.Power) or 90 -- per pad: Cap Steps
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X, power, v.Z)
			humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
			playSound(info.Def.Sound, pad, 1 + math.random() * 0.2)
			local id = info.Id
			if id and not launchedOnce[id] then
				launchedOnce[id] = true
				doneText(info.Def)
			end
		end
	end
end

-- Defend bar -----------------------------------------------------------------------------------------------------------

local defendGui: ScreenGui? = nil
local defendLabel: TextLabel? = nil
local defendFill: Frame? = nil

local function ensureDefendGui()
	if defendGui then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "ActivityHud"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Enabled = false
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0.24, 0)
	frame.Size = UDim2.fromOffset(300, 54)
	frame.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
	frame.BorderSizePixel = 0
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(10, 4)
	label.Size = UDim2.new(1, -20, 0, 24)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextColor3 = Color3.fromRGB(240, 232, 210)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = frame
	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(10, 32)
	back.Size = UDim2.new(1, -20, 0, 12)
	back.BackgroundColor3 = Color3.fromRGB(50, 52, 60)
	back.BorderSizePixel = 0
	back.Parent = frame
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(214, 150, 60)
	fill.BorderSizePixel = 0
	fill.Parent = back
	gui.Parent = player:WaitForChild("PlayerGui")
	defendGui, defendLabel, defendFill = gui, label, fill
end

local function stepDefend()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local shown = false
	if root and root:IsA("BasePart") then
		for _, activityRoot in CollectionService:GetTagged(tagName()) do
			if activityRoot:GetAttribute("State") == "Running" and activityRoot:GetAttribute("Integrity") ~= nil then
				local id = gameId(activityRoot)
				local def = if id then defs()[id] else nil
				if type(def) == "table" and def.Kind == "Defend" then
					local center: Vector3? = nil
					for _, child in scopeOf(activityRoot):GetDescendants() do
						if child:GetAttribute("Role") == "Door" and child:IsA("BasePart") then
							center = child.Position
							break
						end
					end
					local radius = (tonumber(def.Radius) or tonumber(activityRoot:GetAttribute("Radius")) or 40) + 20
					if center and (root.Position - center).Magnitude <= radius then
						ensureDefendGui()
						local endsAt = tonumber(activityRoot:GetAttribute("EndsAt")) or 0
						local left = math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow()))
						local integrity = tonumber(activityRoot:GetAttribute("Integrity")) or 0
						local max = tonumber(activityRoot:GetAttribute("IntegrityMax")) or 100
						if defendLabel and defendFill then
							defendLabel.Text = ("%s  -  hold %d:%02d"):format(tostring(def.Name or ""), left // 60, left % 60)
							defendFill.Size = UDim2.fromScale(math.clamp(integrity / math.max(1, max), 0, 1), 1)
						end
						shown = true
						break
					end
				end
			end
		end
	end
	if defendGui then
		defendGui.Enabled = shown
	end
end

-- First-visit captions: entering a working game's Radius (from its Root) shows its HintText once a session.
local function stepHints()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	for _, gameRoot in CollectionService:GetTagged(tagName()) do
		local id = gameId(gameRoot)
		if id and not hinted[id] and gameRoot:GetAttribute("ActivityOn") == true and gameRoot:IsA("BasePart") then
			local def = defs()[id]
			local radius = tonumber(gameRoot:GetAttribute("Radius"))
			if type(def) == "table" and type(def.HintText) == "string" and radius then
				if (root.Position - gameRoot.Position).Magnitude <= radius then
					hinted[id] = true
					-- The day's one blessing is used: say so kindly instead of inviting.
					if def.Kind == "Offering" and blessedAt ~= "" then
						local first = defs()[blessedAt]
						local where = if type(first) == "table" and type(first.Name) == "string" then first.Name else "a spring"
						hint(if blessedAt == id
							then "You've had today's blessing here. Come back tomorrow."
							else ("You've had today's blessing at the %s. Come back tomorrow!"):format(where))
					else
						hint(def.HintText)
					end
				end
			end
		end
	end
end

-- Events -------------------------------------------------------------------------------------------------------------

local function onActivity(payload: { [string]: any })
	local event = payload.Event
	local id = payload.Id
	local def = if type(id) == "string" then defs()[id] else nil
	if type(def) ~= "table" then
		return
	end
	if event == "Note" then
		local note = tonumber(payload.Note) or 1
		local at = payload.Part or payload.Position
		if at then -- never 2D: a far note must not sound next to you
			playSound(soundOf(def), at, pitchOf(def, note))
		end
		glow(payload.Part, colorOf(def))
		-- Your own right note keeps the song alive on the server: keep "Sing" up as long.
		if payload.By == player.UserId and (songUntil[id] or 0) > os.clock() then
			local timeout = if type(ZoneEvents.ActivitySettings) == "table"
				then tonumber(ZoneEvents.ActivitySettings.SongTimeout)
				else nil
			songUntil[id] = os.clock() + (timeout or 30)
			task.delay((timeout or 30) + 0.1, function()
				refreshPrompts(id)
			end)
		end
	elseif event == "Song" then
		local notes, parts = payload.Notes, payload.Parts
		local gap = tonumber(payload.Gap) or 0.7
		local timeout = tonumber(payload.Timeout) or 30
		if type(notes) ~= "table" or type(parts) ~= "table" then
			return
		end
		local now = os.clock()
		singingUntil[id] = now + gap * #notes
		songUntil[id] = now + gap * #notes + timeout
		refreshPrompts(id)
		task.delay(gap * #notes + 0.05, function()
			refreshPrompts(id)
		end)
		task.spawn(function()
			for i, note in notes do
				playSound(soundOf(def), parts[i], pitchOf(def, note))
				glow(parts[i], colorOf(def), gap * 0.8)
				task.wait(gap)
			end
		end)
		task.delay(gap * #notes + timeout + 0.1, function()
			refreshPrompts(id)
		end)
	elseif event == "Wrong" then
		songUntil[id] = nil
		singingUntil[id] = nil
		refreshPrompts(id)
		playSound(def.WrongSound, nil, nil, 0.8)
		if type(def.WrongText) == "string" then
			message(def.WrongText)
		end
	elseif event == "Solved" then
		songUntil[id] = nil
		refreshPrompts(id)
		local root = nil
		for _, r in CollectionService:GetTagged(tagName()) do
			if gameId(r) == id then
				root = r
				break
			end
		end
		local at = payload.Chest or payload.Position or root
		playSound(def.SolvedSound or "QuestComplete", if payload.By == player.UserId then nil else at)
		if payload.By == player.UserId then
			doneText(def)
		end
		if payload.Chest then
			glow(payload.Chest, colorOf(def), 2)
		end
		if root then
			for _, child in scopeOf(root):GetDescendants() do
				if child:GetAttribute("Role") == "Piece" then
					glow(child, colorOf(def), 1.2)
				end
			end
		end
	elseif event == "Opened" then
		playSound(def.Sound or "Loot", payload.Part or payload.Position)
		if typeof(payload.Part) == "Instance" and payload.Part:IsA("BasePart") then
			glow(payload.Part, colorOf(def), 0.8)
		end
	elseif event == "Blessed" then
		playSound(def.Sound or "Loot", payload.Part or payload.Position)
		doneText(def)
		local character = player.Character
		local head = character and character:FindFirstChild("Head")
		if head then
			glow(head, colorOf(def), 1.5)
		end
	elseif event == "Slide" then
		local points = payload.Points
		if type(points) == "table" then
			slide(points, tonumber(payload.Speed) or 60, function()
				doneText(def)
			end)
		end
	elseif event == "Beacon" then
		local at = payload.Part or payload.Position
		if at then -- the fire's own sound is local; the horn below is for the whole zone
			playSound(def.Sound, at)
		end
		local delay = tonumber(payload.HornDelay) or 4
		task.delay(delay, function()
			-- The answer comes from far away: 2D, a little quiet, so it reaches the whole zone.
			playSound(def.HornSound or "Horn", nil, nil, 0.8)
			if type(def.HornText) == "string" then
				message(def.HornText)
			end
		end)
	elseif event == "Defend" or event == "Escort" then
		-- Phase texts from the data: StartText, SmelledText, WonText, LostText.
		local text = def[tostring(payload.Phase) .. "Text"]
		if type(text) == "string" then
			message(text)
		end
	end
end

-- Lifecycle ----------------------------------------------------------------------------------------------------------

function ActivityController:Init(reg: { [string]: any })
	registry = reg
end

-- Today's used rewards: the server's player attributes ActivityDay and ActivityDone ("id1,id2").
local function splitSet(value: any): { [string]: boolean }
	local set: { [string]: boolean } = {}
	if type(value) == "string" then
		for key in string.gmatch(value, "[^,]+") do
			set[key] = true
		end
	end
	return set
end

-- Today's state from the server's player attributes: ActivityDay, ActivityDone, ActivityBless, ActivityChests.
local function readDone()
	doneDay = tonumber(player:GetAttribute("ActivityDay")) or -1
	chestsOpened = splitSet(player:GetAttribute("ActivityChests"))
	local bless = player:GetAttribute("ActivityBless")
	blessedAt = if type(bless) == "string" then bless else ""
	refreshPrompts(nil)
end

-- After UTC midnight yesterday's rewards are free again, even before the server says so.
local function checkDay()
	if doneDay >= 0 and math.floor(workspace:GetServerTimeNow() / 86400) > doneDay then
		doneDay = math.floor(workspace:GetServerTimeNow() / 86400)
		chestsOpened = {}
		blessedAt = ""
		refreshPrompts(nil)
	end
end

function ActivityController:Start()
	if type(ZoneEvents.Activities) ~= "table" then
		return
	end
	player:GetAttributeChangedSignal("ActivityDone"):Connect(readDone)
	player:GetAttributeChangedSignal("ActivityDay"):Connect(readDone)
	player:GetAttributeChangedSignal("ActivityBless"):Connect(readDone)
	player:GetAttributeChangedSignal("ActivityChests"):Connect(readDone)
	readDone()
	Net.listen("Notify", function(kind, payload)
		if kind == "Activity" and typeof(payload) == "table" then
			onActivity(payload)
		end
	end)
	local tag = tagName()
	for _, root in CollectionService:GetTagged(tag) do
		watchRoot(root)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(root)
		task.defer(watchRoot, root)
	end)
	-- Prompts arrive with streaming: apply the local rules to each.
	workspace.DescendantAdded:Connect(function(child)
		if child.Name == PROMPT_NAME and child:IsA("ProximityPrompt") then
			task.defer(refreshPrompt, child)
		elseif child:IsA("BasePart") and child:GetAttribute("Role") == "Pad" then
			-- A pad streamed in after its Root: watch the Root beside it.
			local root = child.Parent and child.Parent:FindFirstChild("Root")
			if root and CollectionService:HasTag(root, tag) then
				task.defer(watchRoot, root)
			end
		end
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		if next(pads) ~= nil then
			stepPads()
		end
		accumulator += dt
		if accumulator >= 0.25 then
			accumulator = 0
			stepDefend()
			stepHints()
			checkDay()
		end
	end)
end

return ActivityController

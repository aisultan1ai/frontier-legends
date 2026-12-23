-- The world's small talk (Plan 1.0; words and settings in Data/Lines, display rules in E's "How the world lines
-- appear"): speech bubbles over NPCs and tavern patrons (Rumors, Moments), and short caption scenes in the lower third.
-- No line text lives here. Both step back for everything else: no bubble in a fight, over an open panel or during a
-- scene; a scene waits for the fight to end and is dropped if that takes too long. The player can always move.
--
-- Once per profile, as far as the client can know: the dungeon scenes need Dungeon[id].Clears == 0, the world boss
-- scenes need WorldBosses[id].Kills == 0, and each scene plays once per session.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Lines = require(Data:WaitForChild("Lines")) :: any
local Places = require(Data:WaitForChild("Places")) :: any
local WorldBosses = require(Data:WaitForChild("WorldBosses")) :: any
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local NpcMarkers = require(script.Parent:WaitForChild("NpcMarkers"))
local QuestInfo = require(script.Parent:WaitForChild("QuestInfo"))

local player = Players.LocalPlayer
local SETTINGS = Lines.Settings

local NPC_TAG = "NPC"
local CHECK_INTERVAL = 0.4
local FADE = 0.25
local SCENE_PATIENCE = 30 -- seconds a scene waits for a quiet moment before it is dropped
local BUBBLE_WIDTH = 252 -- 60 characters fit in two lines
local BUBBLE_TEXT = 14
local ABOVE_MARKER = 46 -- pixels: the bubble sits over the name marker, never on it

local WorldLines = {}
WorldLines.__index = WorldLines

-- opts: Touch, IsBusy() -> boolean (a panel, a dialog or a full-screen page is open), Toast(text)
function WorldLines.new(gui: ScreenGui, registry, opts: { [string]: any })
	local self = setmetatable({}, WorldLines)
	self.State = registry.StateController
	self._busy = opts.IsBusy
	self._toast = opts.Toast
	self._lastFight = -math.huge
	self._nextBubble = 0
	self._speakerReady = {} :: { [Instance]: number }
	self._lastLine = {} :: { [string]: string }
	self._bubble = nil :: any
	self._scene = nil :: any
	self._seen = {} :: { [string]: boolean }
	self._bossUp = {} :: { [string]: boolean }
	self._qualified = {} :: { [string]: boolean }

	self:_buildBubble(gui)
	self:_buildBar(gui, opts.Touch == true)

	Net.listen("Effect", function(kind, payload)
		self:_onEffect(kind, payload)
	end)
	Net.listen("Notify", function(kind, payload)
		self:_onNotify(kind, payload)
	end)
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			self:_update()
		end
	end)
	task.spawn(function()
		self:_arrive()
	end)
	return self
end

-- State ------------------------------------------------------------------------------------------------------------

function WorldLines:_alive(): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

function WorldLines:_quiet(): boolean
	return os.clock() - self._lastFight >= SETTINGS.CombatQuiet
end

function WorldLines:_onEffect(kind: any, payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	if
		(kind == "Hit" and payload.AttackerId == player.UserId)
		or (kind == "PlayerHit" and payload.Character ~= nil and payload.Character == player.Character)
	then
		self._lastFight = os.clock()
	elseif kind == "BossDefeated" and Places.Current() == "Dungeon" then
		local id = self:_dungeonId()
		if self:_firstRun(id) then
			self:_trigger("DungeonBossFirst", "Dungeon", id)
		end
	end
end

function WorldLines:_onNotify(kind: any, payload: any)
	if typeof(payload) ~= "table" or typeof(payload.BossId) ~= "string" then
		return
	end
	local id = payload.BossId
	if kind == "BossParticipation" then
		self._qualified[id] = payload.Qualified == true
	elseif kind == "WorldBoss" then
		local event = payload.Event
		if event == "Awake" then
			self._bossUp[id] = true
			if self:_firstKill(id) then
				self:_trigger("WorldBossFirstWake", "Boss", id, payload.Remote == true)
			end
		elseif event == "Defeated" or event == "Fled" or event == "Reset" or event == "Ended" then
			self._bossUp[id] = nil
			if event == "Defeated" and self._qualified[id] and self:_firstKill(id) then
				self:_trigger("WorldBossFirstKill", "Boss", id)
			end
			self._qualified[id] = nil
		end
	end
end

function WorldLines:_dungeonId(): string?
	local place = Places.Get(Places.CurrentKey())
	return if place then place.DungeonId else nil
end

-- The profile has never cleared this dungeon.
function WorldLines:_firstRun(id: string?): boolean
	local records = self.State:Get("Dungeon")
	local record = if id and typeof(records) == "table" then records[id] else nil
	return id ~= nil and (typeof(record) ~= "table" or (tonumber(record.Clears) or 0) == 0)
end

-- The profile may meet this boss (its unlock quest is done) and has never beaten it.
function WorldLines:_firstKill(id: string): boolean
	local records = self.State:Get("WorldBosses")
	local record = if typeof(records) == "table" then records[id] else nil
	local config = WorldBosses[id]
	local unlock = if typeof(config) == "table" then config.UnlockQuest else nil
	return (typeof(record) ~= "table" or (tonumber(record.Kills) or 0) == 0)
		and (unlock == nil or QuestInfo.isCompleted(self.State.Data, unlock))
end

function WorldLines:_arrive()
	if Places.Current() ~= "Dungeon" then
		return
	end
	self.State:WaitForData()
	while player:GetAttribute("ClientReady") ~= true do
		player:GetAttributeChangedSignal("ClientReady"):Wait()
	end
	task.wait(4) -- the arrival title first
	local id = self:_dungeonId()
	if self:_firstRun(id) then
		self:_trigger("DungeonFirstRun", "Dungeon", id)
	end
end

-- Bubbles ----------------------------------------------------------------------------------------------------------

function WorldLines:_buildBubble(gui: ScreenGui)
	-- In PlayerGui with an Adornee, so a tap reaches it.
	local board = Theme.create("BillboardGui", {
		Name = "SpeechBubble",
		Size = UDim2.fromOffset(BUBBLE_WIDTH + 10, 2 * (ABOVE_MARKER + 70)),
		LightInfluence = 0,
		AlwaysOnTop = true,
		ResetOnSpawn = false,
		Active = true,
		Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local panel = Theme.create("TextButton", {
		Name = "Bubble",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.5, -ABOVE_MARKER),
		BackgroundColor3 = Theme.Color.Panel,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = false,
		Text = "",
		ZIndex = 2,
		Parent = board,
	})
	Theme.create("UICorner", { CornerRadius = UDim.new(0, 6), Parent = panel })
	local stroke = Theme.stroke(panel, Theme.Color.GoldDim, 0.2, 1)
	local tail = Theme.create("Frame", {
		Name = "Tail",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -ABOVE_MARKER),
		Size = UDim2.fromOffset(9, 9),
		Rotation = 45,
		BackgroundColor3 = Theme.Color.Panel,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = board,
	})
	local label = Theme.label({
		Name = "Text",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		TextSize = BUBBLE_TEXT,
		TextWrapped = true,
		ZIndex = 3,
		Parent = panel,
	})
	panel.Activated:Connect(function()
		self:_hideBubble()
	end)
	self.Bubble = { Gui = board, Panel = panel, Stroke = stroke, Tail = tail, Label = label }
	task.defer(function()
		board.Parent = gui.Parent or player:WaitForChild("PlayerGui")
	end)
end

local function alpha(bubble: any, value: number, time: number)
	Theme.tween(bubble.Panel, time, { BackgroundTransparency = value })
	Theme.tween(bubble.Tail, time, { BackgroundTransparency = value })
	Theme.tween(bubble.Label, time, { TextTransparency = value })
	Theme.tween(bubble.Stroke, time, { Transparency = math.max(0.2, value) })
end

function WorldLines:_showBubble(speaker: Instance, part: BasePart, words: string)
	local bubble = self.Bubble
	bubble.Gui.Adornee = part
	bubble.Gui.StudsOffsetWorldSpace = Vector3.new(0, NpcMarkers.topOffset(speaker, part) + 1.6, 0)
	local bounds = TextService:GetTextSize(words, BUBBLE_TEXT, Theme.Font.Text, Vector2.new(BUBBLE_WIDTH - 22, 200))
	bubble.Label.Text = words
	bubble.Label.Size = UDim2.fromOffset(bounds.X + 4, bounds.Y + 2)
	bubble.Panel.Size = UDim2.fromOffset(bounds.X + 26, bounds.Y + 16)
	alpha(bubble, 1, 0)
	bubble.Gui.Enabled = true
	alpha(bubble, 0, FADE)
	self._bubble = { Speaker = speaker, Part = part, EndsAt = os.clock() + SETTINGS.BubbleSeconds }
end

function WorldLines:_hideBubble(instant: boolean?)
	local current = self._bubble
	if not current then
		return
	end
	self._bubble = nil
	local now = os.clock()
	self._nextBubble = now + SETTINGS.BubbleGap
	self._speakerReady[current.Speaker] = now + SETTINGS.BubbleCooldown
	alpha(self.Bubble, 1, if instant then 0 else FADE)
	task.delay(if instant then 0 else FADE, function()
		if not self._bubble then
			self.Bubble.Gui.Enabled = false
		end
	end)
end

function WorldLines:_applies(row: any, who: string): boolean
	if row.Who ~= who then
		return false
	end
	local data = self.State.Data
	local stage = if row.Stage then Lines.Stages[row.Stage] else nil
	local after = row.After or (stage and stage.After)
	local before = row.Before or (stage and stage.Before)
	return (after == nil or QuestInfo.isCompleted(data, after))
		and (before == nil or not QuestInfo.isCompleted(data, before))
		and (row.Active == nil or QuestInfo.isActive(data, row.Active))
		and (row.BossUp == nil or self._bossUp[row.BossUp] == true)
end

-- A random fitting line, never the speaker's last one while there is another.
function WorldLines:_line(who: string): string?
	local fitting, others = {}, {}
	for _, list in { Lines.Moments, Lines.Rumors } do
		for _, row in list do
			if self:_applies(row, who) then
				table.insert(fitting, row.Text)
				if row.Text ~= self._lastLine[who] then
					table.insert(others, row.Text)
				end
			end
		end
	end
	local pool = if #others > 0 then others else fitting
	return if #pool > 0 then pool[math.random(#pool)] else nil
end

function WorldLines:_speak(root: BasePart)
	local now = os.clock()
	local found = {}
	local function consider(inst: Instance, who: any)
		if typeof(who) ~= "string" or (self._speakerReady[inst] or 0) > now then
			return
		end
		local part = NpcMarkers.adorneeOf(inst)
		local distance = if part then (part.Position - root.Position).Magnitude else math.huge
		if part and distance <= SETTINGS.BubbleRange then
			table.insert(found, { Inst = inst, Part = part, Who = who, Distance = distance })
		end
	end
	for _, inst in CollectionService:GetTagged(NPC_TAG) do
		consider(inst, inst:GetAttribute("NpcId"))
	end
	for _, inst in CollectionService:GetTagged(SETTINGS.PatronTag) do
		consider(inst, Lines.PATRON)
	end
	table.sort(found, function(a, b)
		return a.Distance < b.Distance
	end)
	for _, speaker in found do
		local words = self:_line(speaker.Who)
		if words then
			self._lastLine[speaker.Who] = words
			self:_showBubble(speaker.Inst, speaker.Part, words)
			return
		end
	end
end

function WorldLines:_update()
	local root = self:_alive()
	local free = root ~= nil and self:_quiet() and not self._busy()
	if self._scene then
		self:_updateScene(root ~= nil, free)
	end
	local bubble = self._bubble
	if bubble then
		local far = root ~= nil and (bubble.Part.Position - root.Position).Magnitude > SETTINGS.BubbleRange * 1.6
		if not free or self._scene then
			self:_hideBubble(true)
		elseif os.clock() >= bubble.EndsAt or far or not bubble.Part:IsDescendantOf(workspace) then
			self:_hideBubble()
		end
	elseif free and not self._scene and self.State.Data and os.clock() >= self._nextBubble then
		self:_speak(root :: BasePart)
	end
end

-- Caption scenes ---------------------------------------------------------------------------------------------------

function WorldLines:_buildBar(gui: ScreenGui, touch: boolean)
	-- Phones: between the thumbstick and the touch cluster; elsewhere: over the skill bar.
	local width = if touch then 292 else 560
	local bar = Theme.create("TextButton", {
		Name = "CaptionBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = if touch then UDim2.new(0.5, -6, 1, -10) else UDim2.new(0.5, 0, 1, -78),
		Size = UDim2.fromOffset(width, if touch then 72 else 62),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = false,
		Text = "",
		Visible = false,
		ZIndex = 14,
		Parent = gui,
	})
	Theme.corner(bar)
	for _, y in { 0, 1 } do
		Theme.line({
			AnchorPoint = Vector2.new(0.5, y),
			Position = UDim2.fromScale(0.5, y),
			Size = UDim2.new(1, 0, 0, 1),
			ZIndex = 15,
			Parent = bar,
		})
	end
	local label = Theme.label({
		Name = "Caption",
		Position = UDim2.fromOffset(12, 4),
		Size = UDim2.new(1, -24, 1, -8),
		Font = Theme.Font.Title,
		TextSize = if touch then 18 else 22,
		TextWrapped = true,
		ZIndex = 15,
		Parent = bar,
	})
	local skip = Theme.button({
		Name = "Skip",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 0, -4),
		Size = UDim2.fromOffset(64, if touch then 44 else 34),
		Text = "Skip",
		TextSize = 15,
		TextColor3 = Theme.Color.Text,
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 0,
		ZIndex = 15,
		Parent = bar,
	})
	bar.Activated:Connect(function()
		self:_nextCaption()
	end)
	skip.Activated:Connect(function()
		self:_endScene()
	end)
	self.Bar = bar
	self.Caption = label
end

-- Queues every scene of this trigger that belongs to `id`. elsewhere: the boss is in another Place, so only the
-- scene's short line shows, as a toast.
function WorldLines:_trigger(trigger: string, field: string, id: string?, elsewhere: boolean?)
	for sceneId, scene in Lines.Scenes do
		if scene.Trigger == trigger and scene[field] == id and not self._seen[sceneId] then
			if elsewhere then
				if scene.Elsewhere then
					self._seen[sceneId] = true
					self._toast(scene.Elsewhere)
				end
			elseif not self._scene then
				self._seen[sceneId] = true
				self._scene = { Lines = scene.Captions, Index = 0, NextAt = 0, DropAt = os.clock() + SCENE_PATIENCE }
			end
		end
	end
end

function WorldLines:_updateScene(alive: boolean, free: boolean)
	local scene = self._scene
	local now = os.clock()
	if scene.Index == 0 then
		if free then
			self:_hideBubble(true)
			self:_nextCaption()
		elseif now >= scene.DropAt then
			self._scene = nil
		end
	elseif not alive or self._busy() then
		self:_endScene() -- never over a dialog or the death screen
	elseif now >= scene.NextAt then
		self:_nextCaption()
	end
end

function WorldLines:_nextCaption()
	local scene = self._scene
	if not scene then
		return
	end
	scene.Index += 1
	local words = scene.Lines[scene.Index]
	if not words then
		self:_endScene()
		return
	end
	scene.NextAt = os.clock() + SETTINGS.CaptionSeconds
	self.Caption.Text = words
	self.Caption.TextTransparency = 1
	self.Bar.Visible = true
	Theme.tween(self.Caption, 0.3, { TextTransparency = 0 })
end

function WorldLines:_endScene()
	self._scene = nil
	self.Bar.Visible = false
	self._nextBubble = os.clock() + SETTINGS.BubbleGap
end

return WorldLines

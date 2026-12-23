-- The Awakening (Plan 1.0): the hero stands before the old stone, light climbs its veins in the colour of the drawn
-- bloodline, and the words follow. Texts: E's opening texts, section 2, through OriginInfo.
-- Deliberately calm, and the same for every rarity: one slow light and one low note. No spinning, no near misses, no
-- countdowns, no fanfare for the rare ones, nothing to buy; the odds are one tap away on every draw page.
--
-- Pages: Intro -> Reveal (once per draw) -> Choose (more than one bloodline seen) -> Confirm -> Done, plus Odds.
-- The server rolls all three first draws at once (Origin.Pending); "Draw again" only shows the next of them, so
-- nothing is lost by a disconnect. A later draw costs a token: the same bloodline is kept by itself, another one waits
-- for Keep mine / Take new.
-- To UIController it is a menu. Open(info?), Close(), HandleDrawn(payload), Message(text), OnFinished(first: boolean).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local FullScreen = require(script.Parent:WaitForChild("FullScreen"))
local HeroStage = require(script.Parent:WaitForChild("HeroStage"))
local OriginInfo = require(script.Parent:WaitForChild("OriginInfo"))
local SoundController = require(script.Parent.Parent:WaitForChild("Controllers"):WaitForChild("SoundController"))

local COLUMN_W = 360
local COLUMN_H = 306
local BUTTON_H = 52
local BUTTON_Y = 236
local ANSWER_TIME = 5 -- seconds to wait for the server before the buttons come back
local LIGHT_UP, LIGHT_DOWN = 1.7, 0.45

local AwakeningScreen = {}
AwakeningScreen.__index = AwakeningScreen

local function hex(color: Color3): string
	return "#" .. color:ToHex()
end

-- Building blocks ----------------------------------------------------------------------------------------------

local function text(parent: Instance, y: number, height: number, props: { [string]: any }): TextLabel
	local label = Theme.label({
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, height),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		RichText = true,
		Parent = parent,
	})
	for key, value in props do
		(label :: any)[key] = value
	end
	return label
end

local function titleText(parent: Instance, y: number, value: string, size: number?): TextLabel
	return text(parent, y, (size or 38) + 8, {
		Font = Theme.Font.Title,
		TextSize = size or 38,
		TextColor3 = Theme.Color.Gold,
		Text = value,
	})
end

function AwakeningScreen:_button(
	page: Frame,
	x: number,
	width: number,
	caption: string,
	main: boolean,
	onClick: () -> ()
)
	local button, stroke = Theme.button({
		Position = UDim2.fromOffset(x, BUTTON_Y),
		Size = UDim2.fromOffset(width, BUTTON_H),
		Text = caption,
		TextColor3 = if main then Theme.Color.Emerald else Theme.Color.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = page,
	})
	local entry = { Button = button, Stroke = stroke, Main = main }
	function entry.Set(enabled: boolean, newText: string?)
		button.Active = enabled
		button.TextColor3 = if not enabled
			then Theme.Color.TextDim
			elseif main then Theme.Color.Emerald
			else Theme.Color.Text
		if newText then
			button.Text = newText
		end
	end
	button.Activated:Connect(function()
		if button.Active and not self._waiting then
			onClick()
		end
	end)
	return entry
end

-- A quiet text link with a full-size tap area.
function AwakeningScreen:_oddsLink(page: Frame, x: number)
	local link = Theme.create("TextButton", {
		Name = "Odds",
		Position = UDim2.fromOffset(x, BUTTON_Y),
		Size = UDim2.fromOffset(60, BUTTON_H),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Font = Theme.Font.Text,
		TextSize = Theme.TextSize.Caption,
		TextColor3 = Theme.Color.TextDim,
		RichText = true,
		Text = "<u>Odds</u>",
		Parent = page,
	})
	link.Activated:Connect(function()
		if not self._waiting then
			self._oddsFrom = self._page
			self:_show("Odds")
		end
	end)
	return link
end

function AwakeningScreen:_newPage(name: string): Frame
	local page = Theme.create("Frame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = self.Column,
	})
	self.Pages[name] = page
	return page
end

-- Fades labels and buttons in, one after another.
function AwakeningScreen:_fadeIn(items: { GuiObject }, step: number, delay: number)
	self._fadeToken += 1
	local token = self._fadeToken
	self._fading = items
	for index, item in items do
		local isButton = item:IsA("TextButton")
		if isButton then
			item.Visible = false
		end
		local label: any = item
		label.TextTransparency = 1
		task.delay(delay + (index - 1) * step, function()
			if self._fadeToken ~= token then
				return
			end
			if isButton and item:GetAttribute("Hidden") ~= true then
				item.Visible = true
			end
			Theme.tween(item, 0.5, { TextTransparency = 0 })
			if index == #items then
				self._fading = nil
				self:_focusPage()
			end
		end)
	end
end

-- A tap finishes the fade at once.
function AwakeningScreen:_finishFade()
	local items = self._fading
	if not items then
		return
	end
	self._fading = nil
	self._fadeToken += 1
	if self._page == "Reveal" then
		self.Stage:SetAccent(OriginInfo.accent(self._revealed))
	end
	for _, item in items do
		if item:IsA("TextButton") and item:GetAttribute("Hidden") ~= true then
			item.Visible = true
		end
		Theme.tween(item, 0.12, { TextTransparency = 0 })
	end
	self.Stage:SetLight(1, 0.25)
	self:_focusPage()
end

-- Lifecycle ----------------------------------------------------------------------------------------------------

function AwakeningScreen.new(gui: ScreenGui, registry)
	local self = setmetatable({}, AwakeningScreen)
	self.State = registry.StateController
	self.IsOpen = false
	self.OnFinished = nil :: ((boolean) -> ())?
	self.Pages = {}
	self._page = "Intro"
	self._shown = 0 -- how many of the first three draws the player has seen
	self._selected = 1 -- index into Pending
	self._waiting = nil :: string?
	self._waitToken = 0
	self._fadeToken = 0

	self.Screen = FullScreen.new(gui, {
		Name = "Awakening",
		OnClose = function()
			self:Close()
		end,
		OnLayout = function(canvas, offset, full)
			self:_layout(canvas, offset, full)
		end,
	})
	self.Backdrop = self.Screen.Backdrop
	self.Panel = self.Screen.Panel

	self.Stage = HeroStage.new({
		Parent = self.Screen.Full,
		Stone = true,
		FloorColor = FullScreen.Floor,
		Mode = "Sway",
		OnTap = function()
			self:_finishFade()
		end,
	})
	self.Column = Theme.create("Frame", {
		Name = "Column",
		Size = UDim2.fromOffset(COLUMN_W, COLUMN_H),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = self.Panel,
	})
	self.Status = Theme.label({
		Name = "Status",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 17),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.Danger,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = self.Column,
	})
	self:_buildIntro()
	self:_buildReveal()
	self:_buildChoose()
	self:_buildConfirm()
	self:_buildDone()
	self:_buildOdds()

	self.State.Changed:Connect(function(key)
		if self.IsOpen and (key == "Origin" or key == "*") then
			self:_onOrigin()
		end
	end)
	return self
end

function AwakeningScreen:_layout(canvas: Vector2, offset: Vector2, full: Vector2)
	-- Two halves: the stage takes the left, the words sit to the right of it, centred as a pair on wide screens.
	local stageW = math.min(canvas.X - COLUMN_W - 32, canvas.Y * 1.15)
	local gap = math.clamp((canvas.X - stageW - COLUMN_W) / 3, 8, 90)
	local left = math.max(0, (canvas.X - stageW - gap - COLUMN_W) / 2)
	if canvas.X < 900 then
		left = 0
	end
	self.Stage.Frame.Position = UDim2.fromOffset(offset.X + left, 0)
	self.Stage.Frame.Size = UDim2.fromOffset(stageW, full.Y)
	self.Column.Position = UDim2.fromOffset(left + stageW + gap, math.max(6, (canvas.Y - COLUMN_H) / 2))
end

function AwakeningScreen:_origin(): any
	local origin = self.State:Get("Origin")
	return if typeof(origin) == "table" then origin else { Id = "", Pending = {}, Pity = {}, Tokens = 0, Book = {} }
end

function AwakeningScreen:_pending(): { string }
	local pending = self:_origin().Pending
	return if typeof(pending) == "table" then pending else {}
end

function AwakeningScreen:_awake(): boolean
	return OriginInfo.get(self:_origin().Id) ~= nil
end

function AwakeningScreen:Open()
	if self.IsOpen then
		return
	end
	self.IsOpen = true
	self._waiting = nil
	self._finished = false
	self.Status.Text = ""
	self.Screen:Open(function()
		self.Stage:SetHero()
		self.Stage:SetAccent(Theme.Color.Gold)
		self.Stage:SetLight(0, 0.01)
		self.Stage:Start()
		self:_showState()
	end)
end

function AwakeningScreen:Close()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	self._waiting = nil
	self._fadeToken += 1
	self.Screen:Close(function()
		if not self.IsOpen then
			self.Stage:Stop()
		end
	end)
	if self._finished and self.OnFinished then
		self._finished = false
		self.OnFinished(self._firstTime == true)
	end
end

-- The page that fits the profile right now (on opening, or when an answer never came).
function AwakeningScreen:_showState()
	local pending = self:_pending()
	if #pending == 0 then
		self:_refreshIntro()
		self:_show("Intro")
	elseif self:_awake() then
		self:_reveal(1)
	else
		self:_reveal(math.clamp(self._shown, 1, #pending))
	end
end

function AwakeningScreen:_show(name: string)
	self._page = name
	for pageName, page in self.Pages do
		page.Visible = pageName == name
	end
	self:_focusPage()
end

local FOCUS = {
	Intro = "IntroMain",
	Reveal = "RevealKeep",
	Choose = "ChooseMain",
	Confirm = "ConfirmBack",
	Done = "DoneMain",
	Odds = "OddsBack",
}

function AwakeningScreen:_focusPage()
	local entry = self[FOCUS[self._page]]
	if entry and entry.Button.Visible then
		self.Screen:Focus(entry.Button)
	end
end

-- A request is out: the buttons rest until the answer, or until ANSWER_TIME has passed.
function AwakeningScreen:_wait(what: string)
	self._waiting = what
	self._waitToken += 1
	self.Status.Text = ""
	local token = self._waitToken
	task.delay(ANSWER_TIME, function()
		if self.IsOpen and self._waiting and self._waitToken == token then
			self._waiting = nil
			self:_showState()
		end
	end)
end

-- A server line while the page is open (the toasts are behind it).
function AwakeningScreen:Message(value: string)
	self.Status.Text = value
	if self._waiting then
		self._waiting = nil
		self:_showState()
	end
end

-- Intro ----------------------------------------------------------------------------------------------------------

function AwakeningScreen:_buildIntro()
	local page = self:_newPage("Intro")
	titleText(page, 40, "The Awakening")
	Theme.line({ Position = UDim2.fromOffset(0, 94), Size = UDim2.fromOffset(120, 1), Parent = page })
	self.IntroBody = text(page, 108, 66, { TextSize = Theme.TextSize.Body })
	self.IntroNote = text(page, 186, 40, { TextSize = 14, TextColor3 = Theme.Color.TextDim })
	self.IntroMain = self:_button(page, 0, 216, "Awaken", true, function()
		self:_wait("Draw")
		self.IntroMain.Set(false)
		Net.send("OriginDraw")
	end)
	self:_oddsLink(page, 236)
end

function AwakeningScreen:_refreshIntro()
	local origin = self:_origin()
	local def = OriginInfo.get(origin.Id)
	self.Stage:SetLight(if def then 1 else 0, LIGHT_UP)
	if not def then
		self.Stage:SetAccent(Theme.Color.Gold)
		self.IntroBody.Text = "The old stone wakes the blood of everyone who touches it. What runs in yours?"
		self.IntroNote.Text = `{OriginInfo.creationDraws()} free draws. Keep the one you like.`
		self.IntroMain.Set(true, "Awaken")
		return
	end
	self.Stage:SetAccent(OriginInfo.accent(origin.Id))
	local tokens = tonumber(origin.Tokens) or 0
	self.IntroBody.Text =
		`The stone knows you: <font color="{hex(OriginInfo.accent(origin.Id))}">{def.Name} {def.Title}</font>.`
	self.IntroNote.Text = `Awakening tokens: {tokens}/{OriginInfo.maxTokens()}. `
		.. (
			if tokens > 0
				then "A new draw never takes your bloodline without asking."
				else "They are earned by playing."
		)
	self.IntroMain.Set(tokens > 0, "Awaken again")
end

-- Reveal ---------------------------------------------------------------------------------------------------------

function AwakeningScreen:_buildReveal()
	local page = self:_newPage("Reveal")
	self.RevealRarity = text(page, 6, 18, { Font = Theme.Font.Bold, TextSize = 14 })
	self.RevealCount = text(page, 6, 18, { TextSize = 14, TextColor3 = Theme.Color.TextDim })
	self.RevealCount.Size = UDim2.new(1, -52, 0, 18)
	self.RevealCount.TextXAlignment = Enum.TextXAlignment.Right
	self.RevealName = titleText(page, 22, "", 42)
	self.RevealTitle = text(page, 68, 26, { Font = Theme.Font.Title, TextSize = 21, TextColor3 = Theme.Color.Text })
	Theme.line({ Position = UDim2.fromOffset(0, 100), Size = UDim2.fromOffset(120, 1), Parent = page })
	self.RevealBlurb = text(page, 108, 40, { TextSize = Theme.TextSize.Caption, TextColor3 = Theme.Color.TextDim })
	self.RevealPassive = text(page, 152, 20, { TextSize = 15 })
	self.RevealActive = text(page, 175, 52, { TextSize = 15 })
	self.RevealKeep = self:_button(page, 0, 150, "Keep this", true, function()
		self:_keep()
	end)
	self.RevealAgain = self:_button(page, 158, 132, "Draw again", false, function()
		if self._onAgain == "TakeNew" then
			self:_confirm(self._selected, "Reveal")
		else
			self:_reveal(self._shown + 1)
		end
	end)
	self.RevealOdds = self:_oddsLink(page, 298)
end

local function setDetails(id: string, passive: TextLabel, active: TextLabel)
	local color = hex(OriginInfo.accent(id))
	passive.Text = `<font color="{color}">Passive:</font> {OriginInfo.passiveLine(id)}`
	active.Text = `<font color="{color}">Ability:</font> {OriginInfo.activeLine(id)}`
end

function AwakeningScreen:_fillReveal(id: string)
	local def = OriginInfo.get(id)
	self.RevealRarity.Text = string.upper(def.Rarity)
	self.RevealRarity.TextColor3 = OriginInfo.rarityColor(def.Rarity)
	self.RevealName.Text = def.Name
	self.RevealName.TextColor3 = OriginInfo.accent(id)
	self.RevealTitle.Text = def.Title
	self.RevealBlurb.Text = def.Blurb
	setDetails(id, self.RevealPassive, self.RevealActive)
	self.RevealActive.Text ..= `  <font size="13" color="{hex(Theme.Color.TextDim)}">{OriginInfo.cooldownLine(id)}</font>`
end

-- The light sinks, takes the new colour and climbs; the words follow it.
function AwakeningScreen:_playReveal(id: string)
	self._revealed = id
	local alone = self.RevealAgain.Button:GetAttribute("Hidden") == true
	self.RevealKeep.Button.Size = UDim2.fromOffset(if alone then 216 else 150, BUTTON_H)
	self.RevealOdds.Position = UDim2.fromOffset(if alone then 236 else 298, BUTTON_Y)
	self.Stage:SetLight(0, LIGHT_DOWN)
	local token = self._fadeToken + 1
	task.delay(LIGHT_DOWN, function()
		if self.IsOpen and self._fadeToken == token then
			self.Stage:SetAccent(OriginInfo.accent(id))
			self.Stage:SetLight(1, LIGHT_UP)
			SoundController:Play("AwakenLight")
		end
	end)
	self:_fadeIn({
		self.RevealRarity,
		self.RevealName,
		self.RevealTitle,
		self.RevealBlurb,
		self.RevealPassive,
		self.RevealActive,
		self.RevealCount,
		self.RevealKeep.Button,
		self.RevealAgain.Button,
		self.RevealOdds,
	}, 0.16, LIGHT_DOWN + 0.75)
end

-- Shows Pending[index]: one of the first three draws, or (once awakened) the one waiting for an answer.
function AwakeningScreen:_reveal(index: number)
	local pending = self:_pending()
	local id = pending[index]
	local def = OriginInfo.get(id)
	if not def then
		return
	end
	self._selected = index
	self:_fillReveal(id)
	if self:_awake() then
		local mine = OriginInfo.get(self:_origin().Id)
		self.RevealCount.Text = `You are {mine.Name}`
		self.RevealKeep.Set(true, "Keep mine")
		self.RevealAgain.Set(true, "Take new")
		self.RevealAgain.Button:SetAttribute("Hidden", nil)
		self._onKeep, self._onAgain = "KeepMine", "TakeNew"
	else
		self._shown = math.max(self._shown, index)
		local left = #pending - self._shown
		self.RevealCount.Text = `Draws left: {left}`
		self.RevealKeep.Set(true, "Keep this")
		self.RevealAgain.Set(true, "Draw again")
		self.RevealAgain.Button:SetAttribute("Hidden", if left > 0 then nil else true)
		self._onKeep, self._onAgain = "Keep", "Again"
	end
	self:_show("Reveal")
	self:_playReveal(id)
end

-- A token drew the bloodline the hero already has.
function AwakeningScreen:_revealSame(id: string)
	self:_fillReveal(id)
	local book = self:_origin().Book
	local count = if typeof(book) == "table" then tonumber(book[id]) or 1 else 1
	self.RevealCount.Text = `Drawn {count} time{if count == 1 then "" else "s"}`
	self.RevealBlurb.Text = "The same blood answers. Your bloodline stays as it is."
	self.RevealKeep.Set(true, "Continue")
	self.RevealAgain.Button:SetAttribute("Hidden", true)
	self._onKeep = "Back"
	self:_show("Reveal")
	self:_playReveal(id)
end

function AwakeningScreen:_keep()
	local pending = self:_pending()
	if self._onKeep == "Back" then
		self:_showState()
	elseif self._onKeep == "KeepMine" then
		self:_wait("KeepMine")
		Net.send("OriginChoose", 0)
	elseif #self:_seenIndexes(pending) > 1 then
		self:_openChoose()
	else
		self:_confirm(self._selected, "Reveal")
	end
end

-- Choose ---------------------------------------------------------------------------------------------------------

-- The first index of every different bloodline seen so far.
function AwakeningScreen:_seenIndexes(pending: { string }): { number }
	local list, seen = {}, {}
	for index = 1, math.min(self._shown, #pending) do
		local id = pending[index]
		if not seen[id] then
			seen[id] = true
			table.insert(list, index)
		end
	end
	return list
end

function AwakeningScreen:_buildChoose()
	local page = self:_newPage("Choose")
	titleText(page, 6, "Choose your bloodline", 30)
	self.ChooseCards = {}
	local width, gap = 112, 12
	for index = 1, OriginInfo.creationDraws() do
		local card = Theme.create("TextButton", {
			Name = "Card" .. index,
			Position = UDim2.fromOffset((index - 1) * (width + gap), 54),
			Size = UDim2.fromOffset(width, 106),
			BackgroundColor3 = Theme.Color.PanelRaised,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Parent = page,
		})
		Theme.corner(card)
		local stroke = Theme.stroke(card, Theme.Color.GoldDim, 0.4, 1)
		local wash = Theme.create("Frame", { -- a breath of the bloodline's colour from the bottom of the card
			Name = "Wash",
			Size = UDim2.fromScale(1, 1),
			BorderSizePixel = 0,
			Parent = card,
		})
		Theme.create("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new(1, 0.72),
			Parent = wash,
		})
		local function line(y: number, height: number, props: { [string]: any }): TextLabel
			local label = text(card, y, height, props)
			label.Position = UDim2.fromOffset(8, y)
			label.Size = UDim2.new(1, -12, 0, height)
			label.ZIndex = 2
			return label
		end
		local entry = {
			Button = card,
			Stroke = stroke,
			Wash = wash,
			Rarity = line(10, 15, { Font = Theme.Font.Bold, TextSize = 11 }),
			Name = line(28, 24, { Font = Theme.Font.Title, TextSize = 21, TextWrapped = false }),
			Active = line(60, 34, { TextSize = Theme.TextSize.Small, TextColor3 = Theme.Color.TextDim }),
			Index = 0,
		}
		card.Activated:Connect(function()
			if not self._waiting then
				self:_select(entry.Index)
			end
		end)
		self.ChooseCards[index] = entry
	end
	self.ChoosePassive = text(page, 172, 20, { TextSize = 14 })
	self.ChooseActive = text(page, 192, 36, { TextSize = 14 })
	self.ChooseMain = self:_button(page, 0, 236, "", true, function()
		self:_confirm(self._selected, "Choose")
	end)
	self.ChooseBack = self:_button(page, 246, 114, "Back", false, function()
		self:_show("Reveal")
	end)
end

function AwakeningScreen:_openChoose()
	local pending = self:_pending()
	local list = self:_seenIndexes(pending)
	for slot, entry in self.ChooseCards do
		local index = list[slot]
		entry.Button.Visible = index ~= nil
		if index then
			local def = OriginInfo.get(pending[index])
			entry.Index = index
			entry.Rarity.Text = string.upper(def.Rarity)
			entry.Rarity.TextColor3 = OriginInfo.rarityColor(def.Rarity)
			entry.Name.Text = def.Name
			entry.Name.TextColor3 = OriginInfo.accent(pending[index])
			entry.Active.Text = OriginInfo.activeName(pending[index])
			entry.Wash.BackgroundColor3 = OriginInfo.accent(pending[index])
		end
	end
	-- A repeat of an earlier draw selects that earlier card.
	local id = pending[self._selected]
	self:_select(table.find(pending, id) or list[1])
	self:_show("Choose")
end

function AwakeningScreen:_select(index: number)
	local id = self:_pending()[index]
	local def = OriginInfo.get(id)
	if not def then
		return
	end
	self._selected = index
	for _, entry in self.ChooseCards do
		local on = entry.Index == index
		entry.Stroke.Color = if on then OriginInfo.accent(id) else Theme.Color.GoldDim
		entry.Stroke.Transparency = if on then 0 else 0.4
		entry.Stroke.Thickness = if on then 2 else 1
	end
	setDetails(id, self.ChoosePassive, self.ChooseActive)
	self.ChooseMain.Set(true, `Awaken as {def.Name}`)
	self.Stage:SetAccent(OriginInfo.accent(id))
end

-- Confirm --------------------------------------------------------------------------------------------------------

function AwakeningScreen:_buildConfirm()
	local page = self:_newPage("Confirm")
	self.ConfirmTitle = titleText(page, 62, "", 34)
	self.ConfirmBody = text(page, 116, 90, { TextSize = Theme.TextSize.Body })
	self.ConfirmYes = self:_button(page, 0, 174, "Yes", true, function()
		local id = self:_pending()[self._selected]
		if id then
			self._choosing = id
			self._firstTime = not self:_awake()
			self:_wait("Choose")
			Net.send("OriginChoose", self._selected)
		end
	end)
	self.ConfirmBack = self:_button(page, 186, 174, "Back", false, function()
		self:_show(self._confirmFrom)
	end)
end

function AwakeningScreen:_confirm(index: number, from: string)
	local id = self:_pending()[index]
	local def = OriginInfo.get(id)
	if not def then
		return
	end
	self._selected = index
	self._confirmFrom = from
	self.ConfirmTitle.Text = `Become {def.Name}?`
	self.ConfirmTitle.TextColor3 = OriginInfo.accent(id)
	local body = "You can change it later with an Awakening token."
	local left = #self:_pending() - self._shown
	if not self:_awake() and left > 0 then
		body ..= `\nYou still have {left} free draw{if left == 1 then "" else "s"}.`
	end
	self.ConfirmBody.Text = body
	self:_show("Confirm")
end

-- Done -----------------------------------------------------------------------------------------------------------

function AwakeningScreen:_buildDone()
	local page = self:_newPage("Done")
	self.DoneTitle = titleText(page, 56, "", 38)
	self.DoneBody = text(page, 116, 90, { TextSize = Theme.TextSize.Body })
	self.DoneMain = self:_button(page, 0, 216, "Continue", true, function()
		self:Close()
	end)
end

function AwakeningScreen:_showDone(id: string)
	local def = OriginInfo.get(id)
	self._finished = true
	self._shown = 0
	self.DoneTitle.Text = `{def.Name} awakens`
	self.DoneTitle.TextColor3 = OriginInfo.accent(id)
	self.DoneBody.Text =
		`Your bloodline will grow as you do. Look for new marks at levels {OriginInfo.stageLevels(id)}.`
	self:_show("Done")
	self.Stage:SetAccent(OriginInfo.accent(id))
	self.Stage:SetLight(1, 0.8)
	SoundController:Play("AwakenDone")
	self:_fadeIn({ self.DoneTitle, self.DoneBody, self.DoneMain.Button }, 0.35, 0.1)
end

-- Odds -----------------------------------------------------------------------------------------------------------

function AwakeningScreen:_buildOdds()
	local page = self:_newPage("Odds")
	titleText(page, 0, "Awakening odds", 28)
	local y = 38
	for _, row in OriginInfo.oddsRows() do
		text(page, y, 18, {
			TextSize = 14,
			Text = `<font color="{hex(OriginInfo.rarityColor(row.Rarity))}">{row.Rarity}</font> - {row.Text}`,
		})
		y += 19
	end
	y += 5
	text(page, y, 34, { TextSize = Theme.TextSize.Small, Text = OriginInfo.guaranteeText() })
	y += 36
	self.OddsPity = text(page, y, 50, { TextSize = Theme.TextSize.Small, TextColor3 = Theme.Color.Gold })
	text(page, 239, 48, {
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		Text = "Draws are free. They are earned by playing and can't be bought.",
	}).Size =
		UDim2.fromOffset(236, 48)
	self.OddsBack = self:_button(page, 246, 114, "Back", false, function()
		self:_show(self._oddsFrom or "Intro")
	end)
	page:GetPropertyChangedSignal("Visible"):Connect(function()
		if page.Visible then
			self.OddsPity.Text = table.concat(OriginInfo.pityLines(self:_pity()), "\n")
		end
	end)
end

-- The guarantee counters. The first three draws are already rolled, so until all of them have been shown, only the
-- ones the player has seen count: the numbers must not give the next one away.
function AwakeningScreen:_pity(): any
	local pending = self:_pending()
	if self:_awake() or #pending == 0 then
		return self:_origin().Pity
	end
	return OriginInfo.pityAfter({ table.unpack(pending, 1, math.min(self._shown, #pending)) })
end

-- Server answers -------------------------------------------------------------------------------------------------

function AwakeningScreen:_onOrigin()
	local origin = self:_origin()
	local pending = self:_pending()
	if self._waiting == "Choose" and #pending == 0 and origin.Id == self._choosing then
		self._waiting = nil
		self:_showDone(origin.Id)
	elseif self._waiting == "KeepMine" and #pending == 0 then
		self._waiting = nil
		self:_showState()
	elseif self._waiting == "Draw" and #pending > 0 then
		self._waiting = nil
		self._shown = 0
		self:_reveal(1)
	end
end

-- Notify "OriginDrawn" { Ids }: only needed for a repeat of the hero's own bloodline (nothing is left pending).
function AwakeningScreen:HandleDrawn(payload: any)
	local ids = if typeof(payload) == "table" then payload.Ids else nil
	local id = if typeof(ids) == "table" then ids[1] else nil
	if self.IsOpen and self._waiting == "Draw" and id and id == self:_origin().Id and #self:_pending() == 0 then
		self._waiting = nil
		self:_revealSame(id)
	end
end

return AwakeningScreen

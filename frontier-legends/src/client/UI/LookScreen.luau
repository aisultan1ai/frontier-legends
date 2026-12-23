-- The look screen (Plan 1.0): hair, hair colour, face, eyes, skin and outfit from Data/Looks, tried on at once on a
-- turning copy of the hero (HeroStage + LookPreview). Nothing is sent until "Save": SetLook with all six ids; the
-- server checks them (known ids, owned outfit, out of combat) and answers with the Look key.
-- Opens after the first Awakening (it can be left at any time) and from a mirror in town (tag LookMirror).
-- Faces and eyes have no artwork yet: their tabs appear by themselves once Data/Looks has it (LookPreview.shows).
-- To UIController it is a menu. Open(info?), Close(), Message(text), OnSaved().

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local FullScreen = require(script.Parent:WaitForChild("FullScreen"))
local HeroStage = require(script.Parent:WaitForChild("HeroStage"))
local LookPreview = require(script.Parent:WaitForChild("LookPreview"))

local COLUMN_W = 360
local COLUMN_H = 306
local TAB_Y, TAB_H = 46, 44
local BODY_Y = 100
local BUTTON_Y, BUTTON_H = 236, 52
local ANSWER_TIME = 5
local MIRROR_TAG = "LookMirror"

local TABS = {
	{ Kind = "Hair", Label = "Hair", Focus = "Head" },
	{ Kind = "HairColor", Label = "Colour", Focus = "Head" },
	{ Kind = "Face", Label = "Face", Focus = "Head", Front = true },
	{ Kind = "EyeColor", Label = "Eyes", Focus = "Head", Front = true },
	{ Kind = "Skin", Label = "Skin", Focus = "Head" },
	{ Kind = "Outfit", Label = "Outfit", Focus = "Body" },
}

local LookScreen = {}
LookScreen.__index = LookScreen

function LookScreen.new(gui: ScreenGui, registry)
	local self = setmetatable({}, LookScreen)
	self.State = registry.StateController
	self.IsOpen = false
	self.OnSaved = nil :: (() -> ())?
	self._look = LookPreview.complete(nil)
	self._worn = self._look
	self._tab = "Hair"
	self._saving = false
	self._saveToken = 0
	self._cells = {} :: { [string]: { { Id: string, Select: (boolean) -> () } } }

	self.Screen = FullScreen.new(gui, {
		Name = "LookScreen",
		OnClose = function()
			self:Close()
		end,
		OnLayout = function(canvas, offset, full)
			self:_layout(canvas, offset, full)
		end,
	})
	self.Backdrop = self.Screen.Backdrop
	self.Panel = self.Screen.Panel
	self.Stage =
		HeroStage.new({ Parent = self.Screen.Full, FloorColor = FullScreen.Floor, Stone = false, Mode = "Turn" })

	local column = Theme.create("Frame", {
		Name = "Column",
		Size = UDim2.fromOffset(COLUMN_W, COLUMN_H),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = self.Panel,
	})
	self.Column = column
	Theme.title({
		Name = "Title",
		Size = UDim2.fromOffset(COLUMN_W - 60, 40),
		Text = "Your look",
		TextSize = 32,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = column,
	})
	self:_buildTabs()
	self:_buildBodies()

	self.SaveButton = Theme.button({
		Name = "Save",
		Position = UDim2.fromOffset(0, BUTTON_Y),
		Size = UDim2.fromOffset(216, BUTTON_H),
		Text = "Save",
		TextColor3 = Theme.Color.Emerald,
		Parent = column,
	})
	self.SaveButton.Activated:Connect(function()
		self:_save()
	end)
	self.UndoButton = Theme.button({
		Name = "Undo",
		Position = UDim2.fromOffset(226, BUTTON_Y),
		Size = UDim2.fromOffset(134, BUTTON_H),
		Text = "Undo",
		TextColor3 = Theme.Color.Text,
		Parent = column,
	})
	self.UndoButton.Activated:Connect(function()
		if self.UndoButton.Active and not self._saving then
			self._look = table.clone(self._worn)
			self:_changed()
		end
	end)
	self.Status = Theme.label({
		Name = "Status",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 17),
		TextSize = Theme.TextSize.Small,
		TextColor3 = Theme.Color.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = column,
	})

	self.State.Changed:Connect(function(key)
		if not self.IsOpen then
			return
		end
		if key == "Look" and self._saving then
			self:_onSaved()
		elseif key == "Outfits" or key == "*" then
			self:_refreshCells()
		end
	end)
	return self
end

function LookScreen:_layout(canvas: Vector2, offset: Vector2, full: Vector2)
	local stageW = math.min(canvas.X - COLUMN_W - 32, canvas.Y * 1.05)
	local gap = math.clamp((canvas.X - stageW - COLUMN_W) / 3, 8, 90)
	local left = if canvas.X < 900 then 0 else math.max(0, (canvas.X - stageW - gap - COLUMN_W) / 2)
	self.Stage.Frame.Position = UDim2.fromOffset(offset.X + left, 0)
	self.Stage.Frame.Size = UDim2.fromOffset(stageW, full.Y)
	self.Column.Position = UDim2.fromOffset(left + stageW + gap, math.max(6, (canvas.Y - COLUMN_H) / 2))
end

-- Tabs -----------------------------------------------------------------------------------------------------------

function LookScreen:_buildTabs()
	local row = Theme.create("Frame", {
		Name = "Tabs",
		Position = UDim2.fromOffset(0, TAB_Y),
		Size = UDim2.fromOffset(COLUMN_W, TAB_H),
		BackgroundTransparency = 1,
		Parent = self.Column,
	})
	self._tabs = {}
	for _, tab in TABS do
		local button = Theme.create("TextButton", {
			Name = tab.Kind,
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Font = Theme.Font.Bold,
			TextSize = 15,
			TextColor3 = Theme.Color.TextDim,
			Text = tab.Label,
			Parent = row,
		})
		local underline = Theme.create("Frame", {
			Name = "Underline",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.new(1, -14, 0, 2),
			BackgroundColor3 = Theme.Color.Gold,
			BorderSizePixel = 0,
			Visible = false,
			Parent = button,
		})
		button.Activated:Connect(function()
			self:_selectTab(tab.Kind)
		end)
		self._tabs[tab.Kind] = { Button = button, Underline = underline, Info = tab }
	end
end

-- Only tabs whose choices can be seen; the row always fills the column.
function LookScreen:_layoutTabs()
	local shown = {}
	for _, tab in TABS do
		local entry = self._tabs[tab.Kind]
		entry.Button.Visible = LookPreview.shows(tab.Kind, self.Stage.Hero)
		if entry.Button.Visible then
			table.insert(shown, entry.Button)
		end
	end
	local width = COLUMN_W / math.max(1, #shown)
	for index, button in shown do
		button.Position = UDim2.fromOffset((index - 1) * width, 0)
		button.Size = UDim2.fromOffset(width, TAB_H)
	end
end

function LookScreen:_selectTab(kind: string)
	self._tab = kind
	for name, tab in self._tabs do
		local on = name == kind
		tab.Button.TextColor3 = if on then Theme.Color.Gold else Theme.Color.TextDim
		tab.Underline.Visible = on
		self._bodies[name].Visible = on
	end
	local info = self._tabs[kind].Info
	self.Stage:Focus(info.Focus)
	self.Stage.Mode = if info.Front then "Sway" else "Turn"
end

-- Choices --------------------------------------------------------------------------------------------------------

function LookScreen:_buildBodies()
	self._bodies = {}
	for _, tab in TABS do
		local kind = tab.Kind
		local body = Theme.create("Frame", {
			Name = kind,
			Position = UDim2.fromOffset(0, BODY_Y),
			Size = UDim2.fromOffset(COLUMN_W, BUTTON_Y - BODY_Y - 8),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = self.Column,
		})
		self._bodies[kind] = body
		self._cells[kind] = {}
		if kind == "Outfit" then
			self:_buildOutfits(body)
		elseif kind == "HairColor" or kind == "EyeColor" or kind == "Skin" then
			self:_buildColors(kind, body)
		else
			self:_buildNames(kind, body)
		end
	end
end

function LookScreen:_pick(kind: string, id: string)
	if self._saving or self._look[kind] == id then
		return
	end
	self._look[kind] = id
	self:_changed()
end

function LookScreen:_buildNames(kind: string, body: Frame)
	local columns, gap, height = 4, 5, 39
	local width = (COLUMN_W - (columns - 1) * gap) / columns
	for index, id in LookPreview.ids(kind) do
		local column, row = (index - 1) % columns, (index - 1) // columns
		local button, stroke = Theme.button({
			Name = id,
			Position = UDim2.fromOffset(column * (width + gap), row * (height + gap)),
			Size = UDim2.fromOffset(width, height),
			Font = Theme.Font.Text,
			TextSize = 13,
			TextColor3 = Theme.Color.Text,
			TextWrapped = true,
			Text = LookPreview.entry(kind, id).Name,
			Parent = body,
		})
		button.Activated:Connect(function()
			self:_pick(kind, id)
		end)
		local mark = Theme.stroke(button, Theme.Color.Gold, 1, 2)
		table.insert(self._cells[kind], {
			Id = id,
			Select = function(on: boolean)
				mark.Transparency = if on then 0 else 1
				stroke.Enabled = not on
				button.TextColor3 = if on then Theme.Color.Gold else Theme.Color.Text
			end,
		})
	end
end

function LookScreen:_buildColors(kind: string, body: Frame)
	local ids = LookPreview.ids(kind)
	local columns = if #ids > 10 then 6 elseif #ids > 8 then 5 else 4
	local cell = 50
	local caption = Theme.label({
		Name = "Caption",
		Position = UDim2.fromOffset(0, 104),
		Size = UDim2.fromOffset(COLUMN_W, 20),
		TextSize = Theme.TextSize.Caption,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = body,
	})
	for index, id in ids do
		local entry = LookPreview.entry(kind, id)
		local column, row = (index - 1) % columns, (index - 1) // columns
		local button = Theme.create("TextButton", {
			Name = id,
			Position = UDim2.fromOffset(column * (cell + 10), row * cell),
			Size = UDim2.fromOffset(cell, cell),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			Parent = body,
		})
		local dot = Theme.create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(38, 38),
			BackgroundColor3 = entry.Color,
			BorderSizePixel = 0,
			Parent = button,
		})
		Theme.round(dot)
		local rim = Theme.stroke(dot, Theme.Color.GoldDim, 0.5, 1)
		button.Activated:Connect(function()
			self:_pick(kind, id)
		end)
		table.insert(self._cells[kind], {
			Id = id,
			Select = function(on: boolean)
				rim.Color = if on then Theme.Color.Gold else Theme.Color.GoldDim
				rim.Transparency = if on then 0 else 0.5
				rim.Thickness = if on then 3 else 1
				if on then
					caption.Text = entry.Name
				end
			end,
		})
	end
end

function LookScreen:_buildOutfits(body: Frame)
	local columns, gap, height = 3, 6, 60
	local width = (COLUMN_W - (columns - 1) * gap) / columns
	for index, id in LookPreview.ids("Outfit") do
		local entry = LookPreview.entry("Outfit", id)
		local column, row = (index - 1) % columns, (index - 1) // columns
		local button, stroke = Theme.button({
			Name = id,
			Position = UDim2.fromOffset(column * (width + gap), row * (height + gap)),
			Size = UDim2.fromOffset(width, height),
			Parent = body,
		})
		for chip, color in { entry.Torso, entry.Accent, entry.Trim } do
			Theme.create("Frame", {
				Name = "Chip",
				Position = UDim2.fromOffset(8 + (chip - 1) * 16, 8),
				Size = UDim2.fromOffset(13, 13),
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				Parent = button,
			})
		end
		local label = Theme.label({
			Name = "Label",
			Position = UDim2.fromOffset(8, 25),
			Size = UDim2.new(1, -12, 0, 32),
			TextSize = 13,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = button,
		})
		local mark = Theme.stroke(button, Theme.Color.Gold, 1, 2)
		button.Activated:Connect(function()
			if self:_owns(id) then
				self:_pick("Outfit", id)
			else
				self.Status.Text = `Visit the {entry.School or "school"} hall to earn this outfit.`
			end
		end)
		table.insert(self._cells.Outfit, {
			Id = id,
			Select = function(on: boolean)
				local owned = self:_owns(id)
				mark.Transparency = if on then 0 else 1
				stroke.Enabled = not on
				label.Text = if owned then entry.Name else `{entry.School or "School"} hall`
				label.TextColor3 = if on
					then Theme.Color.Gold
					elseif owned then Theme.Color.Text
					else Theme.Color.TextDim
				for _, chip in button:GetChildren() do
					if chip.Name == "Chip" then
						(chip :: Frame).BackgroundTransparency = if owned then 0 else 0.7
					end
				end
			end,
		})
	end
end

function LookScreen:_owns(id: string): boolean
	local outfits = self.State:Get("Outfits")
	return (typeof(outfits) == "table" and outfits[id] == true) or self._worn.Outfit == id
end

function LookScreen:_refreshCells()
	for kind, cells in self._cells do
		for _, cell in cells do
			cell.Select(self._look[kind] == cell.Id)
		end
	end
	local changed = false
	for _, kind in LookPreview.KINDS do
		changed = changed or self._look[kind] ~= self._worn[kind]
	end
	self.UndoButton.Active = changed
	self.UndoButton.TextColor3 = if changed then Theme.Color.Text else Theme.Color.TextDim
end

function LookScreen:_changed()
	self.Status.Text = self:_hint()
	self.Status.TextColor3 = Theme.Color.TextDim
	self:_refreshCells()
	LookPreview.apply(self.Stage, self._look, self._worn)
end

function LookScreen:_hint(): string
	return if #CollectionService:GetTagged(MIRROR_TAG) > 0 then "You can change it any time at the Inn mirror." else ""
end

-- Lifecycle ------------------------------------------------------------------------------------------------------

function LookScreen:Open()
	if self.IsOpen then
		return
	end
	self.IsOpen = true
	self._saving = false
	self._worn = LookPreview.complete(self.State:Get("Look"))
	self._look = table.clone(self._worn)
	self.SaveButton.Active = true
	self.SaveButton.Text = "Save"
	self.Screen:Open(function()
		self.Stage:SetHero({ KeepGear = false })
		self.Stage:SetAccent(Theme.Color.Gold)
		self.Stage:SetLight(0.6, 1)
		self.Stage:Start()
		self:_layoutTabs()
		self:_selectTab("Hair")
		self:_changed()
		self.Screen:Focus(self.SaveButton)
	end)
end

function LookScreen:Close()
	if not self.IsOpen then
		return
	end
	self.IsOpen = false
	self._saving = false
	self.Screen:Close(function()
		if not self.IsOpen then
			self.Stage:Stop()
		end
	end)
end

function LookScreen:_save()
	if self._saving then
		return
	end
	self._saving = true
	self._saveToken += 1
	self.SaveButton.Active = false
	self.Status.Text = ""
	Net.send("SetLook", table.clone(self._look))
	local token = self._saveToken
	task.delay(ANSWER_TIME, function()
		if self.IsOpen and self._saving and self._saveToken == token then
			self:Message("That didn't go through. Try again.")
		end
	end)
end

function LookScreen:_onSaved()
	local look = self.State:Get("Look")
	for _, kind in LookPreview.KINDS do
		if typeof(look) ~= "table" or look[kind] ~= self._look[kind] then
			return
		end
	end
	self:Close()
	if self.OnSaved then
		self.OnSaved()
	end
end

-- A server line while the page is open (for example "You can't change your look in combat.").
function LookScreen:Message(value: string)
	self.Status.Text = value
	self.Status.TextColor3 = Theme.Color.Danger
	self._saving = false
	self.SaveButton.Active = true
end

return LookScreen

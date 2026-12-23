-- Party frames (CONTRACTS "Slice 6", I-dungeon.md §1.2, §6). HUD level, always on.
-- UIController gives a slot: PartyFrames.new(slot: Frame, registry, opts { Touch }). Design units.
--   PC: the slot sits under the player card, right of the menu column; 168 wide, AutomaticSize Y, rows of 34.
--   Phone: the strip right of the card, 176 x 60; rows of 20 (name plus a thin health bar).
-- Rows:
--   * An invite row ("Invite: <name>") while someone invited you; tapping it opens the Party panel, whose Invite tab
--     has Accept / Decline (registry.UIController:OpenMenu("Party")).
--   * One row per other member: name (gold for the leader) and a health bar read straight from their Humanoid
--     (health replicates; no remote needed). Greenhaven: the party. Dungeon Place: everyone in the run.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Theme = require(script.Parent:WaitForChild("Theme"))

local player = Players.LocalPlayer

local MAX_ROWS = 3
local UPDATE_INTERVAL = 0.2
local SIZES = {
	Pc = { RowH = 34, Gap = 4, NameH = 16, NameSize = Theme.TextSize.Small, BarH = 8 },
	Touch = { RowH = 18, Gap = 2, NameH = 11, NameSize = Theme.TextSize.Tiny, BarH = 4 },
}

local PartyFrames = {}
PartyFrames.__index = PartyFrames

function PartyFrames.new(slot: Frame, registry, opts: { [string]: any }?)
	local self = setmetatable({}, PartyFrames)
	self.Controller = registry.PartyController
	self.Registry = registry
	self.Slot = slot
	self.Size = if opts and opts.Touch then SIZES.Touch else SIZES.Pc
	self.Rows = {} :: { { [string]: any } }

	Theme.create("UIListLayout", {
		Padding = UDim.new(0, self.Size.Gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = slot,
	})

	if self.Controller then
		self.Controller.PartyChanged:Connect(function()
			self:_rebuild()
		end)
		self.Controller.InvitesChanged:Connect(function()
			self:_rebuild()
		end)
	end
	Players.PlayerAdded:Connect(function()
		self:_rebuild()
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(function()
			self:_rebuild()
		end)
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= UPDATE_INTERVAL then
			acc = 0
			self:_update()
		end
	end)
	self:_rebuild()
	return self
end

-- Other members: { UserId, Name, Leader: boolean }.
function PartyFrames:_others(): { { [string]: any } }
	local list = {}
	local controller = self.Controller
	if not controller then
		return list
	end
	if controller.Mode == "Dungeon" then
		for _, other in Players:GetPlayers() do
			if other ~= player then
				table.insert(list, { UserId = other.UserId, Name = other.DisplayName, Leader = false })
			end
		end
		return list
	end
	local party = controller.Party
	if not party then
		return list
	end
	for _, member in party.Members do
		if member.UserId ~= player.UserId then
			table.insert(list, { UserId = member.UserId, Name = member.Name, Leader = member.UserId == party.Leader })
		end
	end
	return list
end

function PartyFrames:_row(order: number): Frame
	local size = self.Size
	return Theme.create("Frame", {
		Name = "Row",
		Size = UDim2.new(1, 0, 0, size.RowH),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		BorderSizePixel = 0,
		LayoutOrder = order,
		Parent = self.Slot,
	})
end

function PartyFrames:_inviteRow(order: number, invite: { [string]: any })
	local size = self.Size
	local button = Theme.create("TextButton", {
		Name = "Invite",
		Size = UDim2.new(1, 0, 0, size.RowH),
		BackgroundColor3 = Theme.Color.PanelRaised,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Font = Theme.Font.Bold,
		TextSize = size.NameSize,
		TextColor3 = Theme.Color.Emerald,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "  Invite: " .. tostring(invite.FromName),
		LayoutOrder = order,
		Parent = self.Slot,
	})
	Theme.stroke(button, Theme.Color.Emerald, 0.4, 1)
	button.Activated:Connect(function()
		local ui = self.Registry.UIController
		if ui and type(ui.OpenMenu) == "function" then
			ui:OpenMenu("Party")
		end
	end)
	table.insert(self.Rows, { Frame = button })
end

function PartyFrames:_memberRow(order: number, member: { [string]: any })
	local size = self.Size
	local frame = self:_row(order)
	local name = Theme.label({
		Name = "Name",
		Position = UDim2.fromOffset(6, 1),
		Size = UDim2.new(1, -12, 0, size.NameH),
		Font = Theme.Font.Bold,
		TextSize = size.NameSize,
		TextColor3 = if member.Leader then Theme.Color.Gold else Theme.Color.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = tostring(member.Name or "?"),
		Parent = frame,
	})
	Theme.textStroke(name, 0.4, 1)
	local bar = Theme.bar({
		Parent = frame,
		Name = "Health",
		Position = UDim2.new(0, 6, 1, -(size.BarH + 3)),
		Size = UDim2.new(1, -12, 0, size.BarH),
		Color = Theme.Color.Health,
		ShowText = false,
	})
	table.insert(self.Rows, { UserId = member.UserId, Frame = frame, Name = name, Bar = bar })
end

function PartyFrames:_rebuild()
	for _, row in self.Rows do
		row.Frame:Destroy()
	end
	table.clear(self.Rows)
	local order = 0
	local controller = self.Controller
	local invite = if controller and controller.Mode == "Hub" then controller.Invites[1] else nil
	if invite then
		order += 1
		self:_inviteRow(order, invite)
	end
	for _, member in self:_others() do
		if order >= MAX_ROWS then
			break
		end
		order += 1
		self:_memberRow(order, member)
	end
	self:_update()
end

function PartyFrames:_update()
	for _, row in self.Rows do
		if row.UserId then
			local other = Players:GetPlayerByUserId(row.UserId)
			local character = other and other.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				row.Bar:Set(humanoid.Health, humanoid.MaxHealth)
				row.Name.TextTransparency = 0
			else
				if humanoid then
					row.Bar:Set(0, 1)
				end
				row.Name.TextTransparency = 0.5 -- dead, between lives, or not streamed in
			end
		end
	end
end

return PartyFrames

-- The Origin button (the 5th action): a SkillSlot fed by the hero's bloodline instead of the weapon school. Hidden
-- until the Awakening. Its cooldown is its own (CombatController:GetOriginCooldown, the server's OriginReadyAt), so a
-- weapon swap never changes it. Used by the HUD skill bar and the touch cluster.
-- While Kindle burns, a small number shows the boosted hits left (player attribute KindleHits).

local Players = game:GetService("Players")

local Theme = require(script.Parent:WaitForChild("Theme"))
local OriginInfo = require(script.Parent:WaitForChild("OriginInfo"))
local SkillSlot = require(script.Parent:WaitForChild("SkillSlot"))

local player = Players.LocalPlayer

local OriginSlot = {}

-- opts: as SkillSlot (Parent, Size, Position, AnchorPoint, Round, KeyHint), plus Combat, State, OnPress and
-- OnVisible(visible: boolean)?. Returns the SkillSlot (Button, Update, SetKeyHint).
function OriginSlot.new(opts: { [string]: any }): any
	local combat = opts.Combat
	local source = {}
	function source.GetSkill(_self, _slot)
		local id, active = combat:GetOrigin()
		if not active then
			return nil, false, 0
		end
		return { Name = active.Name, Icon = active.Icon, Color = OriginInfo.accent(id) }, true, 0
	end
	function source.GetCooldown(_self, _slot)
		return combat:GetOriginCooldown()
	end

	local settings = table.clone(opts)
	settings.Slot = 5
	settings.Combat = source
	local slot = SkillSlot.new(settings)
	slot.Button.Name = "Origin"

	local hits = Theme.label({
		Name = "Hits",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, if opts.Round then -7 else -3, 1, if opts.Round then -4 else -1),
		Size = UDim2.fromOffset(16, 16),
		Font = Theme.Font.Bold,
		TextSize = SkillSlot.smallText(opts.Size or 46) + 2,
		Visible = false,
		ZIndex = 8,
		Parent = slot.Button,
	})
	Theme.textStroke(hits, 0.1, 1)
	local token = 0
	local function showHits()
		token += 1
		local left = player:GetAttribute("KindleHits")
		local _, active = combat:GetOrigin()
		hits.Visible = typeof(left) == "number" and left > 0 and active ~= nil and active.NextHits ~= nil
		hits.Text = if hits.Visible then tostring(left) else ""
		if hits.Visible then
			-- The server clears the attribute on the next hit only, so an unused Kindle runs out here.
			local mine = token
			task.delay(active.Duration or 8, function()
				if token == mine then
					hits.Visible = false
				end
			end)
		end
	end
	player:GetAttributeChangedSignal("KindleHits"):Connect(showHits)
	showHits()

	local shown: boolean? = nil
	local function refresh()
		slot:Refresh()
		local id = combat:GetOrigin()
		hits.TextColor3 = OriginInfo.accent(id)
		local visible = id ~= nil
		if visible ~= shown then
			shown = visible
			slot.Button.Visible = visible
			if opts.OnVisible then
				opts.OnVisible(visible)
			end
		end
	end
	opts.State.Changed:Connect(function(key)
		if key == "*" or key == "Origin" then
			refresh()
		end
	end)
	refresh()
	return slot
end

return OriginSlot

-- Flying rewards (PLAN-1.0 Stage 1): after a kill, XP motes, coins and item tokens pop out of the monster, hang for a
-- moment, then fly into the player. The loot toasts and the HUD's XP and gold react as they land.
--
-- Visual only. The server has already granted everything, and nothing waits for a flight to finish: every loot line
-- is also on a timer (DEADLINE), so its toast shows even if the flight is dropped, capped or interrupted.
--
-- Where each reward starts:
--   * Loot from a kill carries the monster's Position (Notify "Loot", server, 2026-12-23): it is used as sent. Loot
--     without one is not from a kill (shop, gathering, chest, skinning) and its toast shows at once, with no flight.
--   * XP arrives as Delta("XP") with no position. For each kill the server sends the XP, then the loot, so XP waits
--     JOIN seconds for that loot and starts from the same place.
--   * A kill that dropped nothing leaves its XP alone: it takes an unclaimed recent death (Effect "MonsterDied"), our
--     own killing blows first, then the oldest, waiting up to WAIT seconds because that remote is unreliable. This
--     last case is a guess; a wrong one only means motes from the neighbouring monster.
--
-- Bosses: loot and XP wait for the fall. Hold(seconds) keeps every reward and toast back that long; it starts by
-- itself when a boss dies (its Health reaches 0, or MonsterDied says Boss) and Effect "BossDefeated" sets the real time.
--
-- Budget: pooled parts moved by one RenderStepped loop that only runs while something flies; CAP per VfxQuality tier.
-- Past half the cap each reward sends a single flier. At the cap there is no flier and the toast shows at once.
--
-- API: Setup(getFolder, stateController); MonsterDied(payload); Loot(lines, deliver, position?); Hold(seconds);
-- Landed signal
-- (kind: "XP" | "Gold" | "Item").

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = Shared:WaitForChild("Data")
local Items = require(Data:WaitForChild("Items")) :: any
local Weapons = require(Data:WaitForChild("Weapons")) :: any
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local ItemInfo = require(UI:WaitForChild("ItemInfo"))
local VfxQuality = require(script.Parent:WaitForChild("VfxQuality"))

local player = Players.LocalPlayer

-- Matching (seconds)
local WINDOW_MINE = 0.6 -- how long a death we caused can still be claimed
local WINDOW_OTHER = 0.25 -- somebody else's killing blow: shorter, it may have nothing to do with us
local JOIN = 0.05 -- how long XP waits for the loot of the same kill
local WAIT = 0.15 -- how long XP without loot waits for a death to arrive
local WARM_DELAY = 4.5 -- seconds after Setup before the pools fill
local KEEP = 1 -- how long a death is remembered, claimed or not
local SAME_SPOT = 1 -- studs: a loot Position this close to a death is that death

-- Flight (seconds)
local POP = 0.32
local HANG = 0.22
local HOME_MIN, HOME_MAX = 0.34, 0.6 -- by distance
local START = 0.12 -- after the flash
local BOSS_START = 0.4
local DEADLINE = 2.2 -- a toast never waits longer than this

local BOSS_HOLD = 2.5 -- until Effect "BossDefeated" says otherwise

local CAP = { High = 60, Med = 36, Low = 16 }
local XP_MOTES = { High = 6, Med = 4, Low = 2 }
local COINS = { High = 4, Med = 3, Low = 1 }
local BOSS_COUNT = 2
local MAX_TOKENS = 5 -- item tokens per kill; further lines land with the last one

local DEFAULT_SIZE = Vector3.new(3, 3, 3)
local XP_COLOR = Color3.fromRGB(14, 186, 104) -- darker than Theme's emerald: Neon lifts it back to that green
local COIN_COLOR = Color3.fromRGB(255, 196, 64)
local COIN_EDGE = Color3.fromRGB(140, 92, 20)
local COIN_LIGHT = Color3.fromRGB(255, 232, 150)

local RewardFlight = {}
RewardFlight.Landed = Signal.new()

export type Line = { Id: string, Count: number } -- Id "Gold" for gold
type Deliver = (id: string, count: number) -> ()
type Death = {
	Position: Vector3,
	Size: Vector3,
	Boss: boolean,
	Mine: boolean,
	Time: number,
	Claimed: boolean,
	Early: boolean?,
}
type Gain = { Time: number, Sent: boolean } -- one XP delta
type Kind = "XP" | "Gold" | "Item"
type Flier = {
	Kind: Kind,
	Part: BasePart,
	Start: number,
	From: Vector3,
	Apex: Vector3,
	Bend: Vector3,
	Hang: number,
	Home: number,
	Phase: number,
	Shown: boolean,
	OnLand: (() -> ())?,
}

local getFolder: () -> Instance

-- Fliers ----------------------------------------------------------------------------------------------

local pools: { [string]: { BasePart } } = { XP = {}, Gold = {}, Item = {} }
local active: { Flier } = {}
local loop: RBXScriptConnection? = nil
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

local function basePart(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Transparency = 1
	return part
end

local function build(kind: Kind): BasePart
	if kind == "XP" then
		local part = basePart("XPMote")
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.one * 0.5
		part.Color = XP_COLOR
		local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
		top.Position = Vector3.new(0, 0.16, 0)
		bottom.Position = Vector3.new(0, -0.16, 0)
		top.Parent, bottom.Parent = part, part
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = top, bottom
		trail.Color = ColorSequence.new(XP_COLOR)
		trail.Transparency = NumberSequence.new(0.35, 1)
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Lifetime = 0.18
		trail.LightEmission = 0.8
		trail.FaceCamera = true
		trail.Enabled = false
		trail.Parent = part
		return part
	elseif kind == "Gold" then
		-- Drawn, like the item token: a Neon coin washed out to a plain yellow blob. step() narrows Disc to spin it.
		local part = basePart("Coin")
		part.Size = Vector3.one * 0.2
		local gui = Theme.create("BillboardGui", {
			Name = "Token",
			Size = UDim2.new(0.75, 8, 0.75, 8),
			LightInfluence = 0,
			MaxDistance = 160,
			Enabled = false,
			Parent = part,
		})
		local disc = Theme.create("Frame", {
			Name = "Disc",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.9, 0.9),
			BackgroundColor3 = COIN_COLOR,
			BorderSizePixel = 0,
			Parent = gui,
		})
		Theme.corner(disc, UDim.new(0.5, 0))
		Theme.stroke(disc, COIN_EDGE, 0, 2)
		local rim = Theme.create("Frame", {
			Name = "Rim",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.6, 0.6),
			BackgroundTransparency = 1,
			Parent = disc,
		})
		Theme.corner(rim, UDim.new(0.5, 0))
		Theme.stroke(rim, COIN_LIGHT, 0, 1.5)
		return part
	end
	-- An invisible carrier with a token drawn like an inventory cell. The pixel offset keeps it readable on phones.
	local part = basePart("ItemToken")
	part.Size = Vector3.one * 0.2
	local gui = Instance.new("BillboardGui")
	gui.Name = "Token"
	gui.Size = UDim2.new(1.1, 10, 1.1, 10)
	gui.LightInfluence = 0
	gui.MaxDistance = 160
	gui.Enabled = false
	gui.Parent = part
	local frame = Theme.create("Frame", {
		Name = "Cell",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.PanelDeep,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Parent = gui,
	})
	Theme.corner(frame, UDim.new(0.2, 0))
	Theme.stroke(frame, Theme.Color.Text, 0.15, 1.5)
	Theme.create("ImageLabel", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.8, 0.8),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	Theme.label({
		Name = "Initials",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.7, 0.6),
		Font = Theme.Font.Bold,
		TextScaled = true,
		Parent = frame,
	})
	return part
end

-- Item icons are not drawn yet: the token shows the item's initials in its rarity colour, like the inventory, and
-- switches to def.Icon by itself once Data/Items has one.
local function dressToken(part: BasePart, id: string)
	local gui = part:FindFirstChild("Token") :: any
	local def = Items[id] or Weapons.Items[id]
	local rarity = ItemInfo.rarityColor(def and def.Rarity)
	local icon = if def and typeof(def.Icon) == "string" then def.Icon else ""
	local cell = gui.Cell
	cell.UIStroke.Color = rarity
	cell.Icon.Image = icon
	cell.Initials.Text = if icon == "" then ItemInfo.initials(def and def.Name or id) else ""
	cell.Initials.TextColor3 = rarity
end

local function setShown(flier: Flier, shown: boolean)
	local part = flier.Part
	flier.Shown = shown
	if flier.Kind ~= "XP" then
		(part :: any).Token.Enabled = shown
		return
	end
	part.Transparency = if shown then 0 else 1
	local trail = (part :: any).Trail :: Trail
	trail:Clear() -- no streak from where this pooled mote was last used
	trail.Enabled = shown and VfxQuality.tier() == "High"
end

-- Where rewards land: the middle of our character, or nil while there is none.
local function chest(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function finish(index: number, landed: boolean)
	local flier = active[index]
	active[index] = active[#active]
	active[#active] = nil
	setShown(flier, false)
	table.insert(pools[flier.Kind], flier.Part)
	if flier.OnLand then
		task.spawn(flier.OnLand)
	end
	if landed then
		RewardFlight.Landed:Fire(flier.Kind)
	end
end

local function step()
	local now = os.clock()
	local target = chest()
	table.clear(moveParts)
	table.clear(moveFrames)
	for i = #active, 1, -1 do
		local flier = active[i]
		local t = now - flier.Start
		if not target then
			finish(i, false) -- died or left: drop the flight, show the toast
			continue
		elseif t < 0 then
			continue
		elseif t >= POP + flier.Hang + flier.Home then
			finish(i, true)
			continue
		end
		local position
		if t < POP then
			local a = t / POP
			local out = 1 - (1 - a) ^ 2
			position = flier.From:Lerp(flier.Apex, out) + Vector3.new(0, math.sin(a * math.pi) * 0.9, 0)
		elseif t < POP + flier.Hang then
			local a = (t - POP) / flier.Hang
			position = flier.Apex + Vector3.new(0, math.sin(a * math.pi) * 0.15, 0)
		else
			-- Slow off the mark, then fast: a curve through Bend that keeps aiming at the moving player.
			local a = ((t - POP - flier.Hang) / flier.Home) ^ 2.2
			position = flier.Apex:Lerp(flier.Bend, a):Lerp(flier.Bend:Lerp(target, a), a)
		end
		local frame = CFrame.new(position)
		if flier.Kind == "Gold" then
			local width = math.max(0.14, math.abs(math.cos(flier.Phase + t * 8)));
			(flier.Part :: any).Token.Disc.Size = UDim2.fromScale(0.9 * width, 0.9)
		end
		if flier.Shown then
			table.insert(moveParts, flier.Part)
			table.insert(moveFrames, frame)
		else
			flier.Part.CFrame = frame -- in place before it shows, so the trail starts here
			setShown(flier, true)
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if #active == 0 and loop then
		loop:Disconnect()
		loop = nil
	end
end

local function capacity(): number
	return CAP[VfxQuality.tier()] or CAP.Low
end

-- Sends `count` fliers of a kind out of `death`; fewer when it is crowded. `delay` staggers the kinds. onLand runs for
-- each one as it ends. Returns how many left.
local function launch(kind: Kind, death: Death, count: number, delay: number, onLand: (() -> ())?, id: string?): number
	local target = chest()
	if not target then
		return 0
	end
	local cap = capacity()
	if #active > cap / 2 then
		count = 1
	end
	count = math.min(count, cap - #active)
	local base = death.Position + Vector3.new(0, death.Size.Y * 0.25, 0)
	local reach = math.clamp(math.max(death.Size.X, death.Size.Z) * 0.5, 1, 5)
	local now = os.clock()
	for i = 1, count do
		local part = table.remove(pools[kind])
		if not part or not part.Parent then
			part = build(kind)
			part.Parent = getFolder()
		end
		if kind == "Item" and id then
			dressToken(part, id)
		end
		local angle = (i + math.random()) / count * math.pi * 2
		local flat = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local lift = if kind == "Item" then 2.2 else 1.2 + math.random() * 1.2
		local apex = base + flat * (reach + math.random() * 1.2) + Vector3.new(0, lift, 0)
		table.insert(active, {
			Kind = kind,
			Part = part,
			Start = now + delay + math.random() * 0.08,
			From = base,
			Apex = apex,
			Bend = apex + flat * 1.5 + Vector3.new(0, 1.6, 0),
			Hang = HANG + (i - 1) * 0.04,
			Home = math.clamp((target - apex).Magnitude / 60, HOME_MIN, HOME_MAX),
			Phase = math.random() * 6.28,
			Shown = false,
			OnLand = onLand,
		})
	end
	if #active > 0 and not loop then
		loop = RunService.RenderStepped:Connect(step)
	end
	return math.max(count, 0)
end

-- Matching --------------------------------------------------------------------------------------------

local deaths: { Death } = {} -- recent, oldest first
local waiting: { Gain } = {} -- XP without loot or a death yet, oldest first
local lastGain: Gain? = nil
local lastXP: any = nil

local function forgetOld(now: number)
	while deaths[1] and (now - deaths[1].Time > KEEP or #deaths > 40) do
		table.remove(deaths, 1)
	end
end

-- An unclaimed recent death: our own killing blows first, then the oldest.
local function takeDeath(): Death?
	local now = os.clock()
	forgetOld(now)
	local other: Death? = nil
	for _, death in deaths do
		if not death.Claimed then
			local age = now - death.Time
			if death.Mine and age <= WINDOW_MINE then
				death.Claimed = true
				return death
			elseif not death.Mine and age <= WINDOW_OTHER and not other then
				other = death
			end
		end
	end
	if other then
		other.Claimed = true
	end
	return other
end

local function deathAt(position: Vector3): Death?
	local best: Death? = nil
	local bestDistance = SAME_SPOT
	for _, death in deaths do
		local distance = (death.Position - position).Magnitude
		if distance <= bestDistance then
			best, bestDistance = death, distance
		end
	end
	return best
end

local function tierCount(counts: { [string]: number }, death: Death): number
	local count = counts[VfxQuality.tier()] or counts.Low
	return if death.Boss then count * BOSS_COUNT else count
end

local holdUntil = 0

-- Seconds rewards still wait. A boss at 0 Health that is still here has died this very moment: its loot can arrive
-- before any of the (unreliable) effects.
local function held(): number
	local now = os.clock()
	if now >= holdUntil then
		for _, monster in CollectionService:GetTagged("Monster") do
			if monster:GetAttribute("Boss") == true and monster:GetAttribute("Health") == 0 then
				holdUntil = now + BOSS_HOLD
				break
			end
		end
	end
	return math.max(0, holdUntil - now)
end

local function startDelay(death: Death): number
	local wait = held()
	return if wait > 0 then wait elseif death.Boss then BOSS_START else START
end

local function sendXP(death: Death)
	launch("XP", death, tierCount(XP_MOTES, death), startDelay(death), nil)
end

-- Hands every line to the toasts exactly once: when its flier lands, or at DEADLINE.
local function sendLoot(death: Death, lines: { Line }, deliver: Deliver)
	local start = startDelay(death)
	local tokens = 0
	local previous: { Line }? = nil -- the lines riding on the last token
	for _, line in lines do
		if line.Id ~= "Gold" and tokens >= MAX_TOKENS and previous then
			table.insert(previous, line)
			continue
		end
		local riding = { line }
		local done = false
		local function land()
			if done then
				return
			end
			done = true
			for _, entry in riding do
				deliver(entry.Id, entry.Count)
			end
		end
		task.delay(DEADLINE + start, land)
		local sent
		if line.Id == "Gold" then
			-- More coins for more gold, up to the tier's count: 1-3 gold one coin, 4-8 two, 9+ more.
			local coins = math.min(tierCount(COINS, death), math.max(1, math.floor(math.sqrt(line.Count))))
			sent = launch("Gold", death, coins, start + 0.05, land)
		else
			tokens += 1
			previous = riding
			sent = launch("Item", death, 1, start + 0.1 + tokens * 0.06, land, line.Id)
		end
		if sent == 0 then
			task.delay(held(), land) -- never at once: later lines may still join this one
		end
	end
end

local function onXP()
	local gain: Gain = { Time = os.clock(), Sent = false }
	lastGain = gain
	task.delay(JOIN, function()
		if gain.Sent then
			return -- left with its loot
		end
		local death = takeDeath()
		if death then
			gain.Sent = true
			sendXP(death)
			return
		end
		table.insert(waiting, gain)
		task.delay(WAIT, function()
			local index = table.find(waiting, gain)
			if index then
				table.remove(waiting, index) -- not from a kill (a quest, say)
			end
		end)
	end)
end

-- API -------------------------------------------------------------------------------------------------

function RewardFlight.Setup(folderGetter: () -> Instance, state: any)
	getFolder = folderGetter
	-- Build a kill's worth of fliers ahead of time, one a frame, so the first kill doesn't hitch.
	task.delay(WARM_DELAY, function()
		local tier = VfxQuality.tier()
		local wanted = { XP = 2 * (XP_MOTES[tier] or XP_MOTES.Low), Gold = 2 * (COINS[tier] or COINS.Low), Item = 2 }
		for kind, count in wanted do
			for _ = 1, count do
				local part = build(kind :: Kind)
				part.Parent = getFolder()
				table.insert(pools[kind], part)
				RunService.Heartbeat:Wait()
			end
		end
	end)
	if typeof(state) ~= "table" or not state.Changed then
		return
	end
	lastXP = state:Get("XP")
	state.Changed:Connect(function(key)
		if key ~= "XP" and key ~= "*" then
			return
		end
		local xp = state:Get("XP")
		local changed = xp ~= lastXP
		lastXP = xp
		-- A lower number is a level-up (the Level delta follows), still a gain. A snapshot is not.
		if key == "XP" and changed then
			onXP()
		end
	end)
end

-- Keeps rewards and their toasts back for `seconds` from now (Effect "BossDefeated").
function RewardFlight.Hold(seconds: number)
	holdUntil = math.max(holdUntil, os.clock() + math.clamp(seconds, 0, 5))
end

-- payload: the Effect("MonsterDied") table; Position is required.
function RewardFlight.MonsterDied(payload: { [string]: any })
	local now = os.clock()
	forgetOld(now)
	local death: Death = {
		Position = payload.Position,
		Size = if typeof(payload.Size) == "Vector3" then payload.Size else DEFAULT_SIZE,
		Boss = payload.Boss == true,
		Mine = payload.KillerId == player.UserId,
		Time = now,
		Claimed = false,
	}
	if death.Boss and held() <= 0 then
		RewardFlight.Hold(BOSS_HOLD)
	end
	local known = deathAt(death.Position)
	if known and known.Early then
		known.Early = nil -- its loot got here first and has already left
		return
	end
	local gain = table.remove(waiting, 1)
	if gain then
		gain.Sent = true
		death.Claimed = true
		sendXP(death)
	end
	table.insert(deaths, death)
end

-- Loot lines from Notify("Loot"). deliver(id, count) shows a line's toast and is called exactly once per line, within
-- DEADLINE at the latest. position: where the monster died; nil when the loot is not from a kill.
function RewardFlight.Loot(lines: { Line }, deliver: Deliver, position: Vector3?)
	if not position then
		local function show()
			for _, line in lines do
				deliver(line.Id, line.Count)
			end
		end
		local wait = held() -- a boss's own reward (world boss) has no position
		if wait > 0 then
			task.delay(wait, show)
		else
			show()
		end
		return
	end
	local now = os.clock()
	forgetOld(now)
	local death = deathAt(position)
	if not death then
		-- MonsterDied is late or lost: go by the position alone.
		death = {
			Position = position,
			Size = DEFAULT_SIZE,
			Boss = false,
			Mine = true,
			Time = now,
			Claimed = true,
			Early = true,
		}
		table.insert(deaths, death)
	end
	local from = death :: Death
	from.Claimed = true
	local gain = lastGain
	if gain and not gain.Sent and now - gain.Time <= JOIN then
		gain.Sent = true
		sendXP(from)
	end
	sendLoot(from, lines, deliver)
end

return RewardFlight

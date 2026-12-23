-- Models for one chunk (session K): trees, rocks, cliffs, edges, and the far wonder. Run in Edit after map.lua, with 06-pieces-data.lua loaded.
-- A model that G has not delivered yet becomes a named marker in ServerStorage.K_Markers, so the script can simply run again later.
local C, P = assert(_G.KC, "run 02-data.lua first"), assert(_G.KP, "run 06-pieces-data.lua first")
assert(game.PlaceId == C.place or game.PlaceId == 0, "wrong Place: this chunk belongs to " .. C.place)
local CH = game:GetService("ChangeHistoryService") CH:SetWaypoint("K " .. C.name .. " pieces: before")
local Env = assert(game.ServerStorage:FindFirstChild("Assets"), "no Assets Package"):FindFirstChild("Environment")
local function folder(p, n) local f = p:FindFirstChild(n) if not f then f = Instance.new("Folder") f.Name = n f.Parent = p end return f end
local D = folder(folder(workspace, "Map"), "Dressing") local old = D:FindFirstChild(C.name) if old then old:Destroy() end local root = folder(D, C.name)
local K = folder(game.ServerStorage, "K_Markers") local oldK = K:FindFirstChild(C.name) if oldK then oldK:Destroy() end local marks = folder(K, C.name)
-- always loaded: only what the first view needs, because the portal can be more than 1024 studs away
local KEEP = { GiantElder_Far = true, ForgeGate = true, ForgeCulvert = true, Metalfall = true, MetalRiver = true, SmokeColumn = true, AnvilMountain = true }
local NOHIT = { SmokeColumn = true, MetalRiver = true, Metalfall = true, GiantElder_Far = true, EdgeTrunks = true, EdgeCliffSnow = true, AnvilMountain = true }
local placed, waiting, n = 0, {}, 0
for kit, list in P do
	local far = string.sub(kit, -4) == "_Far" local t = Env:FindFirstChild(kit, true) or (far and KEEP[kit] and Env:FindFirstChild(string.sub(kit, 1, -5), true)) local f = folder(t and root or marks, kit)
	for i, q in list do
		local cf = CFrame.new(q[1], q[2], q[3]) * CFrame.Angles(0, math.rad(q[4]), 0)
		if t then
			local m = t:Clone() if m:IsA("Model") then if q[5] ~= 1 then m:ScaleTo(q[5]) end m:PivotTo(cf) if KEEP[kit] then m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent end else m.CFrame = cf end
			local parts = m:IsA("BasePart") and { m } or m:GetDescendants()
			for _, d in parts do if d:IsA("BasePart") then d.Anchored = true if far or NOHIT[kit] then d.CanCollide = false d.CanTouch = false d.CanQuery = false d.CastShadow = false end end end
			m.Name = kit .. "_" .. i m.Parent = f placed += 1
		else local v = Instance.new("CFrameValue") v.Name = kit .. "_" .. i v.Value = cf v:SetAttribute("Scale", q[5]) v.Parent = f waiting[kit] = (waiting[kit] or 0) + 1 end
		n += 1 if n % 60 == 0 then task.wait() end
	end
end
CH:SetWaypoint("K " .. C.name .. " pieces: after")
local w = {} for k, c in waiting do table.insert(w, k .. " " .. c) end table.sort(w)
return "placed " .. placed .. " of " .. n .. "\nwaiting for models: " .. (#w > 0 and table.concat(w, ", ") or "none")

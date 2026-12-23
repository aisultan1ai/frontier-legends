-- Luau twin of paint.py: paints a 585x559 classic clothing template into an EditableImage.
-- Same ops, same order, same float math -> same pixels as the PNG.
local AS = game:GetService("AssetService")
local W, H = 585, 559
local M32 = 4294967296
local floor, ceil, sqrt, min, max = math.floor, math.ceil, math.sqrt, math.min, math.max

local function hsh(x, y, s)
	local v = bit32.bxor((x * 73856093) % M32, (y * 19349663) % M32, (s * 83492791) % M32)
	v = bit32.bxor(v, bit32.rshift(v, 13))
	v = (v * 1048573 + 12345) % M32
	v = bit32.bxor(v, bit32.rshift(v, 16))
	return v / M32
end

local function paint(opstr)
	local N = W * H
	local R, G, B, A = table.create(N, 0), table.create(N, 0), table.create(N, 0), table.create(N, 0)
	local function blend(i, r, g, b, al)
		if al >= 1 then
			R[i] = r; G[i] = g; B[i] = b; A[i] = 255
		elseif al > 0 then
			R[i] = R[i] * (1 - al) + r * al
			G[i] = G[i] * (1 - al) + g * al
			B[i] = B[i] * (1 - al) + b * al
			if al * 255 > A[i] then A[i] = al * 255 end
		end
	end
	local function mul(i, f)
		if A[i] > 0 then R[i] *= f; G[i] *= f; B[i] *= f end
	end
	local function clip(x, y, w, h)
		return max(0, x), max(0, y), min(W, x + w), min(H, y + h)
	end
	local n = 0
	for opText in string.gmatch(opstr, "[^;]+") do
		n += 1
		if n % 40 == 0 then task.wait() end
		local f = string.split(opText, ",")
		local k = f[1]
		local p = {}
		for j = 2, #f do p[j - 1] = tonumber(f[j]) end
		if k == "r" then
			local x, y, w, h, r, g, b, a = table.unpack(p)
			local x0, y0, x1, y1 = clip(x, y, w, h)
			for py = y0, y1 - 1 do for px = x0, x1 - 1 do blend(py * W + px + 1, r, g, b, a / 255) end end
		elseif k == "x" then
			local x0, y0, x1, y1 = clip(p[1], p[2], p[3], p[4])
			for py = y0, y1 - 1 do for px = x0, x1 - 1 do
				local i = py * W + px + 1; R[i] = 0; G[i] = 0; B[i] = 0; A[i] = 0
			end end
		elseif k == "n" then
			local x, y, w, h, amp, sc, sd = table.unpack(p)
			local x0, y0, x1, y1 = clip(x, y, w, h)
			for py = y0, y1 - 1 do for px = x0, x1 - 1 do
				local nn = hsh(px // sc, py // sc, sd)
				mul(py * W + px + 1, 1 + amp * (2 * nn - 1))
			end end
		elseif k == "v" then
			local x, y, w, h, t, bt = table.unpack(p)
			local x0, y0, x1, y1 = clip(x, y, w, h)
			for py = y0, y1 - 1 do
				local ff = t + (bt - t) * ((py - y) / max(h - 1, 1))
				for px = x0, x1 - 1 do mul(py * W + px + 1, ff) end
			end
		elseif k == "g" then
			local x, y, w, h, l, rt = table.unpack(p)
			local x0, y0, x1, y1 = clip(x, y, w, h)
			for px = x0, x1 - 1 do
				local ff = l + (rt - l) * ((px - x) / max(w - 1, 1))
				for py = y0, y1 - 1 do mul(py * W + px + 1, ff) end
			end
		elseif k == "e" then
			local x, y, w, h, wd, m = table.unpack(p)
			local x0, y0, x1, y1 = clip(x, y, w, h)
			for py = y0, y1 - 1 do for px = x0, x1 - 1 do
				local d = min(px - x, x + w - 1 - px, py - y, y + h - 1 - py)
				if d < wd then mul(py * W + px + 1, m + (1 - m) * (d / wd)) end
			end end
		elseif k == "t" then
			local ax, ay, bx, by, cx, cy, r, g, b, a = table.unpack(p)
			local mnx = max(0, floor(min(ax, bx, cx))); local mxx = min(W - 1, ceil(max(ax, bx, cx)))
			local mny = max(0, floor(min(ay, by, cy))); local mxy = min(H - 1, ceil(max(ay, by, cy)))
			for py = mny, mxy do for px = mnx, mxx do
				local qx, qy = px + 0.5, py + 0.5
				local d1 = (qx - bx) * (ay - by) - (ax - bx) * (qy - by)
				local d2 = (qx - cx) * (by - cy) - (bx - cx) * (qy - cy)
				local d3 = (qx - ax) * (cy - ay) - (cx - ax) * (qy - ay)
				local neg = d1 < 0 or d2 < 0 or d3 < 0
				local pos = d1 > 0 or d2 > 0 or d3 > 0
				if not (neg and pos) then blend(py * W + px + 1, r, g, b, a / 255) end
			end end
		elseif k == "l" then
			local ax, ay, bx, by, wd, r, g, b, a = table.unpack(p)
			local hw = wd / 2
			local mnx = max(0, floor(min(ax, bx) - hw)); local mxx = min(W - 1, ceil(max(ax, bx) + hw))
			local mny = max(0, floor(min(ay, by) - hw)); local mxy = min(H - 1, ceil(max(ay, by) + hw))
			local dx, dy = bx - ax, by - ay; local L2 = dx * dx + dy * dy
			for py = mny, mxy do for px = mnx, mxx do
				local qx, qy = px + 0.5, py + 0.5
				local t = 0
				if L2 > 0 then t = ((qx - ax) * dx + (qy - ay) * dy) / L2; t = min(1, max(0, t)) end
				local ex, ey = qx - (ax + t * dx), qy - (ay + t * dy)
				if sqrt(ex * ex + ey * ey) <= hw then blend(py * W + px + 1, r, g, b, a / 255) end
			end end
		elseif k == "c" or k == "s" then
			local cx, cy, rad, r, g, b, a = table.unpack(p)
			for py = max(0, floor(cy - rad)), min(H - 1, ceil(cy + rad)) do
				for px = max(0, floor(cx - rad)), min(W - 1, ceil(cx + rad)) do
					local ex, ey = px + 0.5 - cx, py + 0.5 - cy
					local d = sqrt(ex * ex + ey * ey)
					if d <= rad then
						local al = a / 255
						if k == "s" then al = al * (1 - d / rad) end
						blend(py * W + px + 1, r, g, b, al)
					end
				end
			end
		elseif k == "h" or k == "u" then
			local x, y, w, h, sp, off, dash, r, g, b, a = table.unpack(p)
			local x0, y0, x1, y1 = clip(x, y, w, h)
			for py = y0, y1 - 1 do for px = x0, x1 - 1 do
				local along = (k == "h") and (px - x) or (py - y)
				local across = (k == "h") and (py - y) or (px - x)
				if across % sp == off and (dash == 0 or (along // dash) % 2 == 0) then
					blend(py * W + px + 1, r, g, b, a / 255)
				end
			end end
		elseif k == "m" then
			local x, y, w, h = table.unpack(p)
			local x0, y0, x1, y1 = clip(x, y, w, h)
			for py = y0, y1 - 1 do for px = x0, x1 - 1 do
				local ry = py - y
				local cond = (ry % 4 == 0) or ((px - x + ((ry // 4) % 2) * 2) % 4 == 0)
				mul(py * W + px + 1, cond and 0.55 or 1.12)
			end end
		end
	end
	local buf = buffer.create(N * 4)
	for i = 1, N do
		local o = (i - 1) * 4
		if A[i] > 0 then
			buffer.writeu8(buf, o, min(255, max(0, floor(R[i] + 0.5))))
			buffer.writeu8(buf, o + 1, min(255, max(0, floor(G[i] + 0.5))))
			buffer.writeu8(buf, o + 2, min(255, max(0, floor(B[i] + 0.5))))
			buffer.writeu8(buf, o + 3, min(255, max(0, floor(A[i] + 0.5))))
		end
	end
	local ei = AS:CreateEditableImage({ Size = Vector2.new(W, H) })
	ei:WritePixelsBuffer(Vector2.zero, Vector2.new(W, H), buf)
	return ei
end

-- Show templates on an R6 rig via SurfaceGuis (classic template faces map 1:1 onto R6 blocks).
local TORSO = { U = {231, 8, 128, 64}, F = {231, 74, 128, 128}, D = {231, 204, 128, 64}, R = {165, 74, 64, 128}, B = {427, 74, 128, 128}, L = {361, 74, 64, 128} }
local RLIMB = { L = {19, 355, 64, 128}, B = {85, 355, 64, 128}, R = {151, 355, 64, 128}, F = {217, 355, 64, 128}, U = {217, 289, 64, 64}, D = {217, 485, 64, 64} }
local LLIMB = { F = {308, 355, 64, 128}, L = {374, 355, 64, 128}, B = {440, 355, 64, 128}, R = {506, 355, 64, 128}, U = {308, 289, 64, 64}, D = {308, 485, 64, 64} }
local FACE = { F = Enum.NormalId.Front, B = Enum.NormalId.Back, L = Enum.NormalId.Left, R = Enum.NormalId.Right, U = Enum.NormalId.Top, D = Enum.NormalId.Bottom }

local function decal(part, key, rect, ei, z)
	local sg = part:FindFirstChild("Tex_" .. key)
	if not sg then
		sg = Instance.new("SurfaceGui")
		sg.Name = "Tex_" .. key
		sg.Face = FACE[key]
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 64
		sg.LightInfluence = 1
		sg.Parent = part
	end
	local im = Instance.new("ImageLabel")
	im.BackgroundTransparency = 1
	im.Size = UDim2.fromScale(1, 1)
	im.ImageContent = Content.fromObject(ei)
	im.ImageRectOffset = Vector2.new(rect[1], rect[2])
	im.ImageRectSize = Vector2.new(rect[3], rect[4])
	im.ZIndex = z
	im.Parent = sg
end

local function dress(model, shirt, pants)
	local map = {
		{ "Torso", TORSO, pants, 1 }, { "Torso", TORSO, shirt, 2 },
		{ "Right Arm", RLIMB, shirt, 1 }, { "Left Arm", LLIMB, shirt, 1 },
		{ "Right Leg", RLIMB, pants, 1 }, { "Left Leg", LLIMB, pants, 1 },
	}
	for _, m in ipairs(map) do
		local part = model:FindFirstChild(m[1])
		if part then
			for key, rect in pairs(m[2]) do decal(part, key, rect, m[3], m[4]) end
		end
	end
end

_G.G_PAINT = paint
_G.G_DRESS = dress
return "painter ready"

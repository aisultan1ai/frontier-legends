--!strict
-- Argument checks for every remote, run before any game logic (GDD 15.3).

local Validate = {}

function Validate.finite(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Validate.integer(n: any, lo: number, hi: number): boolean
	return Validate.finite(n) and n % 1 == 0 and n >= lo and n <= hi
end

function Validate.oneOf(v: any, list: { string }): boolean
	return typeof(v) == "string" and table.find(list, v) ~= nil
end

function Validate.unitVector(v: any): boolean
	return typeof(v) == "Vector3"
		and Validate.finite(v.X)
		and Validate.finite(v.Y)
		and Validate.finite(v.Z)
		and math.abs(v.Magnitude - 1) < 0.05
end

function Validate.shortString(v: any, maxLength: number): boolean
	return typeof(v) == "string" and #v > 0 and #v <= maxLength
end

return Validate

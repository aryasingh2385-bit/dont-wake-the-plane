-- Roblox datatype stand-ins with real math (Vector3, CFrame, Color3, ...).
local D = {}

-------------------------------------------------------------------------------
-- Vector3
-------------------------------------------------------------------------------
local V3 = {}
local V3mt = {}
local function v3(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0, __type = "Vector3" }, V3mt)
end
V3mt.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif k == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		if m == 0 then
			return v3(0 / 0, 0 / 0, 0 / 0)
		end
		return v3(v.X / m, v.Y / m, v.Z / m)
	end
	return V3[k]
end
V3mt.__add = function(a, b)
	assert(type(b) == "table" and b.__type == "Vector3", "Vector3 + non-Vector3")
	return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3mt.__sub = function(a, b)
	assert(type(b) == "table" and b.__type == "Vector3", "Vector3 - non-Vector3")
	return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V3mt.__mul = function(a, b)
	if type(a) == "number" then
		return v3(b.X * a, b.Y * a, b.Z * a)
	elseif type(b) == "number" then
		return v3(a.X * b, a.Y * b, a.Z * b)
	end
	assert(b.__type == "Vector3", "Vector3 * bad")
	return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3mt.__div = function(a, b)
	if type(b) == "number" then
		return v3(a.X / b, a.Y / b, a.Z / b)
	end
	return v3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V3mt.__unm = function(a)
	return v3(-a.X, -a.Y, -a.Z)
end
V3mt.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
V3mt.__tostring = function(a)
	return string.format("%.2f, %.2f, %.2f", a.X, a.Y, a.Z)
end
function V3.Dot(a, b)
	return a.X * b.X + a.Y * b.Y + a.Z * b.Z
end
function V3.Cross(a, b)
	return v3(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
end
function V3.Lerp(a, b, t)
	return a + (b - a) * t
end
D.Vector3 = { new = v3, zero = v3(0, 0, 0), one = v3(1, 1, 1), xAxis = v3(1, 0, 0), yAxis = v3(0, 1, 0), zAxis = v3(0, 0, 1) }

-------------------------------------------------------------------------------
-- Vector2
-------------------------------------------------------------------------------
local V2mt = {}
local function v2(x, y)
	return setmetatable({ X = x or 0, Y = y or 0, __type = "Vector2" }, V2mt)
end
V2mt.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y)
	end
	return nil
end
V2mt.__add = function(a, b)
	return v2(a.X + b.X, a.Y + b.Y)
end
V2mt.__sub = function(a, b)
	return v2(a.X - b.X, a.Y - b.Y)
end
V2mt.__mul = function(a, b)
	if type(b) == "number" then
		return v2(a.X * b, a.Y * b)
	end
	return v2(a.X * b.X, a.Y * b.Y)
end
V2mt.__div = function(a, b)
	if type(b) == "number" then
		return v2(a.X / b, a.Y / b)
	end
	return v2(a.X / b.X, a.Y / b.Y)
end
D.Vector2 = { new = v2, zero = v2(0, 0), one = v2(1, 1) }

-------------------------------------------------------------------------------
-- CFrame (position + row-major 3x3 rotation)
-------------------------------------------------------------------------------
local CF = {}
local CFmt = {}
local function cf(p, r)
	return setmetatable({ p = p, r = r, __type = "CFrame" }, CFmt)
end
local I = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
local function mulR(a, b)
	local o = {}
	for i = 0, 2 do
		for j = 0, 2 do
			local s = 0
			for k = 0, 2 do
				s += a[i * 3 + k + 1] * b[k * 3 + j + 1]
			end
			o[i * 3 + j + 1] = s
		end
	end
	return o
end
local function rotV(r, v)
	return v3(r[1] * v.X + r[2] * v.Y + r[3] * v.Z, r[4] * v.X + r[5] * v.Y + r[6] * v.Z, r[7] * v.X + r[8] * v.Y + r[9] * v.Z)
end
local function transpose(r)
	return { r[1], r[4], r[7], r[2], r[5], r[8], r[3], r[6], r[9] }
end
CFmt.__index = function(c, k)
	if k == "Position" then
		return c.p
	elseif k == "X" then
		return c.p.X
	elseif k == "Y" then
		return c.p.Y
	elseif k == "Z" then
		return c.p.Z
	elseif k == "LookVector" then
		return v3(-c.r[3], -c.r[6], -c.r[9])
	elseif k == "UpVector" then
		return v3(c.r[2], c.r[5], c.r[8])
	elseif k == "RightVector" then
		return v3(c.r[1], c.r[4], c.r[7])
	elseif k == "Rotation" then
		return cf(v3(0, 0, 0), c.r)
	end
	return CF[k]
end
CFmt.__mul = function(a, b)
	if b.__type == "CFrame" then
		return cf(a.p + rotV(a.r, b.p), mulR(a.r, b.r))
	elseif b.__type == "Vector3" then
		return a.p + rotV(a.r, b)
	end
	error("CFrame * bad operand")
end
CFmt.__add = function(a, b)
	assert(b.__type == "Vector3", "CFrame + non-Vector3")
	return cf(a.p + b, a.r)
end
CFmt.__sub = function(a, b)
	assert(b.__type == "Vector3", "CFrame - non-Vector3")
	return cf(a.p - b, a.r)
end
function CF.Inverse(c)
	local rt = transpose(c.r)
	return cf(-rotV(rt, c.p), rt)
end
function CF.Lerp(a, b, t)
	return cf(a.p:Lerp(b.p, t), if t < 0.5 then a.r else b.r)
end
function CF.VectorToWorldSpace(c, v)
	return rotV(c.r, v)
end
function CF.VectorToObjectSpace(c, v)
	return rotV(transpose(c.r), v)
end
function CF.PointToWorldSpace(c, v)
	return c * v
end
function CF.PointToObjectSpace(c, v)
	return c:Inverse() * v
end
function CF.ToObjectSpace(a, b)
	return a:Inverse() * b
end
function CF.ToWorldSpace(a, b)
	return a * b
end
local function angles(rx, ry, rz)
	local cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
	local Rx = { 1, 0, 0, 0, cx, -sx, 0, sx, cx }
	local Ry = { cy, 0, sy, 0, 1, 0, -sy, 0, cy }
	local Rz = { cz, -sz, 0, sz, cz, 0, 0, 0, 1 }
	return cf(v3(0, 0, 0), mulR(mulR(Rx, Ry), Rz))
end
local function lookAt(at, target, up)
	up = up or v3(0, 1, 0)
	local f = (target - at)
	if f.Magnitude < 1e-9 then
		return cf(at, I)
	end
	f = f.Unit
	local r = f:Cross(up)
	if r.Magnitude < 1e-6 then
		r = f:Cross(v3(0, 0, 1))
	end
	r = r.Unit
	local u = r:Cross(f)
	-- columns: right, up, back(-look)
	return cf(at, { r.X, u.X, -f.X, r.Y, u.Y, -f.Y, r.Z, u.Z, -f.Z })
end
D.CFrame = {
	new = function(a, b, c)
		if a == nil then
			return cf(v3(0, 0, 0), I)
		elseif type(a) == "number" then
			return cf(v3(a, b, c), I)
		elseif b ~= nil then
			return lookAt(a, b)
		end
		return cf(a, I)
	end,
	Angles = angles,
	fromEulerAnglesXYZ = angles,
	lookAt = lookAt,
	identity = cf(v3(0, 0, 0), I),
}

-------------------------------------------------------------------------------
-- Color3
-------------------------------------------------------------------------------
local C3 = {}
local C3mt = { __index = C3 }
local function c3(r, g, b)
	return setmetatable({ R = r or 0, G = g or 0, B = b or 0, __type = "Color3" }, C3mt)
end
function C3.Lerp(a, b, t)
	return c3(a.R + (b.R - a.R) * t, a.G + (b.G - a.G) * t, a.B + (b.B - a.B) * t)
end
function C3.ToHSV(c)
	return 0, 0, math.max(c.R, c.G, c.B)
end
D.Color3 = {
	new = c3,
	fromRGB = function(r, g, b)
		assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "Color3.fromRGB needs numbers")
		return c3(r / 255, g / 255, b / 255)
	end,
	fromHSV = function(h, s, v)
		return c3(v, v * (1 - s), v * (1 - s * h))
	end,
}

-------------------------------------------------------------------------------
-- simple value types
-------------------------------------------------------------------------------
local function simple(typeName, fields)
	return function(...)
		local args = { ... }
		local t = { __type = typeName }
		for i, f in fields do
			t[f] = args[i]
		end
		return t
	end
end
local UDmt = {}
local function udim2(xs, xo, ys, yo)
	return setmetatable({ __type = "UDim2", X = { Scale = xs or 0, Offset = xo or 0 }, Y = { Scale = ys or 0, Offset = yo or 0 } }, UDmt)
end
UDmt.__add = function(a, b)
	return udim2(a.X.Scale + b.X.Scale, a.X.Offset + b.X.Offset, a.Y.Scale + b.Y.Scale, a.Y.Offset + b.Y.Offset)
end
UDmt.__sub = function(a, b)
	return udim2(a.X.Scale - b.X.Scale, a.X.Offset - b.X.Offset, a.Y.Scale - b.Y.Scale, a.Y.Offset - b.Y.Offset)
end
D.UDim2 = {
	new = udim2,
	fromScale = function(x, y)
		return udim2(x, 0, y, 0)
	end,
	fromOffset = function(x, y)
		return udim2(0, x, 0, y)
	end,
}
D.UDim = { new = simple("UDim", { "Scale", "Offset" }) }
D.NumberRange = { new = simple("NumberRange", { "Min", "Max" }) }
D.NumberSequence = { new = simple("NumberSequence", { "Keypoints" }) }
D.NumberSequenceKeypoint = { new = simple("NumberSequenceKeypoint", { "Time", "Value" }) }
D.ColorSequence = { new = simple("ColorSequence", { "A", "B" }) }
D.ColorSequenceKeypoint = { new = simple("ColorSequenceKeypoint", { "Time", "Value" }) }
D.TweenInfo = { new = simple("TweenInfo", { "Time", "EasingStyle", "EasingDirection", "RepeatCount", "Reverses", "DelayTime" }) }
D.Region3 = { new = simple("Region3", { "Min", "Max" }) }
D.Rect = { new = simple("Rect", { "Min", "Max" }) }

-------------------------------------------------------------------------------
-- Enum: any path resolves to an EnumItem-like value
-------------------------------------------------------------------------------
local enumCache = {}
local function enumItem(enumName, itemName)
	local key = enumName .. "." .. itemName
	if not enumCache[key] then
		local value = 0
		for i = 1, #itemName do
			value += string.byte(itemName, i)
		end
		if enumName == "RenderPriority" and itemName == "Camera" then
			value = 200
		end
		enumCache[key] = { __type = "EnumItem", Name = itemName, Value = value, EnumType = enumName }
	end
	return enumCache[key]
end
D.Enum = setmetatable({}, {
	__index = function(_, enumName)
		return setmetatable({}, {
			__index = function(_, itemName)
				return enumItem(enumName, itemName)
			end,
		})
	end,
})

-- Random (deterministic LCG)
D.Random = {
	new = function(seed)
		local state = math.floor(seed or 1) % 2147483647
		if state <= 0 then
			state = 1
		end
		local r = { __type = "Random" }
		local function nextFloat()
			state = (state * 48271) % 2147483647
			return state / 2147483647
		end
		function r.NextNumber(_, a, b)
			a, b = a or 0, b or 1
			return a + (b - a) * nextFloat()
		end
		function r.NextInteger(_, a, b)
			assert(type(a) == "number" and type(b) == "number" and a <= b, "NextInteger bad range")
			return a + math.floor(nextFloat() * (b - a + 1))
		end
		return r
	end,
}

function D.typeof(v)
	local t = type(v)
	if t == "table" then
		if v.__type then
			return v.__type
		end
		if v.__instance then
			return "Instance"
		end
	end
	return t
end

return D

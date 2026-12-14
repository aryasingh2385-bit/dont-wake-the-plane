-- Minimal Roblox shim so pure shared modules can run in plain Luau (via luaurun).
-- Provides: script/Parent/child lookup mapped to the file system, require(), and
-- tiny Color3/Vector3 stand-ins.

local ROOT = arg[1] or "."

local function exists(p)
	return readfile(p) ~= nil
end

local cache = {}
local makeNode

local function loadModule(node)
	if cache[node.__path] ~= nil then
		return cache[node.__path]
	end
	local src = readfile(node.__path)
	assert(src, "module not found: " .. node.__path)
	local fn, err = loadstring(src, node.__path)
	assert(fn, err)
	local env = setmetatable({ script = node }, { __index = _G })
	setfenv(fn, env)
	local result = fn()
	cache[node.__path] = result
	return result
end

makeNode = function(dir, name)
	-- a node is either a directory or a module file under dir
	local node = { __dir = dir, __name = name }
	local filePath = dir .. "/" .. name .. ".luau"
	if exists(filePath) then
		node.__path = filePath
	end
	return setmetatable(node, {
		__index = function(self, key)
			if key == "Parent" then
				local parentDir, parentName = string.match(self.__dir, "^(.*)/([^/]+)$")
				return makeNode(parentDir, parentName)
			end
			return makeNode(self.__dir .. "/" .. self.__name, key)
		end,
	})
end

_G.require = function(node)
	return loadModule(node)
end

_G.Color3 = {
	fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end,
	new = function(r, g, b)
		return { R = r, G = g, B = b }
	end,
}
_G.Vector3 = {
	new = function(x, y, z)
		return { X = x or 0, Y = y or 0, Z = z or 0 }
	end,
}

local Harness = {}
function Harness.module(relPath)
	-- relPath like "src/shared/Logic/Economy"
	local dir, name = string.match(ROOT .. "/" .. relPath, "^(.*)/([^/]+)$")
	return loadModule(makeNode(dir, name))
end

local passed, failed = 0, 0
function Harness.test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print("FAIL " .. name .. ": " .. tostring(err))
	end
end
function Harness.eq(a, b, msg)
	if a ~= b then
		error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2)
	end
end
function Harness.finish()
	print(string.format("%d passed, %d failed", passed, failed))
	return failed
end
return Harness

-- Builds the world on the mock and prints terrain + parts as CSV for rendering.
local ROOT = arg[1]
local API = loadstring(readfile(ROOT .. "/build/api/api.luau"), "api")()
local D = loadstring(readfile(ROOT .. "/tests/mock/datatypes.luau"), "datatypes")()
local R = loadstring(readfile(ROOT .. "/tests/mock/roblox.luau"), "roblox")()(API, D)
local function ensureFolder(parent, name)
	local f = parent:FindFirstChild(name)
	if not f then
		f = R.Instance.new("Folder"); f.Name = name; f.Parent = parent
	end
	return f
end
local serverMain
for i = 2, #arg do
	local path = arg[i]
	local prefix = if string.sub(path, 1, 10) == "src/shared" then "src/shared" elseif string.sub(path, 1, 10) == "src/server" then "src/server" else nil
	if prefix then
		local parts = string.split(string.sub(path, #prefix + 2), "/")
		local parent = if prefix == "src/shared" then ensureFolder(R.ReplicatedStorage, "Shared") else ensureFolder(R.ServerScriptService, "Server")
		for j = 1, #parts - 1 do parent = ensureFolder(parent, parts[j]) end
		local file = parts[#parts]
		local name, kind = string.match(file, "^(.-)%.(%a+)%.luau$")
		local s = R.Instance.new(if kind == "server" then "Script" else "ModuleScript")
		s.Name = name or string.gsub(file, "%.luau$", "")
		rawset(s, "__source", readfile(path)); rawset(s, "__path", path)
		s.Parent = parent
		if kind == "server" then serverMain = s end
	end
end
R.runScript(serverMain)
local w = 0
while not R.workspace:GetAttribute("WorldReady") and w < 120 do R.step(0.1); w += 0.1 end
R.run(20)
local TG = R.require(R.ServerScriptService.Server.World.TerrainGen)
local out = {}
for x = -620, 616, 4 do
	for z = -620, 616, 4 do
		local h = TG.HeightAt(x, z)
		local m = TG.MaterialAt(x, z, h, 0).Name
		local water = (x - 170) ^ 2 + (z - 250) ^ 2 < 56 ^ 2 and h < -2
		table.insert(out, string.format("T,%d,%d,%.1f,%s,%s", x, z, h, m, tostring(water)))
	end
end
for _, d in R.workspace:GetDescendants() do
	if d:IsA("BasePart") and d.ClassName ~= "Terrain" and d.Transparency < 0.95 then
		local cf = d.CFrame
		local rx, rz = cf.RightVector, cf.LookVector
		table.insert(out, string.format("P,%.1f,%.1f,%.1f,%.1f,%.1f,%.1f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%s,%s,%.2f",
			cf.Position.X, cf.Position.Y, cf.Position.Z, d.Size.X, d.Size.Y, d.Size.Z, rx.X, rx.Z, rz.X, rz.Z, d.Color.R, d.Color.G, d.Name,
			string.format("%.3f", d.Color.B), d.Transparency))
	end
end
print(table.concat(out, "\n"))

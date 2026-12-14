-- Compiles every .luau file passed as an argument with the real Luau compiler.
local bad = 0
for _, path in arg do
	local src = readfile(path)
	local err = compilecheck(src, path)
	if err then
		bad += 1
		print("COMPILE ERROR " .. err)
	end
end
print(#arg .. " files compiled, " .. bad .. " errors")

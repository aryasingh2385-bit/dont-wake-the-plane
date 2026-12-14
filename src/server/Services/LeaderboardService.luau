--!strict
-- Global leaderboards via OrderedDataStores (Wakefulness contributed and
-- Dream Level = lucidRank * 100 + level), shown on the board at camp and in UI.
-- Falls back to this server's players when DataStores are offline.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

local LeaderboardService = {}
local S: any

local REFRESH = 150
local boards: { [string]: OrderedDataStore } = {}
local nameCache: { [number]: string } = {}
local latest: { [string]: { { name: string, value: number } } } = { Wake = {}, Level = {} }

function LeaderboardService.Init(services)
	S = services
end

local function nameOf(userId: number): string
	if nameCache[userId] then
		return nameCache[userId]
	end
	local p = Players:GetPlayerByUserId(userId)
	if p then
		nameCache[userId] = p.DisplayName
		return p.DisplayName
	end
	local ok, n = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local name = if ok and type(n) == "string" then n else ("Dreamer " .. userId)
	nameCache[userId] = name
	return name
end

local function valueOf(player: Player, board: string): number?
	local data = S.Data.Get(player)
	if not data then
		return nil
	end
	if board == "Wake" then
		return data.stats.wakeContributed
	end
	return data.lucidRank * 100 + data.level
end

local function localRows(board: string)
	local rows = {}
	for _, p in Players:GetPlayers() do
		local v = valueOf(p, board)
		if v then
			table.insert(rows, { name = p.DisplayName, value = v })
		end
	end
	table.sort(rows, function(a, b)
		return a.value > b.value
	end)
	return rows
end

local function renderBoard()
	local part = workspace.Planet.Camp:FindFirstChild("LeaderboardBoard") :: BasePart?
	if not part then
		return
	end
	local gui = part:FindFirstChild("Board") :: SurfaceGui?
	if not gui then
		local g = Instance.new("SurfaceGui")
		g.Name = "Board"
		g.Face = Enum.NormalId.Front
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 40
		g.LightInfluence = 0
		g.Parent = part
		local list = Instance.new("TextLabel")
		list.Name = "Text"
		list.Size = UDim2.fromScale(1, 1)
		list.BackgroundColor3 = Color3.fromRGB(40, 25, 70)
		list.TextColor3 = Color3.fromRGB(255, 240, 255)
		list.Font = Enum.Font.FredokaOne
		list.TextScaled = true
		list.RichText = true
		list.TextYAlignment = Enum.TextYAlignment.Top
		list.Parent = g
		gui = g
	end
	local lines = { '<font color="#FFD27A">RUDEST AWAKENERS</font>' }
	for i, r in latest.Wake do
		if i > 8 then
			break
		end
		table.insert(lines, string.format("%d. %s  -  %d", i, r.name, r.value))
	end
	if #latest.Wake == 0 then
		table.insert(lines, "(nobody yet... shhh)")
	end
	((gui :: SurfaceGui):FindFirstChild("Text") :: TextLabel).Text = table.concat(lines, "\n")
end

local function refresh()
	for _, board in { "Wake", "Level" } do
		local store = boards[board]
		if store and not S.Data.IsOffline() then
			for _, p in Players:GetPlayers() do
				local v = valueOf(p, board)
				if v and S.Data.CanSave(p) then
					pcall(function()
						store:SetAsync(tostring(p.UserId), math.floor(v))
					end)
				end
			end
			local ok, pages = pcall(function()
				return store:GetSortedAsync(false, 10)
			end)
			if ok and pages then
				local rows = {}
				for _, item in (pages :: DataStorePages):GetCurrentPage() do
					local uid = tonumber(item.key)
					if uid then
						table.insert(rows, { name = nameOf(uid), value = item.value })
					end
				end
				latest[board] = rows
			else
				latest[board] = localRows(board)
			end
		else
			latest[board] = localRows(board)
		end
	end
	renderBoard()
	S.Net.SendAll("Leaderboard", latest)
end

function LeaderboardService.Start()
	if not S.Data.IsOffline() then
		for _, b in { "Wake", "Level" } do
			local ok, store = pcall(function()
				return DataStoreService:GetOrderedDataStore("DWTP_" .. b .. "_v1")
			end)
			if ok then
				boards[b] = store
			end
		end
	end
	S.Net.Handle("GetLeaderboard", {}, function()
		return { ok = true, boards = latest }
	end, 0.5, 2)
	task.spawn(function()
		task.wait(8)
		while true do
			refresh()
			task.wait(if S.Data.IsOffline() then 20 else REFRESH)
		end
	end)
end

return LeaderboardService

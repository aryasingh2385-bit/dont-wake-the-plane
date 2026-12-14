--!strict
-- Player data persistence.
--  * Session locking via UpdateAsync, so two servers can't overwrite each other
--    (and duplication exploits by fast server-hopping are blocked).
--  * Retries with exponential backoff on every DataStore call.
--  * Autosave every AUTOSAVE seconds, save on leave, flush all on shutdown.
--  * If DataStores are unavailable (e.g. Studio without API access), the game
--    keeps running in "offline" mode and tells the player progress won't save.
--  * A profile that failed to load is never saved, so we can't wipe real data.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local DataTemplate = require(game:GetService("ReplicatedStorage").Shared.Logic.DataTemplate)

local DataService = {}

local STORE_NAME = "DWTP_Players_v1"
local AUTOSAVE = 90
local LOCK_EXPIRY = 180 -- seconds before a stale session lock may be taken over
local RETRIES = 5

type Profile = {
	data: any,
	canSave: boolean,
	dirty: boolean,
	loadedAt: number,
	lastSave: number,
}

local store: DataStore? = nil
local offline = false
local profiles: { [Player]: Profile } = {}
local loadedEvent = Instance.new("BindableEvent")
local changedCallbacks: { (Player) -> () } = {}
local releaseCallbacks: { (Player) -> () } = {}
DataService.Loaded = loadedEvent.Event

local function retry<T>(fn: () -> T): (boolean, T | string)
	local delay = 1
	local lastErr: any
	for attempt = 1, RETRIES do
		local ok, res = pcall(fn)
		if ok then
			return true, res
		end
		lastErr = res
		warn(string.format("[Data] attempt %d failed: %s", attempt, tostring(res)))
		if attempt < RETRIES then
			task.wait(delay)
			delay = math.min(delay * 2, 10)
		end
	end
	return false, tostring(lastErr)
end

local function key(player: Player): string
	return "u_" .. player.UserId
end

local function load(player: Player): (any, boolean)
	if offline or not store then
		return DataTemplate.New(), false
	end
	local s = store :: DataStore
	local jobId = if game.JobId == "" then "studio" else game.JobId
	local result: any = nil
	local lockedElsewhere = false
	for _ = 1, 4 do
		lockedElsewhere = false
		local ok, err = retry(function()
			return s:UpdateAsync(key(player), function(old: any)
				old = if type(old) == "table" then old else {}
				local lock = old.lock
				if type(lock) == "table" and lock.job ~= jobId and type(lock.t) == "number" and os.time() - lock.t < LOCK_EXPIRY then
					lockedElsewhere = true
					return nil -- abort the write, leave data untouched
				end
				old.lock = { job = jobId, t = os.time() }
				result = old.data
				return old
			end)
		end)
		if not ok then
			warn("[Data] load failed for", player.Name, err)
			return DataTemplate.New(), false
		end
		if not lockedElsewhere then
			return DataTemplate.Sanitize(result), true
		end
		-- another server still holds the lock (player just hopped); wait for it to release
		task.wait(6)
		if player.Parent ~= Players then
			return DataTemplate.New(), false
		end
	end
	warn("[Data] session lock still held for", player.Name, "- loading without save rights")
	return DataTemplate.New(), false
end

local function save(player: Player, release: boolean): boolean
	local prof = profiles[player]
	if not prof or not prof.canSave or offline or not store then
		return false
	end
	local s = store :: DataStore
	local jobId = if game.JobId == "" then "studio" else game.JobId
	local snapshot = HttpService:JSONDecode(HttpService:JSONEncode(prof.data)) -- deep copy
	local ok, err = retry(function()
		return s:UpdateAsync(key(player), function(old: any)
			old = if type(old) == "table" then old else {}
			local lock = old.lock
			if type(lock) == "table" and lock.job ~= jobId and type(lock.t) == "number" and os.time() - lock.t < LOCK_EXPIRY then
				return nil -- someone else owns this profile now; never clobber
			end
			old.data = snapshot
			old.lock = if release then nil else { job = jobId, t = os.time() }
			old.savedAt = os.time()
			return old
		end)
	end)
	if ok then
		prof.dirty = false
		prof.lastSave = os.clock()
	else
		warn("[Data] save failed for", player.Name, err)
	end
	return ok
end

function DataService.Get(player: Player): any?
	local p = profiles[player]
	return p and p.data
end

function DataService.IsOffline(): boolean
	return offline
end

function DataService.CanSave(player: Player): boolean
	local p = profiles[player]
	return p ~= nil and p.canSave
end

-- Marks data changed; listeners push the new state to the client.
function DataService.Changed(player: Player)
	local p = profiles[player]
	if p then
		p.dirty = true
		for _, cb in changedCallbacks do
			task.spawn(cb, player)
		end
	end
end

function DataService.OnChanged(cb: (Player) -> ())
	table.insert(changedCallbacks, cb)
end

-- Called (synchronously) just before a leaving player's profile is saved.
function DataService.OnBeforeRelease(cb: (Player) -> ())
	table.insert(releaseCallbacks, cb)
end

function DataService.SaveNow(player: Player): boolean
	return save(player, false)
end

function DataService.Init()
	local ok, res = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = res
		-- probe once: in Studio without API access this throws
		local probeOk, probeErr = pcall(function()
			(res :: DataStore):GetAsync("__probe")
		end)
		if not probeOk then
			warn("[Data] DataStores unavailable, running OFFLINE:", probeErr)
			offline = true
		end
	else
		warn("[Data] GetDataStore failed, running OFFLINE:", res)
		offline = true
	end
end

function DataService.Start()
	local function onJoin(player: Player)
		local data, canSave = load(player)
		if player.Parent ~= Players then
			return
		end
		profiles[player] = { data = data, canSave = canSave, dirty = false, loadedAt = os.clock(), lastSave = os.clock() }
		player:SetAttribute("DataLoaded", true)
		player:SetAttribute("SaveStatus", if offline then "offline" elseif canSave then "ok" else "readonly")
		loadedEvent:Fire(player, data)
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, p in Players:GetPlayers() do
		task.spawn(onJoin, p)
	end

	Players.PlayerRemoving:Connect(function(player)
		local prof = profiles[player]
		if prof then
			for _, cb in releaseCallbacks do
				local ok, err = pcall(cb, player)
				if not ok then
					warn("[Data] release callback failed", err)
				end
			end
			prof.data.stats.playSeconds += math.floor(os.clock() - prof.loadedAt)
			save(player, true)
			profiles[player] = nil
		end
	end)

	-- autosave loop, staggered so we don't burst the DataStore budget
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE)
			for player, prof in profiles do
				if prof.dirty and player.Parent == Players then
					local now = os.clock()
					prof.data.stats.playSeconds += math.floor(now - prof.loadedAt)
					prof.loadedAt = now
					task.spawn(save, player, false)
					task.wait(1)
				end
			end
		end
	end)

	game:BindToClose(function()
		if RunService:IsStudio() and offline then
			return
		end
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				for _, cb in releaseCallbacks do
					pcall(cb, player)
				end
				save(player, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

return DataService

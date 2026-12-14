-- A headless Roblox engine stand-in for smoke-testing game code.
-- * Instances validate every property / method / event access against the
--   real Roblox API dump, so typos and invalid members are reported.
-- * A virtual-time scheduler implements task.*, Signal:Wait and Heartbeat.
-- * Services: Players, DataStores (in memory), CollectionService, TweenService
--   (instant), RunService, TextService, HttpService, etc.

return function(API, D)
	local R = {}
	R.errors = {} -- recorded problems (strings)
	local seenErr = {}
	local function report(msg)
		if not seenErr[msg] then
			seenErr[msg] = true
			table.insert(R.errors, msg)
		end
	end
	R.report = report

	---------------------------------------------------------------------------
	-- Scheduler
	---------------------------------------------------------------------------
	local now = 0
	local sleeping = {} -- { co, wake, args }
	local deferred = {}
	R.threadErrors = {}
	local function resume(co, ...)
		local ok, err = coroutine.resume(co, ...)
		if not ok then
			local tb = debug.traceback(co, tostring(err))
			table.insert(R.threadErrors, tb)
		end
	end
	local task = {}
	function task.spawn(f, ...)
		local co = if type(f) == "thread" then f else coroutine.create(f)
		resume(co, ...)
		return co
	end
	function task.defer(f, ...)
		local co = if type(f) == "thread" then f else coroutine.create(f)
		table.insert(deferred, { co = co, args = table.pack(...) })
		return co
	end
	function task.delay(t, f, ...)
		local co = coroutine.create(f)
		table.insert(sleeping, { co = co, wake = now + (t or 0), args = table.pack(...) })
		return co
	end
	function task.wait(t)
		local start = now
		local co = coroutine.running()
		assert(coroutine.isyieldable(), "task.wait called from a non-yieldable context")
		table.insert(sleeping, { co = co, wake = now + math.max(t or 0, 1 / 60), args = table.pack() })
		coroutine.yield()
		return now - start
	end
	function task.cancel(co)
		for i = #sleeping, 1, -1 do
			if sleeping[i].co == co then
				table.remove(sleeping, i)
			end
		end
	end
	R.task = task
	R.os = setmetatable({ clock = function()
		return now
	end, time = function()
		return 1700000000 + math.floor(now)
	end }, { __index = os })
	function R.now()
		return now
	end

	---------------------------------------------------------------------------
	-- Signals
	---------------------------------------------------------------------------
	local Signal = {}
	Signal.__index = Signal
	local function newSignal(name)
		return setmetatable({ handlers = {}, waiting = {}, name = name, __type = "RBXScriptSignal" }, Signal)
	end
	function Signal:Connect(fn)
		assert(type(fn) == "function", "Connect expects a function (" .. tostring(self.name) .. ")")
		local conn = { Connected = true, __type = "RBXScriptConnection" }
		local entry = { fn = fn, conn = conn }
		table.insert(self.handlers, entry)
		function conn.Disconnect()
			conn.Connected = false
			for i, h in self.handlers do
				if h == entry then
					table.remove(self.handlers, i)
					break
				end
			end
		end
		return conn
	end
	function Signal:Once(fn)
		local c
		c = self:Connect(function(...)
			c:Disconnect()
			fn(...)
		end)
		return c
	end
	function Signal:Wait()
		local co = coroutine.running()
		table.insert(self.waiting, co)
		return coroutine.yield()
	end
	function Signal:Fire(...)
		for _, h in table.clone(self.handlers) do
			if h.conn.Connected then
				task.spawn(h.fn, ...)
			end
		end
		local w = self.waiting
		self.waiting = {}
		for _, co in w do
			resume(co, ...)
		end
	end
	R.newSignal = newSignal

	---------------------------------------------------------------------------
	-- API lookups
	---------------------------------------------------------------------------
	local function lookup(class, kind, name)
		local c = class
		while c and c ~= "" do
			local def = API[c]
			if not def then
				return false
			end
			if def[kind][name] then
				return true
			end
			c = def.s
		end
		return false
	end
	local function isA(class, target)
		local c = class
		while c and c ~= "" do
			if c == target then
				return true
			end
			local def = API[c]
			c = def and def.s
		end
		return false
	end

	---------------------------------------------------------------------------
	-- Instances
	---------------------------------------------------------------------------
	local Inst = {}
	local tags = {} -- tag -> { [inst]=true }
	local tagAdded = {}
	local debugId = 0
	local services = {}

	local function defaults(class)
		local p = {}
		if isA(class, "BasePart") then
			p.Size = D.Vector3.new(4, 1, 2)
			p.CFrame = D.CFrame.new()
			p.Transparency = 0
			p.Color = D.Color3.new(0.6, 0.6, 0.6)
			p.Anchored = false
			p.CanCollide = true
			p.CanTouch = true
			p.CanQuery = true
			p.Material = D.Enum.Material.Plastic
			p.AssemblyLinearVelocity = D.Vector3.zero
		end
		if isA(class, "GuiObject") or isA(class, "LayerCollector") then
			p.Size = D.UDim2.new()
			p.Position = D.UDim2.new()
			p.AbsolutePosition = D.Vector2.new(10, 10)
			p.AbsoluteSize = D.Vector2.new(200, 40)
			p.Visible = true
			p.BackgroundTransparency = 0
			p.Active = true
			p.Text = ""
			p.TextTransparency = 0
		end
		if class == "Camera" then
			p.ViewportSize = D.Vector2.new(1366, 768)
			p.CFrame = D.CFrame.new()
		elseif class == "Humanoid" then
			p.WalkSpeed, p.JumpPower, p.Health = 16, 50, 100
		elseif class == "Workspace" then
			p.Gravity = 196.2
		elseif class == "UIScale" then
			p.Scale = 1
		elseif class == "ProximityPrompt" then
			p.Enabled = true
		elseif isA(class, "Light") or class == "ParticleEmitter" then
			p.Enabled = true
		elseif class == "Lighting" then
			p.ExposureCompensation = 0
		end
		return p
	end

	local function newInstance(class, skipCheck)
		if not skipCheck and not API[class] then
			report("Instance.new: unknown class " .. class)
		end
		debugId += 1
		local self = setmetatable({
			__instance = true, __class = class, __props = defaults(class), __children = {}, __attrs = {},
			__signals = {}, __propSignals = {}, __attrSignals = {}, __id = debugId,
		}, Inst)
		rawget(self, "__props").Name = class
		if class == "BindableEvent" then
			local ev = newSignal("BindableEvent.Event")
			rawset(self, "__custom", { Event = ev, Fire = function(_, ...)
				ev:Fire(...)
			end })
		end
		return self
	end
	R.newInstance = newInstance

	local function sig(self, name)
		local s = self.__signals[name]
		if not s then
			s = newSignal(self.__class .. "." .. name)
			self.__signals[name] = s
		end
		return s
	end

	local function setParent(self, parent)
		local old = self.__props.Parent
		if old == parent then
			return
		end
		if old then
			local kids = old.__children
			for i, c in kids do
				if c == self then
					table.remove(kids, i)
					break
				end
			end
			sig(old, "ChildRemoved"):Fire(self)
		end
		self.__props.Parent = parent
		if parent then
			table.insert(parent.__children, self)
			sig(parent, "ChildAdded"):Fire(self)
			local p = parent
			while p do
				sig(p, "DescendantAdded"):Fire(self)
				p = p.__props.Parent
			end
		end
	end

	local methods = {}
	function methods.FindFirstChild(self, name, recursive)
		for _, c in self.__children do
			if c.__props.Name == name then
				return c
			end
		end
		if recursive then
			for _, c in self.__children do
				local f = methods.FindFirstChild(c, name, true)
				if f then
					return f
				end
			end
		end
		return nil
	end
	function methods.FindFirstChildOfClass(self, class)
		for _, c in self.__children do
			if c.__class == class then
				return c
			end
		end
		return nil
	end
	function methods.FindFirstChildWhichIsA(self, class)
		for _, c in self.__children do
			if isA(c.__class, class) then
				return c
			end
		end
		return nil
	end
	function methods.FindFirstAncestorOfClass(self, class)
		local p = self.__props.Parent
		while p do
			if p.__class == class then
				return p
			end
			p = p.__props.Parent
		end
		return nil
	end
	function methods.WaitForChild(self, name, timeout)
		local c = methods.FindFirstChild(self, name)
		if c then
			return c
		end
		if not coroutine.isyieldable() then
			report("WaitForChild (non-yieldable) missing: " .. self.__props.Name .. "." .. name)
			return nil
		end
		local deadline = now + (timeout or 5)
		while now < deadline do
			task.wait(0.1)
			c = methods.FindFirstChild(self, name)
			if c then
				return c
			end
		end
		report("WaitForChild timed out: " .. self.__props.Name .. "." .. name)
		return nil
	end
	function methods.GetChildren(self)
		return table.clone(self.__children)
	end
	function methods.GetDescendants(self)
		local out = {}
		local function walk(i)
			for _, c in i.__children do
				table.insert(out, c)
				walk(c)
			end
		end
		walk(self)
		return out
	end
	function methods.IsA(self, class)
		return isA(self.__class, class)
	end
	function methods.IsDescendantOf(self, other)
		local p = self.__props.Parent
		while p do
			if p == other then
				return true
			end
			p = p.__props.Parent
		end
		return false
	end
	function methods.Destroy(self)
		sig(self, "Destroying"):Fire()
		for _, c in table.clone(self.__children) do
			methods.Destroy(c)
		end
		setParent(self, nil)
		for tag, set in tags do
			set[self] = nil
		end
		self.__destroyed = true
	end
	function methods.ClearAllChildren(self)
		for _, c in table.clone(self.__children) do
			methods.Destroy(c)
		end
	end
	function methods.Clone(self)
		local c = newInstance(self.__class, true)
		for k, v in self.__props do
			if k ~= "Parent" then
				c.__props[k] = v
			end
		end
		for k, v in self.__attrs do
			c.__attrs[k] = v
		end
		for _, kid in self.__children do
			local kc = methods.Clone(kid)
			setParent(kc, c)
		end
		return c
	end
	function methods.SetAttribute(self, k, v)
		local t = D.typeof(v)
		if v ~= nil and t ~= "string" and t ~= "number" and t ~= "boolean" and t ~= "Vector3" and t ~= "Color3" and t ~= "CFrame" and t ~= "UDim2" and t ~= "Vector2" then
			report("SetAttribute with unsupported type " .. t .. " (" .. tostring(k) .. ")")
		end
		self.__attrs[k] = v
		local s = self.__attrSignals[k]
		if s then
			s:Fire()
		end
	end
	function methods.GetAttribute(self, k)
		return self.__attrs[k]
	end
	function methods.GetAttributes(self)
		return table.clone(self.__attrs)
	end
	function methods.GetAttributeChangedSignal(self, k)
		local s = self.__attrSignals[k]
		if not s then
			s = newSignal("attr " .. k)
			self.__attrSignals[k] = s
		end
		return s
	end
	function methods.GetPropertyChangedSignal(self, k)
		if not lookup(self.__class, "p", k) then
			report("GetPropertyChangedSignal: " .. self.__class .. " has no property " .. k)
		end
		local s = self.__propSignals[k]
		if not s then
			s = newSignal("prop " .. k)
			self.__propSignals[k] = s
		end
		return s
	end
	function methods.GetDebugId(self)
		return "dbg" .. self.__id
	end
	function methods.GetFullName(self)
		local parts = {}
		local p = self
		while p do
			table.insert(parts, 1, p.__props.Name)
			p = p.__props.Parent
		end
		return table.concat(parts, ".")
	end
	-- Models / parts
	local function modelParts(self)
		local out = {}
		if isA(self.__class, "BasePart") then
			table.insert(out, self)
		end
		for _, d in methods.GetDescendants(self) do
			if isA(d.__class, "BasePart") then
				table.insert(out, d)
			end
		end
		return out
	end
	function methods.GetPivot(self)
		if isA(self.__class, "BasePart") then
			return self.__props.CFrame
		end
		local pp = self.__props.PrimaryPart
		if pp then
			return pp.__props.CFrame
		end
		local parts = modelParts(self)
		if #parts > 0 then
			return D.CFrame.new(parts[1].__props.CFrame.Position)
		end
		return D.CFrame.new()
	end
	function methods.PivotTo(self, cf)
		assert(D.typeof(cf) == "CFrame", "PivotTo expects a CFrame")
		local old = methods.GetPivot(self)
		local delta = cf * old:Inverse()
		for _, p in modelParts(self) do
			p.__props.CFrame = delta * p.__props.CFrame
		end
	end
	-- services & misc methods implemented generically
	function methods.GetService(self, name)
		return services[name] or report("GetService: unknown service " .. name)
	end
	function methods.Kick(self, reason)
		R.kicked = reason or "kicked"
	end

	Inst.__index = function(self, k)
		if type(k) == "string" and string.sub(k, 1, 2) == "__" then
			return nil
		end
		local props = rawget(self, "__props")
		local class = rawget(self, "__class")
		if k == "ClassName" then
			return class
		end
		if k == "Parent" or k == "Name" then
			return props[k]
		end
		if k == "Position" and isA(class, "BasePart") then
			return props.CFrame.Position
		end
		if k == "Orientation" and isA(class, "BasePart") then
			return D.Vector3.zero
		end
		local custom = rawget(self, "__custom")
		if custom and custom[k] ~= nil then
			return custom[k]
		end
		if lookup(class, "p", k) then
			local v = props[k]
			if v == nil and lookup(class, "e", k) then
				return sig(self, k)
			end
			if v == nil then
				for _, c in rawget(self, "__children") do
					if c.__props.Name == k then
						return c
					end
				end
			end
			return v
		end
		if lookup(class, "e", k) then
			return sig(self, k)
		end
		if lookup(class, "f", k) then
			local m = methods[k]
			if m then
				return m
			end
			return function()
				return nil
			end
		end
		-- child lookup
		for _, c in rawget(self, "__children") do
			if c.__props.Name == k then
				return c
			end
		end
		report(string.format("%s is not a valid member of %s (%s)", tostring(k), class, tostring(props.Name)))
		return nil
	end
	Inst.__newindex = function(self, k, v)
		if type(k) == "string" and string.sub(k, 1, 2) == "__" then
			rawset(self, k, v)
			return
		end
		local class = rawget(self, "__class")
		local props = rawget(self, "__props")
		if k == "Parent" then
			setParent(self, v)
			return
		end
		if k == "Position" and isA(class, "BasePart") then
			local cf = props.CFrame
			props.CFrame = cf - cf.Position + v
			return
		end
		if k == "Orientation" then
			return
		end
		if not lookup(class, "p", k) then
			report(string.format("cannot set %s.%s (not a property)", class, tostring(k)))
		end
		if k == "Shape" and isA(class, "BasePart") and v and v.Name == "Ball" then
			local s = props.Size
			if s and (s.X ~= s.Y or s.Y ~= s.Z) then
				-- Roblox forces balls to be uniform; mirror that
				local m = math.min(s.X, s.Y, s.Z)
				props.Size = D.Vector3.new(m, m, m)
			end
		end
		props[k] = v
		if k == "Size" and isA(class, "BasePart") and props.Shape and props.Shape.Name == "Ball" then
			local m = math.min(v.X, v.Y, v.Z)
			props.Size = D.Vector3.new(m, m, m)
		end
		local ps = rawget(self, "__propSignals")[k]
		if ps then
			ps:Fire()
		end
		if k == "Value" and isA(class, "ValueBase") then
			sig(self, "Changed"):Fire(v)
		elseif isA(class, "Instance") and rawget(self, "__signals").Changed and not isA(class, "ValueBase") then
			sig(self, "Changed"):Fire(k)
		end
	end
	Inst.__tostring = function(self)
		return rawget(self, "__props").Name
	end

	R.Instance = {
		new = function(class, parent)
			local i = newInstance(class)
			if parent then
				i.Parent = parent
			end
			return i
		end,
	}

	---------------------------------------------------------------------------
	-- Services
	---------------------------------------------------------------------------
	local game = newInstance("DataModel")
	game.__custom = { JobId = "", CreatorId = 42, PlaceId = 1 }
	R.game = game
	local closeFns = {}
	game.__custom.BindToClose = function(_, fn)
		table.insert(closeFns, fn)
	end
	R.closeFns = closeFns

	local function service(name, class)
		local s = newInstance(class or name)
		s.__props.Name = name
		s.__props.Parent = nil
		table.insert(game.__children, s)
		s.__props.Parent = game
		services[name] = s
		return s
	end
	local workspace = service("Workspace")
	workspace.__custom = {
		GetServerTimeNow = function()
			return 1700000000 + now
		end,
	}
	local terrain = newInstance("Terrain")
	terrain.__props.Name = "Terrain"
	terrain.Parent = workspace
	workspace.__props.Terrain = terrain
	R.voxelWrites = 0
	terrain.__custom = {
		WriteVoxels = function(_, region, res, mats, occ)
			assert(D.typeof(region) == "Region3", "WriteVoxels region")
			assert(res == 4, "resolution must be 4")
			assert(#mats == #occ and #mats[1] == #occ[1], "voxel array shapes differ")
			R.voxelWrites += 1
		end,
		FillBall = function(_, c, r, m)
			assert(D.typeof(c) == "Vector3" and type(r) == "number" and D.typeof(m) == "EnumItem", "FillBall args")
		end,
		FillBlock = function(_, cf, size, m)
			assert(D.typeof(cf) == "CFrame" and D.typeof(size) == "Vector3" and D.typeof(m) == "EnumItem", "FillBlock args")
		end,
		SetMaterialColor = function(_, m, c)
			assert(D.typeof(m) == "EnumItem" and D.typeof(c) == "Color3", "SetMaterialColor args")
		end,
	}
	local camera = newInstance("Camera")
	camera.Parent = workspace
	workspace.__props.CurrentCamera = camera
	R.workspace = workspace

	local players = service("Players")
	local replicatedStorage = service("ReplicatedStorage")
	local sss = service("ServerScriptService")
	service("ServerStorage")
	local lighting = service("Lighting")
	service("SoundService")
	local starterGui = service("StarterGui")
	starterGui.__custom = { SetCoreGuiEnabled = function() end, SetCore = function() end }
	service("StarterPlayer")
	service("TextChatService")
	service("ProximityPromptService")
	R.ReplicatedStorage, R.ServerScriptService, R.Lighting, R.Players = replicatedStorage, sss, lighting, players

	-- RunService
	local runService = service("RunService")
	R.isClient = false
	local heartbeat, renderStepped, stepped = newSignal("Heartbeat"), newSignal("RenderStepped"), newSignal("Stepped")
	local renderBinds = {}
	runService.__custom = {
		Heartbeat = heartbeat, RenderStepped = renderStepped, Stepped = stepped,
		IsStudio = function()
			return true
		end,
		IsServer = function()
			return not R.isClient
		end,
		IsClient = function()
			return R.isClient
		end,
		BindToRenderStep = function(_, name, prio, fn)
			assert(type(name) == "string" and type(prio) == "number" and type(fn) == "function", "BindToRenderStep args")
			renderBinds[name] = fn
		end,
		UnbindFromRenderStep = function(_, name)
			renderBinds[name] = nil
		end,
	}

	-- CollectionService
	local cs = service("CollectionService")
	cs.__custom = {
		AddTag = function(_, inst, tag)
			tags[tag] = tags[tag] or {}
			if not tags[tag][inst] then
				tags[tag][inst] = true
				if tagAdded[tag] then
					tagAdded[tag]:Fire(inst)
				end
			end
		end,
		RemoveTag = function(_, inst, tag)
			if tags[tag] then
				tags[tag][inst] = nil
			end
		end,
		HasTag = function(_, inst, tag)
			return tags[tag] ~= nil and tags[tag][inst] == true
		end,
		GetTagged = function(_, tag)
			local out = {}
			for i in tags[tag] or {} do
				if not i.__destroyed then
					table.insert(out, i)
				end
			end
			table.sort(out, function(a, b)
				return a.__id < b.__id
			end)
			return out
		end,
		GetInstanceAddedSignal = function(_, tag)
			tagAdded[tag] = tagAdded[tag] or newSignal("tag " .. tag)
			return tagAdded[tag]
		end,
		GetInstanceRemovedSignal = function(_, tag)
			return newSignal("tagrem " .. tag)
		end,
	}

	-- TweenService: applies goals instantly, fires Completed next step
	local tweenService = service("TweenService")
	tweenService.__custom = {
		Create = function(_, obj, info, goals)
			assert(obj and obj.__instance, "Tween target must be an Instance")
			assert(D.typeof(info) == "TweenInfo", "TweenInfo expected")
			for k in goals do
				if not lookup(obj.__class, "p", k) then
					report("Tween goal: " .. obj.__class .. " has no property " .. k)
				end
			end
			local completed = newSignal("Completed")
			local tw = { __type = "Tween", Completed = completed }
			function tw.Play()
				for k, v in goals do
					obj[k] = v
				end
				task.delay(math.min(info.Time or 0, 0.5), function()
					completed:Fire(D.Enum.PlaybackState.Completed)
				end)
			end
			function tw.Cancel() end
			function tw.Pause() end
			return tw
		end,
	}

	-- DataStores (in-memory, shared across "servers" so rejoin tests work)
	R.stores = R.stores or {}
	local dss = service("DataStoreService")
	local function store(name, ordered)
		R.stores[name] = R.stores[name] or {}
		local data = R.stores[name]
		local s = { __type = "DataStore" }
		function s.GetAsync(_, key)
			return data[key]
		end
		function s.SetAsync(_, key, value)
			data[key] = value
		end
		function s.UpdateAsync(_, key, fn)
			local new = fn(data[key])
			if new ~= nil then
				data[key] = new
			end
			return new
		end
		if ordered then
			function s.GetSortedAsync(_, ascending, size)
				local rows = {}
				for k, v in data do
					table.insert(rows, { key = k, value = v })
				end
				table.sort(rows, function(a, b)
					return if ascending then a.value < b.value else a.value > b.value
				end)
				local page = {}
				for i = 1, math.min(size, #rows) do
					page[i] = rows[i]
				end
				return { GetCurrentPage = function()
					return page
				end }
			end
		end
		return s
	end
	dss.__custom = {
		GetDataStore = function(_, name)
			return store(name, false)
		end,
		GetOrderedDataStore = function(_, name)
			return store(name, true)
		end,
	}

	local textService = service("TextService")
	textService.__custom = {
		FilterStringAsync = function(_, text, userId, ctx)
			assert(type(text) == "string" and type(userId) == "number", "FilterStringAsync args")
			return { GetNonChatStringForBroadcastAsync = function()
				return text
			end }
		end,
	}
	local http = service("HttpService")
	local function deep(v)
		if type(v) ~= "table" then
			return v
		end
		local o = {}
		for k, x in v do
			if type(k) ~= "string" and type(k) ~= "number" then
				report("JSONEncode: unsupported key type " .. type(k))
			end
			if type(x) == "table" and (x.__type or x.__instance) then
				report("JSONEncode: unsupported value type " .. D.typeof(x) .. " at key " .. tostring(k))
			end
			o[k] = deep(x)
		end
		return o
	end
	http.__custom = {
		JSONEncode = function(_, v)
			return { __json = deep(v) }
		end,
		JSONDecode = function(_, s)
			return deep(s.__json)
		end,
		GenerateGUID = function()
			return "guid"
		end,
	}

	local uis = service("UserInputService")
	uis.__custom = {
		TouchEnabled = false, KeyboardEnabled = true, MouseEnabled = true,
		JumpRequest = newSignal("JumpRequest"), InputBegan = newSignal("InputBegan"), InputChanged = newSignal("InputChanged"), InputEnded = newSignal("InputEnded"),
		IsKeyDown = function()
			return false
		end,
		GetFocusedTextBox = function()
			return nil
		end,
	}

	---------------------------------------------------------------------------
	-- Players
	---------------------------------------------------------------------------
	local playerAdded, playerRemoving = newSignal("PlayerAdded"), newSignal("PlayerRemoving")
	local playerList = {}
	players.__custom = {
		PlayerAdded = playerAdded, PlayerRemoving = playerRemoving,
		GetPlayers = function()
			return table.clone(playerList)
		end,
		GetPlayerByUserId = function(_, id)
			for _, p in playerList do
				if p.__custom.UserId == id then
					return p
				end
			end
			return nil
		end,
		GetPlayerFromCharacter = function(_, char)
			for _, p in playerList do
				if p.__props.Character == char then
					return p
				end
			end
			return nil
		end,
		GetNameFromUserIdAsync = function(_, id)
			return "User" .. id
		end,
	}

	function R.makeCharacter(p, pos)
		local char = newInstance("Model")
		char.__props.Name = p.__props.Name
		local hrp = newInstance("Part")
		hrp.__props.Name = "HumanoidRootPart"
		hrp.__props.CFrame = D.CFrame.new(pos or D.Vector3.new(0, 20, 20))
		hrp.Parent = char
		local hum = newInstance("Humanoid")
		hum.__custom = {
			GetState = function()
				return D.Enum.HumanoidStateType.Running
			end,
			ChangeState = function() end,
		}
		hum.Parent = char
		char.__props.PrimaryPart = hrp
		char.Parent = workspace
		p.__props.Character = char
		return char
	end

	function R.addPlayer(userId, name)
		local p = newInstance("Player")
		p.__props.Name = name
		p.__custom = {
			UserId = userId, DisplayName = name,
			Chatted = newSignal("Chatted"), CharacterAdded = newSignal("CharacterAdded"),
		}
		local pg = newInstance("PlayerGui")
		pg.__props.Name = "PlayerGui"
		pg.Parent = p
		p.Parent = players
		table.insert(playerList, p)
		playerAdded:Fire(p)
		local char = R.makeCharacter(p)
		p.__custom.CharacterAdded:Fire(char)
		return p
	end
	function R.removePlayer(p)
		playerRemoving:Fire(p)
		for i, x in playerList do
			if x == p then
				table.remove(playerList, i)
			end
		end
		p.Parent = nil
	end

	---------------------------------------------------------------------------
	-- Stepping
	---------------------------------------------------------------------------
	function R.step(dt)
		now += dt
		-- deferred first
		local d = deferred
		deferred = {}
		for _, e in d do
			resume(e.co, table.unpack(e.args, 1, e.args.n))
		end
		-- wake due sleepers (in wake order)
		table.sort(sleeping, function(a, b)
			return a.wake < b.wake
		end)
		local due = {}
		local keep = {}
		for _, s in sleeping do
			if s.wake <= now then
				table.insert(due, s)
			else
				table.insert(keep, s)
			end
		end
		sleeping = keep
		for _, s in due do
			if coroutine.status(s.co) == "suspended" then
				resume(s.co, table.unpack(s.args, 1, s.args.n))
			end
		end
		heartbeat:Fire(dt)
		stepped:Fire(now, dt)
		if R.isClient then
			renderStepped:Fire(dt)
			for _, fn in renderBinds do
				task.spawn(fn, dt)
			end
		end
	end
	function R.run(seconds, dt)
		dt = dt or 0.1
		local t = 0
		while t < seconds do
			R.step(dt)
			t += dt
		end
	end

	---------------------------------------------------------------------------
	-- Environment for game scripts
	---------------------------------------------------------------------------
	function R.env(scriptInst)
		return setmetatable({
			script = scriptInst, game = game, workspace = workspace, Instance = R.Instance, task = task, os = R.os,
			typeof = D.typeof, Vector3 = D.Vector3, Vector2 = D.Vector2, CFrame = D.CFrame, Color3 = D.Color3, UDim2 = D.UDim2,
			UDim = D.UDim, NumberRange = D.NumberRange, NumberSequence = D.NumberSequence, NumberSequenceKeypoint = D.NumberSequenceKeypoint,
			ColorSequence = D.ColorSequence, ColorSequenceKeypoint = D.ColorSequenceKeypoint, TweenInfo = D.TweenInfo, Region3 = D.Region3,
			Rect = D.Rect, Enum = D.Enum, Random = D.Random, require = R.require, warn = function(...)
				local parts = {}
				for _, v in { ... } do
					table.insert(parts, tostring(v))
				end
				table.insert(R.warnings, table.concat(parts, " "))
			end, print = function() end,
		}, { __index = _G })
	end
	R.warnings = {}
	local moduleCache = {}
	function R.require(m)
		assert(m and m.__instance and m.__class == "ModuleScript", "require expects a ModuleScript")
		if moduleCache[m] ~= nil then
			return moduleCache[m]
		end
		local src = m.__source
		local fn, err = loadstring(src, m.__path)
		assert(fn, err)
		setfenv(fn, R.env(m))
		local result = fn()
		moduleCache[m] = result
		return result
	end
	function R.runScript(s)
		local fn, err = loadstring(s.__source, s.__path)
		assert(fn, err)
		setfenv(fn, R.env(s))
		task.spawn(fn)
	end

	return R
end

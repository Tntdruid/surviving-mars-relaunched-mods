-- Hub balancing test. Run from the mod folder: lua tools/test_balance.lua [code file]
-- Loads the real mod code with a small mock of the game and simulates sols of balancing.
local repeats, now = {}, 0
local class = function() return {} end
local env = setmetatable({}, { __index = _G })
env.const = { HourDuration = 1000, MaxBuildingPriority = 3 }
env.guim, env.g_Classes, env.empty_table, env.CurrentModOptions = 1000, {}, {}, {}
env.OnMsg = setmetatable({}, { __newindex = function() end })
env.Min, env.Max = math.min, math.max
env.IsValid = function(o) return o and not o.dead end
env.IsKindOf = function(o, c) return o.class == c end
env.GameTime = function() return now end
env.GetDroneRestrictRadius = function() return 1000 end
env.MapGameTimeRepeat = function(name, _, f) repeats[name] = f end
env.LoadedMaps = {}
-- classes and presets the mod wraps: every method exists and does nothing
local function Class() return setmetatable({}, { __index = function(_, k)
	if type(k) == "string" and k:match("^%u") then return function() end end end }) end
setmetatable(env, { __index = function(_, k)
	if _G[k] ~= nil then return _G[k] end
	if type(k) == "string" and k:match("^%u%l") then local c = Class(); rawset(env, k, c); return c end
end })
assert(loadfile(arg[1] or "Code/SmarterDrones.lua", "t", env))()
local balance = env.SmarterDrones.BalanceHubs

local map = { City = { labels = { DroneControl = {} } } }
local function Hub(n, load)
	local hub = { class = "DroneHub", drones = {}, load = load, are_requesters_connected = true }
	hub.behind_since = load == "high" and 0 or false
	function hub:CanCommandDrones() return true end
	function hub:GetMap() return map end
	function hub:GetDroneLoad() return self.load end
	function hub:CanHaveMoreDrones() return #self.drones < 100 end
	function hub:GetMaxDrones() return 100 end
	function hub:GetDist2D() return 10 end
	function hub:GetDroneApproachDist() return 10 end
	for _ = 1, n do
		local d = { class = "Drone", command = "Idle", command_center = hub }
		function d:IsDisabled() return false end
		function d:SetCommandCenterUser(to)
			for i, x in ipairs(self.command_center.drones) do
				if x == self then table.remove(self.command_center.drones, i) break end
			end
			self.command_center = to
			table.insert(to.drones, self)
		end
		hub.drones[#hub.drones + 1] = d
	end
	return hub
end
local function Setup(...) map.City.labels.DroneControl = { ... } end
local function Hours(n) for _ = 1, n do now = now + 1000; balance(map) end end
local function Load(hub, load) hub.load, hub.behind_since = load, load == "high" and now or false end
local function Check(what, got, want)
	assert(got == want, what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
	print("ok  " .. what)
end

-- a quiet hub beside a hub that is always busy
local a, b = Hub(20, "low"), Hub(5, "high")
Setup(a, b)
Hours(5)
assert(#a.drones < 20, "balancing moved nothing")
Hours(500)
Check("donor keeps half of its drones", #a.drones, 10)
Check("busy hub got the rest", #b.drones, 15)

-- the work is done: everything goes home, and nothing more
Load(b, "low"); Hours(100)
Check("lent drones return", #a.drones, 20)
Check("borrower keeps its own", #b.drones, 5)

-- several busy neighbours cannot empty it either
local c = Hub(5, "high"); Load(b, "high")
Setup(a, b, c); Hours(500)
Check("two busy neighbours: donor keeps half", #a.drones, 10)

-- drones the player moves are no longer on loan
Load(b, "low"); Load(c, "low")
Setup(a, b, c)
local lent = b.drones[#b.drones]
lent:SetCommandCenterUser(c)
Hours(200)
Check("drone moved by the player stays", lent.command_center, c)

-- a demolished home hub
local d, e = Hub(10, "low"), Hub(5, "high")
Setup(d, e); Hours(50)
Check("small hub keeps half", #d.drones, 5)
d.dead = true; Load(e, "low"); Setup(d, e); Hours(50)
Check("home gone: drones stay", #e.drones, 10)

-- tiny hub
local f, g = Hub(4, "low"), Hub(5, "high")
Setup(f, g); Hours(100)
Check("never below 3", #f.drones, 3)

print("all passed")

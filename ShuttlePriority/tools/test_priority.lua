-- Test (Lua 5.4, outside the game) with mocks that mirror the checks in LRManager.lua and ShuttleHub.lua.
-- Run: lua tools/test_priority.lua Code/ShuttlePriority.lua
setmetatable(_G, { __index = function(_, k) error("undefined global " .. tostring(k), 2) end }) -- like the debug game
empty_table = {}
OnMsg = {}
GameState = {}
Compute, ComputeUsed = 0, 0
function IsValid(o) return not o.deleted end
function IsKindOf(o, class) return o.kind == class end
function Untranslated(s) return s end
NotificationPresets = { ComputeShortage = { Text = "grounded" } }
UIColony = false

local seen, fail
LRManager = {
	FindTransportTask = function(self, requestor, demand_only)
		seen = GameState.ComputeShortage
		if fail then error("boom") end
		if GameState.ComputeShortage and not demand_only then return end
		return "task", requestor, IsLRTransportAvailable() -- a nested check, as for Colonists
	end,
	EstimateTaskCount = function() if GameState.ComputeShortage then return 0 end return 7 end,
}
function IsLRTransportAvailable() return not GameState.ComputeShortage end

assert(loadfile(arg[1]))()

local function use(b) return b.on end
local hub = { kind = "ShuttleHubBase", compute_consumption = 3000, on = true, IsAffectingCompute = use }
local hub2 = { kind = "ShuttleHubBase", compute_consumption = 3000, on = true, IsAffectingCompute = use }
local lab = { kind = "Lab", compute_consumption = 23000, on = true, IsAffectingCompute = use }
local function set(capacity)
	local used = 0
	for _, b in ipairs(UIColony.labels.ComputeConsumer) do if b.on and not b.deleted then used = used + b.compute_consumption end end
	Compute, ComputeUsed = capacity - used, used
	GameState.ComputeShortage = Compute < 0 or nil
end
local function find(demand_only) return LRManager:FindTransportTask("hub", demand_only) end

-- outside a game
assert(IsLRTransportAvailable() == true)

UIColony = { labels = { ComputeConsumer = { hub, hub2, lab } } }
-- enough Compute: as in the base game
set(29000); assert(find() == "task" and LRManager:EstimateTaskCount() == 7 and GameState.ComputeShortage == nil)

-- 29 used of 28 (the case from the game): Shuttles fly, and the shortage is still there for everything else
set(28000)
assert(GameState.ComputeShortage)
local task, requestor, nested = find()
assert(task == "task" and requestor == "hub" and nested == true and seen == nil)
assert(GameState.ComputeShortage == true)
assert(IsLRTransportAvailable() and LRManager:EstimateTaskCount() == 7 and GameState.ComputeShortage == true)

-- the limit: exactly enough for the two hubs, then one too little
set(6000); assert(find() == "task")
set(5000); assert(find() == nil and not IsLRTransportAvailable() and LRManager:EstimateTaskCount() == 0)
assert(find(true) == "task", "a loaded Shuttle may always deliver")
-- a hub that is off or gone needs nothing
hub2.on = false; set(5000); assert(find() == "task")
hub2.on = true; hub2.deleted = true; set(5000); assert(find() == "task")

-- an error in the game's code is passed on, and the shortage comes back
fail = true
local ok, err = pcall(find)
assert(not ok and tostring(err):find("boom") and GameState.ComputeShortage == true)
fail = false

OnMsg.ModsReloaded()
assert(NotificationPresets.ComputeShortage.Text:find("keep flying"))
print("ok")

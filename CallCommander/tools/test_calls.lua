-- Simulates a corridor of hexes outside the game. Run: lua tools/test_calls.lua Code/CallCommander.lua
-- World: hex (q, r) with r = 0 is passable, everything else is rock; rubble fills one hex. 1 hex = 1000 units.
local raw_ipairs = ipairs
function ipairs(t) return raw_ipairs(t or {}) end -- the game's ipairs takes nil/false
empty_table, max_int = {}, math.maxinteger
const = { HourDuration = 30000, DayDuration = 720000, GridSpacing = 1000, HexSize = 577, PathMaxImpassableSourceDist = 1 }
local now = 0
function GameTime() return now end
OnMsg, CurrentModOptions = {}, {}
function MapGameTimeRepeat() end
function GameVar(name, value) _G[name] = value() end
Min = math.min
function OpenXInfopanel() end
function RebuildInfopanel() end
local quiet = print; function print(...) if select(1, ...) ~= "[CallCommander]" then quiet(...) end end
SelectedObj, g_RoverAIResearched = false, true
function IsValid(o) return type(o) == "table" and not o.deleted end
function IsKindOf(o, c) return o.class == c end

local P = {}; P.__index = P
function point(x, y) return setmetatable({ x = x, y = y }, P) end
function IsPoint(p) return getmetatable(p) == P end
local function xy(o) if IsPoint(o) then return o.x, o.y end return o.q * 1000, o.r * 1000 end
local function dist(a, b) local ax, ay = xy(a); local bx, by = xy(b); return math.floor(math.sqrt((ax-bx)^2 + (ay-by)^2)) end
P.Dist2D = dist
function P:xy() return self.x, self.y end
function HexToWorld(q, r) return q * 1000, r * 1000 end
function HexShapeForEach(shape, obj, f) for _, h in raw_ipairs(shape) do f(obj.q + h[1], obj.r + h[2]) end end

local map, rubbles, objs
local LEN = 60
local function passable(q, r)
	if r ~= 0 or q < 0 or q > LEN then return false end
	for _, o in raw_ipairs(rubbles) do if not o.deleted and math.abs(o.q - q) <= (o.half or 0) then return false end end
	return true
end
terrain = { GetMapSize = function() return (LEN + 1) * 1000, 10000 end, FindPassable = function(_, pt, _, radius)
	if passable(pt.x // 1000, pt.y // 1000) then return pt end
	for d = 0, radius // 1000 do
		for _, q in raw_ipairs{ pt.x // 1000 - d, pt.x // 1000 + d } do
			local p = point(q * 1000, 0)
			if passable(q, 0) and dist(p, pt) <= radius then return p end
		end
	end
end }
function ConnectivityCheck(_, a, b)
	local ax = xy(a); local bx = xy(b); ax, bx = ax // 1000, bx // 1000
	for q = math.min(ax, bx), math.max(ax, bx) do if not passable(q, 0) then return false end end
	return true
end

function ConnectivityCheckAll(_, a, dests)
	local t = {}
	for i, d in raw_ipairs(dests) do t[i] = ConnectivityCheck(nil, a, d) and dist(a, d) or -1 end
	return t
end

local Obj = {}; Obj.__index = Obj
function Obj:GetDist2D(o) return dist(self, o) end
function Obj:GetPos() return point(xy(self)) end
function Obj:IsValidPos() return true end
Obj.name = "Rover"

local function Rubble(q, t)
	local o = setmetatable({ class = "TunnelBlockerRubble", q = q, r = 0, progress = 0, clear_request = {}, command_centers = {} }, { __index = function(_, k)
		return ({ GetShapePoints = function() return { {0,0} } end, CanBeCleared = function(s) return not s.locked end,
			RequestClear = function(s) s.clear_request = {} end, GetClearProgress = function(s) return s.progress end })[k] or Obj[k] end })
	for k, v in pairs(t or {}) do o[k] = v end
	rubbles[#rubbles + 1] = o
	return o
end
local function Drones(n, command)
	local t = {}
	for i = 1, n do t[i] = { command = command or "Idle", IsDisabled = function(s) return s.command == "Malfunction" end } end
	return t
end
local function Commander(q, t)
	local o = setmetatable({ class = "RCRover", q = q, r = 0, command = "Idle", working = true, sieged_state = true, drones = Drones(4), command_thread = {}, city = map.City }, { __index = function(_, k)
		return ({ HasCommandsInQueue = function(s) return s.queued end, CanAffordDeployDrones = function(s) return not s.poor end,
			SetSiegedState = function(s, v) s.sieged_state = v end,
			SetCommand = function(s, c, d) s.command, s.goto_target, s.command_thread, s.working = c, d, {}, false end })[k] or Obj[k] end })
	for k, v in pairs(t or {}) do o[k] = v end
	map.City.labels.RCRover[#map.City.labels.RCRover + 1] = o
	return o
end
local function Setup()
	now, rubbles = now + 10000000, {}
	CurrentModOptions.Explore = false
	CallCommander_Explored = { cells = {}, failed = {} }
	map = { City = { labels = { RCRover = {}, TunnelBlockerRubble = rubbles } } }
	UndergroundMap = map
	local L = map.City.labels
	local a = setmetatable({ class = "SubsurfaceAnomaly", q = 50, r = 0, revealed = true }, Obj)
	local e = setmetatable({ class = "ExplorerRover", q = 5, r = 0, command = "Idle", city = map.City, blocked = { [a] = 1 },
		IsAutoModeEnabled = function(s) return not s.manual end, GetUnreachableObjectsTable = function(s) return s.blocked end }, Obj)
	L.Anomaly, L.ExplorerRover = { a }, { e }
	L.DepositRevealer = { e }
	e.command_thread = {}
	e.SetCommand = function(s, c, d) s.command, s.goto_target, s.command_thread = c, d, {} end
	if OnMsg.LoadGame then OnMsg.LoadGame(); OnMsg.RubbleCleared() end
	return e, a
end

dofile(arg[1])
local CC = CallCommander
local function Step(t) now = now + (t or 7500); CC.Update(map) end
local function Arrive(c) c.q, c.command, c.working = c.goto_target.x // 1000, "Idle", c.sieged_state end
local function State(c) return c.call_commander_job and c.call_commander_job.state end
local tests = {}
local function test(name, f) tests[#tests + 1] = { name, f } end

test("full round trip", function()
	Setup(); local r = Rubble(30); local c = Commander(10)
	Step(); assert(State(c) == "going" and c.command == "Goto" and c.goto_target.x == 26000)
	Step(); assert(State(c) == "going")
	Arrive(c); Step(); assert(State(c) == "clearing")
	r.deleted = true; Step(); assert(State(c) == "waiting")
	map.City.labels.ExplorerRover[1].command = "Analyze"
	Step(40000); assert(State(c) == "returning" and c.goto_target.x == 10000)
	Arrive(c); Step(); assert(State(c) == nil and c.sieged_state == true)
end)
test("rubble beside the route or behind the first blockade is not chosen", function()
	local e, a = Setup(); Rubble(2); local r = Rubble(30); Rubble(40); Commander(10)
	assert(CC.FindBlockade(map, e, { a }) == r)
end)
test("touching rubble is still found", function()
	local e, a = Setup(); local r = Rubble(30); Rubble(31); Rubble(32); Rubble(33)
	assert(CC.FindBlockade(map, e, { a }) == r)
end)
test("no blockade: nobody is called", function()
	local e = Setup(); local c = Commander(10); Step(); assert(State(c) == nil)
	assert(CC.Result(e):find("no blockade") and CC.ButtonText(c):find("no blockade"))
end)
test("REGRESSION: no revealed anomaly behind the blockade", function()
	local e, a = Setup(); a.revealed = false; e.blocked = {}
	Rubble(40); local r = Rubble(30); local c = Commander(10)
	Step(); assert(State(c) == "going" and c.call_commander_job.rubble == r)
	e, a = Setup(); a.revealed = false; Rubble(30); c = Commander(10)
	CurrentModOptions.OpenNewAreas = false; Step(); assert(State(c) == nil); CurrentModOptions.OpenNewAreas = nil
end)
test("REGRESSION: rock larger than its hexes", function()
	Setup(); local r = Rubble(30, { half = 5 }); local c = Commander(10)
	Step(); assert(State(c) == "going" and c.goto_target.x == 24000)
end)
test("reasons are shown", function()
	local e = Setup(); Rubble(30); Step(); assert(CC.Result(e) == "no RC Commander underground")
	local c = Commander(10, { drones = {} }); Step(); assert(CC.Result(e) == "no RC Commander is available")
	assert(CC.ButtonText(c):find("no working Drones"))
end)
test("nearest available commander; busy, off, orphaned, poor and queued ones stay", function()
	Setup(); Rubble(30)
	local no = { Commander(25, { drones = Drones(4, "Work") }), Commander(24, { call_commander_off = true }), Commander(23, { drones = {} }),
		Commander(22, { poor = true }), Commander(21, { queued = true }), Commander(20, { command = "Goto" }) }
	local far, near = Commander(8), Commander(12)
	Step(); assert(State(near) == "going" and State(far) == nil)
	for _, c in ipairs(no) do assert(State(c) == nil) end
	Step(); assert(State(far) == nil, "only one per blockade")
end)
test("commander behind the rubble comes from its own side, cut-off one is skipped", function()
	Setup(); Rubble(30); Rubble(45); local cut, c = Commander(48), Commander(40)
	Step(); assert(State(c) == "going" and c.goto_target.x == 34000 and State(cut) == nil)
end)
test("player orders cancel the call", function()
	Setup(); Rubble(30); local c = Commander(10); Step()
	c:SetCommand("Goto", point(15000, 0)); CC.UpdateJob(map, c); assert(State(c) == nil and c.goto_target.x == 15000)
	-- a short order that already finished between two checks
	c.command = "Idle"; Step(); assert(State(c) == "going")
	c:SetCommand("Goto", point(3000, 0)); Arrive(c); CC.UpdateJob(map, c); assert(State(c) == nil and c.q == 3)
end)
test("unreachable goal gives up and does not repeat", function()
	Setup(); Rubble(30); local c = Commander(10); Step()
	c.command = "Idle"; c.q = 12; Step(); assert(State(c) == "returning")
	Arrive(c); Step(); Step(); assert(State(c) == nil)
	Step(3 * const.DayDuration); assert(State(c) == "going")
end)
test("no progress gives up", function()
	Setup(); local r = Rubble(30); local c = Commander(10); Step(); Arrive(c); Step()
	Step(300000); assert(State(c) == "clearing"); r.progress = 5; Step(300000); assert(State(c) == "clearing")
	Step(300000); Step(100000); assert(State(c) == "returning")
end)
test("next blockade in range is taken over, the way home is kept", function()
	Setup(); local r = Rubble(30); local c = Commander(10); Step(); Arrive(c); Step()
	local r2 = Rubble(35, { command_centers = { c } }); r.deleted = true
	Step(); assert(State(c) == "clearing" and c.call_commander_job.rubble == r2)
	r2.deleted = true; Step(); map.City.labels.ExplorerRover[1].command = "Analyze"; Step(40000)
	assert(State(c) == "returning" and c.goto_target.x == 10000)
end)
test("next blockade out of range keeps the first home", function()
	Setup(); local r = Rubble(20); Rubble(40); local c = Commander(10, { sieged_state = false }); Step(); Arrive(c); Step()
	r.deleted = true; Step(); assert(State(c) == "going" and c.goto_target.x == 36000)
	assert(c.call_commander_job.home.x == 10000 and c.call_commander_job.home_sieged == false)
end)
test("working drones in range handle it, unless nothing happens", function()
	Setup(); Rubble(30, { command_centers = { { working = true, drones = Drones(3) } } }); local c = Commander(10)
	Step(); assert(State(c) == nil); Step(370000); assert(State(c) == "going")
end)
test("cancelled or locked rubble is left alone", function()
	Setup(); Rubble(30, { clear_request = false }); local c = Commander(10); Step(); assert(State(c) == nil)
	Setup(); Rubble(30, { locked = true }); c = Commander(10); Step(); assert(State(c) == nil)
	Setup(); local r = Rubble(30, { clear_request = false, requires_clearing_tech = true }); c = Commander(10); Step()
	assert(State(c) == "going" and r.clear_request)
end)
test("manual, untried, no tech, option off, other map", function()
	local e, a = Setup(); Rubble(30); local c = Commander(10)
	e.manual = true; Step(); assert(not State(c)); e.manual = false
	e.blocked = {}; Step(); assert(not State(c)); e.blocked = { [a] = 1 }
	g_RoverAIResearched = false; Step(); assert(not State(c)); g_RoverAIResearched = true
	CurrentModOptions.Enabled = false; Step(); assert(not State(c)); CurrentModOptions.Enabled = nil
	UndergroundMap = {}; Step(); assert(not State(c)); UndergroundMap = map
	Step(); assert(State(c) == "going")
end)
test("stay option", function()
	Setup(); local r = Rubble(30); local c = Commander(10); Step(); Arrive(c); Step(); r.deleted = true; Step()
	map.City.labels.ExplorerRover[1].command = "Analyze"; CurrentModOptions.ReturnHome = false
	Step(40000); assert(State(c) == nil and c.command == "Idle"); CurrentModOptions.ReturnHome = nil
end)

local function ExploreSetup()
	local e, a = Setup(); a.revealed = false; e.blocked = {}; CurrentModOptions.Explore = nil
	return e, a
end
test("explores what it can reach, then a Commander is called, then goes on behind the rubble", function()
	local e = ExploreSetup(); local r = Rubble(35); local c = Commander(5); map.City.labels.DepositRevealer[2] = c
	Step(); assert(e.command == "Goto" and CC.Result(e) == "exploring" and State(c) == nil)
	local trips, seen = 0, {}
	while not State(c) do
		trips = trips + 1; assert(trips < 10, "never finishes")
		local x = e.goto_target.x; assert(x < 35000 and not seen[x], "same or unreachable place"); seen[x] = true
		e.q = x // 1000; e.command = "Idle"; Step()
	end
	assert(trips >= 1 and e.command == "Idle" and c.call_commander_job.rubble == r)
	r.deleted = true; OnMsg.RubbleCleared(); Step()
	assert(e.command == "Goto" and e.goto_target.x > 35000)
end)
test("stops for an anomaly found on the way", function()
	local e, a = ExploreSetup(); Step(); assert(e.command == "Goto")
	a.revealed = true; Step(); assert(e.command == "Idle" and not e.call_commander_trip)
end)
test("explorer: orders, auto mode off and failed trips", function()
	local e = ExploreSetup(); Step(); e:SetCommand("Goto", point(1000, 0)); e.manual = true; Step()
	assert(e.goto_target.x == 1000 and not e.call_commander_trip)
	e = ExploreSetup(); Step(); e.manual = true; Step(); assert(e.command == "Idle")
	e = ExploreSetup(); Step(); local x = e.goto_target.x; e.command = "Idle"; Step()
	assert(e.goto_target.x ~= x, "a place it cannot get to is not tried again")
end)
test("two explorers take different places", function()
	local e = ExploreSetup(); local e2 = setmetatable({}, { __index = e }); for k, v in pairs(e) do e2[k] = v end; e2.command_thread = {}
	map.City.labels.ExplorerRover[2] = e2; Step(); assert(e.goto_target.x ~= e2.goto_target.x)
end)
test("explore option off: straight to the blockade", function()
	local e = ExploreSetup(); CurrentModOptions.Explore = false; Rubble(30); local c = Commander(10)
	Step(); assert(e.command == "Idle" and State(c) == "going")
end)
test("a revealed anomaly behind rubble: Commander is called while exploring", function()
	local e, a = ExploreSetup(); a.revealed = true; e.blocked = { [a] = 1 }; Rubble(35); local c = Commander(10)
	Step(); assert(e.command == "Goto" and State(c) == "going")
end)

local failed = 0
for _, t in ipairs(tests) do
	local ok, err = xpcall(t[2], debug.traceback)
	print((ok and "ok    " or "FAIL  ") .. t[1] .. (ok and "" or "\n" .. err))
	if not ok then failed = failed + 1 end
end
os.exit(failed == 0 and 0 or 1)

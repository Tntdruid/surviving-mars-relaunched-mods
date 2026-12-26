-- Simulates a small underground outside the game. Run from the mod's folder: lua tools/test_lights.lua Code/UndergroundLights.lua
-- World: squares of 1000 units are "hexes" (q, r); 1 m = 100 units, so a square of the mod is 10 x 10 hexes. walls[q] is a column
-- of rock over the full height.
local raw_ipairs = ipairs
function ipairs(t) return raw_ipairs(t or {}) end -- the game's ipairs takes nil/false
empty_table, guim, Min, Max, abs = {}, 100, math.min, math.max, math.abs
const = { HourDuration = 30000, DayDuration = 720000, GridSpacing = 1000, ResourceScale = 1000, PathMaxImpassableSourceDist = 1 }
local now = 0
function GameTime() return now end
OnMsg, CurrentModOptions, CurrentModId = {}, {}, "me"
local repeat_fn
function MapGameTimeRepeat(_, _, fn) repeat_fn = fn end
function GameVar(name, value) _G[name] = value() end
function table.find_value(t, k, v) for _, o in raw_ipairs(t) do if o[k] == v then return o end end end
function OpenXInfopanel() end
function RebuildInfopanel() end
function Untranslated(s) return s end
SelectedObj = false
local quiet = print; function print(...) if select(1, ...) ~= "[UndergroundLights]" then quiet(...) end end
function IsValid(o) return type(o) == "table" and not o.deleted end
function IsKindOf(o, c) return o.class == c end

local P = {}; P.__index = P
function point(x, y) return setmetatable({ x = x, y = y }, P) end
function P:xy() return self.x, self.y end
function P:Dist2D(o) return math.floor(math.sqrt((self.x - o.x) ^ 2 + (self.y - o.y) ^ 2)) end
function HexToWorld(q, r) return q * 1000 + 500, r * 1000 + 500 end
function WorldToHex(p) return p.x // 1000, p.y // 1000 end

local W, H = 200, 60
local map, walls, unbuildable, polymers
terrain = { GetMapSize = function() return W * 1000, H * 1000 end,
	FindPassable = function(_, pt) if not walls[pt.x // 1000] then return pt end end }
function ConnectivityCheck(_, rover, pt)
	local a, b = rover.pos.x // 1000, pt.x // 1000
	for q = Min(a, b), Max(a, b) do if walls[q] then return -1 end end
	return 1
end
function ConnectivityCheckAll(m, rover, dests)
	local t = {}
	for i, d in raw_ipairs(dests) do t[i] = ConnectivityCheck(m, rover, d) == 1 and rover.pos:Dist2D(d) or -1 end
	return t
end
function HexGridGetObjectsInRange(_, q, r, range, class)
	local t = {}
	for _, o in raw_ipairs(map.objs) do
		local oq, orr = WorldToHex(o.pos)
		if not o.deleted and (not class or o.class == class) and Max(abs(oq - q), abs(orr - r), abs(oq - q + orr - r)) <= range then t[#t + 1] = o end
	end
	return t
end
function GetCityResourceOverview() return { GetAvailable = function() return polymers end } end

local Obj = {}; Obj.__index = Obj
function Obj:GetPos() return self.pos end
function Obj:IsValidPos() return true end
function Obj:CanReveal() return true end
function Obj:GetRevealRange() return self.range end
local function Light(q, r, range)
	local o = setmetatable({ class = "Light", pos = point(HexToWorld(q, r)), range = range or 270 }, Obj)
	map.objs[#map.objs + 1] = o; map.RevealDarknessObjects[#map.RevealDarknessObjects + 1] = o
	return o
end
function PlaceConstructionSite(city, class, pos, angle, params)
	local site = setmetatable({ class = "ConstructionSite", building_class = class, pos = pos, waiting = true }, Obj)
	for k, v in pairs(params or {}) do site[k] = v end
	function site:IsWaitingResources() return self.waiting end
	function site:Cancel() self.deleted = true; OnMsg.ConstructionSiteCanceled(self) end
	function site:UpdateNoDroneServiceNotification() self.warned = not self.skip_colony_notifications end
	map.objs[#map.objs + 1] = site; table.insert(city.labels.ConstructionSite, site)
	return site
end
local function Build(site) site.deleted = true; polymers = polymers - 1000; return Light(WorldToHex(site.pos)) end

local function Rover(q, r, t)
	local o = setmetatable({ class = "RCConstructor", pos = point(HexToWorld(q, r)), command = "Idle", city = map.City, underground_lights_on = true }, Obj)
	function o:GetDist2D(p) return self.pos:Dist2D(p) end
	function o:HasCommandsInQueue() return self.queued end
	function o:CanBeControlled() return not self.dead end
	function o:IsAutoModeEnabled() return self.auto end
	function o:GetStoredAmount(res) return (self.stored or 0) + (not res and self.other or 0) end
	function o:GetEmptyStorage() return 57000 - self:GetStoredAmount() end
	function o:FindResourceSource(_, amount) return not self.no_source and amount <= (self.depot or 1000) and { class = "StorageDepot" } or nil end
	function o:SetCommand(c, a, _, _, n) self.command, self.arg, self.amount, self.construction_work = c, a, n, c == "Construct" and a end
	function o:GetMap() return map end
	for k, v in pairs(t or {}) do o[k] = v end
	table.insert(map.City.labels.RCConstructor, o)
	return o
end
BuildingTemplates = { LightTripod = { reveal_range = 270 }, RCConstructorBuilding = { sponsor_conditions = { "ISRO" } } }
CargoPreset = { RCConstructor = { locked = true, TransportationRules = "rule" } }
ResupplyItemDefinitions = {}

local function Setup()
	now, walls, unbuildable, polymers = now + 100000000, {}, {}, 1000000
	CurrentModOptions = {}
	map = { objs = {}, RevealDarknessObjects = {}, City = { labels = { RCConstructor = {}, ConstructionSite = {} } }, near = false }
	map.buildable = { IsBuildable = function(_, q, r) return not walls[q] and not (unbuildable[q] or unbuildable[q .. "," .. r]) end, GetZ = function() return 7 end }
	function map:MapFindNearest(pos) return self.near and self.near(pos) or nil end
	UndergroundMap = map
	UndergroundLights_Skip = { player = {}, failed = {} }
	OnMsg.NewGame()
end

RCConstructor = { Automation_Unload = function(self) self.unloaded = true end }
dofile(arg[1])
local UL = UndergroundLights
local function Step(t) now = now + (t or 7500); repeat_fn(0, map) end
local function Job(r) return r.underground_lights_job end
local tests = {}
local function test(name, f) tests[#tests + 1] = { name, f } end

test("lights up everything it can reach, with few lights, then stops", function()
	Setup(); walls[150] = true; local r = Rover(5, 5); local n = 0
	for _ = 1, 60 do
		Step()
		local job = Job(r); if not job then break end
		assert(r.command == "Construct" and r.arg == job.site)
		assert(job.pos.x < 150000, "behind the rock")
		n = n + 1; Build(job.site); r.pos, r.command = job.pos, "Idle"
	end
	assert(not Job(r) and UL.Result(r):find("no dark place"))
	for x = 5000, 145000, 10000 do for y = 5000, 55000, 10000 do
		local ok; for _, l in ipairs(map.RevealDarknessObjects) do ok = ok or l.pos:Dist2D(point(x, y)) <= 28000 end
		assert(ok, "dark at " .. x .. "," .. y)
	end end
	assert(n >= 3 and n <= 10, "lights: " .. n)
	walls[150] = nil; OnMsg.RubbleCleared(); Step(); assert(Job(r) and Job(r).pos.x > 150000, "goes on when rubble is cleared")
end)
test("nothing where it is already light", function()
	Setup(); for q = 10, 190, 30 do Light(q, 30, 500) end
	local r = Rover(5, 5); Step(); assert(not Job(r))
end)
test("off by default, one site per rover, two rovers go to different places", function()
	Setup(); local off = Rover(5, 5, { underground_lights_on = false }); Step(); assert(not Job(off))
	local a, b = Rover(5, 5), Rover(6, 5); Step(); Step()
	assert(#map.City.labels.ConstructionSite == 2 and Job(a).pos:Dist2D(Job(b).pos) > 20000)
end)
test("polymers: reserve, no source, own cargo", function()
	Setup(); CurrentModOptions.Reserve = 10; polymers = 10000; local r = Rover(5, 5); Step(); assert(not Job(r) and UL.Result(r):find("there are 10, .* 10 are kept"))
	polymers = 11000; Step(); assert(Job(r))
	Setup(); r = Rover(5, 5, { no_source = true }); Step(); assert(not Job(r)); r.stored = 1000; Step(); assert(Job(r))
	Setup(); polymers = 0; r = Rover(5, 5); Step(); assert(not Job(r) and UL.Result(r):find("there are 0, a light needs 1$")); polymers = 1000; Step(); assert(Job(r))
end)
test("player orders come first; automated mode gets a site while it is busy", function()
	Setup(); local r = Rover(5, 5, { command = "Goto" }); Step(); assert(not Job(r) and r.command == "Goto")
	r.auto = true; Step(); assert(Job(r) and r.command == "Goto"); r.command = "Idle"; Step(); assert(r.command == "Construct")
	Setup(); r = Rover(5, 5, { queued = true }); Step(); assert(not Job(r))
	Setup(); r = Rover(5, 5, { dead = true }); Step(); assert(not Job(r))
end)
test("a light the player cancels is not placed again", function()
	Setup(); local r = Rover(5, 5); Step(); local pos = Job(r).pos; Job(r).site:Cancel(); assert(not Job(r))
	OnMsg.RubbleCleared(); r.command = "Idle"; Step(); assert(Job(r) and Job(r).pos:Dist2D(pos) > 10000)
end)
test("turning it off removes the site, and the area can be lit later", function()
	Setup(); local r = Rover(5, 5); Step(); local site = Job(r).site; UL.Toggle(r)
	assert(site.deleted and not Job(r) and not next(UndergroundLights_Skip.player) and not r.underground_lights_on)
	r.command = "Idle"; UL.Toggle(r); Step(); assert(Job(r))
end)
test("a site it cannot build is given up, another place is tried", function()
	Setup(); local r = Rover(5, 5); Step(); local site, pos = Job(r).site, Job(r).pos
	for _ = 1, 3 do r.command = "Idle"; Step() end
	assert(site.deleted and next(UndergroundLights_Skip.failed) and not next(UndergroundLights_Skip.player))
	assert(Job(r) and Job(r).pos:Dist2D(pos) > 10000)
end)
test("polymers that do not arrive: the site is removed, the area not skipped", function()
	Setup(); local r = Rover(5, 5); Step(); local site = Job(r).site; Step(800000)
	assert(site.deleted and not Job(r) and not next(UndergroundLights_Skip.failed))
end)
test("stands on free ground only", function()
	Setup(); map.objs[1] = setmetatable({ class = "RubbleBase", pos = point(HexToWorld(25, 25)) }, Obj)
	for q = 0, W do if q % 10 < 6 then unbuildable[q] = true end end
	map.near = function(pos) return pos.x < 40000 end
	local r = Rover(5, 5); Step(); local q = Job(r).pos.x // 1000
	assert(q >= 40 and q % 10 >= 7 and q % 10 <= 8, q)
end)
test("nowhere to build: no error, no site", function()
	Setup(); for q = 0, W do unbuildable[q] = true end
	local r = Rover(5, 5); Step(); assert(not Job(r) and #map.City.labels.ConstructionSite == 0)
end)
test("REGRESSION: the button is green while on and red while off, like the game's own", function()
	local icon, color = UL.ButtonLook{ underground_lights_on = true }; assert(icon:find("turn_off") and color == "green")
	icon, color = UL.ButtonLook{}; assert(icon:find("turn_on") and color == "red")
end)
test("no drone range warning for the rover's own sites only", function()
	Setup(); local mine = PlaceConstructionSite(map.City, "LightTripod", point(195000, 5000)); mine.warned = true
	local r = Rover(5, 5); Step(); local site = Job(r).site
	assert(site.skip_colony_notifications and site.warned == nil and mine.warned == true, "quiet without an update on a new site")
	site.skip_colony_notifications, site.underground_lights_quiet = nil, nil; Step(); assert(site.warned == false, "sites from before this version")
	r.deleted = true; Step(); assert(site.warned == true, "the rover is gone")
end)
test("fetches several polymers at a time, then builds without driving back", function()
	Setup(); local r = Rover(5, 5, { depot = 100000 }); Step()
	assert(r.command == "TransferResources" and r.arg.class == "StorageDepot" and r.amount == 10000)
	r.stored, r.command = 10000, "Idle"; Step(); assert(r.command == "Construct" and r.arg == Job(r).site)
	Build(Job(r).site); r.stored, r.command = 9000, "Idle"; Step(); assert(r.command == "Construct", "has some left")
	Setup(); r = Rover(5, 5, { depot = 100000 }); Step(); r.command = "Idle"; Step(); assert(r.command == "Construct", "loading failed: no loop")
	Setup(); CurrentModOptions = { PerTrip = 20, Reserve = 5 }; polymers = 12000; r = Rover(5, 5, { depot = 100000 }); Step(); assert(r.amount == 7000)
	Setup(); CurrentModOptions.PerTrip = 1; r = Rover(5, 5, { depot = 100000 }); Step(); assert(r.command == "Construct")
end)
test("automated mode: fetching one is turned into a full trip, but not while building", function()
	Setup(); local r = Rover(5, 5, { depot = 100000, auto = true, command = "Goto" }); Step(); local site = Job(r).site
	r:SetCommand("Construct", site); site.waiting = false; Step(); assert(r.command == "Construct")
	site.waiting = true; Step(); assert(r.command == "TransferResources" and r.amount == 10000)
end)
test("automated mode: keeps its polymers between lights only", function()
	Setup(); local r = Rover(5, 5, { stored = 5000, auto = true })
	local function unloads() r.unloaded = nil; RCConstructor.Automation_Unload(r); return r.unloaded or false end
	assert(not unloads()); r.other = 1000; assert(unloads(), "other cargo"); r.other = nil
	r.underground_lights_on = false; assert(unloads()); r.underground_lights_on = true
	r.command = "Idle"; for q = 0, W do unbuildable[q] = true end; Step(); assert(unloads(), "nothing left to light up")
end)
local function Elevator(q, r)
	local e = setmetatable({ class = "Elevator", pos = point(HexToWorld(q, r)) }, Obj)
	map.objs[#map.objs + 1] = e; map.City.labels.Elevator = map.City.labels.Elevator or {}; table.insert(map.City.labels.Elevator, e)
	for q = 10, W, 20 do for r = 10, H, 20 do Light(q, r) end end
	return e
end
test("done: drives back to the Elevator once, and out again when there is something to light up", function()
	Setup(); local e = Elevator(20, 30); local r = Rover(150, 30); Step()
	assert(r.command == "Goto" and r.arg:Dist2D(e.pos) <= 15000 and r.arg:Dist2D(e.pos) > 1000)
	r.pos, r.command, r.arg = point(HexToWorld(150, 30)), "Idle", nil; Step(40000); assert(r.command == "Idle", "the player moved it: stays")
	for _, l in ipairs(map.RevealDarknessObjects) do if l.pos.x > 120000 then l.deleted = true end end
	OnMsg.RubbleCleared(); Step(); assert(Job(r) and r.command == "Construct")
	for q = 130, W, 20 do for y = 10, H, 20 do Light(q, y) end end
	Build(Job(r).site); r.command = "Idle"; Step(); assert(r.command == "Goto", "again after new work")
end)
test("done with the last polymer: drives back; still dark: waits there", function()
	Setup(); Elevator(20, 30); local r = Rover(150, 30); polymers = 0; Step(); assert(r.command == "Goto")
	Setup(); Elevator(20, 30); r = Rover(150, 30); polymers = 0
	for _, l in ipairs(map.RevealDarknessObjects) do if l.pos.x > 120000 then l.deleted = true end end
	Step(); Step(); assert(r.command == "Idle" and not Job(r))
end)
test("done: stays when turned off, busy, already there, cut off or without an Elevator", function()
	Setup(); CurrentModOptions = { ReturnHome = false }; Elevator(20, 30); local r = Rover(150, 30); Step(); assert(r.command == "Idle")
	Setup(); Elevator(20, 30); r = Rover(150, 30, { auto = true, command = "Load" }); Step(); assert(r.command == "Load")
	Setup(); Elevator(20, 30); r = Rover(25, 30); Step(); assert(r.command == "Idle")
	Setup(); Elevator(20, 30); walls[100] = true; r = Rover(150, 30); Step(); assert(r.command == "Idle")
	Setup(); Elevator(20, 30).deleted = true; r = Rover(150, 30); Step(); assert(r.command == "Idle")
end)
test("other maps are left alone", function()
	Setup(); local r = Rover(5, 5); UndergroundMap = {}; Step(); assert(not Job(r)); UndergroundMap = false; Step()
end)
test("sponsor lock: opened, given back, ISRO untouched", function()
	local template, preset = BuildingTemplates.RCConstructorBuilding, CargoPreset.RCConstructor
	local def = setmetatable({ id = "RCConstructor" }, { __index = preset }); ResupplyItemDefinitions = { def }
	CurrentModOptions = {}; OnMsg.LoadGame()
	assert(#template.sponsor_conditions == 0 and not preset.TransportationRules and not def.locked)
	CurrentModOptions.AnySponsor = false; OnMsg.ApplyModOptions("other"); assert(not def.locked); OnMsg.ApplyModOptions("me")
	assert(template.sponsor_conditions[1] == "ISRO" and preset.TransportationRules == "rule" and def.locked == true)
	def.locked = false; OnMsg.LoadGame(); assert(def.locked == false); CurrentModOptions = {}; OnMsg.LoadGame()
	CurrentModOptions.AnySponsor = false; OnMsg.LoadGame(); assert(def.locked == false, "ISRO keeps it")
end)

local failed = 0
for _, t in ipairs(tests) do
	local ok, err = xpcall(t[2], debug.traceback)
	print((ok and "ok    " or "FAIL  ") .. t[1] .. (ok and "" or "\n" .. err))
	if not ok then failed = failed + 1 end
end
os.exit(failed == 0 and 0 or 1)

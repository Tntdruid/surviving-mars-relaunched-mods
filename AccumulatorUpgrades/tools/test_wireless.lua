-- Test (Lua 5.4, outside the game) of the wireless link: who sends, how much, the loss and the limits.
-- Run from the mod folder: lua tools/test_wireless.lua
-- The game's handlers accumulate on OnMsg; here the last one wins, which is enough.
OnMsg = {}
function IsValid(o) return o and not o.destroyed or false end
function Min(a, ...) for _, v in ipairs{...} do if v < a then a = v end end return a end
function Max(a, b) return a > b and a or b end
function MulDivRound(a, b, c) return (a * b + c // 2) // c end
local function no_producer(self) return #self.electricity.grid.producers <= 0 and "sign" end
local function elevator_check(self) return no_producer(self) end
g_Classes = {
	ElectricityStorage = { ShouldShowNotConnectedToPowerGridSign = no_producer },
	AtomicBattery = { ShouldShowNotConnectedToPowerGridSign = no_producer }, -- copied from the parent, as in the game
	ElevatorBase = { ShouldShowNotConnectedToPowerGridSign = elevator_check }, -- has its own version
	Unrelated = {},
}
AccumulatorUpgrades = {}
Cities = {}
-- like the debug game: reading an undefined global is an error
setmetatable(_G, { __index = function(_, name) error("Attempt to use an undefined global '" .. tostring(name) .. "'", 2) end })
-- the game divides integers: load the code with every " / " as "//"
local f = assert(io.open("Code/WirelessLink.lua")); local src = f:read("a"); f:close()
assert(load(src:gsub(" / ", " // "), "WirelessLink"))()
local AU = AccumulatorUpgrades

local C = 2000000
local city
local function battery(stored, grid, off)
	local b = { class = "AtomicBattery", working = true, city = city, on = not off }
	function b:IsUpgradeOn(id) return id == "AccumulatorUpgrades_WirelessLink" and self.on end
	function b:SetStorageState(_, state) self.mode = state end
	b.electricity = { building = b, grid = grid, storage_capacity = C, current_storage = stored,
		discharge_factor = 10, max_discharge = 100000, max_charge = 50000, charge = 0, discharge = 0,
		storage_mode = stored == 0 and "empty" or stored == C and "full" or "charging" }
	function b.electricity:SetStoredAmount(amount, resource)
		assert(resource == "electricity" and math.type(amount) == "integer" and amount >= 0 and amount <= C)
		self.current_storage = amount
		-- as the game's UpdateStorage: below 10% nothing is discharged, even if it was discharging before
		self:SetStorage(Min(self.max_charge, C - amount), amount >= C / self.discharge_factor and Min(self.max_discharge, amount) or 0)
	end
	function b.electricity:SetStorage(charge, discharge) self.charge, self.discharge = charge, discharge end
	table.insert(city.labels.AtomicBattery, b)
	return b
end
local function new_map() city = { labels = { AtomicBattery = {} } }; Cities = { city } end
local function stored(b) return b.electricity.current_storage end

-- full to empty: 50 sent, 40 arrives, the states follow
new_map()
local a, b = battery(C, "A"), battery(0, "B")
OnMsg.NewHour()
assert(stored(a) == C - 50000 and stored(b) == 40000)
assert(a.mode == "discharging" and b.mode == "charging")

-- it evens out, never swings back, and then stops losing power
for _ = 1, 200 do OnMsg.NewHour(); assert(stored(a) >= stored(b)) end
local sa, sb = stored(a), stored(b)
assert((sa - sb) * 100 < 5 * C + C / 100, "still far apart")
OnMsg.NewHour()
assert(stored(a) == sa and stored(b) == sb, "idle links must not lose power")

-- the same grid, an upgrade that is off, a stopped or removed accumulator: nothing is sent
for _, change in ipairs{
	function(x) x.electricity.grid = "A" end, function(x) x.on = false end, function(x) x.working = false end,
	function(x) x.destroyed = true end, function(x) x.electricity.grid = false end,
} do
	new_map()
	a, b = battery(C, "A"), battery(0, "B")
	change(b)
	OnMsg.NewHour()
	assert(stored(a) == C and stored(b) == 0)
	assert(not AU.HasLinkPartner(a))
end

-- limits: one sender shares its 50 between receivers, one receiver gets at most 50 (40 after the loss)
new_map()
a, b = battery(C, "A"), battery(0, "B")
local c = battery(0, "C")
OnMsg.NewHour()
assert(stored(a) == C - 50000 and stored(b) + stored(c) == 40000)
new_map()
a, b, c = battery(C, "A"), battery(C, "B"), battery(0, "C")
OnMsg.NewHour()
assert(stored(a) + stored(b) == 2 * C - 50000 and stored(c) == 40000)

-- an accumulator that is discharging below 10% must not be cut off by a transfer; one that is not stays off
for _, discharging in ipairs{ true, false } do
	new_map()
	a, b = battery(C, "A"), battery(C // 20, "B")
	b.electricity.discharge = discharging and 100000 or 0
	OnMsg.NewHour()
	assert(stored(b) == C // 20 + 40000)
	assert((b.electricity.discharge > 0) == discharging, "the receiver was cut off or switched on")
end
-- a sender keeps the 10% it needs to serve its own grid
new_map()
a, b = battery(C // 10 + 1000, "A"), battery(0, "B")
OnMsg.NewHour()
assert(stored(a) == C // 10 and stored(b) == 800)
OnMsg.NewHour()
assert(stored(a) == C // 10 and stored(b) == 800)

-- maps are separate
new_map()
a = battery(C, "A")
local surface = city
new_map()
b = battery(0, "B")
Cities = { surface, city }
OnMsg.NewHour()
assert(stored(a) == C and stored(b) == 0)

-- no accumulators at all
Cities = { { labels = {} } }
OnMsg.NewHour()

-- the "no power producer" check: a building in a grid without producers passes it through a linked accumulator
new_map()
local home, remote = { producers = { {} } }, { producers = {} }
a, b = battery(C, home), battery(0, remote)
home.storages, remote.storages = { a.electricity }, { b.electricity }
local elevator = { class = "Elevator", electricity = { grid = remote } }
local function sign(class, obj) return g_Classes[class].ShouldShowNotConnectedToPowerGridSign(obj) end
assert(sign("ElevatorBase", elevator) == false and sign("AtomicBattery", b) == false)
assert(sign("AtomicBattery", a) == false, "has its own producer")
b.on = false
assert(sign("ElevatorBase", elevator) == "sign" and sign("AtomicBattery", b) == "sign", "no link: the game's own answer")
b.on = true
b.class = "Battery_WaterFuelCell"
assert(sign("ElevatorBase", elevator) == "sign", "only Atomic Accumulators link")
b.class = "AtomicBattery"
-- wrapped once, also when the patch runs again, and other classes are left alone
local before = g_Classes.ElevatorBase.ShouldShowNotConnectedToPowerGridSign
OnMsg.ClassesBuilt(); OnMsg.ModsReloaded()
assert(g_Classes.ElevatorBase.ShouldShowNotConnectedToPowerGridSign == before)
assert(next(g_Classes.Unrelated) == nil)

-- the texts name the real numbers
local send = AU.LinkRate // 1000
local receive = send * (100 - AU.LinkLoss) // 100
for _, name in ipairs{ "Code/AccumulatorUpgrades.lua", "Data/Tech.lua", "metadata.lua" } do
	local file = assert(io.open(name)); local text = file:read("a"); file:close()
	assert(text:find("can send " .. send .. " ", 1, true) and text:find("receive " .. receive .. " (" .. AU.LinkLoss .. "%", 1, true), name)
end
print("ok")

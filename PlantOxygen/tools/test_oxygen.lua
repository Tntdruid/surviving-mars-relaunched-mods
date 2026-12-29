-- Test (Lua 5.4, outside the game) with mocks that mirror Modifiers.lua, SupplyGrid.lua and Dome.lua.
-- Run: lua tools/test_oxygen.lua Code/PlantOxygen.lua
setmetatable(_G, { __index = function(_, k) error("undefined global " .. tostring(k), 2) end }) -- like the debug game
local handlers = {}
OnMsg = setmetatable({}, { __newindex = function(_, k, f) handlers[k] = handlers[k] or {}; table.insert(handlers[k], f) end })
function Msg(name, ...) for _, f in ipairs(handlers[name] or {}) do f(...) end end
CurrentModId, CurrentModOptions, UIColony = "PlantOxygenTnt", {}, false
empty_table, Max = {}, math.max
function MulDivRound(a, b, c) return (a * b + c // 2) // c end
function IsValid(o) return o and not o.deleted end
function IsKindOf(o, class) return type(o) == "table" and o.kind == class end
function Untranslated(t) return type(t) == "table" and (t[1]:gsub("<air%(amount%)>", tostring(t.amount))) or t end
function table.remove_entry(t, e) for i, x in ipairs(t) do if x == e then return table.remove(t, i) end end end

-- the grid
local updates = 0
local function new_grid() return { production = 0, throttled_production = 0, consumption = 0, producers = {} } end
local Element = {}
Element.__index = Element
function Element:SetProduction(new, throttled)
	throttled = throttled or 0
	if self.production == new and self.throttled_production == throttled then return end
	if self.grid then
		self.grid.production = self.grid.production - self.production + new
		self.grid.throttled_production = self.grid.throttled_production - self.throttled_production + throttled
		updates = updates + 1
	end
	self.production, self.throttled_production = new, throttled
end
local function connect(grid, el)
	el.grid = grid
	if el.production then
		grid.production = grid.production + el.production
		table.insert(grid.producers, el)
	end
end

-- domes: Modifiable:SetModifier / UpdateModifier / ModifyValue
local Dome = { kind = "Dome" }
Dome.__index = Dome
function Dome:GetPropertyModifiers() return self.mods end
function Dome:FindModifier(id) for _, m in ipairs(self.mods or {}) do if m.id == id then return m end end end
function Dome:recalc()
	local m = self.mods or { amount = 0, percent = 100 }
	self.air_consumption = Max(MulDivRound(self.base_air_consumption, m.percent, 100) + m.amount, 0)
end
function Dome:mod(id, amount, percent)
	percent = percent or 0
	local m = self.mods or { amount = 0, percent = 100 }
	self.mods = m
	for i, x in ipairs(m) do
		if x.id == id then
			m.amount, m.percent = m.amount - x.amount, m.percent - x.percent
			table.remove(m, i)
			break
		end
	end
	if amount ~= 0 or percent ~= 0 then
		table.insert(m, { id = id, amount = amount, percent = percent })
		m.amount, m.percent = m.amount + amount, m.percent + percent
	end
	self:recalc()
end
local function new_dome(base, grid)
	local d = setmetatable({ base_air_consumption = base }, Dome)
	d.air = setmetatable({ building = d, consumption = 0, production = false, throttled_production = false }, Element)
	if grid then connect(grid, d.air) end
	d:recalc()
	return d
end

local panel_text
local section = { OnContextUpdate = function(self) self.idAir:SetText("Oxygen 1") end }
g_Classes = { sectionConsumption = section }
local orig_update = section.OnContextUpdate

local function load_mod() assert(loadfile(arg[1]))() end
load_mod()

-- the main menu: no game, no error
Msg("ApplyModOptions", CurrentModId); Msg("SaveGameStart"); Msg("SaveGameDone"); Msg("NewHour", 1)

local grid = new_grid()
local dome = new_dome(1000, grid)
UIColony = { labels = { Dome = { dome } } }
Msg("CityStart")
local function hour() Msg("NewHour", 1) end
local function check(amount)
	assert(grid.production == amount, "grid " .. grid.production .. ", expected " .. amount)
	assert(#grid.producers == (amount > 0 and 1 or 0))
	assert((dome.air.production or 0) == amount)
	if amount == 0 then assert(dome.air.production == false and dome.air.throttled_production == false) end
end

-- no crops, and crops that only cover a part of the consumption: as in the base game
hour(); check(0)
dome:mod("Farm1", -300); dome:mod("Farm2", -500)
hour(); check(0); assert(dome.air_consumption == 200)
-- the rest goes into the grid
dome:mod("Farm3", -500)
hour(); check(300); assert(dome.air_consumption == 0)
local before = updates
hour(); check(300); assert(updates == before, "nothing changed: no grid update")
-- a fracture uses it, and repaired again
dome:mod({}, 1000); hour(); check(0); assert(dome.air_consumption == 700)
dome.mods = nil; dome:recalc()
for i = 1, 5 do dome:mod("Farm" .. i, -300) end
hour(); check(500)
-- a modifier from something else is not a crop
dome:mod("SomeTech", -200); hour(); check(700)
dome:mod("SomeTech", 0)
-- percent: half the consumption leaves more over; more consumption leaves less
dome:mod("Law", 0, -50); hour(); check(1000)
dome:mod("Law", 0, 100); hour(); check(0); assert(dome.air_consumption == 500)
dome:mod("Law", 0)
-- an open dome uses none
dome.base_air_consumption = 0; dome:recalc(); hour(); check(1500)
dome.base_air_consumption = 1000; dome:recalc(); hour(); check(500)

-- the option: the extra goes into the grid, also when the dome still needs Oxygen
CurrentModOptions = { CropOxygen = 200 }
Msg("ApplyModOptions", "another mod"); check(500)
Msg("ApplyModOptions", CurrentModId); check(2000)
for i = 3, 5 do dome:mod("Farm" .. i, 0) end
hour(); check(600); assert(dome.air_consumption == 400)
CurrentModOptions = {}
for i = 3, 5 do dome:mod("Farm" .. i, -300) end
hour(); check(500)

-- saving: no trace of it and no grid update, and back afterwards
before = updates
Msg("SaveGameStart"); check(0); assert(updates == before)
Msg("SaveGameDone"); check(500)
Msg("SaveGameStart"); Msg("LoadGame"); check(500)

-- other producers and other domes in the grid are left alone
local moxie = setmetatable({ production = 5000, throttled_production = 0 }, Element)
connect(grid, moxie)
local other = new_dome(1000, grid)
table.insert(UIColony.labels.Dome, other)
hour(); assert(grid.production == 5500 and #grid.producers == 2)
Msg("SaveGameStart"); assert(grid.production == 5000 and grid.producers[1] == moxie and #grid.producers == 1)
Msg("SaveGameDone"); assert(grid.production == 5500)

-- a dome without a grid: counted when it is connected. Destroyed domes and domes without an element: skipped
local alone = new_dome(0)
alone:mod("Farm9", -400)
table.insert(UIColony.labels.Dome, alone)
table.insert(UIColony.labels.Dome, setmetatable({ deleted = true }, Dome))
table.insert(UIColony.labels.Dome, setmetatable({ air = false }, Dome))
hour(); assert(alone.air.production == 400 and grid.production == 5500)
connect(grid, alone.air); assert(grid.production == 5900)
alone:mod("Farm9", 0); hour(); assert(grid.production == 5500 and #grid.producers == 2)

-- the infopanel
local win = { idAir = { SetText = function(_, t) panel_text = t end, GetText = function() return panel_text end } }
local sep = "<newline><left>"
local function panel(obj, expected)
	section.OnContextUpdate(win, obj)
	assert(panel_text == expected, panel_text)
end
local crops, to_grid = "Oxygen from crops<right><green>+%d</green>", "Oxygen to the grid<right><green>+%d</green>"
panel(dome, "Oxygen 1" .. sep .. crops:format(1500) .. sep .. to_grid:format(500))
panel(other, "Oxygen 1")
panel({ kind = "MOXIE", air = moxie }, "Oxygen 1")
-- one farm with Rice in a Basic Dome: all of it is used by the dome itself, and both panels say what it gives
other:mod("Farm20", -100); hour()
assert(other.air_consumption == 900 and other.air.production == false)
panel(other, "Oxygen 1" .. sep .. crops:format(100))
local farm = { kind = "FarmBase", farm_id = "Farm20", parent_dome = other }
panel(farm, "Oxygen 1" .. sep .. "Oxygen from crop<right><green>+100</green>")
CurrentModOptions = { CropOxygen = 500 }; hour()
assert(other.air.production == 400)
panel(farm, "Oxygen 1" .. sep .. "Oxygen from crop<right><green>+500</green>")
panel(other, "Oxygen 1" .. sep .. crops:format(500) .. sep .. to_grid:format(400))
CurrentModOptions = {}
other:mod("Farm20", 0); hour() -- not working
panel(farm, "Oxygen 1"); panel({ kind = "FarmBase", farm_id = "Farm21", parent_dome = false }, "Oxygen 1")
Msg("LoadGame") -- not wrapped twice
section.OnContextUpdate(win, dome)
assert(select(2, panel_text:gsub("Oxygen from crops", "")) == 1 and section.OnContextUpdate ~= orig_update)
print("ok")

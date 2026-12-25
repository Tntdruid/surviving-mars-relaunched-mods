-- Test (Lua 5.4, outside the game): the upgrades must be added to the Power Accumulator's template class and
-- preset exactly once, also when the class only inherits its list or the patch runs again (ClassesBuilt, ModsReloaded).
-- Run from the mod folder: lua tools/test_upgrades.lua
OnMsg = {}
function point(x, y) return { x, y } end
function set(...) return { ... } end
function Untranslated(s) return s end
function PlaceObj(class, props)
	local obj = { class = class }
	if type(props[1]) == "string" then -- flat list: 'key', value, ...
		for i = 1, #props, 2 do obj[props[i]] = props[i + 1] end
	else
		for k, v in pairs(props) do obj[k] = v end
	end
	return obj
end

local hermetic = { id = "Battery_WaterFuelCell_HermeticSealing" }
local ElectricityStorage = { upgrades = false }
ElectricityStorage.__index = ElectricityStorage
local battery = setmetatable({}, ElectricityStorage)
rawset(battery, "upgrades", { hermetic })
local atomic = setmetatable({}, ElectricityStorage) -- inherits only
g_Classes = { Battery_WaterFuelCell = battery, AtomicBattery = atomic, ElectricityStorage = ElectricityStorage }
local drawn = {}
local function draw(kind) return function(_, a, b) drawn[#drawn + 1] = kind .. ":" .. a.id .. ">" .. b.id end end
local tree = { DrawConnection = draw("line"), DrawConnectionArrow = draw("arrow"), ConnectionColorOneWay = 1 }
g_Classes.TechTreePresetMap = tree
BuildingTemplatesPresets = { Battery_WaterFuelCell = { upgrades = rawget(battery, "upgrades") } }

-- the debug game (used by Mod Editor) stops with an assert when a mod reads a global that does not exist
setmetatable(_G, { __index = function(_, name) error("Attempt to use an undefined global '" .. tostring(name) .. "'", 2) end })
dofile("Code/AccumulatorUpgrades.lua")
setmetatable(_G, nil)
local AU = AccumulatorUpgrades

local function ids(list)
	local t = {}
	for i, u in ipairs(list) do t[i] = u.id end
	return table.concat(t, ",")
end
local expected = "Battery_WaterFuelCell_HermeticSealing,AccumulatorUpgrades_DenseCells,AccumulatorUpgrades_FastCharge,AccumulatorUpgrades_Busbars"

assert(ids(battery.upgrades) == expected, ids(battery.upgrades))
assert(ids(BuildingTemplatesPresets.Battery_WaterFuelCell.upgrades) == expected)
-- a class that only inherits its list gets its own; the parent is not changed
assert(rawget(atomic, "upgrades") and ids(atomic.upgrades) == "AccumulatorUpgrades_WirelessLink")
assert(ElectricityStorage.upgrades == false)

-- again, as on ClassesBuilt / ModsReloaded
OnMsg.ClassesBuilt(); OnMsg.ModsReloaded(); OnMsg.BuildingTemplatesCreated()
assert(ids(battery.upgrades) == expected, "no duplicates: " .. ids(battery.upgrades))

assert(#atomic.upgrades == 1)

-- upgrade contents
local dense = battery.upgrades[2]
assert(dense.class == "BuildingUpgrade" and dense.display_name == "Dense Cell Packing")
assert(dense.modifiers[1].mod_prop_id == "capacity" and dense.modifiers[1].mul_value == 20)
assert(dense.upgrade_cost.class == "UpgradeCostList" and dense.upgrade_cost.Polymers == 3000)
assert(battery.upgrades[3].can_disable == true and battery.upgrades[4].can_disable == false)

-- every upgrade has a research that unlocks it; Mod Editor keeps them in Data/Tech.lua, with references in items.lua
local items, place = {}, PlaceObj
T = T or function(text) return text end
function PlaceObj(class, props)
	local obj = place(class, props)
	if class == "ModItemTech" then items[#items + 1] = obj end
	return obj
end
dofile("Data/Tech.lua")
PlaceObj = place
local refs = 0
for _, item in ipairs(dofile("items.lua")) do
	if item.class == "ModItemRef" then refs = refs + 1 end
end
assert(refs == #items, "items.lua refers to " .. refs .. " items, Data/Tech.lua has " .. #items)
local techs = {}
for _, item in ipairs(items) do
	if item.class == "ModItemTech" then
		techs[item.id] = item
		assert(item[1] and item[1].class == "Effect_UnlockUpgrade", item.id .. " unlocks nothing")
		techs[item[1].Upgrade] = techs[item[1].Upgrade] or item
	end
end
for _, def in ipairs(AU.Defs) do
	assert(techs[def.id] and techs[def.id][1].Upgrade == def.id, def.id .. " has no research")
end

-- the research connections go both ways, are added once, and leave the game's own connections alone
Techs = {
	AccumulatorDurability = { id = "AccumulatorDurability", RequireTech = { { To = "StirlingGenerator" } } },
	AtomicAccumulator = { id = "AtomicAccumulator", RequireTech = false },
}
for _, def in ipairs(AU.Defs) do Techs[def.id] = techs[def.id] end
OnMsg.ModsReloaded(); OnMsg.DataLoaded(); OnMsg.DataChanged()
local function links(id)
	local t = {}
	for i, c in ipairs(Techs[id].RequireTech) do t[i] = c.To end
	return table.concat(t, ",")
end
assert(links("AccumulatorDurability") == "StirlingGenerator,AccumulatorUpgrades_DenseCells")
assert(links("AtomicAccumulator") == "AccumulatorUpgrades_WirelessLink")
assert(links("AccumulatorUpgrades_DenseCells") == "AccumulatorDurability,AccumulatorUpgrades_FastCharge")
assert(links("AccumulatorUpgrades_FastCharge") == "AccumulatorUpgrades_DenseCells,AccumulatorUpgrades_Busbars")
assert(links("AccumulatorUpgrades_Busbars") == "AccumulatorUpgrades_FastCharge")

-- the tree draws each connection from both ends: one arrow towards each new tech, plain lines for the game's own
for id in pairs(Techs) do
	for _, c in ipairs(Techs[id].RequireTech) do
		tree:DrawConnection(Techs[id], Techs[c.To] or { id = c.To }, 0, 24, "MapPos")
	end
end
table.sort(drawn)
assert(table.concat(drawn, " ") == "arrow:AccumulatorDurability>AccumulatorUpgrades_DenseCells"
	.. " arrow:AccumulatorUpgrades_DenseCells>AccumulatorUpgrades_FastCharge"
	.. " arrow:AccumulatorUpgrades_FastCharge>AccumulatorUpgrades_Busbars"
	.. " arrow:AtomicAccumulator>AccumulatorUpgrades_WirelessLink"
	.. " line:AccumulatorDurability>StirlingGenerator", table.concat(drawn, " "))
print("ok")

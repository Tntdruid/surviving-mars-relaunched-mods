-- Test (Lua 5.4, outside the game) of the limits, pausing, the class patch and the infopanel row, with mocks that mirror
-- the game. Run: lua tools/test_factories.lua Code/SmartFactories.lua
setmetatable(_G, { __index = function(_, k) error("undefined global " .. tostring(k), 2) end }) -- like the debug game
empty_table = {}
OnMsg = {}
const = { ResourceScale = 1000, HourDuration = 30000, vkShift = 16 }
function Max(a, b) return a > b and a or b end
function Clamp(v, a, b) return v < a and a or v > b and b or v end
function MulDivRound(a, b, c) return (a * b + c // 2) // c end
function table.find(t, v) for i, x in ipairs(t) do if x == v then return i end end end
function Untranslated(s) return s end
function RGBA() return 0 end
function IsValid(o) return type(o) == "table" and not o.deleted end
function ObjModified() end
function RebuildInfopanel() end
function CreateGameTimeThread(f, ...) f(...) end
local hourly
function MapGameTimeRepeat(_, _, f) hourly = f end
function ResolvePropObj(c) return c end
CurrentModOptions, CurrentModId = { Enabled = true }, "SmartFactoriesTnt"
NotWorkingWarning = {}
local shift = false
terminal = { IsKeyPressed = function() return shift end }
local stock = {}
function GetCityResourceOverview() return { GetAvailable = function(_, r) return stock[r] or 0 end } end

g_Classes = {}
local function class(name, parent, def)
	def = def or {}
	def.class, def.__ancestors = name, {}
	if parent then
		def.__ancestors[parent] = true
		for a in pairs(g_Classes[parent].__ancestors) do def.__ancestors[a] = true end
		for k, v in pairs(g_Classes[parent]) do if def[k] == nil then def[k] = v end end -- flattened, as in the game
	end
	g_Classes[name] = def
	return def
end
function IsKindOf(o, c) return o.class == c or (o.__ancestors and o.__ancestors[c]) and true or false end
function IsKindOfClasses(o, ...) for _, c in ipairs{ ... } do if IsKindOf(o, c) then return true end end return false end

class("Building", nil, {
	GetWorkNotPermittedReason = function(self) if not self.ui_working then return "TurnedOff" end end,
	UpdateWorking = function(self) self.working = not self:GetWorkNotPermittedReason() end,
	UpdateConsumption = function(self) self.power = self:GetWorkNotPermittedReason() and 0 or 10 end,
})
class("ResourceProducer", "Building", { IsProducerShownInUI = function() return true end })
class("PolymerPlant", "ResourceProducer", {
	GetWorkNotPermittedReason = function(self) -- its own version: with shifts
		if self.closed then return "InactiveWorkshift" end
		if not self.ui_working then return "TurnedOff" end
	end,
})
class("FarmBase", "ResourceProducer")
class("BatchResourceProducer", "Building")
class("SolventExtractor", "BatchResourceProducer")

local function wclass(name)
	return class(name, nil, { new = function(self, args, parent, context)
		local w = setmetatable(args or {}, { __index = {
			SetText = function(w, t) w.Text = t end, SetVisible = function(w, v) w.visible = v end } })
		w.context = context
		if parent then parent[#parent + 1] = w end
		return w
	end })
end
XWindow, XContextWindow, XTextButton, InfopanelText = wclass"XWindow", wclass"XContextWindow", wclass"XTextButton", wclass"InfopanelText"
for _, id in ipairs{ "sectionResourceProducer", "sectionMine", "sectionBatchResourceFactory" } do
	class(id, nil, { new = function(_, _, _, context) if not context.no_section then return { idContent = {} } end end })
end

-- the game divides whole numbers to a whole number
local src = assert(io.open(arg[1])):read("a"):gsub("limit / const%.ResourceScale", "limit // const.ResourceScale")
assert(load(src, "@SmartFactories.lua"))()
OnMsg.ClassesBuilt()
local SF = SmartFactories

local city = { labels = { ResourceProducer = {}, FactoryBuildings = {} } }
Cities = { city }
local function producer(res) return { GetResourceProduced = function() return res end } end
local function place(cls, label, o)
	o.city, o.ui_working, o.working, o.power = city, true, true, 10
	setmetatable(o, { __index = g_Classes[cls] })
	table.insert(city.labels[label], o)
	return o
end
local function hour() hourly(1, { City = city }) end
local a = place("PolymerPlant", "ResourceProducer", { producers = { producer"Polymers" } })
local b = place("PolymerPlant", "ResourceProducer", { producers = { producer"Polymers" } })
local fuel = place("ResourceProducer", "ResourceProducer", { producers = { producer"Fuel" } })
local farm = place("FarmBase", "ResourceProducer", { producers = { producer"Polymers" } })
local rock = place("ResourceProducer", "ResourceProducer", { producers = { producer"WasteRock" } })
table.insert(city.labels.FactoryBuildings, a) -- in both labels, as in the game

-- no limit: nothing changes, and nothing is stored
stock.Polymers = 500000
hour()
assert(a.working and rawget(city, "SmartFactories_limits") == nil)

-- 100 Polymers: pauses at the limit, uses no power, and other buildings go on
stock.Polymers = 99999
SF.Toggle(city, "Polymers")
assert(SF.GetLimit(city, "Polymers") == 100000 and a.working)
stock.Polymers = 100000
hour()
assert(not a.working and not b.working and a.power == 0)
assert(a:GetWorkNotPermittedReason() == SF.Reason and NotWorkingWarning[SF.Reason].text)
assert(fuel.working and farm.working and rock.working)

-- it waits until 5% is used, then starts again and runs up to the limit
stock.Polymers = 96000; hour(); assert(not a.working)
stock.Polymers = 95000; hour(); assert(a.working and a.power == 10)
stock.Polymers = 99000; hour(); assert(a.working)

-- the game's own reasons come first, and a factory the player turned off stays off
stock.Polymers = 100000; hour()
a.ui_working = false; assert(a:GetWorkNotPermittedReason() == "TurnedOff")
stock.Polymers = 0; hour(); assert(not a.working and b.working)
a.ui_working = true; a.closed = true; assert(a:GetWorkNotPermittedReason() == "InactiveWorkshift"); a.closed = nil
a:UpdateWorking()

-- off starts them at once and keeps the amount
stock.Polymers = 100000; hour(); assert(not a.working)
SF.Change(city, "Polymers", 1, true); assert(SF.GetLimit(city, "Polymers") == 150000 and a.working)
SF.Toggle(city, "Polymers"); assert(SF.GetLimit(city, "Polymers") == nil)
SF.Change(city, "Polymers", 1); assert(SF.GetLimit(city, "Polymers") == 150000, "the first press only turns it on")
SF.SetLimit(city, "Polymers", -5, true); assert(SF.GetLimit(city, "Polymers") == 5000)
assert(not a.working)
stock.Polymers = 4000; hour(); assert(a.working, "a small limit still has a margin of 1")

-- several outputs: only when there is enough of all of them
local s = place("SolventExtractor", "FactoryBuildings", { OutputResources = { { resource = "Metals" }, { resource = "PreciousMetals" } } })
stock.Metals, stock.PreciousMetals = 200000, 10000
SF.Toggle(city, "Metals"); assert(s.working)
SF.Toggle(city, "PreciousMetals"); assert(s.working)
stock.PreciousMetals = 100000; hour(); assert(not s.working)

-- the mod option turns everything off
CurrentModOptions.Enabled = false
OnMsg.ApplyModOptions("other"); assert(not s.working)
OnMsg.ApplyModOptions(CurrentModId); assert(s.working)
CurrentModOptions.Enabled = true
OnMsg.LoadGame(); assert(not s.working)

-- the infopanel
SF.SetLimit(city, "Polymers", 100000, true)
local row = g_Classes.sectionResourceProducer:new({}, nil, a).idContent[1]
row:OnContextUpdate()
local line, info = row[1], row[2]
local control, label = line[1], line[2]
local minus, plus, number = control[1], control[2], control[3]
assert(row.visible and number.Text == "100" and label.Text.res == "Polymers" and info.Text.amount == 4000)
plus:OnPress(); row:OnContextUpdate(); assert(number.Text == "105")
shift = true; minus:OnPress(); shift = false; row:OnContextUpdate(); assert(number.Text == "55")
number:OnPress(); row:OnContextUpdate(); assert(number.Text == "Off")
assert(#g_Classes.sectionBatchResourceFactory:new({}, nil, s).idContent == 2, "a row per resource")
assert(#g_Classes.sectionResourceProducer:new({}, nil, rock).idContent == 0)
assert(#g_Classes.sectionResourceProducer:new({}, nil, farm).idContent == 0)
assert(g_Classes.sectionMine:new({}, nil, { no_section = true }) == nil)

SF.Patch() -- twice is harmless
assert(#g_Classes.sectionResourceProducer:new({}, nil, a).idContent == 1)
print("ok")

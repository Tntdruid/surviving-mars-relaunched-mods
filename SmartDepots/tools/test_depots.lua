-- Test (Lua 5.4, outside the game) of the amounts, the class patches and the row control, with mocks that mirror
-- Lua/Buildings/StorageDepot.lua. Run: lua tools/test_depots.lua Code/SmartDepots.lua
setmetatable(_G, { __index = function(_, k) error("undefined global " .. tostring(k), 2) end }) -- like the debug game
empty_table = {}
OnMsg = {}
const = { ResourceScale = 1000, vkShift = 16 }
function Min(a, b) return a < b and a or b end
function Max(a, b) return a > b and a or b end
function Clamp(v, a, b) return v < a and a or v > b and b or v end
function table.copy(t) local r = {} for k, v in pairs(t) do r[k] = v end return r end
function Untranslated(s) return s end
function box(...) return { ... } end
function IsValid(o) return type(o) == "table" and not o.deleted end
function ObjModified() end
function PlayFX() end
local keys, ctrl = {}, false
terminal = { IsKeyPressed = function(k) return keys[k] end }
function IsMassUIModifierPressed() return ctrl end

g_Classes = {}
local function class(name, parent, def)
	def = def or {}
	def.class = name
	def.__ancestors = {}
	if parent then
		local p = g_Classes[parent]
		def.__ancestors[parent] = true
		for a in pairs(p.__ancestors) do def.__ancestors[a] = true end
		for k, v in pairs(p) do if def[k] == nil then def[k] = v end end -- flattened, as in the game
	end
	g_Classes[name] = def
	return def
end
function IsKindOf(o, c) return o.class == c or (o.__ancestors and o.__ancestors[c]) and true or false end
function IsKindOfClasses(o, ...) for _, c in ipairs{ ... } do if IsKindOf(o, c) then return true end end return false end
local function new(name, o) return setmetatable(o or {}, { __index = g_Classes[name] }) end

local Req = {}
Req.__index = Req
function Req:SetDesiredAmount(a) self.desired = a end
function Req:GetActualAmount() return self.amount end
local function req(a) return setmetatable({ amount = a }, Req) end

class("BaseBuilding", nil, { GetCopyParams = function(self) return { ui_working = true } end, ApplyCopyParams = function() end })
class("StorageDepot", "BaseBuilding", {
	desired_amount = 3000, max = 30000, storage_row_hint = true,
	GetMaxStorage = function(self) return self.max end,
	GetResStorageMode = function(self, res)
		if self.demand and self.demand[res] and self.removed[res] then return "remove" end
		return self.storage_modes and self.storage_modes[res] or "auto"
	end,
	GetResModeDesiredAmount = function(self, res)
		return self.storage_modes and self.storage_modes[res] == "store" and 0 or self.desired_amount
	end,
	UpdateResDesiredAmount = function(self, res)
		local d = self:GetResModeDesiredAmount(res)
		self.supply[res]:SetDesiredAmount(d)
		self.demand[res]:SetDesiredAmount(Max(0, self:GetMaxStorage(res) - d))
	end,
	SetAcceptResource = function(self, res) self.removed[res] = not self.removed[res] end,
	ResourceRolloverText = function(self, res) return "keep " .. self.desired_amount end,
})
class("UniversalStorageDepotBase", "StorageDepot")
-- a subclass with its own version of a patched method
class("MultiResourceDepotBase", "StorageDepot", { SetAcceptResource = function(self, res) self.removed[res] = not self.removed[res]; self.own = true end })
class("Station", "MultiResourceDepotBase")
class("MechanizedDepot", "BaseBuilding", {
	desired_amount = 0, resource = "Metals", stockpiling = false,
	GetMaxStorage = function() return 3950000 end,
	GetStorageMode = function(self) return self.is_unloading and "remove" or self.stockpiling and "stockpile" or "store" end,
	SetStorageMode = function(self, mode) self.is_unloading = mode == "remove"; self.stockpiling = mode == "stockpile" end,
	UpdateStockpileDesire = function(self) self.stockpiles[1].supply_request:SetDesiredAmount(self.desired_amount) end,
})
class("MechanizedDepotMetals", "MechanizedDepot")

-- windows
local Win = { SetDock = function(w, v) w.Dock = v end, SetMinWidth = function() end, SetTextHAlign = function() end,
	SetVisible = function(w, v) w.visible = v end, SetText = function(w, t) w.text = t end }
Win.__index = Win
local function wclass() return { new = function(_, args, parent) local w = setmetatable(args or {}, Win); if parent then parent[#parent + 1] = w end return w end } end
XWindow, XText, XTextButton = wclass(), wclass(), wclass()
class("sectionStorageRow", nil, {
	new = function(self, args, parent, context)
		local r = setmetatable({ context = context }, { __index = self })
		r.idSectionTitles = XWindow:new(); r.idSectionTitleRight = XText:new()
		return r
	end,
	RolloverHintGamepad = "class",
	SetRolloverHintGamepad = function(self, v) self.RolloverHintGamepad = v end,
	OnContextUpdate = function(self, context)
		self.updated = true
		if context[1].storage_row_hint then self:SetRolloverHintGamepad("modes") end
	end,
	OnShortcut = function(self, shortcut) return "orig " .. shortcut end,
})

local depots = {}
function BroadcastAction(b, f, ...) for _, d in ipairs(depots) do if d.class == b.class then f(d, ...) end end end

-- the game divides whole numbers to a whole number
local src = assert(io.open(arg[1])):read("a")
src = src:gsub("([^\n]-) / const%.ResourceScale", "%1 // const.ResourceScale")
assert(load(src, "@SmartDepots.lua"))()
assert(OnMsg.ClassesBuilt)
OnMsg.ClassesBuilt()
local SD = SmartDepots

local function depot(cls)
	local d = new(cls, { removed = {}, supply = {}, demand = {} })
	for _, r in ipairs{ "Food", "Metals" } do d.supply[r] = req(0); d.demand[r] = req(30000); d:UpdateResDesiredAmount(r) end
	depots[#depots + 1] = d
	return d
end

-- unchanged depots behave as in the base game
local a, b = depot("UniversalStorageDepotBase"), depot("UniversalStorageDepotBase")
assert(a.supply.Food.desired == 3000 and a.demand.Food.desired == 27000)

-- one resource, one depot
SD.SetAmount(a, "Food", 20000)
assert(a.supply.Food.desired == 20000 and a.demand.Food.desired == 10000)
assert(a.supply.Metals.desired == 3000 and b.supply.Food.desired == 3000)
assert(a:ResourceRolloverText("Food") == "keep 20000" and a:ResourceRolloverText("Metals") == "keep 3000")
assert(rawget(a, "desired_amount") == nil, "the game's own property is untouched")

-- modes: Store keeps 0, Stockpile and Remove the game's own amount, and Auto gets the player's back
a.storage_modes = { Food = "store" }; a:UpdateResDesiredAmount("Food"); assert(a.supply.Food.desired == 0)
a.storage_modes = { Food = "stockpile" }; a:UpdateResDesiredAmount("Food"); assert(a.supply.Food.desired == 3000)
a.storage_modes = nil; a:UpdateResDesiredAmount("Food"); assert(a.supply.Food.desired == 20000)
a:SetAcceptResource("Food"); assert(a.supply.Food.desired == 3000, "Remove must not hold on to the amount")
a:SetAcceptResource("Food"); assert(a.supply.Food.desired == 20000)
local m = depot("MultiResourceDepotBase")
SD.SetAmount(m, "Food", 9000)
m:SetAcceptResource("Food"); assert(m.own and m.supply.Food.desired == 3000)

-- steps, limits, all depots of the type
SD.Change(a, "Food", 1); assert(SD.GetAmount(a, "Food") == 21000)
SD.Change(a, "Food", 1, true); assert(SD.GetAmount(a, "Food") == 26000)
SD.Change(a, "Food", 1, true); assert(SD.GetAmount(a, "Food") == 30000)
SD.Change(b, "Food", -1, true); assert(SD.GetAmount(b, "Food") == 0 and b.supply.Food.desired == 0)
SD.Change(b, "Metals", 1, false, true)
assert(SD.GetAmount(a, "Metals") == 4000 and SD.GetAmount(b, "Metals") == 4000 and SD.GetAmount(m, "Metals") == 3000)
a.max = 15000; assert(SD.GetAmount(a, "Food") == 15000, "never more than there is room for"); a.max = nil

-- back to the game's own amount: nothing is stored
SD.SetAmount(b, "Food", 3000); SD.SetAmount(b, "Metals", 3000)
assert(rawget(b, "SmartDepots_amounts") == nil)

-- copy: before and after the requests exist, and independent of the original
local params = a:GetCopyParams()
assert(params.ui_working and params.SmartDepots_amounts.Food == 30000)
local c = new("UniversalStorageDepotBase", { removed = {} })
c:ApplyCopyParams(params)
c.supply, c.demand = { Food = req(0) }, { Food = req(0) }
c:UpdateResDesiredAmount("Food"); assert(c.supply.Food.desired == 30000)
b:ApplyCopyParams(params); assert(b.supply.Food.desired == 30000)
SD.SetAmount(b, "Food", 5000); assert(SD.GetAmount(a, "Food") == 30000 and params.SmartDepots_amounts.Food == 30000)

-- stations keep their own rules
local s = depot("Station")
SD.SetAmount(s, "Food", 9000); assert(s.supply.Food.desired == 3000 and rawget(s, "SmartDepots_amounts") == nil)

-- mechanized depot
local mech = new("MechanizedDepotMetals", { stockpiles = { { supply_request = req(0), demand_request = req(0) } } })
local io_req = mech.stockpiles[1].supply_request
SD.Change(mech, "Metals", 1, true); assert(io_req.desired == 50000 and rawget(mech, "desired_amount") == nil)
mech:SetStorageMode("remove"); assert(io_req.desired == 0)
mech:SetStorageMode("store"); assert(io_req.desired == 50000)

-- the row
local Row = g_Classes.sectionStorageRow
local ctx = { a, res = "Food" }
local row = Row:new(nil, nil, ctx)
row:OnContextUpdate(ctx) -- the game does this when the row is opened
local control = rawget(row, "smart_depots_control")
assert(control.visible and rawget(row, "smart_depots_text").text == "30")
control[1].OnPress(); row:OnContextUpdate(ctx)
assert(row.updated and rawget(row, "smart_depots_text").text == "29")
ctrl = true; control[1].OnPress(); ctrl = false
assert(SD.GetAmount(b, "Food") == 28000)
keys[16] = true; control[2].OnPress(); keys[16] = nil
assert(SD.GetAmount(a, "Food") == 30000)

-- gamepad: LB/RB, with LT five times as much, with RT all depots of the type; other buttons are the game's
assert(row:OnShortcut("LeftShoulder", "gamepad") == "break" and SD.GetAmount(a, "Food") == 29000)
assert(row:OnShortcut("LeftTrigger-LeftShoulder") == "break" and SD.GetAmount(a, "Food") == 24000)
assert(row:OnShortcut("RightTrigger-RightShoulder") == "break")
assert(SD.GetAmount(a, "Food") == 25000 and SD.GetAmount(b, "Food") == 25000)
assert(row:OnShortcut("ButtonA") == "orig ButtonA" and row:OnShortcut("LeftTrigger") == "orig LeftTrigger")
local function count_hints(r) return select(2, r.RolloverHintGamepad:gsub("Keep more", "")) end
row:OnContextUpdate(ctx); row:OnContextUpdate(ctx)
assert(count_hints(row) == 1 and row.RolloverHintGamepad:find("^modes"))
local mctx = { mech, res = "Metals" }
local mrow = Row:new(nil, nil, mctx)
mrow:OnContextUpdate(mctx); mrow:OnContextUpdate(mctx)
assert(count_hints(mrow) == 1 and mrow.RolloverHintGamepad:find("^class"), "the hint must not grow")

a.storage_modes = { Food = "store" }; row:OnContextUpdate(ctx); assert(control.visible == false)
assert(count_hints(row) == 0 and row:OnShortcut("LeftShoulder") == "orig LeftShoulder")
assert(SD.GetAmount(a, "Food") == 25000, "no change when the amount is not in use")
assert(rawget(Row:new(nil, nil, { s, res = "Food" }), "smart_depots_control") == nil)

-- patching twice changes nothing
local before = g_Classes.StorageDepot.SetAcceptResource
SD.Patch(); assert(g_Classes.StorageDepot.SetAcceptResource == before)
print("ok")

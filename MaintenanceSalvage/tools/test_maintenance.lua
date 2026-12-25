-- Test (Lua 5.4, outside the game) with mocks that mirror RequiresMaintenance.lua, Building.lua and Modifiers.lua.
-- Run: lua tools/test_maintenance.lua Code/MaintenanceSalvage.lua
setmetatable(_G, { __index = function(_, k) error("undefined global " .. tostring(k), 2) end }) -- like the debug game
OnMsg = {}
CurrentModId = "MaintenanceSalvageTnt"
CurrentModOptions = {}
MainCity, g_Consts = false, false
Min, Max = math.min, math.max
function MulDivRound(a, b, c) return (a * b + c // 2) // c end
function FormatResource(_, a, b, c) return c and a .. "/" .. b .. " " .. c or a .. " " .. b end
function T(t) return t end
function CreateGameTimeThread(f, ...) f(...) end
function GetNotWorkingWarningText(reason) return "text " .. reason end

local function request()
	return { amount = 0, AddAmount = function(self, n) self.amount = self.amount + n end, GetActualAmount = function(self) return self.amount end }
end

RequiresMaintenance = {
	StartDemandPhase = function(self)
		self.maintenance_resource_request:AddAmount(self.maintenance_resource_amount)
		self.maintenance_demand_total = self.maintenance_resource_request:GetActualAmount()
		self.maintenance_phase = "demand"
	end,
	GetMaintenanceResourceText = function(self)
		local req = self.maintenance_phase == "demand" and self.maintenance_resource_request
		if not req or self.maintenance_demand_total <= 0 then
			return FormatResource(self, self.maintenance_resource_amount, self.maintenance_resource_type)
		end
		return FormatResource(self, self.maintenance_demand_total - req:GetActualAmount(), self.maintenance_demand_total, self.maintenance_resource_type)
	end,
	StartWorkPhase = function(self) self.maintenance_phase = "work" end,
	ResetMaintenanceRequests = function(self) self.maintenance_resource_request.amount = 0 end,
	DoesRequireMaintenance = function() return true end,
	DoesMaintenanceRequireResources = function(self) return self.maintenance_resource_amount > 0 end,
}
Building = {
	CalcRefundAmount = function(self, total) return MulDivRound(total // 2, self.salvage_modifier, 100) end,
	GetUIWarning = function(self) return self.warning and "text " .. self.warning, self.warning end,
}
-- the classes are built with copies of the methods; Elevator has its own warning
Smelter = { maintenance_resource_amount = 2000 }
for _, base in ipairs{ RequiresMaintenance, Building } do for k, v in pairs(base) do Smelter[k] = v end end
Elevator = { GetUIWarning = function() return "own" end }
g_Classes = { RequiresMaintenance = RequiresMaintenance, Building = Building, Smelter = Smelter, Elevator = Elevator }
BuildingTemplates = { Smelter = setmetatable({ template_name = "Smelter" }, { __index = Smelter }) }
function GetConstructionDescription(template) return template.maintenance_resource_amount end

local objects = {}
function AllMapsForEach(_, _, f) for _, o in ipairs(objects) do f(o) end end
local function new()
	local o = setmetatable({
		maintenance_resource_type = "Metals", maintenance_resource_amount = 2000, maintenance_demand_total = 0,
		maintenance_phase = false, exceptional_circumstances_maintenance = false, salvage_modifier = 100, warning = false,
		maintenance_resource_request = request(),
	}, { __index = Smelter })
	objects[#objects + 1] = o
	return o
end

local function new_consts()
	return { BuildingMaintenancePointsModifier = 100, SetModifier = function(self, prop, id, amount, percent)
		assert(id == "MaintenanceSalvageTnt" and amount == 0)
		self[prop] = 100 + percent
	end }
end
local function wear() return g_Consts.BuildingMaintenancePointsModifier end

assert(loadfile(arg[1]))()

local function set(cost, speed, refund)
	CurrentModOptions = { MaintenanceCost = cost, WearSpeed = speed, SalvageRefund = refund }
	OnMsg.ApplyModOptions(CurrentModId)
end

-- the main menu: no game, no error
set(0, 0, 100)
CurrentModOptions = {}

-- the default values are the base game
MainCity, g_Consts = {}, new_consts()
OnMsg.CityStart()
assert(wear() == 100)
local b = new()
b:StartDemandPhase()
assert(b.maintenance_phase == "demand" and b.maintenance_resource_request.amount == 2000 and b.maintenance_demand_total == 2000)
assert(b:CalcRefundAmount(25000) == 12500 and GetConstructionDescription(BuildingTemplates.Smelter) == 2000)

-- the cost is scaled up and down; the building's own amount stays
for pct, expected in pairs{ [50] = 1000, [300] = 6000, [10] = 200 } do
	set(pct, 100, 50)
	b = new()
	assert(b:GetMaintenanceResourceText() == expected .. " Metals")
	b:StartDemandPhase()
	assert(b.maintenance_resource_request.amount == expected and b.maintenance_demand_total == expected and b.maintenance_resource_amount == 2000)
	assert(b:GetMaintenanceResourceText() == "0/" .. expected .. " Metals")
	assert(GetConstructionDescription(BuildingTemplates.Smelter) == expected and Smelter.maintenance_resource_amount == 2000)
end
assert(GetConstructionDescription(BuildingTemplates.Smelter) == GetConstructionDescription(BuildingTemplates.Smelter), "scaled once")

-- a story event's repair keeps its cost, also when maintenance is free
set(0, 100, 50)
local story = new()
story.exceptional_circumstances_maintenance = true
story:StartDemandPhase()
assert(story.maintenance_resource_request.amount == 2000)

-- free: straight to the work, and buildings that wait stop waiting
b = new(); b:StartDemandPhase()
assert(b.maintenance_phase == "work" and b.maintenance_resource_request.amount == 0)
set(100, 100, 50)
b = new(); b:StartDemandPhase()
set(0, 100, 50)
assert(b.maintenance_phase == "work" and b.maintenance_resource_request.amount == 0)
assert(story.maintenance_phase == "demand" and story.maintenance_resource_request.amount == 2000)

-- the texts that name the amount
b.warning = "MalfunctionRes"
local text, reason = b:GetUIWarning()
assert(text == "text Malfunction" and reason == "MalfunctionRes")
set(50, 100, 50)
text = b:GetUIWarning()
assert(text[1] == "text MalfunctionRes" and text.maintenance_resource_amount == 1000 and text.maintenance_resource_type == "Metals")
b.warning = "NoPower"; assert(b:GetUIWarning() == "text NoPower")
b.warning = false; assert(not b:GetUIWarning())
assert(Elevator:GetUIWarning() == "own")

-- deterioration; a savegame is made without the modifier, and a loaded one gets it again
set(100, 0, 50); assert(wear() == 0)
OnMsg.SaveGameStart(); assert(wear() == 100)
OnMsg.SaveGameDone(); assert(wear() == 0)
g_Consts = new_consts(); OnMsg.LoadGame(); assert(wear() == 0)
set(100, 250, 50); assert(wear() == 250)
CurrentModOptions = { WearSpeed = 0 }
OnMsg.ApplyModOptions("another mod"); assert(wear() == 250)

-- refund: technologies count, but never more than the cost
b = new()
set(100, 100, 100); assert(b:CalcRefundAmount(25000) == 25000)
set(100, 100, 0); assert(b:CalcRefundAmount(25000) == 0)
b.salvage_modifier = 150
set(100, 100, 50); assert(b:CalcRefundAmount(20000) == 15000)
set(100, 100, 60); assert(b:CalcRefundAmount(20000) == 18000)
set(100, 100, 100); assert(b:CalcRefundAmount(20000) == 20000)
b.salvage_modifier = 300 -- the base game gives more than the cost: a higher setting must not give less
assert(b:CalcRefundAmount(20000) == 30000)
print("ok")

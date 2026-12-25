-- Maintenance and Salvage (Surviving Mars: Relaunched)
--
-- Three mod options, all at the base game's value by default:
-- 1. MaintenanceCost: the amount of the maintenance resource is scaled when a building asks for it. The building's own
--    maintenance_resource_amount is left alone: laws, upgrades and story events add their percentages to it.
-- 2. WearSpeed: a modifier on the game's own constant for deterioration (age and dust). It is taken off while the game
--    is saved, so a savegame is the same without the mod.
-- 3. SalvageRefund: replaces the fixed half in Building:CalcRefundAmount.

MaintenanceSalvage = rawget(_G, "MaintenanceSalvage") or {} -- rawget: the debug game asserts on an undefined global
local MS = MaintenanceSalvage

local WEAR_CONST = "BuildingMaintenancePointsModifier"
local MODIFIER_ID = "MaintenanceSalvageTnt"

local function Option(id, default)
	local options = CurrentModOptions
	return tonumber(options and options[id]) or default
end

function MS.CostPct() return Option("MaintenanceCost", 100) end
function MS.WearPct() return Option("WearSpeed", 100) end
function MS.RefundPct() return Option("SalvageRefund", 50) end

-- subclasses got a copy of a method when the classes were built: replace the method and every copy of it
local function ReplaceMethod(base, name, new_func)
	local orig = base[name]
	for _, class in pairs(g_Classes) do
		if type(class) == "table" and rawget(class, name) == orig then
			class[name] = new_func
		end
	end
	base[name] = new_func
end

---------------------------------------------------------------- maintenance cost

-- the amount a repair needs; a repair demanded by a story event keeps the event's amount
function MS.MaintenanceAmount(bld)
	local amount = bld.maintenance_resource_amount
	if bld.exceptional_circumstances_maintenance then
		return amount
	end
	return MulDivRound(amount, MS.CostPct(), 100)
end

local orig_StartDemandPhase = RequiresMaintenance.StartDemandPhase
ReplaceMethod(RequiresMaintenance, "StartDemandPhase", function(self, ...)
	local amount = MS.MaintenanceAmount(self)
	if amount <= 0 then
		return self:StartWorkPhase() -- nothing to deliver: as a building that needs no resource
	end
	orig_StartDemandPhase(self, ...)
	local change = amount - self.maintenance_resource_amount
	if change ~= 0 then
		local req = self.maintenance_resource_request
		req:AddAmount(change)
		self.maintenance_demand_total = req:GetActualAmount()
	end
end)

-- buildings that wait for a resource they no longer need
function MS.ReleaseWaiting()
	if MS.CostPct() > 0 then
		return
	end
	AllMapsForEach(true, "RequiresMaintenance", function(bld)
		if bld.maintenance_phase == "demand" and bld:DoesRequireMaintenance() and MS.MaintenanceAmount(bld) <= 0 then
			bld:ResetMaintenanceRequests() -- also interrupts Drones on their way with the resource
			bld:StartWorkPhase()
		end
	end)
end

-- the amount in the infopanel; during a delivery the game shows what was asked for
local orig_GetMaintenanceResourceText = RequiresMaintenance.GetMaintenanceResourceText
ReplaceMethod(RequiresMaintenance, "GetMaintenanceResourceText", function(self, ...)
	local delivery = self.maintenance_phase == "demand" and self.maintenance_resource_request and self.maintenance_demand_total > 0
	if delivery then
		return orig_GetMaintenanceResourceText(self, ...)
	end
	return FormatResource(self, MS.MaintenanceAmount(self), self.maintenance_resource_type)
end)

-- the amount in "this building has malfunctioned" and "this building needs maintenance"
local names_amount = { MalfunctionRes = true, RequiresMaintenanceEasy = true }
local orig_GetUIWarning = Building.GetUIWarning
ReplaceMethod(Building, "GetUIWarning", function(self, ...)
	local text, reason = orig_GetUIWarning(self, ...)
	if text and names_amount[reason] and self:DoesMaintenanceRequireResources() then
		local amount = MS.MaintenanceAmount(self)
		if amount ~= self.maintenance_resource_amount then
			if amount <= 0 and reason == "MalfunctionRes" then
				text = GetNotWorkingWarningText("Malfunction") -- the game's text without a resource
			else
				text = T{text, maintenance_resource_amount = amount, maintenance_resource_type = self.maintenance_resource_type}
			end
		end
	end
	return text, reason
end)

-- the amount in the build menu. BuildingTemplates holds a table of its own per building, used for descriptions, with
-- the class behind it; buildings are made from the class, so they never see the changed amount.
local orig_GetConstructionDescription = GetConstructionDescription
function GetConstructionDescription(template, ...)
	local id = template and rawget(template, "template_name")
	local class = id and BuildingTemplates[id] == template and g_Classes[id]
	if class and class ~= template and class.maintenance_resource_amount then
		template.maintenance_resource_amount = MulDivRound(class.maintenance_resource_amount, MS.CostPct(), 100)
	end
	return orig_GetConstructionDescription(template, ...)
end

---------------------------------------------------------------- deterioration

function MS.ApplyWear(pct)
	if g_Consts then -- false in the main menu
		g_Consts:SetModifier(WEAR_CONST, MODIFIER_ID, 0, (pct or MS.WearPct()) - 100)
	end
end

function OnMsg.SaveGameStart()
	MS.ApplyWear(100)
end

function OnMsg.SaveGameDone()
	MS.ApplyWear()
end

---------------------------------------------------------------- salvage

-- the game: half the cost * salvage_modifier (100, raised by technologies)
local orig_CalcRefundAmount = Building.CalcRefundAmount
ReplaceMethod(Building, "CalcRefundAmount", function(self, total, ...)
	local base = orig_CalcRefundAmount(self, total, ...)
	local pct = MS.RefundPct()
	if pct == 50 then
		return base
	end
	-- never more than the cost (or than the game itself gives): building and salvaging must not make resources
	return Min(MulDivRound(total, pct * self.salvage_modifier, 100 * 100), Max(total, base))
end)

----------------------------------------------------------------

function MS.Apply()
	MS.ApplyWear()
	if MainCity then
		CreateGameTimeThread(MS.ReleaseWaiting)
	end
end

function OnMsg.CityStart()
	MS.ApplyWear()
end

function OnMsg.LoadGame()
	MS.Apply()
end

function OnMsg.ApplyModOptions(mod_id)
	if mod_id == CurrentModId then
		MS.Apply()
	end
end

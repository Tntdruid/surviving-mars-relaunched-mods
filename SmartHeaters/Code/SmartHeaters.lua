-- Smart Heaters (Surviving Mars: Relaunched)
--
-- A Subsurface Heater only runs when a cold-sensitive building in its range needs heat. "Needs heat" is decided from
-- the temperature the spot would have without any heaters: the map's full heat, minus every cold source in the heat
-- grid (cold waves, also those started by story bits, cold areas, and other cooling objects), plus the ambient heat
-- from terraformed temperature. That baseline does not depend on whether heaters run, so a heater does not flip on
-- and off because of its own heat.
--
-- An idle heater is "not permitted" to work (like a closed work shift): it uses no power or water, the game raises no
-- "not working" notification, and its infopanel says why. A heater the player turned off stays off.

local SH = {}
SmartHeaters = SH

SH.Reason = "SmartHeaterIdle"

local function Option(id, default)
	local options = CurrentModOptions
	local value = options and options[id]
	if value == nil then
		return default
	end
	return value
end

function SH.Enabled()
	return Option("Enabled", true) ~= false
end

-- true: keep buildings above the heat where the cold penalty starts; false: only stop them from freezing
function SH.AvoidPenalty()
	return Option("AvoidPenalty", true) ~= false
end

-- ambient heat added by terraformed temperature (mirrors ApplyAmbientTemperature in Terraforming.lua)
local function TerraformingBoost()
	if not (GetTerraformParam and GetTerraformingThreshold and MaxTerraformingValue) then
		return 0
	end
	local t_max = MaxTerraformingValue
	local thres = MulDivRound(t_max, GetTerraformingThreshold("Temperature", "ColdAreaStop") or 0, 100)
	if thres == 0 or thres >= t_max then
		return 0
	end
	return Clamp(MulDivRound(const.MaxHeat, GetTerraformParam("Temperature") - thres, t_max - thres), 0, const.MaxHeat)
end

-- the cold sources in a heat grid: { heater, drop, x, y, radius } (radius false = the whole map)
local function ColdSources(heat_grid)
	local sources = {}
	for heater, info in pairs(heat_grid.heaters or empty_table) do
		local drop = info[1] or 0 -- the stored value is -heat: positive for something that cools
		if drop > 0 then
			local radius = info[4]
			sources[#sources + 1] = { heater, drop, info[2], info[3], (radius and radius > 0) and radius or false }
		end
	end
	return sources
end

-- the heat at pos if no heater were running
local function BaselineHeat(pos, sources, boost)
	local heat = const.MaxHeat + boost
	local x, y = pos:xy()
	for _, source in ipairs(sources) do
		local heater, drop, cx, cy, radius = source[1], source[2], source[3], source[4], source[5]
		if heater.GetHeatDropAt then
			drop = heater:GetHeatDropAt(pos) -- cold areas fade towards their edge
		elseif radius and cx then
			local dx, dy = x - cx, y - cy
			if dx * dx + dy * dy > radius * radius then
				drop = 0
			end
		end
		heat = heat - drop
	end
	return Clamp(heat, 0, const.MaxHeat)
end

local standard_freezing = {}

-- the heat a building needs not to freeze (and, optionally, not to get the cold penalty); 0 = needs none
local function NeededHeat(bld, avoid_penalty)
	if not IsValid(bld) or bld.destroyed or IsKindOf(bld, "SubsurfaceHeaterBase") or IsObjInDome(bld) then
		return 0
	end
	local needed = 0
	-- custom IsFreezing methods (domes, elevators, heat convectors) never freeze from the outside heat
	if (bld.heating_circuits or 0) <= 0 and standard_freezing[bld.IsFreezing] then
		needed = bld.freeze_heat or 0
	end
	if avoid_penalty and bld.GetColdPenalty ~= return_0 and bld.GetColdPenalty ~= empty_func and (bld.penalty_pct or 0) > 0 then
		needed = Max(needed, bld.penalty_heat or 0)
	end
	return needed
end

-- whether any building in the heater's range would be too cold without heaters
function SH.IsNeeded(heater, ctx)
	local map = heater:GetMap()
	if not map then
		return true
	end
	local x, y = heater:GetHeatCenter()
	local range = heater:GetHeatRange()
	if not x or not range or range <= 0 then
		return true
	end
	local heat_grid = map.heat_grid
	local avoid_penalty = SH.AvoidPenalty()
	local needed = false
	map:MapForEach(point(x, y), range, "ColdSensitive", function(bld)
		local need = NeededHeat(bld, avoid_penalty)
		if need <= 0 then
			return
		end
		local baseline
		if heat_grid then
			ctx.sources = ctx.sources or ColdSources(heat_grid)
			ctx.boost = ctx.boost or TerraformingBoost()
			baseline = BaselineHeat(bld:GetPos(), ctx.sources, ctx.boost)
		else
			baseline = 0 -- maps without a heat grid (asteroids, cold spots): it is always cold outside
		end
		if baseline < need then
			needed = true
			return "break"
		end
	end)
	return needed
end

function SH.SetIdle(heater, idle)
	idle = idle or nil
	if heater.smart_heater_idle == idle then
		return
	end
	heater.smart_heater_idle = idle
	heater:UpdateConsumption()
	heater:UpdateWorking()
	RebuildInfopanel(heater)
end

function SH.Update(heater, ctx)
	if not IsValid(heater) or heater.destroyed then
		return
	end
	local idle = SH.Enabled() and not SH.IsNeeded(heater, ctx or {})
	SH.SetIdle(heater, idle)
end

local function ForEachHeater(map, func)
	local city = map and map.City
	for _, heater in ipairs(city and city.labels.SubsurfaceHeater or empty_table) do
		func(heater)
	end
end

function SH.UpdateMap(map)
	local ctx = {}
	ForEachHeater(map, function(heater) SH.Update(heater, ctx) end)
end

function SH.UpdateAll()
	if ForEachLoadedMap then
		ForEachLoadedMap(SH.UpdateMap)
	elseif MainMap then
		SH.UpdateMap(MainMap)
	end
end

----

-- an idle heater is not permitted to work: no consumption, no "not working" notification.
-- GetWorkNotPermittedReason is an auto-resolved method that the heater inherits, so it may not be in the class
-- table when the mod is loaded: wrap it in every heater class, each with its own original, found when it is called.
local orig_not_permitted = {} -- [class] = original method
local HeaterNotPermitted

-- without an original in the class: the ancestors' own methods combined with "or", as the game's auto-resolve does
local function CombinedOriginal(class)
	local funcs = {}
	for ancestor in pairs(class.__ancestors or empty_table) do
		local def = g_Classes[ancestor]
		local func = def and rawget(def, "GetWorkNotPermittedReason")
		if type(func) == "function" and func ~= HeaterNotPermitted and not table.find(funcs, func) then
			funcs[#funcs + 1] = func
		end
	end
	return function(self, ...)
		for _, func in ipairs(funcs) do
			local reason = func(self, ...)
			if reason then
				return reason
			end
		end
	end
end

local function OriginalNotPermitted(self)
	local class = g_Classes[self.class]
	if not class then
		return BaseBuilding.GetWorkNotPermittedReason
	end
	local orig = orig_not_permitted[class]
	if not orig then
		orig = CombinedOriginal(class)
		orig_not_permitted[class] = orig
	end
	return orig
end

HeaterNotPermitted = function(self, ...)
	local reason = OriginalNotPermitted(self)(self, ...)
	if reason then
		return reason
	end
	if self.smart_heater_idle then
		return SH.Reason
	end
end

function SH.PatchClasses()
	for name, class in pairs(g_Classes) do
		local is_heater = type(class) == "table" and (name == "SubsurfaceHeaterBase"
			or type(class.__ancestors) == "table" and class.__ancestors.SubsurfaceHeaterBase
			or type(class.__parents) == "table" and table.find(class.__parents, "SubsurfaceHeaterBase"))
		if is_heater then
			local current = class.GetWorkNotPermittedReason
			if current ~= HeaterNotPermitted then
				if type(current) == "function" then
					orig_not_permitted[class] = current
				end
				class.GetWorkNotPermittedReason = HeaterNotPermitted
			end
		end
	end
end

SH.PatchClasses()

function OnMsg.ClassesBuilt()
	SH.PatchClasses()
end

standard_freezing[ColdSensitive.IsFreezing] = true
if ElectricityConsumer and ElectricityConsumer.IsFreezing then
	standard_freezing[ElectricityConsumer.IsFreezing] = true
end

if NotWorkingWarning then
	NotWorkingWarning[SH.Reason] = {
		sort_key = 225,
		text = Untranslated("Smart Heaters: no building in range needs heat right now. It starts again when one does, for example during a Cold Wave."),
		short = Untranslated("Idle, no heat needed"),
	}
end

----

MapGameTimeRepeat("SmartHeaters", const.HourDuration, function(dt, map)
	SH.UpdateMap(map)
end)

-- start at once when a cold wave begins, and stop when it ends
function OnMsg.ColdWave(map)
	CreateGameTimeThread(SH.UpdateAll)
end

function OnMsg.ColdWaveEnded(map)
	CreateGameTimeThread(SH.UpdateAll)
end

-- a new building (or heater) near a heater
function OnMsg.ConstructionComplete(bld)
	if IsValid(bld) then
		CreateGameTimeThread(SH.UpdateMap, bld:GetMap())
	end
end

function OnMsg.LoadGame()
	CreateGameTimeThread(SH.UpdateAll)
end

function OnMsg.ApplyModOptions(mod_id)
	if mod_id == CurrentModId then
		CreateGameTimeThread(SH.UpdateAll)
	end
end

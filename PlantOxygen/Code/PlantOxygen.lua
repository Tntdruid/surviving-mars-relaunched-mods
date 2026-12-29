-- Plant Oxygen (Surviving Mars: Relaunched)
--
-- In the base game a crop only lowers the Oxygen consumption of its dome, and never below 0: the rest is lost. This mod
-- sends that rest into the Oxygen grid.
--
-- Each farm puts a modifier with a negative amount on its dome's air_consumption (FarmBase:ApplyOxygenProductionMod). The
-- mod adds these up, subtracts what they really took off the consumption, and lets the dome's own grid element produce the
-- difference. The element is a plain consumer again while the game is saved: a savegame has no trace of the mod.

PlantOxygen = rawget(_G, "PlantOxygen") or {} -- rawget: the debug game asserts on an undefined global
local PO = PlantOxygen

local PROP = "air_consumption"

local function Percent()
	local options = CurrentModOptions
	return tonumber(options and options.CropOxygen) or 100
end

-- the Oxygen the working farms of a dome give in the base game, per hour
function PO.CropTotal(dome)
	local total = 0
	for _, mod in ipairs(dome:GetPropertyModifiers(PROP) or empty_table) do
		if type(mod.id) == "string" and mod.id:match("^Farm%d+$") then
			total = total - mod.amount
		end
	end
	return total
end

-- what is left for the grid when the dome has taken its share
function PO.Surplus(dome)
	local total = PO.CropTotal(dome)
	if total <= 0 then
		return 0
	end
	local mods = dome:GetPropertyModifiers(PROP)
	local without_crops = MulDivRound(dome["base_" .. PROP] or 0, mods.percent or 100, 100) + (mods.amount or 0) + total
	local used = Max(without_crops, 0) - dome[PROP]
	return Max(MulDivRound(total, Percent(), 100) - used, 0)
end

---------------------------------------------------------------- the grid

-- without updating the grid: this also runs right before a save, and what the buildings get must not change there
local function StopProducing(element)
	local grid = element.grid
	if grid then
		grid.production = grid.production - element.production
		grid.throttled_production = grid.throttled_production - element.throttled_production
		table.remove_entry(grid.producers, element)
	end
	element.production = false
	element.throttled_production = false
	element.current_throttled_production = 0
end

local function SetProduction(element, amount)
	if amount > 0 then
		if not element.production then
			element.production = 0
			element.throttled_production = 0
			if element.grid then -- else the grid adds it to its producers when the dome is connected
				table.insert(element.grid.producers, element)
			end
		end
		element:SetProduction(amount)
	elseif element.production then
		element:SetProduction(0) -- updates the grid
		StopProducing(element)
	end
end

local function ForEachDome(func)
	if not UIColony then -- false in the main menu
		return
	end
	for _, dome in ipairs(UIColony.labels.Dome or empty_table) do
		if IsValid(dome) and dome.air then
			func(dome)
		end
	end
end

function PO.Update()
	ForEachDome(function(dome)
		SetProduction(dome.air, PO.Surplus(dome))
	end)
end

OnMsg.NewHour = PO.Update
OnMsg.SaveGameDone = PO.Update

function OnMsg.SaveGameStart()
	ForEachDome(function(dome)
		if dome.air.production then
			StopProducing(dome.air)
		end
	end)
end

function OnMsg.ApplyModOptions(mod_id)
	if mod_id == CurrentModId then
		PO.Update()
	end
end

---------------------------------------------------------------- infopanels

local function Line(text, amount)
	return Untranslated{text .. "<right><green>+<air(amount)></green>", amount = amount}
end

-- the lines for the Consumption section: what a farm gives, or what all farms of a dome give and what goes into the grid
function PO.PanelLines(obj)
	local lines = {}
	if IsKindOf(obj, "Dome") then
		local total = PO.CropTotal(obj)
		if total > 0 then
			lines[1] = Line("Oxygen from crops", MulDivRound(total, Percent(), 100))
		end
		local production = obj.air and obj.air.production or 0
		if production > 0 then
			lines[#lines + 1] = Line("Oxygen to the grid", production)
		end
	elseif IsKindOf(obj, "FarmBase") and obj.parent_dome and obj.farm_id then
		local mod = obj.parent_dome:FindModifier(obj.farm_id, PROP)
		if mod and mod.amount < 0 then
			lines[1] = Line("Oxygen from crop", MulDivRound(-mod.amount, Percent(), 100))
		end
	end
	return lines
end

function PO.PatchPanel()
	local section = g_Classes.sectionConsumption
	if not section or section.OnContextUpdate == PO.OnContextUpdate then
		return
	end
	local orig = section.OnContextUpdate
	PO.OnContextUpdate = function(self, context, ...)
		orig(self, context, ...) -- sets the Oxygen text anew each time
		for _, line in ipairs(PO.PanelLines(context)) do
			local text = self.idAir:GetText()
			self.idAir:SetText(text ~= "" and text .. Untranslated("<newline><left>") .. line or line)
		end
	end
	section.OnContextUpdate = PO.OnContextUpdate
end

function OnMsg.CityStart()
	PO.PatchPanel()
end

function OnMsg.LoadGame()
	PO.PatchPanel()
	PO.Update()
end

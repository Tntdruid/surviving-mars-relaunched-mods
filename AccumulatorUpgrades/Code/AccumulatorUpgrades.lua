-- Accumulator Upgrades
-- Adds three upgrades to the Power Accumulator (Battery_WaterFuelCell) and one to the Atomic Accumulator (the
-- wireless link, see WirelessLink.lua). Each upgrade is unlocked by its own
-- research (the ModItemTech entries in items.lua) and is built per accumulator for a resource cost.
-- The upgrades are kept modest so the Atomic Accumulator stays the best battery.

AccumulatorUpgrades = rawget(_G, "AccumulatorUpgrades") or {} -- rawget: the debug game asserts on an undefined global
local AU = AccumulatorUpgrades

-- modifiers: { property, percent }; costs use the resource scale (1000 = 1 unit)
-- after: the tech that opens this one (as in items.lua); target: the building template that gets the upgrade
AU.Defs = {
	{
		id = "AccumulatorUpgrades_DenseCells",
		after = "AccumulatorDurability",
		target = "Battery_WaterFuelCell",
		display_name = "Dense Cell Packing",
		description = "+20% Capacity, +20% Maintenance cost.",
		icon = "UI/IconsRemaster/Upgrades/zero_space_01.png",
		can_disable = false,
		cost = { Polymers = 3000 },
		modifiers = { { "capacity", 20 }, { "maintenance_resource_amount", 20 } },
	},
	{
		id = "AccumulatorUpgrades_FastCharge",
		after = "AccumulatorUpgrades_DenseCells",
		target = "Battery_WaterFuelCell",
		display_name = "Fast Charge Circuits",
		description = "+25% Max consumption while charging, -5% Conversion efficiency.",
		icon = "UI/IconsRemaster/Upgrades/autoregulator_01.png",
		can_disable = true,
		cost = { Electronics = 3000 },
		modifiers = { { "max_electricity_charge", 25 }, { "conversion_efficiency", -5 } },
	},
	{
		id = "AccumulatorUpgrades_Busbars",
		after = "AccumulatorUpgrades_FastCharge",
		target = "Battery_WaterFuelCell",
		display_name = "Superconducting Busbars",
		description = "+25% Max output while discharging.",
		icon = "UI/IconsRemaster/Upgrades/magnetic_filtering_01.png",
		can_disable = false,
		cost = { PreciousMetals = 3000 },
		modifiers = { { "max_electricity_discharge", 25 } },
	},
	{
		id = "AccumulatorUpgrades_WirelessLink",
		after = "AtomicAccumulator",
		target = "AtomicBattery",
		display_name = "Wireless Power Link",
		description = "Every hour, shares stored Power with the other linked Atomic Accumulators on this map, without cables. Each accumulator you build with this upgrade can send 50 Power per hour and receive 40 (20% is lost on the way). Build more to move more.",
		icon = "UI/IconsRemaster/Upgrades/amplify_01.png",
		can_disable = true,
		cost = { Electronics = 5000, PreciousMetals = 5000 },
		modifiers = {},
	},
}

function AU.MakeUpgrade(def)
	local modifiers = {}
	for i, m in ipairs(def.modifiers) do
		modifiers[i] = PlaceObj('UpgradeModifier', {
			'mod_prop_id', m[1],
			'mul_value', m[2],
		})
	end
	return PlaceObj('BuildingUpgrade', {
		'id', def.id,
		'display_name', Untranslated(def.display_name),
		'description', Untranslated(def.description),
		'icon', def.icon,
		'can_disable', def.can_disable,
		'modifiers', modifiers,
		'upgrade_cost', PlaceObj('UpgradeCostList', def.cost),
	})
end

local function HasUpgrade(list, id)
	for _, upgrade in ipairs(list) do
		if upgrade.id == id then
			return true
		end
	end
end

-- appends target's missing upgrades to list (creates it if needed) and returns it; safe to call again
function AU.AddTo(list, target)
	list = list or {}
	for _, def in ipairs(AU.Defs) do
		if def.target == target and not HasUpgrade(list, def.id) then
			list[#list + 1] = AU.MakeUpgrade(def)
		end
	end
	return list
end

local function CopyList(list)
	local copy = {}
	for i, v in ipairs(list or {}) do
		copy[i] = v
	end
	return copy
end

function AU.Patch()
	for _, def in ipairs(AU.Defs) do
		local id = def.target
		local preset = BuildingTemplatesPresets and BuildingTemplatesPresets[id]
		if preset then
			preset.upgrades = AU.AddTo(preset.upgrades or nil, id)
		end
		-- buildings read the list from their template class; give it its own list if it only inherits one
		local class = g_Classes[id]
		if class then
			local own = rawget(class, "upgrades")
			if not own then
				own = CopyList(class.upgrades)
			end
			rawset(class, "upgrades", AU.AddTo(own, id))
		end
	end
end

-- The game's own techs list a connection at both ends. With only our end (items.lua), the tech tree draws an arrow
-- pointing at the required tech, and code that walks the tree from the start never reaches our techs.
function AU.LinkTechs()
	local techs = rawget(_G, "Techs")
	if not techs then return end
	for _, def in ipairs(AU.Defs) do
		local tech = techs[def.id]
		for _, connection in ipairs(tech and tech.RequireTech or {}) do
			local other = techs[connection.To]
			if other then
				local list = other.RequireTech or {}
				local found
				for _, back in ipairs(list) do
					found = found or back.To == def.id
				end
				if not found then
					list[#list + 1] = PlaceObj('TechTreeConnection', { 'To', def.id })
					other.RequireTech = list
				end
			end
		end
	end
end

-- Our connections are drawn as arrows from the required tech to the new one, so the mod's techs stand out in the tree.
-- The tree draws a two-way connection once from each end: draw the arrow for one of them and skip the other.
function AU.PatchTreeArrows()
	local class = g_Classes.TechTreePresetMap
	local orig = class and class.DrawConnection
	if type(orig) ~= "function" or orig == AU.DrawConnection then return end
	local after = {}
	for _, def in ipairs(AU.Defs) do
		after[def.id] = def.after
	end
	AU.DrawConnection = function(self, preset, preset2, color, width, ...)
		if after[preset2.id] == preset.id then
			return self:DrawConnectionArrow(preset, preset2, self.ConnectionColorOneWay, width, ...)
		elseif after[preset.id] == preset2.id then
			return
		end
		return orig(self, preset, preset2, color, width, ...)
	end
	class.DrawConnection = AU.DrawConnection
end

AU.Patch()
AU.PatchTreeArrows()

function OnMsg.ClassesBuilt() AU.Patch() AU.PatchTreeArrows() end
function OnMsg.BuildingTemplatesCreated() AU.Patch() end
function OnMsg.ModsReloaded() AU.Patch() AU.LinkTechs() end
function OnMsg.DataLoaded() AU.LinkTechs() end
function OnMsg.DataChanged() AU.LinkTechs() end

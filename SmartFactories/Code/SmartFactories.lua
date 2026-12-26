-- Smart Factories (Surviving Mars: Relaunched)
--
-- A stock limit per resource: when the colony has that much, the factories that make it pause, and they start again
-- when the stock has dropped a little. The stock is the number in the game's own resource bar, counted per map (surface,
-- underground, asteroid), so a limit is shared by all factories on the same map that make the resource.
--
-- A paused factory is "not permitted" to work (like a closed work shift): it uses no power, water or raw materials, the
-- game raises no "not working" notification, its workers keep their jobs, and its infopanel says why.
--
-- Saved in the savegame: city.SmartFactories_limits[resource] = { amount = , on = } and bld.SmartFactories_paused.

SmartFactories = rawget(_G, "SmartFactories") or {} -- rawget: the debug game asserts on an undefined global
local SF = SmartFactories

local LIMITS = "SmartFactories_limits"
local PAUSED = "SmartFactories_paused"

SF.Reason = "SmartFactoriesStockLimit"
SF.DefaultAmount = 100 * const.ResourceScale -- the first time a limit is turned on
SF.Step = 5 * const.ResourceScale
SF.BigStep = 50 * const.ResourceScale
SF.MaxAmount = 100000 * const.ResourceScale

function SF.Enabled()
	local options = CurrentModOptions
	return not options or options.Enabled ~= false
end

---- limits

local function Entry(city, res)
	local limits = city and rawget(city, LIMITS)
	return limits and limits[res]
end

-- the limit in use, or nil
function SF.GetLimit(city, res)
	local entry = Entry(city, res)
	return entry and entry.on and entry.amount or nil
end

function SF.SetLimit(city, res, amount, on)
	local limits = rawget(city, LIMITS)
	if not limits then
		limits = {}
		rawset(city, LIMITS, limits)
	end
	limits[res] = { amount = Clamp(amount, SF.Step, SF.MaxAmount), on = on }
	SF.UpdateCity(city)
end

-- off keeps the amount for the next time
function SF.Toggle(city, res)
	local entry = Entry(city, res)
	SF.SetLimit(city, res, entry and entry.amount or SF.DefaultAmount, not (entry and entry.on))
end

-- - and +: the first press only turns the limit on
function SF.Change(city, res, direction, big)
	local entry = Entry(city, res)
	if not entry or not entry.on then
		SF.Toggle(city, res)
	else
		SF.SetLimit(city, res, entry.amount + direction * (big and SF.BigStep or SF.Step), true)
	end
end

---- buildings

-- farms and ranches make food by the season: pausing them would only waste the crop
function SF.IsSupported(bld)
	return IsValid(bld) and IsKindOfClasses(bld, "ResourceProducer", "BatchResourceProducer")
		and not IsKindOfClasses(bld, "FarmBase", "Pasture")
end

-- what the building makes, without the Waste Rock by-product
function SF.GetResources(bld)
	local list = {}
	local function Add(res)
		if res and res ~= "" and res ~= "WasteRock" and not table.find(list, res) then
			list[#list + 1] = res
		end
	end
	if IsKindOf(bld, "BatchResourceProducer") then
		for _, entry in ipairs(bld.OutputResources or empty_table) do
			Add(entry.resource)
		end
	else
		for _, producer in ipairs(bld.producers or empty_table) do
			if bld:IsProducerShownInUI(producer) then
				Add(producer:GetResourceProduced())
			end
		end
	end
	return list
end

function SF.GetStock(city, res)
	return GetCityResourceOverview(city):GetAvailable(res)
end

-- a paused factory waits until 5% of the limit is used, so it does not switch on and off all the time
local function IsStocked(city, res, paused)
	local limit = SF.GetLimit(city, res)
	if not limit then
		return false
	end
	local stock = SF.GetStock(city, res)
	if paused then
		return stock > limit - Max(const.ResourceScale, MulDivRound(limit, 5, 100))
	end
	return stock >= limit
end

-- a building that makes several resources only pauses when there is enough of all of them
function SF.ShouldPause(bld)
	if not SF.Enabled() or not SF.IsSupported(bld) or not bld.city then
		return false
	end
	local resources = SF.GetResources(bld)
	local paused = rawget(bld, PAUSED)
	for _, res in ipairs(resources) do
		if not IsStocked(bld.city, res, paused) then
			return false
		end
	end
	return #resources > 0
end

function SF.Update(bld)
	if not IsValid(bld) or bld.destroyed then
		return
	end
	local pause = SF.ShouldPause(bld) or nil
	if rawget(bld, PAUSED) == pause then
		return
	end
	rawset(bld, PAUSED, pause)
	bld:UpdateConsumption()
	bld:UpdateWorking()
	RebuildInfopanel(bld)
end

function SF.UpdateCity(city)
	if not city or not rawget(city, LIMITS) then
		return -- no limit was ever set here
	end
	for _, label in ipairs({ "ResourceProducer", "FactoryBuildings" }) do
		for _, bld in ipairs(city.labels[label] or empty_table) do
			if SF.IsSupported(bld) then
				SF.Update(bld)
			end
		end
	end
end

function SF.UpdateAll()
	for _, city in ipairs(Cities or empty_table) do
		SF.UpdateCity(city)
	end
end

---- class patch

local is_wrapper = {} -- [function] = true for the functions made here

local function NotPermittedWrapper(orig)
	return function(self, ...)
		local reason = orig(self, ...)
		if reason then
			return reason
		end
		if rawget(self, PAUSED) then
			return SF.Reason
		end
	end
end

local function Inherits(name, class, base)
	return name == base or type(class.__ancestors) == "table" and class.__ancestors[base]
end

-- each class has its own (auto-resolved) version of the method: wrap each around its own original
local function PatchMethod(method, make, ...)
	local made = {} -- [original] = wrapper
	for name, class in pairs(g_Classes) do
		if type(class) == "table" then
			for _, base in ipairs({ ... }) do
				local orig = Inherits(name, class, base) and class[method]
				if type(orig) == "function" and not is_wrapper[orig] then
					local wrapper = made[orig]
					if not wrapper then
						wrapper = make(orig)
						made[orig] = wrapper
						is_wrapper[wrapper] = true
					end
					class[method] = wrapper
				end
			end
		end
	end
end

if NotWorkingWarning then
	NotWorkingWarning[SF.Reason] = {
		sort_key = 225,
		text = Untranslated("Paused: the stock limit is reached. Production starts again when some of the stock has been used."),
		short = Untranslated("Paused, enough in stock"),
	}
end

---- the limit rows in the Production section of the infopanel

local ROLLOVER = "Production pauses when this much is in stock, and starts again when 5% of it has been used. A paused building uses no power, water or raw materials, and its workers keep their jobs.<newline><newline>The limit is shared by all buildings on this map that make the resource."
local HINT = "<left_click> on - or +: change the limit by 5<newline><em>Shift + <left_click></em> Change it by 50<newline><left_click> on the number: turn the limit on or off"

local function AddButton(parent, bld, args)
	args.VAlign = "center"
	args.MinHeight = 26
	args.MaxHeight = 26
	args.RolloverTemplate = "InfopanelSectionRollover"
	args.RolloverAnchor = "left"
	args.RolloverTitle = Untranslated("Stock limit")
	args.RolloverText = Untranslated(ROLLOVER)
	args.RolloverHint = Untranslated(HINT)
	return XTextButton:new(args, parent, bld)
end

local function AddArrow(parent, bld, index, direction)
	local add = direction > 0
	return AddButton(parent, bld, {
		Dock = add and "right" or "left",
		MinWidth = 26,
		MaxWidth = 26,
		SqueezeX = true,
		SqueezeY = true,
		Image = add and "UI/CommonRemaster/arrow_add.png" or "UI/CommonRemaster/arrow_remove.png",
		FXMouseIn = add and "RocketAddCargoHover" or "RocketRemoveCargoHover",
		FXPress = add and "RocketAddCargoClick" or "RocketRemoveCargoClick",
		RepeatStart = 300,
		RepeatInterval = 150,
		OnPress = function()
			local res = IsValid(bld) and SF.GetResources(bld)[index]
			if res then
				SF.Change(bld.city, res, direction, terminal.IsKeyPressed(const.vkShift))
				ObjModified(bld)
			end
		end,
	})
end

function SF.AddRow(parent, bld, index)
	local label, number, stock
	local row = XContextWindow:new({
		LayoutMethod = "VList",
		FoldWhenHidden = true,
		ContextUpdateOnOpen = true,
		OnContextUpdate = function(self)
			-- looked up each time: a Replicator can switch to another resource
			local res = IsValid(bld) and bld.city and SF.GetResources(bld)[index]
			self:SetVisible(res and SF.Enabled() or false)
			if not res then
				return
			end
			local limit = SF.GetLimit(bld.city, res)
			label:SetText(Untranslated({ "Stock limit, <resource(res)>", res = res }))
			number:SetText(limit and tostring(limit / const.ResourceScale) or "Off")
			stock:SetText(Untranslated({ "In stock<right><resource(amount,res)>", amount = SF.GetStock(bld.city, res), res = res }))
		end,
	}, parent, bld)
	local line = XWindow:new({}, row)
	local control = XWindow:new({ Dock = "right", VAlign = "center" }, line)
	AddArrow(control, bld, index, -1)
	AddArrow(control, bld, index, 1)
	local clear = RGBA(0, 0, 0, 0)
	number = AddButton(control, bld, {
		MinWidth = 50,
		Background = clear,
		FocusedBackground = clear,
		RolloverBackground = clear,
		PressedBackground = clear,
		Translate = false,
		Text = "",
		TextStyle = "InfopanelResourceAccept",
		LayoutMethod = "Box",
		OnPress = function()
			local res = IsValid(bld) and SF.GetResources(bld)[index]
			if res then
				SF.Toggle(bld.city, res)
				ObjModified(bld)
			end
		end,
	})
	label = InfopanelText:new({}, line, bld)
	stock = InfopanelText:new({}, row, bld)
	return row
end

local function PatchSection(id)
	local class = g_Classes[id]
	local orig_new = class and class.new
	if not orig_new or is_wrapper[orig_new] then
		return
	end
	class.new = function(self, args, parent, context, ...)
		local section = orig_new(self, args, parent, context, ...)
		local bld = section and ResolvePropObj(context)
		if bld and SF.IsSupported(bld) and section.idContent then
			for index = 1, #SF.GetResources(bld) do
				SF.AddRow(section.idContent, bld, index)
			end
		end
		return section
	end
	is_wrapper[class.new] = true
end

function SF.Patch()
	PatchMethod("GetWorkNotPermittedReason", NotPermittedWrapper, "ResourceProducer", "BatchResourceProducer")
	PatchSection("sectionResourceProducer")
	PatchSection("sectionMine")
	PatchSection("sectionBatchResourceFactory")
end

-- mod code is loaded before the classes are built
function OnMsg.ClassesBuilt()
	SF.Patch()
end

---- updates

MapGameTimeRepeat("SmartFactories", const.HourDuration, function(dt, map)
	SF.UpdateCity(map and map.City)
end)

function OnMsg.LoadGame()
	CreateGameTimeThread(SF.UpdateAll)
end

function OnMsg.ApplyModOptions(mod_id)
	if mod_id == CurrentModId then
		CreateGameTimeThread(SF.UpdateAll)
	end
end

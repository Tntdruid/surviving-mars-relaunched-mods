-- Smart Depots (Surviving Mars: Relaunched)
--
-- Sets how much of each resource a depot keeps. The game still has a "desired amount" per depot, but since update 1.2.0
-- it is fixed by the building template (3 for most depots). This mod keeps an amount per resource and hands it to the
-- game's own code, so drones and shuttles move the goods exactly as they always do.
--
-- The amount belongs to the Auto mode. Mechanized depots have no Auto; there it belongs to Store, whose normal amount
-- is 0. The other modes work as in the base game.
--
-- The amounts are stored on the depot (depot.SmartDepots_amounts[resource]), so they are part of the savegame.

SmartDepots = rawget(_G, "SmartDepots") or {} -- rawget: the debug game asserts on an undefined global
local SD = SmartDepots

local FIELD = "SmartDepots_amounts"

-- depots in name only: they move goods by their own rules (the game's own storage mode fixup skips them too)
local excluded = { "RocketBase", "UniversalRocketBase", "SpaceElevatorBase", "Station", "MapSharedDepot" }

function SD.IsSupported(depot)
	return IsValid(depot) and IsKindOfClasses(depot, "StorageDepot", "MechanizedDepot")
		and not IsKindOfClasses(depot, table.unpack(excluded))
end

local function IsMechanized(depot)
	return IsKindOf(depot, "MechanizedDepot")
end

-- whether the amount is in use: the resource is on Auto (Store for a mechanized depot)
function SD.IsActive(depot, res)
	if IsMechanized(depot) then
		return depot:GetStorageMode() == "store"
	end
	return depot:GetResStorageMode(res) == "auto"
end

-- the amount the player chose, or nil for the game's own
local function CustomAmount(depot, res)
	local amounts = rawget(depot, FIELD)
	local amount = amounts and amounts[res]
	return amount and Min(amount, depot:GetMaxStorage(res)) or nil
end

function SD.GetAmount(depot, res)
	return CustomAmount(depot, res) or depot.desired_amount or 0
end

-- hand the amount to the requests that drones and shuttles look at
local function Apply(depot, res)
	if IsMechanized(depot) then
		local io = depot.stockpiles and depot.stockpiles[1]
		if io and io.supply_request and io.demand_request then
			depot:UpdateStockpileDesire()
		end
	elseif depot.demand and depot.supply and depot.demand[res] and depot.supply[res] then
		depot:UpdateResDesiredAmount(res)
	end
end

function SD.SetAmount(depot, res, amount)
	if not SD.IsSupported(depot) then
		return
	end
	amount = Clamp(amount, 0, depot:GetMaxStorage(res))
	local amounts = rawget(depot, FIELD) or {}
	-- the game's own amount is not stored
	amounts[res] = amount ~= depot.desired_amount and amount or nil
	rawset(depot, FIELD, next(amounts) and amounts or nil)
	Apply(depot, res)
	ObjModified(depot)
end

-- one press on - or +: 1 unit, 10 in depots too big for that; Shift makes it five times as much
function SD.Step(depot, res, shift)
	local unit = const.ResourceScale
	local step = depot:GetMaxStorage(res) > 200 * unit and 10 * unit or unit
	return shift and 5 * step or step
end

function SD.Change(depot, res, direction, shift, broadcast)
	local amount = SD.GetAmount(depot, res) + direction * SD.Step(depot, res, shift)
	amount = Clamp(amount, 0, depot:GetMaxStorage(res))
	if broadcast then
		BroadcastAction(depot, SD.SetAmountFrom, res, amount)
	else
		SD.SetAmount(depot, res, amount)
	end
end

-- called for every depot of the same type
function SD.SetAmountFrom(depot, res, amount)
	SD.SetAmount(depot, res, amount)
end

---- class patches

-- run func while depot.desired_amount is the player's amount. The property itself stays the game's own, so nothing is
-- left behind in it when the mod is removed. func must not sleep.
local function WithAmount(depot, amount, func, ...)
	local own = rawget(depot, "desired_amount")
	rawset(depot, "desired_amount", amount)
	local result = func(depot, ...)
	rawset(depot, "desired_amount", own)
	return result
end

local function ActiveAmount(depot, res)
	if rawget(depot, FIELD) and SD.IsSupported(depot) and SD.IsActive(depot, res) then
		return CustomAmount(depot, res)
	end
end

local patches = {
	-- the one place where the game looks up the amount of a normal depot
	{ "StorageDepot", "GetResModeDesiredAmount", function(orig)
		return function(self, res, ...)
			return ActiveAmount(self, res) or orig(self, res, ...)
		end
	end },
	-- "tries to keep at least N" in the row's rollover
	{ "StorageDepot", "ResourceRolloverText", function(orig)
		return function(self, res, ...)
			local amount = ActiveAmount(self, res)
			if amount then
				return WithAmount(self, amount, orig, res, ...)
			end
			return orig(self, res, ...)
		end
	end },
	-- switching to Remove does not update the amount in the base game: without this the depot would hold on to it
	{ "StorageDepot", "SetAcceptResource", function(orig)
		return function(self, res, ...)
			orig(self, res, ...)
			local amounts = rawget(self, FIELD)
			if amounts and amounts[res] and SD.IsSupported(self) then
				Apply(self, res)
			end
		end
	end },
	{ "MechanizedDepot", "UpdateStockpileDesire", function(orig)
		return function(self, ...)
			local amount = ActiveAmount(self, self.resource)
			if amount then
				return WithAmount(self, amount, orig, ...)
			end
			return orig(self, ...)
		end
	end },
	{ "MechanizedDepot", "SetStorageMode", function(orig)
		return function(self, mode, broadcast, ...)
			orig(self, mode, broadcast, ...)
			if not broadcast and rawget(self, FIELD) then
				Apply(self, self.resource)
			end
		end
	end },
	-- the game's Copy button (and mods that use it, like Move Building)
	{ "BaseBuilding", "GetCopyParams", function(orig)
		return function(self, ...)
			local params = orig(self, ...)
			local amounts = rawget(self, FIELD)
			if params and amounts then
				params[FIELD] = table.copy(amounts)
			end
			return params
		end
	end },
}

local function ApplyCopyParamsPatch(orig)
	return function(self, params, ...)
		orig(self, params, ...)
		local amounts = params and params[FIELD]
		if amounts and SD.IsSupported(self) then
			rawset(self, FIELD, table.copy(amounts))
			for res in pairs(amounts) do
				Apply(self, res)
			end
		end
	end
end
patches[#patches + 1] = { "StorageDepot", "ApplyCopyParams", ApplyCopyParamsPatch }
patches[#patches + 1] = { "MechanizedDepot", "ApplyCopyParams", ApplyCopyParamsPatch }

local is_wrapper = {} -- [function] = true for the functions made here

local function Inherits(name, class, base)
	return name == base or type(class.__ancestors) == "table" and class.__ancestors[base]
end

-- subclasses hold copies of inherited methods, or their own: wrap each of them around its own original
local function PatchMethod(base, method, make)
	local made = {} -- [original] = wrapper
	for name, class in pairs(g_Classes) do
		if type(class) == "table" and Inherits(name, class, base) then
			local orig = rawget(class, method)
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

---- the - amount + control in a resource row of the infopanel

local function Rollover()
	return Untranslated("How much of this resource the depot tries to keep. Drones and Shuttles bring it from other Storages, and leave it here unless it is needed.")
end

local function RolloverHint()
	return Untranslated("<left_click> Change the amount<newline><em>Shift + <left_click></em> Change it 5 times as much<newline><em>Ctrl + <left_click></em> Set for all depots of this type")
end

-- gamepad: the row has the focus, so it takes the shoulder buttons (the game's own infopanel sliders use them too);
-- the triggers change the step like in the game's cargo screen
local gamepad_actions = {} -- [shortcut] = { direction, five times as much, all depots of the type }
for button, direction in pairs({ LeftShoulder = -1, RightShoulder = 1 }) do
	gamepad_actions[button] = { direction, false, false }
	gamepad_actions["LeftTrigger-" .. button] = { direction, true, false }
	gamepad_actions["RightTrigger-" .. button] = { direction, false, true }
end

local function GamepadHint()
	return Untranslated("<newline><LB> Keep less <RB> Keep more<newline><em><LT> + <LB>/<RB></em> Change it 5 times as much<newline><em><RT> + <LB>/<RB></em> Set for all depots of this type")
end

-- returns "break" when the shortcut was used
function SD.OnRowShortcut(row, shortcut)
	local action = gamepad_actions[shortcut]
	local context = row.context
	local depot = context and context[1]
	if not action or not rawget(row, "smart_depots_control") or not IsValid(depot) or not SD.IsActive(depot, context.res) then
		return
	end
	PlayFX(action[1] > 0 and "RocketAddCargoClick" or "RocketRemoveCargoClick", "start", row)
	SD.Change(depot, context.res, action[1], action[2], action[3])
	return "break"
end

local function AddButton(parent, context, direction)
	local add = direction > 0
	local button = XTextButton:new({
		Dock = add and "right" or "left",
		VAlign = "center",
		MinWidth = 26,
		MaxWidth = 26,
		MinHeight = 26,
		MaxHeight = 26,
		SqueezeX = true,
		SqueezeY = true,
		Image = add and "UI/CommonRemaster/arrow_add.png" or "UI/CommonRemaster/arrow_remove.png",
		FXMouseIn = add and "RocketAddCargoHover" or "RocketRemoveCargoHover",
		FXPress = add and "RocketAddCargoClick" or "RocketRemoveCargoClick",
		RepeatStart = 300,
		RepeatInterval = 150,
		RolloverTemplate = "InfopanelSectionRollover",
		RolloverAnchor = "left",
		RolloverTitle = Untranslated("Amount to keep"),
		RolloverText = Rollover(),
		RolloverHint = RolloverHint(),
		OnPress = function()
			local depot = context[1]
			if IsValid(depot) then
				SD.Change(depot, context.res, direction, terminal.IsKeyPressed(const.vkShift), IsMassUIModifierPressed())
			end
		end,
	}, parent, context)
	return button
end

function SD.AddControl(row, context)
	local titles = row.idSectionTitles
	if not titles or not row.idSectionTitleRight then
		return
	end
	-- from the right: the stored amount, then the control; the resource name gets the rest
	row.idSectionTitleRight:SetDock("right")
	row.idSectionTitleRight:SetMinWidth(85)
	row.idSectionTitleRight:SetTextHAlign("right")
	local control = XWindow:new({
		Dock = "right",
		VAlign = "center",
		HandleMouse = true,
		FoldWhenHidden = true,
		OnMouseButtonDown = function() return "break" end, -- a click between the buttons must not change the mode
	}, titles, context)
	AddButton(control, context, -1)
	AddButton(control, context, 1)
	local text = XText:new({
		VAlign = "center",
		HAlign = "center",
		MinWidth = 36,
		Padding = box(2, 0, 2, 0),
		HandleMouse = false,
		Translate = false,
		WordWrap = false,
		TextHAlign = "center",
		TextStyle = "InfopanelResourceAccept",
	}, control, context)
	rawset(row, "smart_depots_control", control)
	rawset(row, "smart_depots_text", text)
end

function SD.UpdateControl(row, context)
	local control = rawget(row, "smart_depots_control")
	local depot = context and context[1]
	if not control or not IsValid(depot) then
		return
	end
	local active = SD.IsActive(depot, context.res)
	control:SetVisible(active)
	-- the game sets the hint again on each update, except for mechanized depots: there it is the one of the class
	local hint = depot.storage_row_hint and row.RolloverHintGamepad or g_Classes.sectionStorageRow.RolloverHintGamepad
	row:SetRolloverHintGamepad(active and hint .. GamepadHint() or hint)
	if active then
		rawget(row, "smart_depots_text"):SetText(tostring(SD.GetAmount(depot, context.res) / const.ResourceScale))
	end
end

local function PatchRow()
	local class = g_Classes.sectionStorageRow
	if not class or is_wrapper[class.new] then
		return
	end
	local orig_new = class.new
	class.new = function(self, args, parent, context, ...)
		local row = orig_new(self, args, parent, context, ...)
		if row and context and SD.IsSupported(context[1]) then
			SD.AddControl(row, context)
		end
		return row
	end
	is_wrapper[class.new] = true
	local orig_update = class.OnContextUpdate
	class.OnContextUpdate = function(self, context, ...)
		orig_update(self, context, ...)
		SD.UpdateControl(self, context)
	end
	local orig_shortcut = class.OnShortcut
	class.OnShortcut = function(self, shortcut, ...)
		return SD.OnRowShortcut(self, shortcut) or orig_shortcut(self, shortcut, ...)
	end
end

function SD.Patch()
	for _, patch in ipairs(patches) do
		PatchMethod(patch[1], patch[2], patch[3])
	end
	PatchRow()
end

-- mod code is loaded before the classes are built
function OnMsg.ClassesBuilt()
	SD.Patch()
end

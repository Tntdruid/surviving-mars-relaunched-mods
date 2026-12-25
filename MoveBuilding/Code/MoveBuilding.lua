-- Move Building (Surviving Mars: Relaunched)
--
-- Adds a Move button to the infopanel of buildings. It opens construction mode for the same building (like the
-- game's own Copy button), with the same skin and settings. By default the new construction site needs no resources
-- (option "Move cost (%)" can make it cost a share of the normal price), but drones still build it. When it is complete, the old building is removed: stored resources are dropped on the
-- ground like when a building is refabricated, and nothing is refunded. Cancelling the site keeps the old building.
-- Upgrades move along for free: built ones are applied to the new building, ones underway are started again there.
--
-- The link between a site and the building it replaces is kept in a GameVar, so it survives save/load.

local MB = {}
MoveBuilding = MB

GameVar("MoveBuildingPending", {}) -- [construction site] = building it replaces; in the savegame (a GlobalVar is not)

-- [new building] = upgrades it still has to get, see MB.ReadUpgrades; in the savegame in case it is saved in between
GameVar("MoveBuildingUpgrades", {})

local function Pending()
	MoveBuildingPending = MoveBuildingPending or {}
	return MoveBuildingPending
end

local function Option(id, default)
	local options = CurrentModOptions
	local value = options and options[id]
	if value == nil then
		return default
	end
	return value
end

-- share of the normal construction cost a move costs; 0 = free
function MB.CostPct()
	return Clamp(tonumber(Option("MoveCostPct", 0)) or 0, 0, 100)
end

-- read the content path when it is needed: for a packed (Paradox/Workshop) mod, CurrentModPath points to a
-- temporary mount that is replaced by Mod/<id>/ when the mod is loaded
function MB.IconPath()
	local def = CurrentModDef
	local path = def and def.content_path or CurrentModPath or ""
	return path .. "Images/Move.png"
end

function MB.SiteFor(bld)
	for site, old in pairs(Pending()) do
		if old == bld and IsValid(site) then
			return site
		end
	end
end

-- buildings that can be moved: normal buildings the game could also turn into a prefab
-- (no rovers, stockpiles, construction sites, passages or rockets), built with the ordinary construction mode
function MB.CanMove(bld)
	if not IsValid(bld) or not IsKindOf(bld, "Building") then
		return false
	end
	if IsKindOfClasses(bld, "Dome", "ConstructionSite", "LandingPadBase", "ElevatorBase", "Tunnel") then
		return false
	end
	if not bld:IsRefabable() or not bld.can_refab or bld.refab_work_request or bld.indestructible then
		return false
	end
	if not bld.ui_interaction_state then
		return false
	end
	local template = ResolveBaseBuildingTemplate(bld)
	if not template or template.construction_mode ~= "construction" then
		return false
	end
	if not (template.count_as_building or IsKindOf(bld, "StorageDepot")) then
		return false
	end
	return true
end

-- the move being placed right now; its callback identifies our construction mode
MB.active = false

-- mirrors the game's CopyBuilding (Lua/X/Infopanel.lua), but free (or cheaper) and with a callback that links the new site
function MB.StartMove(obj)
	if not MB.CanMove(obj) or MB.SiteFor(obj) then
		return
	end
	local template = ResolveBaseBuildingTemplate(obj)
	local template_name = template.template_name
	local ent = obj.alternative_entity_t and obj.alternative_entity_t.entity or obj:GetEntity()
	local skins, palettes = GetBuildingSkins(template_name)
	local class = BuildingTemplates[template_name] or g_Classes[template_name]
	local is_open_air = GetOpenAirBuildings(obj:GetMap())
	if class and is_open_air then
		local _, closed_entity = class:CalcOpenAirEntity(ent)
		ent = closed_entity or ent
	end
	local idx = table.find(skins, ent)
	local palette = idx and palettes[idx]
	local entity = idx and skins[idx] or ent
	if class and is_open_air then
		entity = class:CalcOpenAirSkin(entity) or entity
	end

	local copy_params = obj:GetCopyParams()
	copy_params.is_copy = true

	local pct = MB.CostPct()
	local callback = function(site)
		MB.OnSitePlaced(site, obj)
	end
	MB.active = { callback = callback, pct = pct }

	GetInGameInterface():SetMode(template.construction_mode, {
		template = template_name,
		params = {
			supplied = pct <= 0,
			prefab = false,
			alternative_entity_t = { entity = entity, palette = palette },
			copy_params = copy_params,
			ui_callback = callback,
		},
		selected_dome = next(UICity.selected_dome),
	})
end

function MB.OnSitePlaced(site, old)
	MB.active = false
	if not IsValid(site) or not IsValid(old) then
		return
	end
	if IsKindOf(site, "ConstructionSite") then
		Pending()[site] = old
	else
		-- placed instantly (e.g. instant_build): the new building already exists
		MB.Replace(old, site)
	end
	-- one move per press: leave construction mode after the first placement
	DelayedCall(0, function()
		if GetInGameInterfaceMode() == "construction" then
			CloseModeDialog()
		end
	end)
end

-- same steps as Building:Refabricate, without adding a prefab
function MB.RemoveOld(old)
	if not IsValid(old) or old.destroyed then
		return
	end
	if old.demolishing then
		old:ToggleDemolish()
	end
	if old.working then
		old:ChangeWorkingStateAnim(false)
	end
	old:OnDestroyed()
	old:ReturnStoredResources()
	PlayFXAroundBuilding(old, "Remove")
	old:RestoreTerrain()
	if SelectedObj == old then
		SelectObj(false)
	end
	DoneObject(old)
end

---------------------------------------------------------------- upgrades

-- built upgrades (on or off) and upgrades underway, in the building's own order; nil if there are none
function MB.ReadUpgrades(old)
	local list = {}
	for _, upgrade in ipairs(old.upgrades or {}) do
		local id = upgrade.id
		if old:HasUpgrade(id) then
			list[#list + 1] = { id = id, built = true, on = old:IsUpgradeOn(id) and true or false }
		elseif old:IsUpgradeBeingConstructed(id) then
			list[#list + 1] = { id = id, built = false }
		end
	end
	return #list > 0 and list or nil
end

-- leave resources delivered for unfinished upgrades, or stored for running ones, on the ground
-- (the game's ReturnStoredResources does not include them)
function MB.ReturnUpgradeResources(old)
	for id, data in pairs(old.upgrades_under_construction or {}) do
		for i, req in ipairs(data.reqs or {}) do
			local resource = req:GetResource()
			local supply = data.canceled and data.sreqs and data.sreqs[i]
			local amount = supply and supply:GetActualAmount() or old:GetUpgradeCost(id, resource) - req:GetActualAmount()
			old:PlaceReturnStockpile(resource, amount, "tall_piles")
		end
	end
	for _, consumption in ipairs(old.upgrade_consumption_objects or {}) do
		old:PlaceReturnStockpile(consumption.consumption_resource_type, consumption.consumption_stored_resources or 0, "tall_piles")
	end
end

-- runs in a game time thread: upgrades need a building whose GameInit is done (its dome, for example)
function MB.ApplyUpgrades(bld)
	Sleep(1)
	local list = MoveBuildingUpgrades[bld]
	if not list then
		return
	end
	if IsValid(bld) then
		for _, entry in ipairs(list) do
			local id = entry.id
			if bld:GetUpgradeTier(id) and not bld:HasUpgrade(id) then
				if entry.built then
					bld:ApplyUpgrade(id)
				elseif not bld:IsUpgradeBeingConstructed(id) then
					bld:StartUpgradeConstruction(id)
				end
			end
		end
		Sleep(1) -- an upgrade that consumes resources gets its own object, which needs its GameInit before a toggle
	end
	if IsValid(bld) then
		for _, entry in ipairs(list) do
			if entry.built and not entry.on and bld:IsUpgradeOn(entry.id) then
				bld:ToggleUpgradeOnOff(entry.id)
			end
		end
		RebuildInfopanel(bld)
	end
	MoveBuildingUpgrades[bld] = nil
end

-- the new building is there: hand over the upgrades and remove the old one
function MB.Replace(old, bld)
	if not IsValid(old) or old.destroyed then
		return
	end
	local list = MB.ReadUpgrades(old)
	MB.ReturnUpgradeResources(old)
	MB.RemoveOld(old)
	if list then
		MoveBuildingUpgrades[bld] = list
		CreateGameTimeThread(MB.ApplyUpgrades, bld)
	end
end

---------------------------------------------------------------- move cost

-- PlaceConstructionSite passes params to the new site as fields, before the site gathers its resources
function OnMsg.ConstructionSitePlace(class_name, pos, angle, params)
	local active = MB.active
	if not active or active.pct <= 0 or type(params) ~= "table" then
		return
	end
	local ctrl = GetConstructionController("construction")
	if ctrl and ctrl.ui_callback == active.callback then
		params.mb_move_cost_pct = active.pct
	end
end

-- subclasses got a copy of a method when the classes were built: replace the method and every copy of it
local function ReplaceMethod(base, name, new_func)
	local orig = base[name]
	for _, class in pairs(g_Classes) do
		if type(class) == "table" and rawget(class, name) == orig then
			class[name] = new_func
		end
	end
	base[name] = new_func
	return orig
end

local orig_GetConstructionCost = ConstructionSite.GetConstructionCost
local function MovedConstructionCost(self, resource, mod_o)
	local cost = orig_GetConstructionCost(self, resource, mod_o)
	local pct = self.mb_move_cost_pct
	if pct and resource ~= "build_points" and cost > 0 then
		cost = MulDivRound(cost, pct, 100)
	end
	return cost
end
ReplaceMethod(ConstructionSite, "GetConstructionCost", MovedConstructionCost)

-- the construction cost shown in construction mode while placing a moved building
local orig_GetConstructionCostAmounts = ConstructionController.GetConstructionCostAmounts
local function MovedConstructionCostAmounts(self, ...)
	local costs = orig_GetConstructionCostAmounts(self, ...)
	local active = MB.active
	if not costs or not active or self.ui_callback ~= active.callback then
		return costs
	end
	local moved = {}
	for resource, amount in pairs(costs) do
		amount = MulDivRound(amount, active.pct, 100)
		if amount > 0 then
			moved[resource] = amount
		end
	end
	return moved
end
ReplaceMethod(ConstructionController, "GetConstructionCostAmounts", MovedConstructionCostAmounts)

-- ConstructionSite:Complete removes the site (ConstructionSiteRemoved) and then fires ConstructionComplete for the
-- new building at the same position, synchronously. A cancelled site fires only ConstructionSiteRemoved.
local just_removed

function OnMsg.ConstructionSiteRemoved(site)
	local pending = Pending()
	local old = pending[site]
	if old == nil then
		return
	end
	pending[site] = nil
	just_removed = { old = old, pos = site:GetPos(), class = site.building_class }
end

function OnMsg.ConstructionComplete(bld)
	local entry = just_removed
	just_removed = nil
	if not entry or not IsValid(bld) then
		return
	end
	if bld:GetPos() ~= entry.pos or (entry.class and bld.class ~= entry.class and bld.template_name ~= entry.class) then
		return
	end
	MB.Replace(entry.old, bld)
end

-- drop links to buildings that disappeared in another way (destroyed, demolished)
function OnMsg.LoadGame()
	local pending = Pending()
	for site, old in pairs(pending) do
		if not IsValid(site) or not IsValid(old) then
			pending[site] = nil
		end
	end
	-- saved between completion and the upgrades
	for bld in pairs(MoveBuildingUpgrades) do
		CreateGameTimeThread(MB.ApplyUpgrades, bld)
	end
end

---------------------------------------------------------------- infopanel button

function MB.CostText()
	local pct = MB.CostPct()
	local cost = pct <= 0 and "at no cost" or pct >= 100 and "at the normal construction cost"
		or string.format("for %d%% of the normal construction cost", pct)
	return "Build this <display_name> somewhere else " .. cost .. ". Drones build it, and this one is removed when it is complete. Upgrades move along. Stored resources are left on the ground."
end

function MB.AddButton(dlg, context)
	local buttons = dlg:ResolveId("idActionButtons")
	if not buttons then
		return
	end
	local site = MB.SiteFor(context)
	local button = InfopanelActionBottom:new({
		RolloverTitle = Untranslated("Move"),
		RolloverText = site
			and Untranslated("A new <display_name> is being built. This one is removed when it is complete. Cancel the construction site to keep it here.")
			or Untranslated(MB.CostText()),
		RolloverOffset = box(0, 0, -30, 0),
		RolloverHintGamepad = Untranslated("<ButtonA> Activate"),
		Margins = box(0, 0, 0, 8),
		Padding = box(0, 0, 0, 0),
		VAlign = "bottom",
		MinWidth = 56,
		MinHeight = 41,
		MaxWidth = 56,
		MaxHeight = 41,
		ScaleModifier = point(850, 850),
		RelativeFocusOrder = "next-in-line",
		OnPress = function(self, gamepad)
			local pending_site = MB.SiteFor(self.context)
			if pending_site then
				ViewAndSelectObject(pending_site)
			else
				MB.StartMove(self.context)
			end
		end,
		Icon = MB.IconPath(),
		IconColumns = 2,
	}, buttons, context)
	-- place it right after the Copy button (children are laid out in array order)
	for i = 1, #buttons - 1 do
		if buttons[i].Icon == "UI/InfopanelRemaster/copy.png" then
			if buttons[#buttons] == button then
				table.remove(buttons)
				table.insert(buttons, i + 1, button)
				buttons:InvalidateLayout()
			end
			break
		end
	end
	if buttons.window_state == "open" then
		button:Open()
	end
end

local orig_OpenXInfopanel = OpenXInfopanel
function OpenXInfopanel(parent, context, template, ...)
	local dlg = orig_OpenXInfopanel(parent, context, template, ...)
	if dlg and context and context == SelectedObj and MB.CanMove(context) then
		local ok, err = pcall(MB.AddButton, dlg, context)
		if not ok then
			print("MoveBuilding:", err)
		end
	end
	return dlg
end

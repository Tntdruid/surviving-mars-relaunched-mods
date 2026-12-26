-- Underground Lights (Surviving Mars: Relaunched)
--
-- A button on the RC Constructor makes it light up the underground: the mod places a Light Tripod construction site at a
-- dark place it can drive to, the rover builds it with the game's own Construct command, and the next one follows.
-- One site per rover at a time, and none when there are too few Polymers.
--
-- Everything is driven from one repeating check per map that never sleeps. The state is a plain table on the rover
-- (underground_lights_job), so it is saved with it; the sites and lights are ordinary ones and stay without the mod.
--
-- The RC Constructor is an ISRO rover. Option AnySponsor lets every sponsor buy and build it, with the same technology.

local UL = {}
UndergroundLights = UL

local class_name = "LightTripod"
local resource = "Polymers"
local tick = const.HourDuration / 4
local cell_size = 10000					-- the map is checked in squares of 100 m
local batch_size = 24					-- places compared by driving distance at a time
local lit_pct = 90						-- of the range of a light counts as lit, so that the lights overlap a little
local min_new = 2						-- squares a new light has to light up
local max_places = 12					-- dark places looked at in one search
local search_hexes = 6					-- how far from the middle of the square the light may stand
local home_hexes = 15						-- how far from the Elevator the rover may park
local rubble_hexes = 4					-- kept free around rubble
local free_space = 2 * const.GridSpacing	-- to deposits, anomalies and rovers
local search_pause = const.HourDuration	-- after a search that found nothing
local max_tries = 3
local resource_timeout = const.DayDuration	-- a site that still waits for Polymers is removed again
local build_timeout = 3 * const.DayDuration

local function Option(id, default)
	local options = CurrentModOptions
	local value = options and options[id]
	if value == nil then
		return default
	end
	return value
end

function UL.Reserve()
	return (tonumber(Option("Reserve", 0)) or 0) * const.ResourceScale
end

---------------------------------------------------------------- the map in squares

-- saved with the game: squares left dark because the player cancelled the light there, or the rover could not build it
GameVar("UndergroundLights_Skip", function()
	return { player = {}, failed = {} }
end)

local cell_points = false	-- [key] = a passable point in the square, for the squares that have one; not saved
local cell_points_map = false
local next_search = setmetatable({}, { __mode = "k" })
local next_done_check = setmetatable({}, { __mode = "k" })
local results = setmetatable({}, { __mode = "k" })

local function ForgetMap()
	cell_points = false
	next_search = setmetatable({}, { __mode = "k" })
	next_done_check = setmetatable({}, { __mode = "k" })
end

local function CellKey(cx, cy)
	return cx * 10000 + cy
end

local function CellPoints(map, pfclass)
	if not cell_points or cell_points_map ~= map then
		cell_points, cell_points_map = {}, map
		local width, height = terrain.GetMapSize(map)
		for cx = 0, (width - 1) // cell_size do
			for cy = 0, (height - 1) // cell_size do
				local center = point(cx * cell_size + cell_size // 2, cy * cell_size + cell_size // 2)
				local pt = terrain.FindPassable(map, center, pfclass, cell_size // 2)
				if pt then
					cell_points[CellKey(cx, cy)] = pt
				end
			end
		end
	end
	return cell_points
end

-- calls fn(key, pt) for the squares with their point within the radius
local function ForEachCell(points, pos, radius, fn)
	local x, y = pos:xy()
	for cx = (x - radius) // cell_size, (x + radius) // cell_size do
		for cy = (y - radius) // cell_size, (y + radius) // cell_size do
			local key = CellKey(cx, cy)
			local pt = points[key]
			if pt and pt:Dist2D(pos) <= radius then
				fn(key, pt)
			end
		end
	end
end

local function LitRadius(range)
	return range * guim * lit_pct // 100
end

local function TripodRadius()
	return LitRadius(BuildingTemplates[class_name].reveal_range)
end

-- [key] = true for the squares that have light, will get it from a site, or are to be left alone
function UL.LitCells(map, points)
	local lit = {}
	local function mark(key)
		lit[key] = true
	end
	for _, obj in ipairs(map.RevealDarknessObjects) do
		if IsValid(obj) and obj:IsValidPos() and obj:CanReveal() then
			ForEachCell(points, obj:GetPos(), LitRadius(obj:GetRevealRange()), mark)
		end
	end
	local radius = TripodRadius()
	for _, site in ipairs(map.City.labels.ConstructionSite) do
		if IsValid(site) and site.building_class == class_name then
			ForEachCell(points, site:GetPos(), radius, mark)
		end
	end
	for _, list in pairs(UndergroundLights_Skip) do
		for key in pairs(list) do
			lit[key] = true
		end
	end
	return lit
end

---------------------------------------------------------------- where the next light goes

local directions = { {1, 0}, {0, 1}, {-1, 1}, {-1, 0}, {0, -1}, {1, -1} }

-- flat, buildable ground with free hexes all around, so that nothing gets blocked
local function CanStandAt(map, q, r)
	local buildable = map.buildable
	if not buildable:IsBuildable(q, r) then
		return false
	end
	local z = buildable:GetZ(q, r)
	for _, dir in ipairs(directions) do
		if not buildable:IsBuildable(q + dir[1], r + dir[2]) or buildable:GetZ(q + dir[1], r + dir[2]) ~= z then
			return false
		end
	end
	local grid = map.object_hex_grid
	if #(HexGridGetObjectsInRange(grid, q, r, 1) or empty_table) > 0
		or #(HexGridGetObjectsInRange(grid, q, r, rubble_hexes, "RubbleBase") or empty_table) > 0 then
		return false
	end
	local pos = point(HexToWorld(q, r))
	local dont_build = map.g_DontBuildHere
	if dont_build and dont_build.Check and dont_build:Check(pos) then
		return false
	end
	return not map:MapFindNearest(pos, pos, free_space, "Deposit", "SubsurfaceAnomaly", "BaseRover")
end

-- the hex closest to pt where a light can stand and the rover can get to
local function FindHex(map, rover, pt, max_hexes)
	local cq, cr = WorldToHex(pt)
	for dist = 0, max_hexes or search_hexes do
		for dq = -dist, dist do
			for dr = -dist, dist do
				if Max(abs(dq), abs(dr), abs(dq + dr)) == dist and CanStandAt(map, cq + dq, cr + dr) then
					local pos = point(HexToWorld(cq + dq, cr + dr))
					local conn = ConnectivityCheck(map, rover, pos, rover.pfclass, const.PathMaxImpassableSourceDist)
					if conn and conn ~= -1 then
						return pos
					end
				end
			end
		end
	end
end

-- goes through the list in batches and calls fn(item) for the places the rover can drive to; the closest one by driving
-- distance first in each batch when nearest is set. Stops when fn returns true.
local function ForEachReachable(map, rover, list, nearest, fn)
	for first = 1, #list, batch_size do
		local dests, found = {}, {}
		for i = first, Min(#list, first + batch_size - 1) do
			dests[#dests + 1] = list[i].pt
		end
		local conn = ConnectivityCheckAll(map, rover, dests, nil, const.PathMaxImpassableSourceDist)
		if conn and #conn == #dests then
			for i, dist in ipairs(conn) do
				if dist >= 0 then
					found[#found + 1] = { item = list[first + i - 1], dist = dist, order = i }
				end
			end
		end
		if nearest then
			table.sort(found, function(a, b)
				if a.dist ~= b.dist then
					return a.dist < b.dist
				end
				return a.order < b.order
			end)
		end
		for _, entry in ipairs(found) do
			if fn(entry.item) then
				return
			end
		end
	end
end

-- Returns where to build the next light, or nil: the nearest dark place decides the area, and within reach of it the light
-- goes where it lights up the most.
function UL.FindSpot(map, rover)
	local points = CellPoints(map, rover.pfclass)
	local lit = UL.LitCells(map, points)
	local radius = TripodRadius()
	local dark = {}
	for key, pt in pairs(points) do
		if not lit[key] then
			dark[#dark + 1] = { key = key, pt = pt, dist = rover:GetDist2D(pt) }
		end
	end
	table.sort(dark, function(a, b)
		if a.dist ~= b.dist then
			return a.dist < b.dist
		end
		return a.key < b.key
	end)

	local spot
	local places, tried = 0, {}
	ForEachReachable(map, rover, dark, true, function(place)
		if tried[place.key] then
			return false
		end
		places = places + 1
		if places > max_places then
			return true
		end
		local candidates = {}
		ForEachCell(points, place.pt, radius, function(key, pt)
			local new = 0
			ForEachCell(points, pt, radius, function(other)
				if not lit[other] then
					new = new + 1
				end
			end)
			if new >= min_new then
				candidates[#candidates + 1] = { key = key, pt = pt, new = new, dist = pt:Dist2D(place.pt) }
			end
		end)
		table.sort(candidates, function(a, b)
			if a.new ~= b.new then
				return a.new > b.new
			elseif a.dist ~= b.dist then
				return a.dist < b.dist
			end
			return a.key < b.key
		end)
		ForEachReachable(map, rover, candidates, false, function(candidate)
			spot = FindHex(map, rover, candidate.pt)
			return spot
		end)
		if not spot then -- the squares next to it have the same places around them
			ForEachCell(points, place.pt, 2 * cell_size, function(key)
				tried[key] = true
			end)
		end
		return spot
	end)
	return spot
end

---------------------------------------------------------------- the rover's work

local function Refresh(rover)
	if SelectedObj == rover then
		RebuildInfopanel(rover)
	end
end

local function SetResult(rover, text)
	if results[rover] ~= text then
		results[rover] = text
		print("[UndergroundLights]", rover.name or "RC Constructor", "-", text)
	end
end

function UL.Result(rover)
	return results[rover]
end

-- leaves the area dark that a light at pos would have lit
local function SkipArea(map, rover, pos, reason)
	local list = UndergroundLights_Skip[reason]
	ForEachCell(CellPoints(map, rover.pfclass), pos, TripodRadius(), function(key)
		list[key] = true
	end)
end

-- forgets the job first: then ConstructionSiteCanceled does not take it for the player's doing
local function RemoveSite(rover)
	local job = rover.underground_lights_job
	rover.underground_lights_job = nil
	if job and IsValid(job.site) then
		job.site:Cancel()
	end
end

function OnMsg.ConstructionSiteCanceled(site)
	local map = UndergroundMap
	if not map or site.building_class ~= class_name or not map.City then
		return
	end
	for _, rover in ipairs(map.City.labels.RCConstructor) do
		local job = rover.underground_lights_job
		if job and job.site == site then
			rover.underground_lights_job = nil
			SkipArea(map, rover, job.pos, "player")
			SetResult(rover, "you cancelled the light, so this area stays dark")
		end
	end
end

function OnMsg.RubbleCleared()
	ForgetMap()
	UndergroundLights_Skip.failed = {}
end

OnMsg.NewGame = ForgetMap

local function IsFree(rover)
	return rover.command == "Idle" and not rover:HasCommandsInQueue()
end

-- nil when the rover can get enough Polymers for one light, else what is missing
function UL.MissingPolymers(map, rover)
	local cost = const.ResourceScale
	local available = GetCityResourceOverview(map.City):GetAvailable(resource) or 0
	if available - cost < UL.Reserve() then
		local keep = UL.Reserve() // const.ResourceScale
		return "not enough Polymers underground: there are " .. available // const.ResourceScale .. ", a light needs 1"
			.. (keep > 0 and " and " .. keep .. " are kept (Mod Options)" or "")
	end
	if rover:GetStoredAmount(resource) < cost and not rover:FindResourceSource(resource, cost) then
		return "the Polymers underground are out of reach or in use"
	end
end

-- How many Polymers to fetch before building, and from where; nil when the rover has some, or when the site's own request will
-- do. The Construct command fetches exactly what one site needs, so without this it drives back for every light.
function UL.Supplies(map, rover)
	local cost = const.ResourceScale
	if rover:GetStoredAmount(resource) >= cost then
		return
	end
	local available = GetCityResourceOverview(map.City):GetAvailable(resource) or 0
	local trip = (tonumber(Option("PerTrip", 10)) or 10) * const.ResourceScale
	local amount = Min(Min(trip, available - UL.Reserve()), rover:GetEmptyStorage(resource)) // cost * cost
	if amount <= cost then
		return
	end
	local source = rover:FindResourceSource(resource, amount) or rover:FindResourceSource(resource, 2 * cost)
	if source and not IsKindOf(source, "SurfaceDeposit") and not IsKindOf(source, "ResourcePile") then
		return source, amount
	end
end

-- one step towards the light: fetch Polymers, once per site, or build
local function Work(map, rover, job)
	if not job.loaded then
		job.loaded = true
		local source, amount = UL.Supplies(map, rover)
		if source then
			rover:SetCommand("TransferResources", source, "load", resource, amount)
			return
		end
	end
	job.tries = job.tries + 1
	rover:SetCommand("Construct", job.site)
end

function UL.UpdateJob(map, rover)
	local job = rover.underground_lights_job
	local site = job.site
	if not IsValid(site) then -- built
		rover.underground_lights_job = nil
		return
	end
	local age = GameTime() - job.since
	if age > resource_timeout and site:IsWaitingResources() then
		RemoveSite(rover)
		next_search[rover] = GameTime() + search_pause
		SetResult(rover, "the Polymers did not arrive, trying again later")
	elseif age > build_timeout or job.tries >= max_tries and IsFree(rover) then
		SkipArea(map, rover, job.pos, "failed")
		RemoveSite(rover)
		SetResult(rover, "could not build a light, trying another place")
	elseif IsFree(rover) then
		Work(map, rover, job)
	elseif not job.loaded and rover.command == "Construct" and rover.construction_work == site and site:IsWaitingResources()
		and rover:GetStoredAmount(resource) <= 0 and UL.Supplies(map, rover) then
		Work(map, rover, job) -- Automated Mode was first and is on its way to fetch a single one
	end
end

-- The game warns "Out of Drone Range" about every site no Drone can get to. A rover builds these, so its own sites are left
-- out; a site whose rover is gone gets the warning back.
function UL.UpdateWarnings(map)
	local owned = {}
	for _, rover in ipairs(map.City.labels.RCConstructor) do
		local job = IsValid(rover) and rover.underground_lights_job
		if job then
			owned[job.site] = true
		end
	end
	for _, site in ipairs(map.City.labels.ConstructionSite) do
		if IsValid(site) and site.building_class == class_name then
			local hide = owned[site] or false
			if hide ~= (site.underground_lights_quiet or false) then
				site.underground_lights_quiet = hide or nil
				site.skip_colony_notifications = hide or nil
				site:UpdateNoDroneServiceNotification()
			end
		end
	end
end

-- Nothing is left to light up: drive back to the nearest Elevator and park next to it. Once per round of work
-- (underground_lights_parked, saved with the rover), so that the player can move the rover elsewhere afterwards.
function UL.GoHome(map, rover)
	if rover.underground_lights_parked or Option("ReturnHome", true) == false or not IsFree(rover) then
		return false
	end
	rover.underground_lights_parked = true
	local elevators = {}
	for _, elevator in ipairs(map.City.labels.Elevator) do
		if IsValid(elevator) and elevator:IsValidPos() then
			elevators[#elevators + 1] = { pos = elevator:GetPos(), dist = rover:GetDist2D(elevator:GetPos()), order = #elevators }
		end
	end
	table.sort(elevators, function(a, b)
		if a.dist ~= b.dist then
			return a.dist < b.dist
		end
		return a.order < b.order
	end)
	if elevators[1] and elevators[1].dist <= home_hexes * const.GridSpacing then
		return false -- already there
	end
	for _, elevator in ipairs(elevators) do
		local pos = FindHex(map, rover, elevator.pos, home_hexes)
		if pos then
			rover:SetCommand("Goto", pos)
			return true
		end
	end
	return false
end

local function Finish(map, rover)
	next_search[rover] = GameTime() + search_pause
	SetResult(rover, UL.GoHome(map, rover) and "everything it can get to has light, drives back to the Elevator"
		or "found no dark place it can get to")
end

local function StartJob(map, rover)
	if GameTime() < (next_search[rover] or 0) then
		return
	end
	local missing = UL.MissingPolymers(map, rover)
	if missing then
		-- the last Polymer may have gone into the last light: then it is done, and does not wait for more
		if not rover.underground_lights_parked and GameTime() >= (next_done_check[rover] or 0) then
			next_done_check[rover] = GameTime() + search_pause
			if not UL.FindSpot(map, rover) then
				Finish(map, rover)
				return
			end
		end
		SetResult(rover, missing)
		return
	end
	local pos = UL.FindSpot(map, rover)
	if not pos then
		Finish(map, rover)
		return
	end
	-- quiet from the start: the new site is not set up yet, so its warning cannot be updated in this check
	local site = PlaceConstructionSite(map.City, class_name, pos, 0, { skip_colony_notifications = true, underground_lights_quiet = true })
	if not IsValid(site) then
		SkipArea(map, rover, pos, "failed")
		return
	end
	rover.underground_lights_parked = nil
	rover.underground_lights_job = { site = site, pos = pos, since = GameTime(), tries = 0 }
	SetResult(rover, "building a light")
	Refresh(rover)
	if IsFree(rover) then
		Work(map, rover, rover.underground_lights_job)
	end
end

function UL.Update(map)
	if not map or map ~= UndergroundMap or not map.City then
		return
	end
	for _, rover in ipairs(map.City.labels.RCConstructor) do
		if IsValid(rover) and rover:IsValidPos() and rover:CanBeControlled() and rover.underground_lights_on then
			if rover.underground_lights_job then
				UL.UpdateJob(map, rover)
			end
			-- also while it does something else, so that Automated Mode finds the site before it starts to gather resources
			if not rover.underground_lights_job and (IsFree(rover) or rover:IsAutoModeEnabled()) then
				StartJob(map, rover)
			end
		end
	end
	UL.UpdateWarnings(map)
end

MapGameTimeRepeat("UndergroundLights", tick, function(dt, map)
	UL.Update(map)
end)

function UL.Toggle(rover, broadcast)
	local on = not rover.underground_lights_on
	for _, other in ipairs(broadcast and rover.city.labels.RCConstructor or { rover }) do
		other.underground_lights_on = on or nil
		next_search[other] = nil
		results[other] = nil
		if not on then
			RemoveSite(other)
		end
	end
end

-- Automated Mode brings left-over cargo back to a depot as soon as there is nothing to build. Between two lights the rover keeps
-- its Polymers instead. The original may sleep: it is called as a tail call, so no function of the mod is in a saved thread.
function UL.KeepsCargo(rover)
	if not rover.underground_lights_on or not UndergroundMap or rover:GetMap() ~= UndergroundMap
		or GameTime() < (next_search[rover] or 0) then
		return false
	end
	local polymers = rover:GetStoredAmount(resource)
	return polymers > 0 and rover:GetStoredAmount() == polymers and not UL.MissingPolymers(UndergroundMap, rover)
end

local rover_class = rawget(_G, "RCConstructor")
local orig_Unload = rover_class and rover_class.Automation_Unload or (rawget(_G, "RCTransport") or empty_table).Automation_Unload
if type(orig_Unload) == "function" then
	function rover_class:Automation_Unload(...)
		if UL.KeepsCargo(self) then
			return
		end
		return orig_Unload(self, ...)
	end
end

---------------------------------------------------------------- RC Constructor for every sponsor

local template_id, cargo_id = "RCConstructorBuilding", "RCConstructor"
local orig_conditions, orig_rules

-- Only the preset data in memory changes, so nothing of it is left in a savegame without the mod. The one saved thing is the
-- cargo entry's lock; without the mod the preset's own sponsor rule still applies.
function UL.UpdateSponsorLock()
	local open = Option("AnySponsor", true) ~= false
	local template = (rawget(_G, "BuildingTemplates") or empty_table)[template_id]
	if template then
		orig_conditions = orig_conditions or template.sponsor_conditions or empty_table
		template.sponsor_conditions = open and {} or orig_conditions
	end
	local preset = (rawget(_G, "CargoPreset") or empty_table)[cargo_id]
	if preset then
		orig_rules = orig_rules or preset.TransportationRules
		preset.TransportationRules = not open and orig_rules or nil
	end
	local def = table.find_value(rawget(_G, "ResupplyItemDefinitions") or empty_table, "id", cargo_id)
	if def and open and def.locked then
		def.locked = false
		def.underground_lights_unlocked = true
	elseif def and not open and def.underground_lights_unlocked then
		def.locked = nil
		def.underground_lights_unlocked = nil
	end
end

function OnMsg.LoadGame()
	ForgetMap()
	UL.UpdateSponsorLock()
end

function OnMsg.PostNewGame()
	ForgetMap()
	UL.UpdateSponsorLock()
end

function OnMsg.ApplyModOptions(mod_id)
	if mod_id == CurrentModId then
		UL.UpdateSponsorLock()
	end
end

---------------------------------------------------------------- infopanel button

function UL.ButtonText(rover)
	local result = rover.underground_lights_on and UL.Result(rover)
	return "This rover builds Light Tripods in the dark parts of the underground it can drive to, one at a time. Each one costs 1 Polymer.\n\nCurrent Status: "
		.. (rover.underground_lights_on and "On" or "Off")
		.. (result and "\nNow: " .. result or "")
end

-- as the game's own on/off button: green while on, red while off, and the icon shows what a click does
function UL.ButtonLook(rover)
	if rover.underground_lights_on then
		return "UI/IconsRemaster/IPButtons/turn_off.tga", "green"
	end
	return "UI/IconsRemaster/IPButtons/turn_on.tga", "red"
end

function UL.AddButton(dlg, rover)
	local parent = rawget(dlg, "idMainButtons") or dlg:ResolveId("idMainButtons")
	if not parent then
		return
	end
	local button = InfopanelButton:new({
		RolloverTitle = Untranslated("Light up the underground"),
		RolloverText = Untranslated(UL.ButtonText(rover)),
		RolloverHint = Untranslated("<left_click> Toggle\n<em>Ctrl + <left_click></em> Toggle for all RC Constructors underground"),
		RolloverHintGamepad = Untranslated("<ButtonA> Toggle\n<ButtonY> Toggle for all RC Constructors underground"),
		Icon = (UL.ButtonLook(rover)),
		OnPress = function(self, gamepad)
			UL.Toggle(self.context, not gamepad and IsMassUIModifierPressed())
			RebuildInfopanel(self.context)
		end,
		AltPress = true,
		OnAltPress = function(self, gamepad)
			if gamepad then
				UL.Toggle(self.context, true)
				RebuildInfopanel(self.context)
			end
		end,
		OnContextUpdate = function(self, context)
			local icon, color = UL.ButtonLook(context)
			self:SetRolloverText(Untranslated(UL.ButtonText(context)))
			self:SetIcon(icon)
			self:SetRolloverImageColor(color)
		end,
	}, parent, rover)
	if button and parent.window_state == "open" then
		button:Open()
	end
end

local orig_OpenXInfopanel = OpenXInfopanel
function OpenXInfopanel(parent, context, template, ...)
	local dlg = orig_OpenXInfopanel(parent, context, template, ...)
	if dlg and context and context == SelectedObj and IsKindOf(context, "RCConstructor") and UndergroundMap
		and context:GetMap() == UndergroundMap then
		local ok, err = pcall(UL.AddButton, dlg, context)
		if not ok then
			print("UndergroundLights:", err)
		end
	end
	return dlg
end

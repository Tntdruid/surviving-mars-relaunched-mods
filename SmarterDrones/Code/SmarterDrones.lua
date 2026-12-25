-- Smarter Drones (Surviving Mars: Relaunched)
--
-- 1. Nearer supply: when a drone takes a hauling task (pick up at A, deliver to B), it checks whether the same
--    resource can be picked up somewhere that makes the whole trip (drone -> pickup -> B) clearly shorter.
--    The game's task search is round-robin, so the pickup it hands out is often not the nearest one.
-- 2. Task swap tuning: the game's own task swap (Drone:TryTaskSwap) gets more candidates and a tunable minimum gain.
--
-- 3. Urgent repairs: maintenance of a building that has stopped working (broken or out of maintenance)
--    gets the top task priority, so it goes before ordinary hauling. Leaking pipes and cables already have it.
-- 4. Hub balancing: idle drones at a hub without work are lent to a nearby hub that has been behind on work.
--    A hub keeps at least half of its drones, and lent drones return once they are idle and the work is done.
-- 5. Early recharge: a drone with a low battery recharges before it takes a new task, if a free recharger is
--    close, instead of running dry in the middle of the task.
--
-- 6. Preventive maintenance: a hub with idle drones services its most worn buildings before they reach the limit.
-- 7. Fewer depot trips: automatic balancing between two depots far apart is filtered out of the task search.
-- 8. Logistics lines in the hub infopanel: idle drones, how long the hub has been behind, open tasks and
--    what this mod has done there.
-- 9. Drones at extenders: a share of a hub's drones waits at its hub extenders instead of at the hub, so
--    distant buildings are reached sooner.
-- 10. Nearest free drone: a task found by a free drone goes to a free drone of the same hub that is clearly closer.
--
-- 1, 2 and 5 run only at the moment a drone takes a task, never while it is travelling.

local SD = {}
SmarterDrones = SD

local function Option(id, default)
	local options = CurrentModOptions
	local value = options and options[id]
	if value == nil then
		return default
	end
	return value
end

-- mirrors the game's local DroneTravelLen in Drone.lua: 2D for flying drones, connectivity estimate for ground ones
local function TravelLen(drone, target)
	if IsKindOf(drone, "FlyingObject") then
		return drone:GetDist2D(target)
	end
	return target.GetDroneApproachDist and target:GetDroneApproachDist(drone)
end

-- flags that must match between the original pickup and the replacement, so special pairings
-- (dumping sites, rocket/landscape restrictions) and depot-vs-producer behaviour stay as the game intended
local function PairingMask()
	return (const.rfSpecialDemandPairing or 0) | (const.rfSpecialSupplyPairing or 0) | (const.rfStorageDepot or 0)
		| (const.rfCanExecuteAlone or 0)
end

function SD.MinGain()
	return Option("MinGainMeters", 40) * guim
end

-- returns a better supply request and its amount, or nil
function SD.FindNearerSupply(drone)
	local s_request, d_request = drone.s_request, drone.d_request
	local amount = drone.request_amount
	local command_center = drone.command_center
	if not (s_request and d_request and amount and amount > 0) or drone.resource then
		return
	end
	if not IsValid(command_center) or not command_center:CanCommandDrones() then
		return
	end
	local s_building = s_request:GetSource(drone)
	local d_building = d_request:GetSource(drone)
	if not (IsValid(s_building) and IsValid(d_building) and s_building:IsValidPos() and d_building:IsValidPos()) then
		return
	end
	local resource = s_request:GetResource()
	if resource ~= d_request:GetResource() then
		return
	end

	local priority = s_building.GetPriorityForRequest and s_building:GetPriorityForRequest(s_request) or nil
	local candidate, cand_amount = command_center:FindSupplyRequest(drone, resource, amount, priority, nil, nil,
		d_building, drone)
	if not candidate or candidate == s_request or (cand_amount or 0) < amount or not candidate:CanAssignUnit(amount) then
		return
	end
	if candidate:IsAnyFlagSet(const.rfSuspended) then
		return
	end
	local mask = PairingMask()
	if (candidate:GetFlags() & mask) ~= (s_request:GetFlags() & mask) then
		return
	end
	local c_building = candidate:GetSource(drone)
	if not IsValid(c_building) or not c_building:IsValidPos() or c_building == s_building or c_building == d_building
		or c_building:GetMap() ~= drone:GetMap()
		or (drone.unreachable_buildings and drone.unreachable_buildings[c_building])
	then
		return
	end

	local old_leg = TravelLen(drone, s_building)
	local new_leg = TravelLen(drone, c_building)
	if not old_leg or not new_leg then
		return
	end
	local old_total = old_leg + s_building:GetDist2D(d_building)
	local new_total = new_leg + c_building:GetDist2D(d_building)
	if new_total + SD.MinGain() > old_total then
		return
	end
	return candidate, amount
end

---------------------------------------------------------------- fewer depot-to-depot trips

local function StorageMode(building, resource)
	return building and building.GetResStorageMode and building:GetResStorageMode(resource)
end

-- an automatic balancing move between two depots that are far apart; moves the player asked for
-- (emptying a depot, or a depot set to stockpile) are always allowed
-- returns the destination depot when the task is a long automatic transfer, else nil
function SD.IsLongDepotTransfer(s_request, d_request, drone)
	local max_m = Option("DepotMaxDistance", 150)
	if max_m <= 0 or not s_request or not d_request then
		return
	end
	local depot = const.rfStorageDepot
	if not (s_request:IsAnyFlagSet(depot) and d_request:IsAnyFlagSet(depot)) then
		return
	end
	local s_building, d_building = s_request:GetSource(drone), d_request:GetSource(drone)
	if not (IsValid(s_building) and IsValid(d_building)) then
		return
	end
	local resource = s_request:GetResource()
	if StorageMode(s_building, resource) == "remove" or StorageMode(d_building, resource) == "stockpile" then
		return
	end
	if s_building:GetDist2D(d_building) > max_m * guim then
		return d_building
	end
end

local function CountStat(hub, key)
	if IsValid(hub) then
		hub.sd_stats = hub.sd_stats or {}
		hub.sd_stats[key] = (hub.sd_stats[key] or 0) + 1
	end
end

-- counts each depot pair at most once per sol, so drones searching again and again do not inflate the number
local function CountAvoided(hub, d_building, s_request)
	if not IsValid(hub) then
		return
	end
	hub.sd_avoided_seen = hub.sd_avoided_seen or setmetatable({}, { __mode = "k" })
	local seen = hub.sd_avoided_seen[d_building]
	if not seen then
		seen = setmetatable({}, { __mode = "k" })
		hub.sd_avoided_seen[d_building] = seen
	end
	local now = GameTime()
	if not seen[s_request] or now - seen[s_request] >= const.DayDuration then
		seen[s_request] = now
		CountStat(hub, "depot_avoided")
	end
end

local depot_retries = 4

-- the search is filtered before a drone takes the task: the drone stays free (so the hub's load stays right) and
-- searches find the next task instead. The game's own exclusion list (unreachable_buildings) hides the far depot
-- for one more search; it is restored before returning, and the C search does not yield.
local orig_FindTask = TaskRequestHub.FindTask
local function DepotFilteredFindTask(self, agent, flags, peek)
	local request, pair, resource, amount, priority = orig_FindTask(self, agent, flags, peek)
	if not pair or not IsKindOf(agent, "Drone") then
		return request, pair, resource, amount, priority
	end
	local ok, far = pcall(SD.IsLongDepotTransfer, request, pair, agent)
	if not (ok and far) then
		return request, pair, resource, amount, priority
	end
	local own_table = not agent.unreachable_buildings
	local excluded = agent.unreachable_buildings or {}
	agent.unreachable_buildings = excluded
	local added = {}
	for _ = 1, depot_retries do
		if not peek then
			CountAvoided(self, far, request)
		end
		if excluded[far] then
			break
		end
		excluded[far] = GameTime()
		added[#added + 1] = far
		request, pair, resource, amount, priority = orig_FindTask(self, agent, flags, peek)
		ok, far = pcall(SD.IsLongDepotTransfer, request, pair, agent)
		if not (ok and far) then
			break
		end
	end
	for _, building in ipairs(added) do
		excluded[building] = nil
	end
	if own_table then
		agent.unreachable_buildings = nil
	end
	if ok and far then
		return -- only long depot transfers left: no task
	end
	return request, pair, resource, amount, priority
end

---------------------------------------------------------------- nearest free drone takes the task

-- The task search does not look at distance: whichever free drone asks first gets the task, even when another
-- free drone (for example one waiting at a hub extender) is right next to it. A task found by a free drone goes
-- to a free drone of the same hub that is clearly closer, given the way TryTakeTask would give it.
local handover_pct = 75 -- the closer drone's trip must be at most this share of the asking drone's trip

local function IsFreeDrone(drone)
	local cmd = drone.command
	if cmd ~= "Idle" and not (cmd == "GoHome" and drone.can_take_task_on_the_way) then
		return false
	end
	return not drone.resource and not drone.holder and not drone:IsDisabled()
		and drone.battery > g_Consts.DroneEmergencyPower * 2 and drone:CanBeControlled()
end

function SD.FindCloserFreeDrone(hub, agent, request)
	local target = request:GetSource(agent)
	if not IsValid(target) or not agent:IsValidPos() then
		return
	end
	-- cheap 2D distance first; the path estimate only for the best candidate
	local agent_2d = agent:GetDist2D(target)
	local mapslot = agent:GetMapSlot()
	local best, best_2d
	for _, drone in ipairs(hub.drones or empty_table) do
		if drone ~= agent and drone.command_center == hub and drone:IsValidPos() and drone:GetMapSlot() == mapslot
			and IsFreeDrone(drone) and not (drone.unreachable_buildings and drone.unreachable_buildings[target])
		then
			local d = drone:GetDist2D(target)
			if d * 100 <= agent_2d * handover_pct and (not best or d < best_2d) then
				best, best_2d = drone, d
			end
		end
	end
	if not best then
		return
	end
	local agent_len, best_len = TravelLen(agent, target), TravelLen(best, target)
	if agent_len and best_len and best_len * 100 <= agent_len * handover_pct
		and agent_len - best_len >= SD.MinGain()
	then
		return best
	end
end

function TaskRequestHub:FindTask(agent, flags, peek)
	local request, pair, resource, amount, priority = DepotFilteredFindTask(self, agent, flags, peek)
	if peek or not request or not IsKindOf(agent, "Drone") or not Option("NearestDrone", true)
		or not IsFreeDrone(agent) or agent.command_center ~= self
	then
		return request, pair, resource, amount, priority
	end
	local ok, closer = pcall(SD.FindCloserFreeDrone, self, agent, request)
	if not (ok and closer) then
		return request, pair, resource, amount, priority
	end
	if request:IsAnyFlagSet(const.rfWork) then
		closer:SetCommand("Work", request, resource, amount)
	else
		closer:SetCommand("PickUp", request, pair, resource, amount, false, "swappable")
	end
	CountStat(self, "handed_over")
	-- no task for the asking drone this time: the closer drone assigns the request only once its command runs,
	-- so a new search now could hand out the same request twice
end

-- kept so a save made with an older version, where a drone was in this command, still loads
function Drone:SmarterDronesSkipTask()
	Sleep(1000)
end

local orig_TryTaskSwap = Drone.TryTaskSwap
function Drone:TryTaskSwap(...)
	if const.DroneTaskSwapEnabled then
		const.DroneTaskSwapMinGain = SD.MinGain()
	end
	orig_TryTaskSwap(self, ...) -- on a swap this does not return

	if not Option("NearerSupply", true) or self.command ~= "PickUp" then
		return
	end
	local ok, candidate, amount = pcall(SD.FindNearerSupply, self)
	if not ok or not candidate then
		return
	end
	-- same pattern as the game's swap: the PickUp destructor returns the old requests, the new PickUp assigns the
	-- new ones; "swapped" keeps it from evaluating again, so it cannot loop
	self:SetCommand("PickUp", candidate, self.d_request, candidate:GetResource(), amount, false, "swapped")
end

---------------------------------------------------------------- early recharge

local recharge_max_value = 150 -- recharger score (see the game's recharge_eval): free and about 150 m away at most

function SD.ShouldRechargeEarly(drone)
	local pct = Option("RechargeAtPct", 30)
	if pct <= 0 or drone.resource or not drone.battery or not drone.battery_max then
		return
	end
	if drone.battery > MulDivRound(drone.battery_max, pct, 100) then
		return
	end
	local command_center = drone.command_center
	if not IsValid(command_center) or command_center:ProvidesRemoteBatteryCharging() then
		return
	end
	local recharger, value = drone:PickRechargeStation()
	if recharger and value and value <= recharge_max_value then
		return recharger
	end
end

local orig_TryTakeTask = Drone.TryTakeTask
function Drone:TryTakeTask(command_center, ...)
	local ok, recharger = pcall(SD.ShouldRechargeEarly, self)
	if ok and recharger then
		self:SetCommand("EmergencyPower", recharger) -- the game's own recharge command; does not return
	end
	return orig_TryTakeTask(self, command_center, ...)
end

---------------------------------------------------------------- urgent repairs

function SD.IsUrgentRepair(building)
	local mode = Option("UrgentRepairs", "All broken buildings")
	if mode == "Off" then
		return false
	end
	if not (building.is_malfunctioned or building.is_need_maintenance) then
		return false
	end
	if mode == "Life support and power" then
		return IsKindOfClasses(building, "WaterProducer", "AirProducer", "ElectricityProducer")
	end
	return true
end

-- the root implementation; subclasses with their own priority rules keep them
local orig_GetPriorityForRequest = TaskRequester.GetPriorityForRequest
function TaskRequester:GetPriorityForRequest(req)
	local lookup = self.maintenance_request_lookup
	if lookup and lookup[req] and SD.IsUrgentRepair(self) then
		return const.MaxBuildingPriority
	end
	return orig_GetPriorityForRequest(self, req)
end

-- request priorities are read when a building joins a hub, so re-join to apply a change (as SetPriority does);
-- oldp < newp keeps the hub from resetting drones already on their way
function SD.RefreshPriorities(building)
	if not IsValid(building) then
		return
	end
	for _, center in ipairs(building.command_centers or empty_table) do
		center:RemoveBuilding(building, 0, 1)
		center:AddBuilding(building)
	end
end

local function WrapStateChange(class, method)
	local orig = class[method]
	if not orig then
		return
	end
	class[method] = function(self, ...)
		local was = SD.IsUrgentRepair(self)
		local res = orig(self, ...)
		if SD.IsUrgentRepair(self) ~= was then
			SD.RefreshPriorities(self)
		end
		return res
	end
end
WrapStateChange(RequiresMaintenance, "SetMalfunction")
WrapStateChange(RequiresMaintenance, "SetNeedsMaintenanceState")
WrapStateChange(RequiresMaintenance, "Repair")

function SD.RefreshAllPriorities()
	AllMapsForEach(true, "RequiresMaintenance", function(obj)
		if obj.maintenance_request_lookup and (obj.is_malfunctioned or obj.is_need_maintenance) then
			SD.RefreshPriorities(obj)
		end
	end)
end

function OnMsg.LoadGame()
	SD.RefreshAllPriorities()
end

function OnMsg.ApplyModOptions(mod_id)
	if mod_id == CurrentModId then
		SD.RefreshAllPriorities()
	end
end

---------------------------------------------------------------- hub balancing

local balance_cooldown = const.HourDuration * 4 -- a hub gives or gets drones at most this often

local function IsBalanceHub(hub)
	return IsKindOf(hub, "DroneHub") and IsValid(hub) and hub:CanCommandDrones() and hub.are_requesters_connected
end

local function IdleDrones(hub)
	local list = {}
	for _, drone in ipairs(hub.drones) do
		if drone.command == "Idle" and not drone.resource and not drone:IsDisabled() then
			list[#list + 1] = drone
		end
	end
	return list
end

local function CanReach(drone, target)
	if IsKindOf(drone, "FlyingObject") or not target.GetDroneApproachDist then
		return true -- hub extenders are no task requesters and have no approach estimate
	end
	return target:GetDroneApproachDist(drone) and true
end

-- A moved drone is on loan: it remembers the hub it came from and the hub it was lent to. If it is at any other
-- hub, the player or the game has moved it since, and the loan no longer counts.
Drone.sd_home_hub = false
Drone.sd_lent_to = false

local min_keep = 3 -- a hub never lends its last drones
local keep_pct = 50 -- share of its own drones (at the hub or lent out) a hub always keeps

local function LoanHome(drone)
	local home = drone.sd_home_hub
	if home and IsValid(home) and drone.sd_lent_to == drone.command_center then
		return home
	end
end

-- how many drones must stay at each hub
local function DronesToKeep(hubs)
	local own = {}
	for _, hub in ipairs(hubs) do
		for _, drone in ipairs(hub.drones) do
			local home = LoanHome(drone) or hub
			own[home] = (own[home] or 0) + 1
		end
	end
	local keep = {}
	for _, hub in ipairs(hubs) do
		keep[hub] = Max(min_keep, ((own[hub] or 0) * keep_pct + 99) // 100)
	end
	return keep
end

local function MoveDrone(drone, from, to)
	local home = LoanHome(drone) or from
	drone:SetCommandCenterUser(to)
	drone.sd_home_hub = home ~= to and home
	drone.sd_lent_to = home ~= to and to
	CountStat(from, "drones_out")
	CountStat(to, "drones_in")
end

-- lent drones go home when they are idle and the hub that borrowed them keeps up with its work
local function ReturnLentDrones(hubs, keep, max_move, now)
	for _, hub in ipairs(hubs) do
		if not hub.behind_since and hub:GetDroneLoad() == "low"
			and now - (hub.sd_balance_time or -balance_cooldown) >= balance_cooldown
		then
			local moved = 0
			for _, drone in ipairs(IdleDrones(hub)) do
				if moved >= max_move or #hub.drones <= keep[hub] then
					break
				end
				local home = LoanHome(drone)
				if home and keep[home] and home:CanHaveMoreDrones() and CanReach(drone, home) then
					MoveDrone(drone, hub, home)
					moved = moved + 1
				end
			end
		end
	end
end

function SD.BalanceHubs(map)
	local max_move = Option("BalanceDrones", 2)
	local city = map and map.City
	if max_move <= 0 or not city then
		return
	end
	local now = GameTime()
	local max_dist = GetDroneRestrictRadius(map)
	local hubs = {}
	for _, hub in ipairs(city.labels.DroneControl or empty_table) do
		if IsBalanceHub(hub) and hub:GetMap() == map then
			hubs[#hubs + 1] = hub
		end
	end
	local keep = DronesToKeep(hubs)
	ReturnLentDrones(hubs, keep, max_move, now)
	for _, receiver in ipairs(hubs) do
		local load = receiver:GetDroneLoad()
		if (load == "medium" or load == "high") and receiver:CanHaveMoreDrones()
			and now - (receiver.sd_balance_time or -balance_cooldown) >= balance_cooldown
		then
			local best, best_dist, best_idle
			for _, donor in ipairs(hubs) do
				if donor ~= receiver and not donor.behind_since and donor:GetDroneLoad() == "low"
					and now - (donor.sd_balance_time or -balance_cooldown) >= balance_cooldown
				then
					local dist = donor:GetDist2D(receiver)
					if dist <= max_dist and (not best or dist < best_dist) then
						local idle = IdleDrones(donor)
						-- one idle drone and the donor's own share stay
						if #idle >= 2 and #donor.drones > keep[donor] then
							best, best_dist, best_idle = donor, dist, idle
						end
					end
				end
			end
			if best then
				local count = Min(max_move, #best_idle - 1, #best.drones - keep[best],
					receiver:GetMaxDrones() - #receiver.drones)
				local moved = 0
				for _, drone in ipairs(best_idle) do
					if moved >= count then
						break
					end
					if CanReach(drone, receiver) then
						MoveDrone(drone, best, receiver)
						moved = moved + 1
					end
				end
				if moved > 0 then
					best.sd_balance_time = now
					receiver.sd_balance_time = now
				end
			end
		end
	end
end

MapGameTimeRepeat("SmarterDronesBalance", const.HourDuration, function(dt, map)
	local ok, err = pcall(SD.BalanceHubs, map)
	if not ok then
		print("SmarterDrones: hub balancing failed:", err)
	end
end)

---------------------------------------------------------------- preventive maintenance

local maintenance_per_hub = 3 -- at most this many early maintenances per hub per hour

local function CanMaintainEarly(bld, pct)
	if not IsKindOf(bld, "RequiresMaintenance") or not IsValid(bld) then
		return false
	end
	if bld.maintenance_phase or bld.is_malfunctioned or bld.is_need_maintenance or bld.exceptional_circumstances
		or bld.destroyed or not bld:DoesRequireMaintenance() or bld:IsMaintenancePrevented()
		or not bld.maintenance_request_lookup or not bld:CanBeServiced()
	then
		return false
	end
	local threshold = bld.maintenance_threshold_current or 0
	if threshold <= 0 or bld.accumulated_maintenance_points * 100 < threshold * pct then
		return false
	end
	-- only when the maintenance resource is in reach, so the building does not sit waiting for it
	if bld:DoesMaintenanceRequireResources() and not bld:HasAvailableSupplyInRange(bld.maintenance_resource_type) then
		return false
	end
	return true
end

function SD.PreventiveMaintenance(map)
	local pct = Option("PreventivePct", 70)
	local city = map and map.City
	if pct <= 0 or pct >= 100 or not city then
		return
	end
	for _, hub in ipairs(city.labels.DroneControl or empty_table) do
		if IsBalanceHub(hub) and hub:GetMap() == map and hub:GetDroneLoad() == "low" and not hub.behind_since then
			local free = #IdleDrones(hub)
			local budget = Min(maintenance_per_hub, free - 1) -- keep a drone free for new work
			if budget > 0 then
				local candidates = {}
				for _, bld in ipairs(hub.connected_task_requesters or empty_table) do
					if CanMaintainEarly(bld, pct) then
						candidates[#candidates + 1] = bld
					end
				end
				-- the most worn first
				table.sort(candidates, function(a, b)
					return a.accumulated_maintenance_points * b.maintenance_threshold_current
						> b.accumulated_maintenance_points * a.maintenance_threshold_current
				end)
				for i = 1, Min(budget, #candidates) do
					candidates[i]:RequestMaintenance() -- the same call the game uses when the player orders maintenance
					CountStat(hub, "maintenance")
				end
			end
		end
	end
end

MapGameTimeRepeat("SmarterDronesMaintenance", const.HourDuration, function(dt, map)
	local ok, err = pcall(SD.PreventiveMaintenance, map)
	if not ok then
		print("SmarterDrones: preventive maintenance failed:", err)
	end
end)

---------------------------------------------------------------- drones stationed at hub extenders

-- replaces a Drone method in Drone and in every drone class that holds a copy of it (classes get copies of
-- inherited methods once they are built)
local function ReplaceDroneMethod(name, new_func)
	local orig = rawget(Drone, name) or Drone[name]
	if type(orig) ~= "function" then
		print("SmarterDrones: Drone." .. name .. " is not a Lua method; not replaced")
		return
	end
	for _, class in pairs(g_Classes) do
		if type(class) == "table" and (class == Drone or class.__ancestors and class.__ancestors.Drone)
			and rawget(class, name) == orig
		then
			class[name] = new_func
		end
	end
	Drone[name] = new_func
	return orig
end

Drone.sd_anchor = false -- the extender an idle drone waits at, or false for the hub itself

-- the working extenders linked to a hub, also through other extenders
local function CollectExtenders(node, list)
	for _, extender in ipairs(node.linked_extenders or empty_table) do
		if IsValid(extender) and extender.working and not list[extender] then
			list[extender] = true
			list[#list + 1] = extender
			CollectExtenders(extender, list)
		end
	end
	return list
end

local function ValidAnchor(drone)
	local anchor = drone.sd_anchor
	if anchor and IsValid(anchor) and anchor.working and IsValid(drone.command_center)
		and anchor:GetCommandCenter() == drone.command_center
	then
		return anchor
	end
end

-- hands out a share of each hub's drones to its extenders, evenly; drones keep their extender while it needs them
function SD.StationAtExtenders(map)
	local pct = Option("ExtenderDronesPct", 20)
	local city = map and map.City
	if not city then
		return
	end
	for _, hub in ipairs(city.labels.DroneControl or empty_table) do
		if IsValid(hub) and hub:GetMap() == map and hub.drones then
			local extenders = pct > 0 and CollectExtenders(hub, {}) or empty_table
			local count = #extenders > 0 and (#hub.drones * pct) // 100 or 0
			local quota = {}
			for i, extender in ipairs(extenders) do
				quota[extender] = count // #extenders + (i <= count % #extenders and 1 or 0)
			end
			local unassigned = {}
			for _, drone in ipairs(hub.drones) do
				local anchor = ValidAnchor(drone)
				if anchor and (quota[anchor] or 0) > 0 then
					quota[anchor] = quota[anchor] - 1
				else
					drone.sd_anchor = false
					unassigned[#unassigned + 1] = drone
				end
			end
			local next_drone = 1
			for _, extender in ipairs(extenders) do
				while quota[extender] > 0 and next_drone <= #unassigned do
					local drone = unassigned[next_drone]
					next_drone = next_drone + 1
					if CanReach(drone, extender) then
						drone.sd_anchor = extender
						quota[extender] = quota[extender] - 1
					end
				end
			end
		end
	end
end

MapGameTimeRepeat("SmarterDronesExtenders", const.HourDuration, function(dt, map)
	local ok, err = pcall(SD.StationAtExtenders, map)
	if not ok then
		print("SmarterDrones: extender stationing failed:", err)
	end
end)

function SD.RefreshStations()
	for _, map in ipairs(LoadedMaps or empty_table) do
		pcall(SD.StationAtExtenders, map)
	end
end

function OnMsg.ApplyModOptions(mod_id)
	if mod_id == CurrentModId then
		SD.RefreshStations()
	end
end

-- An idle drone stationed at an extender stays there. The game's Idle sends a drone home whenever it is far from
-- the hub, so GoHome is the one place to change: it walks to the extender, and a drone already there waits as a
-- free drone (it takes tasks, as drones on their way home do), then hands back to Idle for its usual checks.
-- IsCloser2D and other engine (C) methods are not Lua class members and must not be replaced.
local extender_wait = 10000

local orig_GoHome
orig_GoHome = ReplaceDroneMethod("GoHome", function(self, min, max, pos, ui_str_override, clear_space)
	local anchor = not pos and not clear_space and ValidAnchor(self)
	if not anchor then
		return orig_GoHome(self, min, max, pos, ui_str_override, clear_space)
	end
	if self:GetDist2D(anchor) > self.command_center.distance_to_provoke_go_home_cmd then
		return orig_GoHome(self, min, max, anchor, ui_str_override, clear_space)
	end
	self.override_ui_status = "Idle"
	self.can_take_task_on_the_way = true
	self:PushDestructor(function(self)
		self.override_ui_status = nil
		self.can_take_task_on_the_way = false
	end)
	self:SetState("idle")
	local waited = 0
	while waited < extender_wait and ValidAnchor(self) == anchor do
		self:TryTakeTaskOnTheWay() -- changes the command (and does not return) when it finds a task
		Sleep(1000)
		waited = waited + 1000
	end
	self:PopAndCallDestructor()
end)

local function StationedCount(hub)
	local n = 0
	for _, drone in ipairs(hub.drones or empty_table) do
		if ValidAnchor(drone) then
			n = n + 1
		end
	end
	return n
end

---------------------------------------------------------------- logistics lines in the hub infopanel

local function FormatHours(time)
	local hours = time // const.HourDuration
	if hours >= 24 then
		return string.format("%d sol %d h", hours // 24, hours % 24)
	end
	return string.format("%d h", hours)
end

-- whether this hub's drones can pick the resource up anywhere (mirrors TaskRequester:HasAvailableSupplyInRange,
-- but for one hub)
local function HubHasSupply(hub, resource)
	for priority = -1, const.MaxBuildingPriority do
		local queues = hub.supply_queues and hub.supply_queues[priority]
		for _, req in ipairs(queues and queues[resource] or empty_table) do
			local min = req:IsAnyFlagSet(const.rfWaitToFill) and const.ResourceScale - 1 or 0
			if req:GetTargetAmount() > min and not req:IsAnyFlagSet(const.rfSuspended) then
				return true
			end
		end
	end
	return false
end

local function SortedCounts(counts)
	local list = {}
	for resource, count in pairs(counts) do
		list[#list + 1] = { resource = resource, count = count }
	end
	table.sort(list, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		return a.resource < b.resource
	end)
	return list
end

-- open tasks, split into those a drone could do now (work, or a delivery whose resource is in reach) and those
-- waiting for a resource the hub's drones cannot get; returns both lists and both totals
function SD.WaitingTasks(hub)
	local for_drones, for_resources = {}, {}
	local n_drones, n_resources = 0, 0
	local supply_cache = {}
	for priority = -1, const.MaxBuildingPriority do
		for _, request in ipairs(hub.priority_queue and hub.priority_queue[priority] or empty_table) do
			if request:GetTargetAmount() > 0 and not request:IsAnyFlagSet(const.rfSuspended)
				and not request:IsAnyFlagSet(const.rfStorageDepot) and request:CanAssignUnit()
			then
				local resource = request:GetResource()
				local doable = request:IsAnyFlagSet(const.rfWork)
				if not doable then
					if supply_cache[resource] == nil then
						supply_cache[resource] = HubHasSupply(hub, resource)
					end
					doable = supply_cache[resource]
				end
				if doable then
					for_drones[resource] = (for_drones[resource] or 0) + 1
					n_drones = n_drones + 1
				else
					for_resources[resource] = (for_resources[resource] or 0) + 1
					n_resources = n_resources + 1
				end
			end
		end
	end
	return SortedCounts(for_drones), n_drones, SortedCounts(for_resources), n_resources
end

local function ResourceName(resource)
	if resource == "repair" then
		return "Repair"
	end
	local def = Resources and Resources[resource]
	if def and def.display_name then
		return _InternalTranslate(def.display_name)
	end
	return tostring(resource)
end

function SD.LogisticsText(hub)
	local lines = {}
	local enabled = hub:GetEnabledDronesCount()
	lines[#lines + 1] = string.format("Idle drones<right>%d / %d<left>", hub:GetFreeDronesCount(), enabled)
	if hub.behind_since then
		lines[#lines + 1] = string.format("Behind on work for<right>%s<left>", FormatHours(GameTime() - hub.behind_since))
	end
	local drone_tasks, n_drones, res_tasks, n_resources = SD.WaitingTasks(hub)
	local function Summary(tasks)
		local parts = {}
		for i = 1, Min(3, #tasks) do
			parts[#parts + 1] = string.format("%s %d", ResourceName(tasks[i].resource), tasks[i].count)
		end
		return "  " .. table.concat(parts, ", ")
	end
	if n_drones > 0 then
		lines[#lines + 1] = string.format("Waiting for drones<right>%d<left>", n_drones)
		lines[#lines + 1] = Summary(drone_tasks)
	end
	if n_resources > 0 then
		lines[#lines + 1] = string.format("Waiting for resources<right><yellow>%d</yellow><left>", n_resources)
		lines[#lines + 1] = Summary(res_tasks)
	end
	local stats = hub.sd_stats
	if stats then
		local parts = {}
		if (stats.drones_in or 0) > 0 then parts[#parts + 1] = string.format("+%d drones", stats.drones_in) end
		if (stats.drones_out or 0) > 0 then parts[#parts + 1] = string.format("-%d drones", stats.drones_out) end
		if (stats.maintenance or 0) > 0 then parts[#parts + 1] = string.format("%d early maintenance", stats.maintenance) end
		if (stats.depot_avoided or 0) > 0 then parts[#parts + 1] = string.format("%d far depot trips avoided", stats.depot_avoided) end
		if #parts > 0 then
			lines[#lines + 1] = "Smarter Drones: " .. table.concat(parts, ", ")
		end
	end
	-- the game's lines before ours may end right-aligned ("Available Prefabs <right>..."), so reset each line
	return "<left>" .. table.concat(lines, "\n<left>")
end

local orig_GetDronesStatusText = DroneControl.GetDronesStatusText
function DroneControl:GetDronesStatusText(...)
	local text = orig_GetDronesStatusText(self, ...)
	if not Option("LogisticsPanel", true) then
		return text
	end
	local ok, extra = pcall(SD.LogisticsText, self)
	if ok and extra and extra ~= "" then
		return text .. "\n" .. Untranslated(extra)
	end
	return text
end

-- tooltip of the hub's Drones section: what the lines mean, every open task and which features are on
local function OnOff(value)
	return value and "<green>On</green>" or "<red>Off</red>"
end

function SD.RolloverText(hub)
	-- the game's text has no trailing line break: two empty entries give one blank line before the heading
	local lines = { "", "", "<em>Smarter Drones</em>" }
	local drone_tasks, n_drones, res_tasks, n_resources = SD.WaitingTasks(hub)
	local function List(title, tasks, total)
		lines[#lines + 1] = string.format("%s<right>%d<left>", title, total)
		for _, task in ipairs(tasks) do
			lines[#lines + 1] = string.format("  %s<right>%d<left>", ResourceName(task.resource), task.count)
		end
	end
	if n_drones > 0 then
		List("Waiting for drones", drone_tasks, n_drones)
	end
	if n_resources > 0 then
		List("Waiting for resources (none in reach)", res_tasks, n_resources)
	end
	if n_drones + n_resources == 0 then
		lines[#lines + 1] = "No open tasks (depots not counted)."
	end
	local stats = hub.sd_stats or empty_table
	lines[#lines + 1] = string.format("Drones received / given<right>%d / %d<left>", stats.drones_in or 0, stats.drones_out or 0)
	lines[#lines + 1] = string.format("Early maintenance started<right>%d<left>", stats.maintenance or 0)
	lines[#lines + 1] = string.format("Far depot trips avoided<right>%d<left>", stats.depot_avoided or 0)
	lines[#lines + 1] = string.format("Tasks given to a closer drone<right>%d<left>", stats.handed_over or 0)
	local extenders = #CollectExtenders(hub, {})
	if extenders > 0 then
		lines[#lines + 1] = string.format("Drones stationed at extenders<right>%d (%d extenders)<left>", StationedCount(hub), extenders)
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = string.format("Nearer pickup<right>%s<left>", OnOff(Option("NearerSupply", true)))
	lines[#lines + 1] = string.format("Nearest free drone<right>%s<left>", OnOff(Option("NearestDrone", true)))
	lines[#lines + 1] = string.format("Urgent repairs<right>%s<left>", Option("UrgentRepairs", "All broken buildings"))
	local balance = Option("BalanceDrones", 2)
	lines[#lines + 1] = string.format("Hub balancing<right>%s<left>", balance > 0 and string.format("%d per move", balance) or OnOff(false))
	local recharge = Option("RechargeAtPct", 30)
	lines[#lines + 1] = string.format("Early recharge<right>%s<left>", recharge > 0 and string.format("below %d%%", recharge) or OnOff(false))
	local preventive = Option("PreventivePct", 70)
	lines[#lines + 1] = string.format("Preventive maintenance<right>%s<left>", preventive > 0 and string.format("from %d%%", preventive) or OnOff(false))
	local depot = Option("DepotMaxDistance", 150)
	lines[#lines + 1] = string.format("Depot trips<right>%s<left>", depot > 0 and string.format("max %d m", depot) or OnOff(false))
	local at_extenders = Option("ExtenderDronesPct", 20)
	lines[#lines + 1] = string.format("Drones at extenders<right>%s<left>", at_extenders > 0 and string.format("%d%%", at_extenders) or OnOff(false))
	lines[#lines + 1] = ""
	lines[#lines + 1] = "Counts are kept since the mod was enabled. Settings: Options - Mod Options."
	return table.concat(lines, "<newline><left>")
end

local orig_GetUISectionDroneHubRollover = DroneHubBase.GetUISectionDroneHubRollover
function DroneHubBase:GetUISectionDroneHubRollover(...)
	local text = orig_GetUISectionDroneHubRollover(self, ...)
	if not Option("LogisticsPanel", true) then
		return text
	end
	local ok, extra = pcall(SD.RolloverText, self)
	if ok and extra then
		return text .. Untranslated(extra)
	end
	return text
end

---------------------------------------------------------------- task swap candidates

-- more drones remembered as swap candidates (the game keeps 10 and reads the constant into a local at load)
function DroneControl:AddRecentTaskDrone(drone)
	local list = self.recent_task_drones
	if not list then
		list = {}
		self.recent_task_drones = list
	end
	local max = Option("SwapCandidates", 20)
	while #list >= max do
		table.remove(list, 1)
	end
	if not table.find(list, drone) then
		list[#list + 1] = drone
	end
end

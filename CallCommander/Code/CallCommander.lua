-- Call Commander (Surviving Mars: Relaunched)
--
-- When an automated RC Explorer underground has no anomaly left that it can reach, an available RC Commander on
-- the same map drives to the rubble that blocks the way, deploys its Drones there and drives back when it is cleared.
-- Anomalies underground are only revealed within 100 m of a rover or Drone, so behind a blockade there is usually none
-- to see: the nearest blockade is then cleared as well (option OpenNewAreas).
-- The game itself lets the Explorer try again when rubble is cleared (OnMsg.RubbleCleared in BaseRover.lua).
--
-- Before that, the Explorer drives into the parts of the underground it can reach and nobody has been to (option Explore).
--
-- Everything is driven from one repeating check per map. The state of a call is a plain table on the Commander
-- (call_commander_job), so it is saved with it. No game methods are replaced: an order from the player is noticed
-- because the Commander is then doing something else than the call expects, and the call is dropped.

local CC = {}
CallCommander = CC

local tick = const.HourDuration / 4
local wait_time = const.HourDuration		-- stay this long after clearing, in case the next blockade is behind it
local travel_timeout = 2 * const.DayDuration
local clear_timeout = const.DayDuration / 2	-- without progress
local retry_time = 2 * const.DayDuration	-- before rubble that could not be cleared is tried again
local arrive_dist = 12 * const.GridSpacing
local keep_out = 4							-- hexes between the rubble and the parked Commander
local max_layers = 14						-- how far out from the rubble's hexes to look for passable ground
local cell_size = 10000						-- the underground is explored in squares of 100 m, the range at which rovers reveal
local batch_size = 24						-- places compared by driving distance at a time
local search_pause = const.HourDuration		-- after a search that found no blockade

local function Option(id, default)
	local options = CurrentModOptions
	local value = options and options[id]
	if value == nil then
		return default
	end
	return value
end

function CC.Enabled()
	return Option("Enabled", true) ~= false
end

function CC.ReturnHome()
	return Option("ReturnHome", true) ~= false
end

-- automated Explorers drive into unexplored areas
function CC.Explore()
	return Option("Explore", true) ~= false
end

-- also clear blockades with no known anomaly behind them
function CC.OpenNewAreas()
	return Option("OpenNewAreas", true) ~= false
end

---------------------------------------------------------------- the rubble that blocks the way

local directions = { {1, 0}, {0, 1}, {-1, 1}, {-1, 0}, {0, -1}, {1, -1} }

local function HexKey(q, r)
	return q * 10000 + r
end

local function CanReach(map, from, to, pfclass)
	local result = ConnectivityCheck(map, from, to, pfclass, const.PathMaxImpassableSourceDist)
	return result and result ~= -1 and true or false
end

local function RubbleHexes(rubble)
	local hexes = {}
	HexShapeForEach(rubble:GetShapePoints(), rubble, function(q, r)
		hexes[#hexes + 1] = { q, r }
	end)
	return hexes
end

-- Goes outwards from the rubble hex layer by layer: fn(points, layer, touches) gets the passable points of each layer
-- and whether other rubble lies there, and returns true to stop. The rock can be larger than the hexes the game gives
-- for it, so the first layers may have no passable points.
local function ForEachLayer(map, hexes, pfclass, all_rubble, fn)
	local seen, front = {}, hexes
	for _, hex in ipairs(hexes) do
		seen[HexKey(hex[1], hex[2])] = true
	end
	for layer = 1, max_layers do
		local next_front, points, touches = {}, {}, false
		for _, hex in ipairs(front) do
			for _, dir in ipairs(directions) do
				local q, r = hex[1] + dir[1], hex[2] + dir[2]
				local key = HexKey(q, r)
				if not seen[key] then
					seen[key] = true
					next_front[#next_front + 1] = { q, r }
					if all_rubble and all_rubble[key] then
						touches = true
					else
						local x, y = HexToWorld(q, r)
						local pt = terrain.FindPassable(map, point(x, y), pfclass, const.HexSize)
						if pt then
							points[#points + 1] = pt
						end
					end
				end
			end
		end
		if fn(points, layer, touches) then
			return
		end
		front = next_front
	end
end

-- near: the Explorer reaches one side; far: the points around it that the Explorer does not reach
local function Sides(map, explorer, hexes, all_rubble)
	local near, far, touching, first = false, {}, false, nil
	ForEachLayer(map, hexes, explorer.pfclass, all_rubble, function(points, layer, touches)
		touching = touching or touches
		for _, pt in ipairs(points) do
			if CanReach(map, explorer, pt, explorer.pfclass) then
				near = true
			else
				far[#far + 1] = pt
			end
		end
		first = first or #points > 0 and layer
		return near and #far > 0 or first and layer >= first + 4
	end)
	return near, far, touching
end

-- cleared on request only: rubble without a request was cancelled by the player, except the unstable kind, which the
-- game never requests by itself
local function MayClear(rubble)
	return IsValid(rubble) and rubble:CanBeCleared() and (rubble.clear_request or rubble.requires_clearing_tech) and true or false
end

local function HasUsableDrones(center)
	for _, drone in ipairs(center.drones) do
		if not drone:IsDisabled() then
			return true
		end
	end
	return false
end

-- Another Commander is on its way, or working Drones have it in range and make progress. A parked Commander that
-- has just cleared the rubble in front of this one takes it over from where it stands.
local function IsHandled(rubble, commanders)
	for _, commander in ipairs(commanders) do
		local job = commander.call_commander_job
		if job and job.rubble == rubble then
			return true
		end
	end
	local in_range = false
	for _, center in ipairs(rubble.command_centers) do
		if IsValid(center) and center.working and HasUsableDrones(center) then
			local job = center.call_commander_job
			if job and job.state == "waiting" and rubble.clear_request then
				job.rubble = rubble
				job.state = "clearing"
				job.since = GameTime()
				job.progress = rubble:GetClearProgress()
				return true
			end
			in_range = true
		end
	end
	if not in_range or not rubble.clear_request then
		return false
	end
	local watch = rubble.call_commander_watch
	local progress = rubble:GetClearProgress()
	if not watch or watch.progress ~= progress then
		rubble.call_commander_watch = { progress = progress, time = GameTime() }
		return true
	end
	return GameTime() - watch.time <= clear_timeout
end

-- Returns the rubble to clear, or nil. Rubble blocks when the Explorer reaches one side of it and not another.
-- Best first: the other side leads to the anomaly; other rubble that blocks; rubble that touches more rubble.
function CC.FindBlockade(map, explorer, anomalies)
	local list, hexes_of, all_rubble = {}, {}, {}
	local labels = map.City.labels
	for _, label in ipairs{ "TunnelBlockerRubble", "CaveInRubble" } do
		for _, rubble in ipairs(labels[label]) do
			if IsValid(rubble) then
				local hexes = RubbleHexes(rubble)
				hexes_of[rubble] = hexes
				for _, hex in ipairs(hexes) do
					all_rubble[HexKey(hex[1], hex[2])] = true
				end
				local failed = rubble.call_commander_failed
				if MayClear(rubble) and not (failed and GameTime() - failed < retry_time) then
					list[#list + 1] = rubble
				end
			end
		end
	end

	table.sort(list, function(a, b) return explorer:GetDist2D(a) < explorer:GetDist2D(b) end)
	local best, best_rank, best_dist
	for _, rubble in ipairs(list) do
		local near, far, touches = Sides(map, explorer, hexes_of[rubble], all_rubble)
		if near and (#far > 0 or touches) then
			local rank, dist = #far > 0 and 2 or 3, max_int
			if #anomalies == 0 then
				dist = explorer:GetDist2D(rubble)
			end
			for _, anomaly in ipairs(anomalies) do
				local leads = false
				for _, pt in ipairs(far) do
					if CanReach(map, pt, anomaly, explorer.pfclass) then
						leads = true
						break
					end
				end
				local d = explorer:GetDist2D(rubble) + rubble:GetDist2D(anomaly)
				local r = leads and 1 or rank
				if r < rank or r == rank and d < dist then
					rank, dist = r, d
				end
			end
			if not best or rank < best_rank or rank == best_rank and dist < best_dist then
				best, best_rank, best_dist = rubble, rank, dist
			end
			if #anomalies == 0 and rank == 2 then
				break -- sorted by distance: nothing better follows
			end
		end
	end
	return best
end

---------------------------------------------------------------- Commanders

local parked_commands = { Idle = true, Siege = true }
local idle_drone_commands = { Idle = true, GoHome = true, Embark = true, WaitingCommand = true, Reset = true, EmergencyPower = true }

-- at least half of its usable Drones have work
local function IsBusy(commander)
	local usable, working = 0, 0
	for _, drone in ipairs(commander.drones) do
		if not drone:IsDisabled() then
			usable = usable + 1
			if not idle_drone_commands[drone.command] then
				working = working + 1
			end
		end
	end
	return working > 0 and working * 2 >= usable
end

-- why the Commander cannot take a call, or nil when it can
function CC.WhyNot(commander)
	if commander.call_commander_off then
		return "turned off"
	elseif not commander:IsValidPos() or not parked_commands[commander.command] or commander:HasCommandsInQueue() then
		return "it has other orders"
	elseif not HasUsableDrones(commander) then
		return "it has no working Drones"
	elseif not commander:CanAffordDeployDrones() then
		return "not enough Compute to deploy its Drones"
	end
	local job = commander.call_commander_job
	if job then
		return job.state ~= "waiting" and "it is already on a call" or nil
	elseif IsBusy(commander) then
		return "at least half of its Drones are working"
	end
end

function CC.IsAvailable(commander)
	return IsValid(commander) and not CC.WhyNot(commander)
end

-- where the Commander can park to clear the rubble
local function ParkingSpot(map, commander, hexes)
	local best, best_dist
	ForEachLayer(map, hexes, commander.pfclass, nil, function(points, layer)
		if layer < keep_out then
			return
		end
		for _, pt in ipairs(points) do
			local dist = commander:GetDist2D(pt)
			if (not best or dist < best_dist) and CanReach(map, commander, pt, commander.pfclass) then
				best, best_dist = pt, dist
			end
		end
		return best
	end)
	return best
end

local function Refresh(commander)
	if SelectedObj == commander then
		RebuildInfopanel(commander)
	end
end

local function SetState(job, state)
	job.state = state
	job.since = GameTime()
end

local function Drive(commander, job, state, dest)
	job.dest = dest
	SetState(job, state)
	commander:SetCommand("Goto", dest)
	job.thread = commander.command_thread -- the same thread goes on to Idle on arrival; any new order starts another
end

function CC.Dispatch(map, commander, rubble, spot)
	local old = commander.call_commander_job
	local job = {
		rubble = rubble,
		map = map,
		home = old and old.home or commander:GetPos(),
		home_sieged = commander.sieged_state,
	}
	if old then
		job.home_sieged = old.home_sieged
	end
	commander.call_commander_job = job
	if not rubble.clear_request then
		rubble:RequestClear()
	end
	commander:SetSiegedState(true) -- deploy the Drones on arrival
	Drive(commander, job, "going", spot)
	Refresh(commander)
end

function CC.EndJob(commander)
	commander.call_commander_job = nil
	Refresh(commander)
end

-- the call is over: drive back, or stay here
local function GoBack(commander, job)
	if CC.ReturnHome() and not commander:HasCommandsInQueue() then
		job.rubble = nil
		commander:SetSiegedState(job.home_sieged)
		Drive(commander, job, "returning", job.home)
		Refresh(commander)
	else
		CC.EndJob(commander)
	end
end

local function GiveUp(commander, job)
	if IsValid(job.rubble) then
		job.rubble.call_commander_failed = GameTime()
	end
	GoBack(commander, job)
end

-- driving to job.dest: "driving", "arrived", "failed", or false when it does something else (an order from the player)
local function TravelState(commander, job)
	local command = commander.command
	local own_order = commander.command_thread == job.thread
	if command == "Goto" and own_order then
		local target = commander.goto_target
		if IsPoint(target) and target:Dist2D(job.dest) > const.GridSpacing then
			return false
		end
		return GameTime() - job.since > travel_timeout and "failed" or "driving"
	elseif command == "ExitImpassable" then
		return "driving"
	elseif parked_commands[command] then
		return commander:GetDist2D(job.dest) <= arrive_dist and "arrived" or own_order and "failed"
	end
	return false
end

function CC.UpdateJob(map, commander)
	local job = commander.call_commander_job
	if job.map ~= map or not commander:IsValidPos() then
		return CC.EndJob(commander)
	end
	local state = job.state
	if state == "going" or state == "returning" then
		local travel = TravelState(commander, job)
		if not travel then
			CC.EndJob(commander)
		elseif state == "returning" then
			if travel ~= "driving" then
				CC.EndJob(commander)
			end
		elseif not IsValid(job.rubble) then -- cleared by others in the meantime
			GoBack(commander, job)
		elseif travel == "arrived" then
			SetState(job, "clearing")
			job.progress = job.rubble:GetClearProgress()
			Refresh(commander)
		elseif travel == "failed" then
			GiveUp(commander, job)
		end
		return
	end

	-- clearing or waiting: parked at the rubble with the Drones out
	if not parked_commands[commander.command] or not commander.sieged_state
		or commander:GetDist2D(job.dest) > arrive_dist then
		return CC.EndJob(commander)
	end
	if state == "clearing" then
		if not IsValid(job.rubble) then
			SetState(job, "waiting")
			Refresh(commander)
		elseif not job.rubble.clear_request then -- the player cancelled the clearing
			GoBack(commander, job)
		else
			local progress = job.rubble:GetClearProgress()
			if progress ~= job.progress then
				job.progress = progress
				job.since = GameTime()
			elseif GameTime() - job.since > clear_timeout then
				GiveUp(commander, job)
			end
		end
	elseif GameTime() - job.since > wait_time then
		GoBack(commander, job)
	end
end

---------------------------------------------------------------- Explorers

-- nil while an automated Explorer still has something to do or to try, else the revealed anomalies it cannot reach
-- (none when everything it can see is analyzed); second result: why it needs no help
function CC.StuckOn(explorer)
	if not IsValid(explorer) or not explorer:IsAutoModeEnabled() then
		return nil, "Automated Mode is off"
	elseif explorer.command ~= "Idle" or not explorer:IsValidPos() then
		return nil, "it is busy"
	end
	local unreachable = explorer:GetUnreachableObjectsTable()
	local blocked = {}
	for _, anomaly in ipairs(explorer.city.labels.Anomaly) do
		if IsValid(anomaly) and IsKindOf(anomaly, "SubsurfaceAnomaly") and anomaly.revealed and not anomaly.auto_rover then
			if not unreachable[anomaly] then
				return nil, "it has an anomaly to analyze"
			end
			blocked[#blocked + 1] = anomaly
		end
	end
	return blocked
end

-- what the last check of each Explorer came to, for the button and the log; not saved
local results = setmetatable({}, { __mode = "k" })
local next_search = setmetatable({}, { __mode = "k" })

local function SetResult(explorer, text)
	if results[explorer] ~= text then
		results[explorer] = text
		print("[CallCommander]", explorer.name or "RC Explorer", "-", text)
	end
end

function CC.Result(explorer)
	return results[explorer]
end

---------------------------------------------------------------- exploring

-- saved with the game: the squares a rover, Drone or building has been close to, and those an Explorer failed to get to
GameVar("CallCommander_Explored", function()
	return { cells = {}, failed = {} }
end)

local cell_points = false	-- [key] = a passable point in the square, for the squares that have one; not saved
local cell_points_map = false
local next_explore = setmetatable({}, { __mode = "k" })

function OnMsg.RubbleCleared()
	next_search = setmetatable({}, { __mode = "k" })
	next_explore = setmetatable({}, { __mode = "k" })
	cell_points = false
	CallCommander_Explored.failed = {}
end

function OnMsg.LoadGame()
	cell_points = false
end

function OnMsg.NewGame()
	cell_points = false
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

local function MarkAround(obj, points, cells)
	if not IsValid(obj) or not obj:IsValidPos() then
		return
	end
	local x, y = obj:GetPos():xy()
	local cx, cy = x // cell_size, y // cell_size
	for i = cx - 1, cx + 1 do
		for j = cy - 1, cy + 1 do
			local key = CellKey(i, j)
			if points[key] and not cells[key] and obj:GetDist2D(points[key]) <= cell_size then
				cells[key] = true
			end
		end
	end
end

function CC.MarkExplored(map, pfclass)
	local points, cells = CellPoints(map, pfclass), CallCommander_Explored.cells
	local labels = map.City.labels
	for _, obj in ipairs(labels.DepositRevealer) do
		MarkAround(obj, points, cells)
	end
	for _, obj in ipairs(labels.Building) do
		MarkAround(obj, points, cells)
	end
end

-- the closest unexplored place by driving distance, among the closest ones on the map that can be reached
function CC.FindUnexplored(map, explorer)
	local explored = CallCommander_Explored
	local taken = {}
	for _, other in ipairs(map.City.labels.ExplorerRover) do
		local trip = other ~= explorer and other.call_commander_trip
		if trip then
			taken[trip.key] = true
		end
	end
	local list = {}
	for key, pt in pairs(CellPoints(map, explorer.pfclass)) do
		if not explored.cells[key] and not explored.failed[key] and not taken[key] then
			list[#list + 1] = { key = key, pt = pt, dist = explorer:GetDist2D(pt) }
		end
	end
	table.sort(list, function(a, b)
		if a.dist ~= b.dist then
			return a.dist < b.dist
		end
		return a.key < b.key
	end)
	for first = 1, #list, batch_size do
		local dests = {}
		for i = first, Min(#list, first + batch_size - 1) do
			dests[#dests + 1] = list[i].pt
		end
		local conn = ConnectivityCheckAll(map, explorer, dests, nil, const.PathMaxImpassableSourceDist)
		if conn and #conn == #dests then
			local best
			for i, dist in ipairs(conn) do
				if dist >= 0 and (not best or dist < conn[best]) then
					best = i
				end
			end
			if best then
				return list[first + best - 1]
			end
		end
	end
end

-- sends the Explorer to an unexplored place; false when there is none it can reach
local function StartTrip(map, explorer)
	if GameTime() < (next_explore[explorer] or 0) then
		return false
	end
	local place = CC.FindUnexplored(map, explorer)
	if not place then
		next_explore[explorer] = GameTime() + search_pause
		return false
	end
	explorer:SetCommand("Goto", place.pt)
	explorer.call_commander_trip = { key = place.key, dest = place.pt, thread = explorer.command_thread, since = GameTime() }
	return true
end

-- an anomaly the Explorer has not tried yet turned up on the way
local function HasNewAnomaly(explorer)
	local unreachable = explorer:GetUnreachableObjectsTable()
	for _, anomaly in ipairs(explorer.city.labels.Anomaly) do
		if IsValid(anomaly) and IsKindOf(anomaly, "SubsurfaceAnomaly") and anomaly.revealed and not anomaly.auto_rover
			and not unreachable[anomaly] then
			return true
		end
	end
	return false
end

-- true while the Explorer is still driving
function CC.UpdateTrip(explorer)
	local trip = explorer.call_commander_trip
	if explorer.command_thread ~= trip.thread then -- an order from the player, or something happened to it
		explorer.call_commander_trip = nil
		return false
	end
	if explorer.command == "Goto" then
		local late = GameTime() - trip.since > travel_timeout
		if late then
			CallCommander_Explored.failed[trip.key] = true
		end
		if late or not explorer:IsAutoModeEnabled() or not CC.Enabled() or not CC.Explore() or HasNewAnomaly(explorer) then
			explorer.call_commander_trip = nil
			explorer:SetCommand("Idle") -- the game's automation takes it from here
			return false
		end
		return true
	end
	if explorer:GetDist2D(trip.dest) > cell_size then
		CallCommander_Explored.failed[trip.key] = true
	else
		CallCommander_Explored.cells[trip.key] = true
	end
	explorer.call_commander_trip = nil
	return false
end

function CC.Update(map)
	if not map or map ~= UndergroundMap or not map.City then
		return
	end
	local labels = map.City.labels
	local commanders = labels.RCRover or empty_table
	for _, commander in ipairs(commanders) do
		if IsValid(commander) and commander.call_commander_job then
			CC.UpdateJob(map, commander)
		end
	end
	local driving = {}
	for _, explorer in ipairs(labels.ExplorerRover) do
		if IsValid(explorer) and explorer.call_commander_trip then
			driving[explorer] = CC.UpdateTrip(explorer)
		end
	end
	if not CC.Enabled() or not g_RoverAIResearched then
		return
	end
	local first = labels.ExplorerRover and labels.ExplorerRover[1]
	if first and CC.Explore() then
		CC.MarkExplored(map, first.pfclass)
	end

	local available = {}
	for _, commander in ipairs(commanders) do
		if CC.IsAvailable(commander) then
			available[#available + 1] = commander
		end
	end
	for _, explorer in ipairs(labels.ExplorerRover) do
		local anomalies, reason = CC.StuckOn(explorer)
		local exploring = driving[explorer] or anomalies and CC.Explore() and StartTrip(map, explorer)
		if exploring then
			SetResult(explorer, "exploring")
		end
		if exploring and (not anomalies or #anomalies == 0) then
			-- open new areas only when there is nothing left to explore
		elseif anomalies and #anomalies == 0 and not CC.OpenNewAreas() then
			SetResult(explorer, "nothing left to explore or analyze")
		elseif not anomalies then
			next_search[explorer] = nil
			if IsValid(explorer) then
				SetResult(explorer, "needs no help: " .. reason)
			end
		elseif #available == 0 then
			SetResult(explorer, #commanders == 0 and "no RC Commander underground" or "no RC Commander is available")
		elseif GameTime() >= (next_search[explorer] or 0) then
			local rubble = CC.FindBlockade(map, explorer, anomalies)
			if not rubble then
				next_search[explorer] = GameTime() + search_pause
				SetResult(explorer, "found no blockade that can be cleared")
			elseif IsHandled(rubble, commanders) then
				SetResult(explorer, "the blockade is already being cleared")
			else
				table.sort(available, function(a, b) return a:GetDist2D(rubble) < b:GetDist2D(rubble) end)
				local hexes = RubbleHexes(rubble)
				local sent
				for i, commander in ipairs(available) do
					local spot = ParkingSpot(map, commander, hexes)
					if spot then
						table.remove(available, i)
						CC.Dispatch(map, commander, rubble, spot)
						sent = true
						break
					end
				end
				SetResult(explorer, sent and "an RC Commander is on its way" or "no RC Commander can reach the blockade")
			end
		end
	end
end

MapGameTimeRepeat("CallCommander", tick, function(dt, map)
	CC.Update(map)
end)

---------------------------------------------------------------- infopanel button

local job_text = {
	going = "on the way to a blockade",
	clearing = "clearing a blockade",
	waiting = "waiting for the next blockade",
	returning = "driving back",
}

function CC.ButtonText(commander)
	local job = commander.call_commander_job
	local why = not job and not commander.call_commander_off and CC.WhyNot(commander)
	local lines = ""
	for _, explorer in ipairs(commander.city.labels.ExplorerRover) do
		local result = CC.Result(explorer)
		if result then
			lines = lines .. "\n" .. (explorer.name or "RC Explorer") .. ": " .. result
		end
	end
	return "When an automated RC Explorer is stopped by a cave-in or a collapsed tunnel, this rover drives there and clears it, unless its Drones are busy.\n\nCurrent Status: "
		.. (commander.call_commander_off and "Off" or "On")
		.. (job and "\nNow: " .. (job_text[job.state] or "") or "")
		.. (why and "\nNot available: " .. why or "")
		.. (lines ~= "" and "\n" .. lines or "")
end

function CC.Toggle(commander, broadcast)
	local off = not commander.call_commander_off
	for _, rover in ipairs(broadcast and commander.city.labels.RCRover or { commander }) do
		rover.call_commander_off = off or nil
	end
end

function CC.AddButton(dlg, commander)
	local parent = rawget(dlg, "idMainButtons") or dlg:ResolveId("idMainButtons")
	if not parent then
		return
	end
	local off = commander.call_commander_off
	local button = InfopanelButton:new({
		RolloverTitle = Untranslated("Clear blockades for RC Explorers"),
		RolloverText = Untranslated(CC.ButtonText(commander)),
		RolloverHint = Untranslated("<left_click> Toggle\n<em>Ctrl + <left_click></em> Toggle for all RC Commanders"),
		RolloverHintGamepad = Untranslated("<ButtonA> Toggle\n<ButtonY> Toggle for all RC Commanders"),
		Icon = off and "UI/IconsRemaster/IPButtons/automated_mode_off.tga" or "UI/IconsRemaster/IPButtons/automated_mode_on.tga",
		OnPress = function(self, gamepad)
			CC.Toggle(self.context, not gamepad and IsMassUIModifierPressed())
			RebuildInfopanel(self.context)
		end,
		AltPress = true,
		OnAltPress = function(self, gamepad)
			if gamepad then
				CC.Toggle(self.context, true)
				RebuildInfopanel(self.context)
			end
		end,
		OnContextUpdate = function(self, context)
			self:SetRolloverText(Untranslated(CC.ButtonText(context)))
			self:SetIcon(context.call_commander_off and "UI/IconsRemaster/IPButtons/automated_mode_off.tga"
				or "UI/IconsRemaster/IPButtons/automated_mode_on.tga")
			self:SetRolloverImageColor(context.call_commander_off and "red" or "green")
		end,
	}, parent, commander)
	if button and parent.window_state == "open" then
		button:Open()
	end
end

local orig_OpenXInfopanel = OpenXInfopanel
function OpenXInfopanel(parent, context, template, ...)
	local dlg = orig_OpenXInfopanel(parent, context, template, ...)
	if dlg and context and context == SelectedObj and IsKindOf(context, "RCRover") and g_RoverAIResearched
		and UndergroundMap and CC.Enabled() then
		local ok, err = pcall(CC.AddButton, dlg, context)
		if not ok then
			print("CallCommander:", err)
		end
	end
	return dlg
end

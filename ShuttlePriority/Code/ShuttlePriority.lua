-- Shuttle Priority (Surviving Mars: Relaunched)
--
-- In the base game a Compute shortage of any size grounds every Shuttle. Here the Shuttle Hubs get their Compute first:
-- Shuttles keep flying as long as the colony's whole capacity covers what the working Shuttle Hubs use. Everything else
-- about the shortage stays: slow Drones, stopped labs and factories, and the notification.
--
-- The game checks GameState.ComputeShortage in three functions that decide about Shuttles. Each is run with that state
-- hidden for the length of the call; none of them sleeps, so no other code sees the change.

ShuttlePriority = rawget(_G, "ShuttlePriority") or {} -- rawget: the debug game asserts on an undefined global
local SP = ShuttlePriority

local STATE = "ComputeShortage"

-- what the working Shuttle Hubs use (Jumper Shuttle Hubs too)
function SP.HubConsumption()
	local used = 0
	for _, bld in ipairs(UIColony and UIColony.labels.ComputeConsumer or empty_table) do
		if IsValid(bld) and IsKindOf(bld, "ShuttleHubBase") and bld:IsAffectingCompute() then
			used = used + (bld.compute_consumption or 0)
		end
	end
	return used
end

-- a shortage, but with enough capacity for the Shuttle Hubs. Compute is what is left: capacity = Compute + ComputeUsed
function SP.CanFlyInShortage()
	return GameState[STATE] and Compute + ComputeUsed >= SP.HubConsumption() or false
end

local function Restore(ok, ...)
	GameState[STATE] = true
	if not ok then
		error((...), 0)
	end
	return ...
end

local function WithPriority(orig)
	return function(...)
		if not SP.CanFlyInShortage() then
			return orig(...)
		end
		GameState[STATE] = nil
		return Restore(pcall(orig, ...)) -- pcall: the shortage must come back even after an error
	end
end

LRManager.FindTransportTask = WithPriority(LRManager.FindTransportTask) -- tasks for Shuttles
LRManager.EstimateTaskCount = WithPriority(LRManager.EstimateTaskCount) -- the load shown on Shuttle Hubs
IsLRTransportAvailable = WithPriority(IsLRTransportAvailable) -- whether Colonists can count on a Shuttle

-- the game's text says that Shuttles are grounded
local function PatchNotification()
	local preset = NotificationPresets and NotificationPresets[STATE]
	if preset then
		preset.Text = Untranslated("<em>Drones</em> work at half speed. <em>Shuttles</em> keep flying as long as there is enough <em>Compute</em> for the Shuttle Hubs. Build more <em>Compute</em> capacity or shut down buildings that consume <em>Compute</em>.")
	end
end

OnMsg.ModsReloaded = PatchNotification
OnMsg.LoadGame = PatchNotification

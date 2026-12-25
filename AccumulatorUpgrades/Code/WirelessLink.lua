-- Wireless Power Link (Atomic Accumulator)
-- Every hour, linked accumulators in different power grids on the same map even out their stored power: the fullest
-- send to the emptiest. Only the stored amounts change; the grids stay separate, so nothing needs to be undone when
-- the mod is removed.

local AU = AccumulatorUpgrades

AU.LinkId = "AccumulatorUpgrades_WirelessLink"
AU.LinkClass = "AtomicBattery"
AU.LinkRate = 50000 -- most power an accumulator can send per hour, and most that can be sent to it (50 power)
AU.LinkLoss = 20 -- percent lost on the way
AU.LinkMinDiff = 500 -- smallest difference in fill level worth sending for, in 1/10000 (5%)

local function CanLink(bld)
	return IsValid(bld) and bld.working and bld:IsUpgradeOn(AU.LinkId)
		and bld.electricity and bld.electricity.grid and true or false
end

local function Fill(element)
	return MulDivRound(element.current_storage, 10000, Max(1, element.storage_capacity))
end

-- The game lets an accumulator start discharging at 10% and then run until it is empty, but SetStoredAmount applies the
-- 10% rule again: keep one that is already discharging going, or its grid would lose power.
local function SetStored(element, amount)
	local was_discharging = element.discharge > 0
	element:SetStoredAmount(amount, "electricity")
	if was_discharging and element.discharge == 0 and element.current_storage > 0 then
		element:SetStorage(element.charge, Min(element.max_discharge, element.current_storage))
	end
end

-- what an accumulator can send without going below the 10% it needs to serve its own grid
local function Spare(element)
	return element.current_storage - MulDivRound(element.storage_capacity, 1, Max(1, element.discharge_factor))
end

-- SetStoredAmount only sets the states "full" and "empty"; leave them when they no longer apply
local function FixState(element, old_state, new_state)
	if element.storage_mode == old_state and element.current_storage > 0
		and element.current_storage < element.storage_capacity then
		element.storage_mode = new_state
		element.building:SetStorageState("electricity", new_state)
	end
end

function AU.ShareStoredPower(buildings)
	local links = {}
	for _, bld in ipairs(buildings or {}) do
		if CanLink(bld) then
			links[#links + 1] = {
				element = bld.electricity,
				fill = Fill(bld.electricity),
				index = #links + 1,
				sent = 0,
				received = 0,
			}
		end
	end
	table.sort(links, function(a, b)
		if a.fill ~= b.fill then return a.fill > b.fill end
		return a.index < b.index
	end)
	for i = 1, #links do
		local from = links[i]
		for j = #links, i + 1, -1 do
			local to = links[j]
			-- an accumulator never passes on what it got this hour (it would be lost twice)
			if from.received == 0 and to.sent == 0 and from.element.grid ~= to.element.grid then
				local diff = Fill(from.element) - Fill(to.element)
				if diff >= AU.LinkMinDiff then
					-- the amount that makes both equally full after the loss
					local capacity = Min(from.element.storage_capacity, to.element.storage_capacity)
					local amount = MulDivRound(capacity, diff, 10000 + 100 * (100 - AU.LinkLoss))
					amount = Min(amount, AU.LinkRate - from.sent, AU.LinkRate - to.received, Spare(from.element))
					if amount > 0 then
						from.sent = from.sent + amount
						to.received = to.received + amount
						SetStored(from.element, from.element.current_storage - amount)
						FixState(from.element, "full", "discharging")
						SetStored(to.element, to.element.current_storage + MulDivRound(amount, 100 - AU.LinkLoss, 100))
						FixState(to.element, "empty", "charging")
					end
				end
			end
		end
	end
end

-- true when bld is linked to an accumulator in another grid on its map
function AU.HasLinkPartner(bld)
	if not CanLink(bld) or not bld.city then return false end
	for _, other in ipairs(bld.city.labels[AU.LinkClass] or {}) do
		if other ~= bld and CanLink(other) and other.electricity.grid ~= bld.electricity.grid then
			return true
		end
	end
	return false
end

-- true when obj's power grid has no producer of its own but gets power through a linked accumulator
function AU.IsPoweredByLink(obj)
	local grid = obj.electricity and obj.electricity.grid
	if not grid or #(grid.producers or {}) > 0 then return false end
	for _, storage in ipairs(grid.storages or {}) do
		local bld = storage.building
		if bld and bld.class == AU.LinkClass and AU.HasLinkPartner(bld) then
			return true
		end
	end
	return false
end

-- The game asks for a power producer in the building's own grid: without one it shows a sign and "Must be connected to
-- a Power producer", and colonists do not take jobs there. A linked accumulator counts as one. Several classes have
-- their own version of the check (and copies of inherited ones), so wrap every one of them, once.
local check_name = "ShouldShowNotConnectedToPowerGridSign"
local wrappers = {} -- [original] = wrapper
local is_wrapper = {}

function AU.PatchProducerCheck()
	for _, class in pairs(g_Classes) do
		local orig = type(class) == "table" and rawget(class, check_name)
		if type(orig) == "function" and not is_wrapper[orig] then
			local wrapper = wrappers[orig]
			if not wrapper then
				wrapper = function(self, ...)
					local show = orig(self, ...)
					if show and AU.IsPoweredByLink(self) then return false end
					return show
				end
				wrappers[orig] = wrapper
				is_wrapper[wrapper] = true
			end
			class[check_name] = wrapper
		end
	end
end

AU.PatchProducerCheck()

function OnMsg.ClassesBuilt() AU.PatchProducerCheck() end
function OnMsg.ModsReloaded() AU.PatchProducerCheck() end

-- one city per map, so power is never sent between the surface, the underground and asteroids
function OnMsg.NewHour()
	for _, city in ipairs(Cities or {}) do
		AU.ShareStoredPower(city.labels[AU.LinkClass])
	end
end

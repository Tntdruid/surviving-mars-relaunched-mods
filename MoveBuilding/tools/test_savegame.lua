-- Test (Lua 5.4, outside the game): a move underway survives save, restart and load, and does not leak into another
-- game. GameVar/GlobalVar behave as in the game's CommonLua/Core/lib.lua and persist.lua (only GameVars are saved).
-- Run: lua tools/test_savegame.lua Code/MoveBuilding.lua

-- one run of the game: loads the mod and returns its globals and the game's save, load and new game
local function StartGame()
	local env, handlers, persistable, defaults = {}, {}, {}, {}
	for _, name in ipairs({ "pairs", "ipairs", "next", "type", "tonumber", "tostring", "print", "pcall", "rawget",
		"rawset", "string", "table", "math" }) do
		env[name] = _G[name]
	end
	env._G = env
	env.OnMsg = setmetatable({}, { __newindex = function(_, msg, f)
		handlers[msg] = handlers[msg] or {}
		table.insert(handlers[msg], f)
	end })
	function env.Msg(msg, ...)
		for _, f in ipairs(handlers[msg] or {}) do f(...) end
	end
	local function init(value)
		if type(value) == "function" then return value() end
		if type(value) == "table" then
			local copy = {}
			for k, v in pairs(value) do copy[k] = v end
			return copy
		end
		return value or false
	end
	function env.GlobalVar(name, value) env[name] = init(value) end
	function env.GameVar(name, value)
		env[name] = false
		persistable[name], defaults[name] = true, value
	end
	env.CurrentModOptions = {}
	env.g_Classes = {}
	env.ConstructionSite = { GetConstructionCost = function() return 0 end }
	env.ConstructionController = { GetConstructionCostAmounts = function() return {} end }
	env.OpenXInfopanel = function() end
	env.IsValid = function(o) return type(o) == "table" and not o.deleted end
	env.IsKindOf = function(o, class) return o.class == class end
	env.DelayedCall = function() end
	env.RebuildInfopanel = function() end
	-- threads wait until run_threads, so a save can happen before they run
	local threads = {}
	env.Sleep = function() coroutine.yield() end
	env.CreateGameTimeThread = function(f, ...)
		local args = { ... }
		threads[#threads + 1] = coroutine.create(function() f((table.unpack or unpack)(args)) end)
	end
	env.PlayFXAroundBuilding = function() end
	env.SelectObj = function() end
	env.DoneObject = function(o) o.deleted = true end
	assert(loadfile(arg[1], "t", env))()
	return {
		env = env,
		run_threads = function()
			for _, thread in ipairs(threads) do
				while coroutine.status(thread) ~= "dead" do assert(coroutine.resume(thread)) end
			end
			threads = {}
		end,
		new_game = function()
			for name, value in pairs(defaults) do env[name] = init(value) end
		end,
		save = function()
			local data = {}
			for name in pairs(persistable) do data[name] = init(env[name]) end
			return data
		end,
		load = function(data)
			for name, value in pairs(defaults) do
				if data[name] ~= nil then env[name] = init(data[name]) else env[name] = init(value) end
			end
			env.Msg("LoadGame")
		end,
	}
end

local function Building(pos)
	return { class = "Farm", pos = pos, GetPos = function(o) return o.pos end, OnDestroyed = function() end,
		ReturnStoredResources = function() end, RestoreTerrain = function() end }
end
local function Site(pos)
	return { class = "ConstructionSite", building_class = "Farm", pos = pos, GetPos = function(o) return o.pos end }
end
-- as ConstructionSite:Complete does
local function Complete(game, site)
	game.env.Msg("ConstructionSiteRemoved", site)
	site.deleted = true
	local bld = Building(site.pos)
	game.env.Msg("ConstructionComplete", bld)
	return bld
end

-- a building with the upgrades A, B, C and D, as in the game's Building.lua
local function Upgradable(bld)
	bld.upgrades = { { id = "A" }, { id = "B" }, { id = "C" }, { id = "D" } }
	bld.on, bld.dropped = {}, {}
	function bld:HasUpgrade(id) return self.on[id] ~= nil end
	function bld:IsUpgradeOn(id) return self.on[id] end
	function bld:GetUpgradeTier(id) return id >= "A" and id <= "D" end
	function bld:ApplyUpgrade(id) self.on[id] = true end
	function bld:ToggleUpgradeOnOff(id) self.on[id] = not self.on[id] end
	function bld:GetUpgradeCost() return 10 end
	function bld:IsUpgradeBeingConstructed(id)
		local data = self.upgrades_under_construction and self.upgrades_under_construction[id]
		return data and not data.canceled or false
	end
	function bld:StartUpgradeConstruction(id)
		self.upgrades_under_construction = self.upgrades_under_construction or {}
		self.upgrades_under_construction[id] = { reqs = {} }
	end
	function bld:PlaceReturnStockpile(resource, amount)
		self.dropped[resource] = (self.dropped[resource] or 0) + amount
	end
	return bld
end
local function Request(resource, amount)
	return { GetResource = function() return resource end, GetActualAmount = function() return amount end }
end

-- without a save in between
local game = StartGame()
game.new_game()
local old, site = Building(1), Site(2)
game.env.MoveBuilding.OnSitePlaced(site, old)
assert(game.env.MoveBuilding.SiteFor(old) == site, "the move is known")
Complete(game, site)
assert(old.deleted, "the old building is removed when the new one is complete")

-- saved during the move, the game restarted, loaded, and the new building completed (regression: the old one stayed)
game = StartGame()
game.new_game()
old, site = Building(1), Site(2)
local gone, gone_site = Building(3), Site(4)
game.env.MoveBuilding.OnSitePlaced(site, old)
game.env.MoveBuilding.OnSitePlaced(gone_site, gone)
local saved = game.save()
gone.deleted = true
game = StartGame()
game.load(saved)
assert(game.env.MoveBuilding.SiteFor(old) == site, "the move is known after loading")
assert(game.env.MoveBuildingPending[gone_site] == nil, "links to buildings that are gone are dropped")
Complete(game, site)
assert(old.deleted, "the old building is removed after loading")

-- a save from before the mod (or from a version that did not save the moves) loads, and moving works in it
game = StartGame()
game.load({})
old, site = Building(1), Site(2)
game.env.MoveBuilding.OnSitePlaced(site, old)
assert(game.env.MoveBuilding.SiteFor(old) == site, "moving works in an old save")

-- another game started in the same run knows nothing about the moves of the last one
game.new_game()
assert(next(game.env.MoveBuildingPending) == nil, "no moves carried over to a new game")

-- cancelling the site keeps the old building
old, site = Building(1), Site(2)
game.env.MoveBuilding.OnSitePlaced(site, old)
game.env.Msg("ConstructionSiteRemoved", site)
assert(not old.deleted and game.env.MoveBuilding.SiteFor(old) == nil, "cancelled: the old building stays")

-- upgrades move along (regression: they were lost): A on, B off, C underway (7 of 10 delivered), D not built
local plain_building = Building
Building = function(pos) return Upgradable(plain_building(pos)) end
for _, reload in ipairs({ false, true }) do
	game = StartGame()
	game.new_game()
	old, site = Building(1), Site(2)
	old.on = { A = true, B = false }
	old.upgrades_under_construction = {
		C = { reqs = { Request("Metals", 3) } },
		D = { canceled = true, reqs = { Request("Polymers", 6) }, sreqs = { Request("Polymers", 2) } },
	}
	old.upgrade_consumption_objects = { { consumption_resource_type = "Food", consumption_stored_resources = 5 } }
	game.env.MoveBuilding.OnSitePlaced(site, old)
	local bld = Complete(game, site)
	assert(old.deleted, "the old building is removed")
	assert(not bld:HasUpgrade("A"), "upgrades wait until the new building is initialized")
	if reload then -- saved before the upgrades were applied
		local data = game.save()
		game = StartGame()
		game.load(data)
	end
	game.run_threads()
	assert(bld.on.A == true and bld.on.B == false, "built upgrades move along, on or off as they were")
	assert(bld:IsUpgradeBeingConstructed("C") and not bld:HasUpgrade("C"), "an upgrade underway is started again")
	assert(not bld:HasUpgrade("D") and not bld:IsUpgradeBeingConstructed("D"), "a cancelled upgrade is not started")
	assert(old.dropped.Metals == 7 and old.dropped.Polymers == 2 and old.dropped.Food == 5, "resources are left on the ground")
	assert(next(game.env.MoveBuildingUpgrades) == nil, "nothing left to do")
end

-- built instantly: the callback gets the new building itself
game = StartGame()
game.new_game()
old = Building(1)
old.on = { A = true }
local instant = Building(2)
game.env.MoveBuilding.OnSitePlaced(instant, old)
game.run_threads()
assert(old.deleted and instant.on.A == true, "upgrades move along when built instantly")

print("ok")

-- Test (Lua 5.4, outside the game): the MOD OPTIONS entry in the in-game menu must come right after OPTIONS, once,
-- and be opened once, by the game (XContentTemplate:RespawnContent opens all children after spawning them).
-- Run from the mod folder: lua tools/test_menu.lua
function T(_, s) return s end
function box(...) return { ... } end
function IsKindOf(o, class) return type(o) == "table" and o.class == class end
function GetParentOfKind() end
function GetActionsHost(win) return win.host end
function table.find(t, key, value)
	for i, v in ipairs(t) do
		if value == nil and v == key or value ~= nil and v[key] == value then return i end
	end
end
function table.remove_entry(t, v) table.remove(t, table.find(t, v)) end

local Window = {}
Window.__index = Window
function Window:Open()
	assert(self.window_state == "new", "opened twice: " .. tostring(self.text))
	self.window_state = "open"
	for _, w in ipairs(self) do w:Open() end
end
function Window:SetText(s) self.text = s end
function Window:InvalidateLayout() end
local function new(class, props, parent)
	local w = setmetatable(props or {}, Window)
	w.class, w.window_state = class, "new"
	if parent then parent[#parent + 1] = w end
	return w
end
MenuEntrySmall = { new = function(_, props, parent) return new("MenuEntrySmall", props, parent) end }
XAction = { new = function(_, props, parent) table.insert(parent.host.actions, props) return props end }

local function make_list(parent)
	local host = { actions = {} }
	function host:ActionById(id) return self.actions[table.find(self.actions, "ActionId", id)] end
	local list = new("XContentList", { Id = "idList", host = host }, parent)
	list.SpawnChildWindows = function(l)
		for _, id in ipairs{ "idSave", "idOptions", "idQuit" } do
			new("MenuEntrySmall", { action = { ActionId = id }, text = id }, l)
		end
	end
	return list
end
local prespawned
XIGMenu = { Init = function(self)
	local list = make_list(self)
	if prespawned then list.SpawnChildWindows(list) end
end }
PGBottomButtons = { Init = function() end }
dofile("Code/ModOptionsButton.lua")

local function check(list)
	local ids = {}
	for i, w in ipairs(list) do
		ids[i] = w.action.ActionId
		assert(w.window_state == "open", w.text .. " not opened")
	end
	ids = table.concat(ids, ",")
	assert(ids == "idSave,idOptions,idModOptionsDirect,idQuit", ids)
end
-- as XContentTemplate:RespawnContent
local function respawn(list)
	for i = #list, 1, -1 do list[i] = nil end
	list.host.actions = {}
	list.SpawnChildWindows(list)
	for _, w in ipairs(list) do w:Open() end
end

local menu = new("XIGMenu")
XIGMenu.Init(menu)
menu:Open()
respawn(menu[1]); check(menu[1])
respawn(menu[1]); check(menu[1]) -- back from Options

prespawned = true -- entries already there when the menu is made
menu = new("XIGMenu")
XIGMenu.Init(menu)
menu:Open()
check(menu[1])
print("ok")

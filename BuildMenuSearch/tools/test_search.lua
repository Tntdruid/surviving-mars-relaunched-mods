-- Test (Lua 5.4, outside the game): the mod on top of the game's own ItemsMenu.lua and BuildMenu.lua, with mocked windows.
-- Run: lua tools/test_search.lua Code/BuildMenuSearch.lua [<game>/ModTools/Src]
local SRC = arg[2] or "C:/Games/Steam/steamapps/common/Project Spark/ModTools/Src"
setmetatable(_G, { __index = function(_, k) error("undefined global " .. tostring(k), 2) end }) -- like the debug game
unpack = table.unpack
empty_table, empty_func = {}, function() end
Max, Min = math.max, math.min
OnMsg = {}
Platform = {}
SavegameFixups, TFormat = {}, {}
function GameVar(name, value) _G[name] = value end
function RGBA() return 0 end
function box(...) return { ... } end
function point(x, y) return { x = function() return x end, y = function() return y end } end
box1000 = box()
const = { vkEsc = 27, vkEnter = 13, InterfaceAnimDuration = 1 }
function table.find(t, field, value)
	for i, v in ipairs(t or {}) do if value == nil and v == field or value ~= nil and v[field] == value then return i end end
end
function table.find_value(t, field, value) return t[table.find(t, field, value) or 0] end
function table.sortby(t, field) table.sort(t, function(a, b) return a[field] < b[field] end) end
function table.insert_unique(t, v) if not table.find(t, v) then t[#t + 1] = v end end
function T(id, text) return text or id end
function Untranslated(s) return s end
function TTranslate(t) return t end

---- classes: methods are looked up in the parents; Init of all parents runs, as in the game
local class_mt = { __index = function(c, k)
	for _, name in ipairs(rawget(c, "__parents") or {}) do
		local v = _G[name][k]
		if v ~= nil then return v end
	end
end }
DefineClass = setmetatable({}, { __newindex = function(_, name, def)
	_G[name] = setmetatable(def, class_mt)
	def.class = name
	def.new = function(_, obj, parent, context)
		-- __newindex: like PropertyObject in the debug game, for the fields of the mod
		obj = setmetatable(obj or {}, { __index = def, __newindex = function(o, k, v)
			if type(k) == "string" and k:find("^BuildMenuSearch_") then
				error(name .. "." .. k .. " assignment - object should not have dynamic members", 2)
			end
			rawset(o, k, v)
		end })
		obj.context = context or parent and parent.context
		local done = {}
		local function init(c)
			if done[c] then return end
			done[c] = true
			for _, p in ipairs(rawget(c, "__parents") or {}) do init(_G[p]) end
			if rawget(c, "Init") then c.Init(obj, parent, context) end
		end
		init(def)
		return obj
	end
end })

---- windows
local focus, focus_log, camera_locked = false, {}, {}
desktop = {}
terminal = { desktop = desktop }
function LockCamera(r) camera_locked[r] = true end
function UnlockCamera(r) camera_locked[r] = nil end
function IsCameraLocked(r) return camera_locked[r] or false end
local function set_focus(win)
	desktop.keyboard_focus = win
	if focus == win then return end
	local last = focus
	focus = win
	if last then last:OnKillFocus(win) end
	if win then win:OnSetFocus(win) end
end
DefineClass.XWindow = { Id = "", visible = true, text = "", window_state = "open", enabled = true }
function XWindow:Init(parent)
	self.parent = parent
	if not parent then return end
	parent[#parent + 1] = self
	self.root = rawget(parent, "root") or parent
	if self.Id ~= "" then self:SetId(self.Id) end
end
function XWindow:SetId(id)
	self.Id = id
	local node = self.parent
	while node do rawset(node, id, self); node = rawget(node, "parent") end -- found from every parent
end
function XWindow:ResolveId(id) return rawget(self, id) end
function XWindow:delete()
	assert(self.window_state ~= "destroying")
	self.window_state = "destroying"
	table.remove(self.parent, table.find(self.parent, self))
	if focus == self then self:SetFocus(false) end
end
function XWindow:SetFocus(set)
	if set == false then
		local i = table.find(focus_log, self)
		if i then table.remove(focus_log, i) end
		if focus == self then set_focus(focus_log[#focus_log] or false) end
		return
	end
	local i = table.find(focus_log, self)
	if i then table.remove(focus_log, i) end
	focus_log[#focus_log + 1] = self
	set_focus(self)
end
function XWindow:IsFocused() return focus == self end
function XWindow:OnSetFocus() end
function XWindow:OnKillFocus() end
function XWindow:OnShortcut() end
function XWindow:OnMouseEnter() end
function XWindow:OnMouseLeft() end
function XWindow:OnKbdKeyDown() end
function XWindow:SetVisible(v) self.visible = v end
function XWindow:GetVisible() return self.visible end
function XWindow:SetText(s) self.text = s end
function XWindow:GetText() return self.text end
function XWindow:SetMinWidth(w) self.MinWidth = w end
function XWindow:SetEnabled(e) self.enabled = e end
function XWindow:GetMargins() end
function XWindow:DeleteThread() end
function XWindow:IsThreadRunning() return false end
function XWindow:CreateThread(name, f, ...) f(...) end
for _, m in ipairs { "SetMargins", "SetFocusOrder", "SetScaleModifier", "SetRolloverOffset", "SetVAlign", "ScrollIntoView",
	"AddInterpolation", "SetHighlighting", "SetImage", "SetMaxLen", "SetRollover", "FillRollover" } do XWindow[m] = empty_func end
for _, name in ipairs { "XDialog", "XContextWindow", "XSeparatedBlurRect", "XFrame", "BMDecoration", "XScrollArea", "XScrollThumb",
	"XSuppressInputLayer", "XImage", "XEdit" } do DefineClass[name] = { __parents = { "XWindow" } } end
DefineClass.BMMiddle = { __parents = { "XWindow" }, box = { sizey = function() return 0 end } }
function BMMiddle:Init() XWindow:new({ Id = "idBlurRectMiddle" }, self) end
function XDialog:Open() self:SetFocus() end
function XDialog:Close() self.closed = true end
function XEdit:SetText(s) if self.text ~= s then self.text = s; self:OnTextChanged() end end
DefineClass.MarsEdit = { __parents = { "XWindow" } }
function MarsEdit:Init() XEdit:new({ Id = "idEdit" }, self) end
DefineClass.CategoryList = { __parents = { "XWindow" } }
function CategoryList:Init()
	XWindow:new({ Id = "idCategoriesList" }, self)
	XWindow:new({ Id = "idCategoriesPad" }, self)
	local row = XWindow:new({}, self)
	XWindow:new({ Id = "idCatBkg" }, row)
	XWindow:new({ Id = "idSelectedCat" }, row)
end
DefineClass.MenuCategoryButton = { __parents = { "XWindow" } }
function MenuCategoryButton:Init()
	for _, id in ipairs { "idCategorySelection", "idCategoryButton", "idCategoryRollover" } do self[id] = XWindow:new({}) end
end
DefineClass.HexButtonItemBuildMenu = { __parents = { "XWindow" } }
function HexButtonItemBuildMenu:Init()
	self.idButton = { Press = function() if self.enabled and self.action then self.action(self.root.context, self) end end }
end
function HexButtonItemBuildMenu:SelectButton() end
function HexButtonItemBuildMenu:UpdateContent() end

---- the game around the menu
local gamepad = false
function UseGamepadUI() return gamepad end
function IsUIStyleUsingGamepad() return gamepad end
function IsUIStyleUsingKeyboard() return not gamepad end
function Sleep() end
function GetPreciseTicks() return 0 end
function GetHUD() end
function GetDialog() end
function GetInGameInterfaceMode() return "selection" end
local placed
function GetInGameInterface() return { SetMode = function(_, mode, params) placed = { mode, params } end } end
UICity = { Gossip = empty_func }
RolloverControl, RolloverWin = false, false
g_Tutorial, g_Consts = false, { InstantCables = 1, InstantPipes = 1, InstantPassages = 1 }
CurrentMap = {}
function GetShortcuts() end
function ColonyGetPrefabs() return 0 end
function IsHUDResearchEnabled() return false end
function GetEnvironment() end
function IsBuildingAllowedIn() return true end
function IsKindOf() return false end
function ObjModifiedDelayed() end
g_Classes, blocked_xbox_shortcuts, KbdShortcutToRelation = {}, {}, {}
for _, name in ipairs { "CloseInfopanelItems", "SelectObj", "HidePinsDlg", "ShowPinsDlg", "ObjModified", "HideGamepadCursor",
	"ShowGamepadCursor", "LockHRXboxLeftThumb", "UnlockHRXboxLeftThumb", "PlayFX", "EdgeAnimation", "XDestroyRolloverWindow",
	"SetVisibleBlurRectChildren", "XCreateRolloverWindow", "HintsGetHighlightedID" } do _G[name] = empty_func end

local function cat(id, key) return { id = id, name = id, SortKey = key } end
Presets = { BuildCategory = { Default = { cat("Logistics", 1), cat("Power", 2), cat("Domes", 3), cat("Storages", 4), cat("Hidden", 9) } } }
BuildMenuSubcategories = {
	Trains = { id = "Trains", build_pos = 9, category = "Logistics", category_name = "Trains", open_as_popup = true, allow_template_variants = true, display_name = "Trains" },
	Depots = { id = "Depots", build_pos = 9, category = "Storages", category_name = "Depots", open_as_popup = true, allow_template_variants = false, display_name = "Depots" },
}
BuildingTemplates = {}
local locked = {}
local function building(class, category, name, pos)
	BuildingTemplates[class] = { class = class, build_category = category, display_name = name, build_pos = pos or 1, construction_mode = "construction" }
end
building("DroneHub", "Logistics", "Drone <em>Hub</em>", 1)
building("ShuttleHub", "Logistics", "Shuttle Hub", 2)
building("TrainStation", "Trains", "Train Station", 1)
building("FreightStation", "Trains", "Freight Station", 2)
building("TrainTrack", "Trains", "Train Track", 3)
building("Depots", "Depots", "Universal Depot", 1) -- named as its submenu
building("BigDepot", "Depots", "Large Metals Depot", 2)
building("SolarPanel", "Power", "Solar Panel")
building("ElectricitySwitch", "None", "Power Switch")
building("LifesupportSwitch", "None", "Pipe Valve")
building("Passage", "None", "Passage")
building("PassageRamp", "None", "Passage Ramp")
building("DomeBasic", "Domes", "Basic Dome")
building("Secret", "Hidden", "Secret Station")
building("DomeX", "Domes", "Ärodome")

if not io.open(SRC .. "/Lua/X/BuildMenu.lua") then error("the game's source is not in " .. SRC) end
assert(loadfile(SRC .. "/Lua/X/ItemsMenu.lua"))()
ItemMenuBase.UpdateHintHighlight, ItemMenuBase.StretchCloseAnimation = empty_func, empty_func
-- (the game's file sets handlers as OnMsg.X = Y; Lua 5.4 reads it as it is)
assert(loadfile(SRC .. "/Lua/X/BuildMenu.lua"))()
BuildMenuRecalcNewBuildings, XBuildMenu.EaseInButton = empty_func, empty_func
function GetBuildingTechsStatus() return true, true end
BMHasDomeFor, BMIsLockExempt = function() return true end, function() return true end
local collected = 0
function UIGetBuildingPrerequisites(category, template)
	if template.build_category ~= category then return false end
	collected = collected + 1
	return true, false, not locked[template.class], function(context, data)
		local parent = data.root
		GetInGameInterface():SetMode("construction", { template = data.name, template_variants = parent:GetSubCategoryTemplates(category) })
	end, "description"
end
local refreshed = {}
function RefreshBuilldMenuItem(item, template, category) refreshed[item.name] = category end

assert(loadfile(arg[1]))()

---- the tests
local function open()
	local m = XBuildMenu:new({}, nil, {})
	m:Open()
	return m
end
local function shown(m)
	local ids = {}
	for i, item in ipairs(m.items) do ids[i] = item.Id end
	assert(#ids == #m.idButtonsList, "old buttons are left")
	return table.concat(ids, " ")
end
local function eq(a, b) if a ~= b then error(("got '%s', expected '%s'"):format(tostring(a), tostring(b)), 2) end end

local m = open()
local edit = m.BuildMenuSearch_edit
eq(shown(m), "DroneHub ShuttleHub TrainStation"); eq(m.category, "Logistics")

-- the place of the field, as XWindow:SetLayoutSpace computes it in a row as wide as the screen (1920, scale 0.8):
-- right of the category name (1080), and not past the category icons (about 1335) at the edge of the screen
do
	local field = m.BuildMenuSearch_field
	eq(field.HAlign, "center")
	local left, right, width = field.Margins[1] * 0.8, field.Margins[3] * 0.8, field.MinWidth * 0.8
	local x = left + (1920 - width - left - right) / 2
	assert(x >= 1080 and x + width <= 1335, x)
end

-- a click in the field: it has the keyboard, and the camera stands still
edit:SetFocus()
assert(edit:IsFocused() and IsCameraLocked("BuildMenuSearch"))
-- submenus and other categories; names that start with the text first
edit:SetText("train"); eq(shown(m), "TrainStation TrainTrack")
eq(m.idSelectedCat.text, "Search")
assert(edit:IsFocused(), "typing goes on")
edit:SetText("STAT"); eq(shown(m), "TrainStation FreightStation") -- not the hidden category
edit:SetText("depot"); eq(shown(m), "Depots BigDepot")
edit:SetText("depot large"); eq(shown(m), "BigDepot")
edit:SetText("hub"); eq(shown(m), "DroneHub ShuttleHub") -- without tags
edit:SetText("em"); eq(shown(m), "")
edit:SetText("power"); eq(shown(m), "Cables ElectricitySwitch")
edit:SetText("passage"); eq(shown(m), "Passage PassageRamp")
edit:SetText("."); eq(shown(m), "") -- no patterns
eq(m.idSelectedCat.text, "No matches"); eq(m.idContainer.MinWidth, 500)
for _, item in ipairs(m.items) do assert(not item.open_as_popup) end

-- the list is made once per search, not at every key
local before = collected
edit:SetText("s"); edit:SetText("so"); eq(shown(m), "SolarPanel"); eq(collected, before); eq(m.idContainer.MinWidth, 0)

-- emptying the field: the category is back, and the field keeps the keyboard
edit:SetText(""); eq(shown(m), "DroneHub ShuttleHub TrainStation"); eq(m.idSelectedCat.text, "Logistics")
assert(edit:IsFocused() and m.category_id == "Logistics" and not m.context.instant)
edit:SetText("  "); eq(shown(m), "DroneHub ShuttleHub TrainStation")

-- Esc: first the search, then the menu
edit:SetText("solar")
eq(edit:OnKbdKeyDown(const.vkEsc), "break")
eq(shown(m), "DroneHub ShuttleHub TrainStation"); eq(edit.text, "")
assert(m:IsFocused() and not IsCameraLocked("BuildMenuSearch") and not m.closed)
assert(not table.find(focus_log, edit), "the field may not get the keyboard back by itself")
edit:SetFocus(); eq(edit:OnKbdKeyDown(const.vkEsc), nil) -- the menu's own Esc

-- right-click on the menu ends the search
edit:SetText("solar"); m:OnMouseButtonDown(nil, "R"); eq(shown(m), "DroneHub ShuttleHub TrainStation"); assert(not m.closed)
-- choosing a category too
edit:SetFocus(); edit:SetText("solar"); m:SelectCategory("Power"); eq(shown(m), "SolarPanel Cables"); eq(edit.text, "")
assert(m:IsFocused())

-- Enter: the first one that can be built, with the variants of its submenu
locked.TrainStation = true
edit:SetFocus(); edit:SetText("train")
eq(edit:OnKbdKeyDown(const.vkEnter), "break")
eq(placed[2].template, "TrainTrack"); eq(table.concat(placed[2].template_variants, " "), "FreightStation TrainTrack")
assert(not edit:IsFocused() and not IsCameraLocked("BuildMenuSearch"), "the keys belong to the placement")
-- the search is still there after placing, and knows what changed
m:SetVisible(false); locked.TrainStation = nil; m:SetVisible(true)
edit:SetFocus(); edit:SetText("trai"); assert(m.items[1].enabled)
-- a submenu without variants, and a building outside submenus
edit:SetText("large"); edit:OnKbdKeyDown(const.vkEnter); eq(placed[2].template, "BigDepot"); eq(placed[2].template_variants, nil)
edit:SetText("solar"); edit:OnKbdKeyDown(const.vkEnter); eq(placed[2].template_variants, nil)
edit:SetText("cable"); edit:OnKbdKeyDown(const.vkEnter); eq(placed[1], "electricity_grid")
-- Enter with no match, or nothing written
placed = nil
edit:SetText("zzz"); edit:OnKbdKeyDown(const.vkEnter); edit:SetText(""); edit:OnKbdKeyDown(const.vkEnter); eq(placed, nil)

-- a refresh uses each building's own category
edit:SetText("dome")
for _, item in ipairs(m.items) do RefreshBuilldMenuItem(item, {}, false) end
eq(refreshed.DomeBasic, "Domes")
RefreshBuilldMenuItem({ name = "x" }, {}, "Power"); eq(refreshed.x, "Power")

-- the game's fuzzy search when nothing matches directly
rawset(_G, "Utf8FuzzySearchCurrentLanguage", function(text, name) return text == "ärodome" and name == "Ärodome" end)
edit:SetText("ärodome"); eq(shown(m), "DomeX")
_G.Utf8FuzzySearchCurrentLanguage = nil

-- a long list is cut
for i = 1, 60 do building("Statue" .. i, "Domes", "Statue " .. i, i) end
edit:SetText(""); edit:SetText("statue"); eq(#m.items, 40)

-- closing with an empty row, and with the keyboard in the field
edit:SetFocus(); edit:SetText("zzz")
m:CloseItemsInterpolation()
assert(m.closed and not IsCameraLocked("BuildMenuSearch") and not m.BuildMenuSearch_field.visible)

-- the tutorial hides categories
g_Tutorial = { BuildMenuCategoryBlacklist = { Power = "disabled" } }
m = open(); m.BuildMenuSearch_edit:SetText("solar"); eq(shown(m), "")
g_Tutorial = false

-- a controller: the game's menu
gamepad = true
m = open()
assert(not rawget(m, "BuildMenuSearch_edit")); eq(shown(m), "DroneHub ShuttleHub TrainStation")
print("OK")

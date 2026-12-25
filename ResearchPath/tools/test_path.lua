-- Test outside the game (Lua 5.4). Run from the mod folder: lua tools/test_path.lua Code/ResearchPath.lua
-- Wishlist and undo below follow the game's Lua/TechTree.lua and CommonLua/Core/types.lua.
empty_table = {}
Min = math.min
function table.find(t, v) for i, x in ipairs(t) do if x == v then return i end end end
function Untranslated(s) return s end
function ObjModified() end
local fx; function PlayFX(name) fx = name end
local set_meta = { __index = {
	remove = function(self, id) table.remove(self, table.find(self, id)); self[id] = nil end,
} }
function array_set(...)
	local s = setmetatable({}, set_meta)
	for _, id in ipairs{...} do s[#s + 1] = id; s[id] = true end
	return s
end
function GetObjConnnectedTo(c) return c.To end
local hidden_connection
function IsConnectionVisible(a, b) return hidden_connection ~= a .. b and hidden_connection ~= b .. a end

local state
function GetTechState(id) return state[id] or "locked" end
function IsTechResearched(id) return GetTechState(id) == "researched" end
local function Tree(edges, oneway)
	Techs = {}
	local function node(id) Techs[id] = Techs[id] or { id = id, CanBeResearched = true, RequireTech = {} }; return Techs[id] end
	for a, b in edges:gmatch("(%w+)-(%w+)") do
		table.insert(node(a).RequireTech, { To = b }); table.insert(node(b).RequireTech, { To = a })
	end
	for a, b in (oneway or ""):gmatch("(%w+)<(%w+)") do node(b); table.insert(node(a).RequireTech, { To = b }) end
end
local P = {}; P.__index = P
function P:IsTechWishlisted(id) return self.TechWishlist and self.TechWishlist[id] or false end
function P:CanWishlistTech(id) return Techs[id].CanBeResearched and GetTechState(id) ~= "hidden" and not IsTechResearched(id) end
function P:CanResearchSim(id) return self.points and GetTechState(id) == "enabled" end
function P:NotifyWishlistedTechs() end
function P:AddResearchUndoEntry(id, action, data, group)
	assert(action == "add" and data.data_type == "wishlist")
	self.undo[#self.undo + 1] = { id = id, group = group }
end
function P:Undo()
	local e = table.remove(self.undo); self.TechWishlist:remove(e.id)
	if e.group then self:Undo() end
end
local function NewPlayer(...) UIPlayer = setmetatable({ TechWishlist = array_set(...), undo = {} }, P); return UIPlayer end
local vanilla
XTechNode = { OnShortcut = function(_, s) vanilla = s end, GetRolloverHint = function() return "hint" end }
CurrentModOptions = {}
dofile(arg[1])
local function eq(got, want) got = got and table.concat(got, " "); assert(got == want, tostring(got) .. " ~= " .. tostring(want)) end

-- S researched, A and X can be researched; the short way to T is A B C, the long one X Y Z W
Tree("S-A A-B B-C C-T S-X X-Y Y-Z Z-W W-T")
state = { S = "researched", A = "enabled", X = "enabled" }
local p = NewPlayer()
eq(ResearchPath.Find(p, "T"), "A B C T")
assert(ResearchPath.Add(p, "T")); eq(p.TechWishlist, "A B C T")
assert(not ResearchPath.Add(p, "T"), "nothing left to add")
p:Undo(); eq(p.TechWishlist, ""); assert(#p.undo == 0)

-- the user's case: the target already waits on the list, so the steps go right before it
p = NewPlayer("Q", "T", "R"); ResearchPath.Add(p, "T"); eq(p.TechWishlist, "Q A B C T R")
p:Undo(); eq(p.TechWishlist, "Q T R")
-- a listed step gets what it needs before it
p = NewPlayer("B", "Q"); ResearchPath.Add(p, "T"); eq(p.TechWishlist, "A B Q C T")
-- a mostly listed way costs fewer new technologies
p = NewPlayer("X", "Y", "Z", "W"); ResearchPath.Add(p, "T"); eq(p.TechWishlist, "X Y Z W T")
-- a new game has no list yet
p = NewPlayer(); p.TechWishlist = false; ResearchPath.Add(p, "T"); eq(p.TechWishlist, "A B C T")

-- hidden technologies, initiatives and hidden connections are avoided
state.B = "hidden"; eq(ResearchPath.Find(p, "T"), "X Y Z W T"); state.B = nil
Techs.B.CanBeResearched = false; eq(ResearchPath.Find(p, "T"), "X Y Z W T")
NewPlayer(); hidden_connection = "WT"; eq(ResearchPath.Find(UIPlayer, "T"), nil)
XTechNode.OnShortcut({ context = Techs.T }, "Shift-MouseL")
assert(fx == "UIDisabledButtonPressed" and #UIPlayer.TechWishlist == 0 and not vanilla)
hidden_connection = nil; Techs.B.CanBeResearched = true

-- one-way connections: B needs A, but A does not open from B
Tree("S-A", "B<A"); state = { S = "researched", A = "enabled" }; eq(ResearchPath.Find(p, "B"), "A B")
Tree("S-B", "B<A"); state = { S = "researched", B = "enabled" }; eq(ResearchPath.Find(p, "A"), nil)

-- clicks and hint
Tree("S-A A-B B-T"); state = { S = "researched", A = "enabled" }; NewPlayer()
local node = { context = Techs.T }
assert(XTechNode.GetRolloverHint(node):find("(3 new)", 1, true))
assert(XTechNode.GetRolloverHint{ context = Techs.A } == "hint" and XTechNode.GetRolloverHint{ context = Techs.S } == "hint")
XTechNode.OnShortcut(node, "Shift-MouseL"); eq(UIPlayer.TechWishlist, "A B T"); assert(fx == "EnqueueResearch" and not vanilla)
assert(XTechNode.GetRolloverHint(node) == "hint")
XTechNode.OnShortcut(node, "MouseL"); assert(vanilla == "MouseL")

-- the ClickKeys option: every choice in items.lua works, shows in the hint, and leaves Shift+click to other mods
local items
function PlaceObj(class, props)
	local o = { class = class }
	for i = 1, #props, 2 do o[props[i]] = props[i + 1] end
	return o
end
for _, item in ipairs(dofile("items.lua")) do if item.name == "ClickKeys" then items = item end end
assert(items.DefaultValue == ResearchPath.DefaultKeys and #items.ChoiceList == 5)
for _, keys in ipairs(items.ChoiceList) do
	CurrentModOptions.ClickKeys = keys
	local shortcut = assert(ResearchPath.Shortcuts[keys], keys)
	NewPlayer(); vanilla = nil
	local shown = keys:gsub(" ", ""):gsub("click", "<left_click>")
	assert(XTechNode.GetRolloverHint(node):find("<newline>" .. shown .. " Add", 1, true), keys)
	if keys ~= "Shift + click" then
		XTechNode.OnShortcut(node, "Shift-MouseL"); assert(vanilla == "Shift-MouseL" and #UIPlayer.TechWishlist == 0)
	end
	vanilla = nil
	XTechNode.OnShortcut(node, shortcut); eq(UIPlayer.TechWishlist, "A B T"); assert(not vanilla)
end
CurrentModOptions.ClickKeys = "gone"; assert(ResearchPath.GetShortcut() == "Shift-MouseL", "unknown value: default")
print("ok")

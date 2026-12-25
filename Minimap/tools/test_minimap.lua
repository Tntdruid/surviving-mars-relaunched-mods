-- Test (Lua 5.4, outside the game) of the minimap's coordinates, orientation, object scan, drawing and camera move with
-- mocks. Run: lua tools/test_minimap.lua Code/Minimap.lua
local function mkbox(x1, y1, x2, y2)
	return { x1 = x1, y1 = y1, x2 = x2, y2 = y2,
		minx = function(b) return b.x1 end, miny = function(b) return b.y1 end,
		maxx = function(b) return b.x2 end, maxy = function(b) return b.y2 end,
		sizex = function(b) return b.x2 - b.x1 end, sizey = function(b) return b.y2 - b.y1 end }
end
box = mkbox
local P = {}
P.__index = P
P.__sub = function(a, b) return point(a._x - b._x, a._y - b._y, (a._z or 0) - (b._z or 0)) end
P.__eq = function(a, b) return a._x == b._x and a._y == b._y and a._z == b._z end
function point(x, y, z) return setmetatable({ _x = x, _y = y, _z = z }, P) end
function P:xy() return self._x, self._y end
function P:xyz() return self._x, self._y, self._z end
function P:x() return self._x end
function P:y() return self._y end
function P:SetTerrainZ() return point(self._x, self._y, 50) end
local function px(p) return p._x end
local function py(p) return p._y end
local INVALID = point(-1, -1, -1)
function InvalidPos() return INVALID end
function RGBA(r, g, b, a) return r * 2^24 + g * 2^16 + b * 2^8 + a end
guim = 100
function Min(a, b) return a < b and a or b end
function Max(a, b) return a > b and a or b end
function Clamp(v, a, b) return v < a and a or v > b and b or v end
empty_table = {}
OnMsg = {}
CurrentModOptions = { FitColony = false }
CurrentModId = "MinimapTnt"
function CreateRealTimeThread() end
function Sleep() end
function IsValid(o) return o ~= nil end
function IsValidPos(o) return o.pos ~= nil end
function IsKindOf(o, c) return o.kind == c end
local now = 0
function RealTime() return now end
local printed = {}
function print(s) printed[#printed + 1] = s end
local slow_ticks = false
local ticks = 0
function GetPreciseTicks() ticks = ticks + (slow_ticks and 10000 or 10); return ticks end
local waits = 0
function WaitNextFrame() waits = waits + 1 end
TextStyles = { HUDStatSmall = { GetFontIdHeightBaseline = function() return 7, 14, 12 end } }

local classes = {}
DefineClass = setmetatable({}, { __newindex = function(_, name, def) classes[name] = def; _G[name] = def end })
XWindow = { Open = function() end, Invalidate = function() end, OnScaleChanged = function() end, OnMouseLeft = function() end }

const = { modInterpolation = 1, intRect = 2, vkControl = 17 }
local ctrl = false
terminal = { IsKeyPressed = function(key) return key == const.vkControl and ctrl end }
CurrentModStorageTable = {}
local saves = 0
function WriteModPersistentStorageTable() saves = saves + 1 end
local draws = {}
UIL = {
	DrawSolidRect = function(b, c) draws[#draws + 1] = { "rect", b, c } end,
	DrawLine = function(a, b, c) draws[#draws + 1] = { "line", a, b, c } end,
	DrawBorderRect = function(b) draws[#draws + 1] = { "border", b } end,
	ModifiersGetTop = function() return 3 end,
	ModifiersSetTop = function(i) draws[#draws + 1] = { "pop", i } end,
	PushModifier = function(m) draws[#draws + 1] = { "push", m } return 3 end,
	PushClipRect = function(b, intersect) draws[#draws + 1] = { "clip", b, intersect } end,
	PopClipRect = function() draws[#draws + 1] = { "unclip" } end,
	MeasureText = function(t) return #t * 6, 14 end,
	StretchText = function(t, b) draws[#draws + 1] = { "text", t, b } end,
}
local function count(kind)
	local n = 0
	for _, d in ipairs(draws) do if d[1] == kind then n = n + 1 end end
	return n
end

local function obj(kind, x, y, r) return { kind = kind, pos = point(x, y, 0), r = r,
	GetVisualPos = function(o) return o.pos end, GetPos = function(o) return o.pos end,
	GetRadius = function(o) return o.r end } end
local dome = obj("Dome", 6000, 6000, 1000)
local building = obj("Building", 2000, 2000, 100)
CurrentMap = {
	ConstructableArea = mkbox(2000, 2000, 12000, 7000), -- 10000 x 5000: wide
	City = { labels = {
		Dome = { dome },
		Building = { dome, building },
		Drone = { obj("Drone", 12000, 7000, 10) },
		Rover = {},
	} },
}
terrain = { GetMapSize = function() return 14000, 9000 end }
local cam_eye, cam_la = point(5000, 6000, 3000), point(5000, 4000, 0)
cameraRTS = {
	GetPosLookAt = function() return cam_eye, cam_la end,
	SetCamera = function(e, l) cam_eye, cam_la = e, l end,
}

-- the game's Lua divides two integers to an integer (LuaBasics.md): the mod is loaded with every " / " doing the same.
-- a / b becomes a *DIV* b, which has the same precedence
local HALF = { __mul = function(left, b)
	local a = left.value
	if math.type(a) == "integer" and math.type(b) == "integer" then
		local q = a // b
		return q < 0 and q * b ~= a and q + 1 or q
	end
	return a / b
end }
DIV = setmetatable({}, { __mul = function(a) return setmetatable({ value = a }, HALF) end })
local source = assert(io.open(arg[1], "rb")):read("a"):gsub(" / ", " *DIV* ")
assert(load(source, "@" .. arg[1]))()

local W = setmetatable({ content_box = mkbox(100, 100, 300, 300), desktop = { SetMouseCapture = function() end },
	Invalidate = function() end, scale = point(1000, 1000) },
	{ __index = MinimapTntWindow })
W:Rebuild()

-- without CalcOverviewCameraPos: +y up; wide area in a square window: 200 x 100, centred vertically
assert(W.up == "+y")
local x, y, w, h = W:GetMapRect()
assert(x == 100 and y == 150 and w == 200 and h == 100, ("rect %s %s %s %s"):format(x, y, w, h))

-- drone below (under), building above; the dome is not a building dot but a circle
-- (the boxes are made in the scan, in screen coordinates: high x, high y is top left, see below)
assert(#W.under == 2 and W.under[1].x1 == 99 and W.under[1].y1 == 149 and W.under[1].x2 == 102, "drone under")
assert(#W.dots == 2 and W.dots[1].x1 == 298 and W.dots[1].x2 == 303, "building half size 100*0.02 = 2")
assert(#W.dome_fills == 1 and #W.dome_lines == 40, "dome: fill and 20 segments")

-- +y up with +x to the left, as the game's world is seen from above (regression: the first versions were mirrored,
-- first vertically, then horizontally: moving the camera left moved the frame right)
local sx, sy = W:WorldToScreen(2000, 2000, x, y, w, h)
assert(sx == 300 and sy == 250, ("low x, low y: bottom right, got %d %d"):format(sx, sy))
sx, sy = W:WorldToScreen(12000, 7000, x, y, w, h)
assert(sx == 100 and sy == 150, "high x, high y: top left")

-- drones can be hidden
CurrentModOptions.ShowDrones = false
W:Rebuild()
assert(#W.under == 0)
CurrentModOptions.ShowDrones = nil

-- drawing: background, area, drone, dome fill, building = 5 rects; 20 dome segments + 4 camera lines
W:Rebuild()
draws = {}
W:DrawContent()
assert(count("rect") == 5 and count("line") == 24, ("rects %d lines %d"):format(count("rect"), count("line")))

-- click in the middle of the map: camera keeps its offset and looks at the centre of the area
W:OnMouseButtonDown(point(200, 200), "L")
assert(px(cam_la) == 7000 and py(cam_la) == 4500, ("lookat %s %s"):format(px(cam_la), py(cam_la)))
assert(px(cam_eye) == 7000 and py(cam_eye) == 6500, "eye keeps offset (0, +2000)")
-- clicks outside the map rect are clamped to the edge
W:OnMousePos(point(100, 120))
assert(px(cam_la) == 12000 and py(cam_la) == 7000, "top left is high x, high y")
W:OnMousePos(point(300, 250))
assert(px(cam_la) == 2000 and py(cam_la) == 2000, "bottom right is low x, low y")
-- moving the camera towards -x (left when +y is up) moves the frame to the left on the minimap
W:OnMouseButtonUp(point(300, 250), "L")
local before_x = W:WorldToScreen(7000, 4500, x, y, w, h)
local after_x = W:WorldToScreen(7000 + 1000, 4500, x, y, w, h)
assert(after_x < before_x, "+x is to the left")
W:OnMouseButtonDown(point(300, 250), "L")
assert(W:OnMouseButtonUp(point(0, 0), "L") == "break" and not W.dragging)
assert(W:OnMousePos(point(200, 200)) == nil, "no move after release")

-- no camera while the camera is invalid
cam_la = INVALID
W:DrawContent()
cam_la = point(5000, 4000, 0)

----- orientation follows the overview of the map

-- the overview looks along (dx, dy); that direction is up, and world and screen round-trip without a mirror
local ov_dir
function CalcOverviewCameraPos(angle, map)
	assert(angle == 45 * 60 and map == CurrentMap)
	return point(0, 0, 0), point(ov_dir[1], ov_dir[2], 0)
end
for _, case in ipairs({
	{ { 1, 100 }, "+y" }, { { 3, -100 }, "-y" }, { { 100, -2 }, "+x" }, { { -100, 5 }, "-x" },
}) do
	ov_dir = case[1]
	W:Rebuild()
	assert(W.up == case[2], "up " .. W.up .. " for " .. case[2])
	x, y, w, h = W:GetMapRect()
	if case[2] == "+x" or case[2] == "-x" then
		assert(w == 100 and h == 200, "x up: the wide area stands upright")
	end
	-- the point furthest in the up direction is at the top
	local fx, fy = 7000, 4500
	if case[2] == "+y" then fy = 7000 elseif case[2] == "-y" then fy = 2000
	elseif case[2] == "+x" then fx = 12000 else fx = 2000 end
	local tx, ty = W:WorldToScreen(fx, fy, x, y, w, h)
	assert(ty == y, case[2] .. ": top " .. ty)
	-- right on screen is (-up.y, up.x) in the game's left-handed world
	local ux, uy = ({ ["+y"] = { 0, 1 }, ["-y"] = { 0, -1 }, ["+x"] = { 1, 0 }, ["-x"] = { -1, 0 } })[case[2]][1],
		({ ["+y"] = { 0, 1 }, ["-y"] = { 0, -1 }, ["+x"] = { 1, 0 }, ["-x"] = { -1, 0 } })[case[2]][2]
	local rx, ry = -uy, ux
	local cx, cy = W:WorldToScreen(7000, 4500, x, y, w, h)
	local r2x = W:WorldToScreen(7000 + rx * 1000, 4500 + ry * 1000, x, y, w, h)
	assert(r2x > cx, case[2] .. ": right is right")
	-- screen to world and back
	for _, p in ipairs({ { x + 10, y + 20 }, { x + w - 5, y + h - 7 }, { cx, cy } }) do
		local wx, wy = W:ScreenToWorld(p[1], p[2])
		local bx, by = W:WorldToScreen(wx, wy, x, y, w, h)
		assert(math.abs(bx - p[1]) <= 1 and math.abs(by - p[2]) <= 1, case[2] .. ": round trip")
	end
end
ov_dir = { 0, 100 }
W:Rebuild()

----- building colours and problems (from the game's own warnings)

local function color_at(wx, wy)
	local sx, sy = W:WorldToScreen(wx, wy, W:GetMapRect())
	for i = 1, #W.dots, 2 do
		local r = W.dots[i]
		if r.x1 <= sx and sx < r.x2 and r.y1 <= sy and sy < r.y2 then return W.dots[i + 1] end
	end
end
local plant = obj("ElectricityProducer", 3000, 3000, 100)
local lab = obj("Lab", 3500, 3000, 100)
local broken = obj("Mine", 4000, 3000, 100); broken.is_malfunctioned = true
local idle = obj("Factory", 4500, 3000, 100)
local plain = obj("Factory", 5000, 3000, 100)
local elsewhere = obj("Factory", 5500, 3000, 100)
CurrentMap.City.labels.Building = { dome, plant, lab, broken, idle, plain, elsewhere }
CurrentMap.City.labels.ResearchBuildings = { lab }
local other_map = {}
Notifications = {
	NotWorkingBuildings = { { CurrentMap, objects = { idle } } },
	FundingReceived = { { CurrentMap, objects = { plain } } },            -- not a warning
	BuildingStorageFull = { { other_map, objects = { elsewhere } } },     -- another map
}
NotificationPresets = {
	NotWorkingBuildings = { NotificationTemplate = "NotificationImportant" },
	FundingReceived = {},
	BuildingStorageFull = { NotificationTemplate = "NotificationImportant" },
}
function GetNotificationMap(n) return n[1] end
W:Rebuild()
assert(color_at(3000, 3000) == RGBA(255, 210, 60, 255), "power is yellow")
assert(color_at(3500, 3000) == RGBA(190, 140, 255, 255), "research is purple")
assert(color_at(5000, 3000) == RGBA(230, 150, 200, 255), "other notifications are not problems")
assert(color_at(5500, 3000) == RGBA(230, 150, 200, 255), "warnings on another map are not problems")
assert(#W.problems == 2, "broken and not working are problems, got " .. #W.problems)
-- a warning on the current map makes it a problem as well
Notifications.BuildingStorageFull[1][1] = CurrentMap
W:Rebuild()
assert(#W.problems == 3)
-- they blink: bright, bright, dim, dim
local seen = {}
for t = 0, 3 do
	W.tick = t
	draws = {}
	W:DrawContent()
	for _, d in ipairs(draws) do
		if d[1] == "rect" and (d[3] == RGBA(255, 50, 40, 255) or d[3] == RGBA(120, 20, 20, 255)) then seen[t] = d[3] end
	end
end
assert(seen[0] == seen[1] and seen[2] == seen[3] and seen[0] ~= seen[2], "blinks")
CurrentModOptions.ShowProblems = false
W:Rebuild()
assert(#W.problems == 0 and #W.dots == 12, "problems off: drawn in their own colour")
CurrentModOptions.ShowProblems = nil

----- sectors

local function sector(id, x1, y1, status) return { id = id, area = mkbox(x1, y1, x1 + 5000, y1 + 2500), status = status } end
CurrentMap.City.MapSectors = {
	{ sector("A1", 2000, 2000, "unexplored"), sector("A2", 2000, 4500, "scanned") },
	{ sector("B1", 7000, 2000, "deep scanned"), sector("B2", 7000, 4500, "deep scanned") },
	{ sector("Z9", 900000, 900000, "unexplored") }, -- outside: not drawn
}
W:Rebuild()
assert(#W.frames == 4, "four sector frames (one outside), got " .. #W.frames)
assert(#W.shades == 4, "unexplored and scanned shaded")
assert(#W.texts == 8 and W.texts[1] == "A1", "sector names (100 px wide)")
draws = {}
W:DrawContent()
assert(count("border") == 5 and count("text") == 4, "frames, the window border and names drawn")
-- the cells are kept between scans: names measured once, but a newly scanned sector is shaded at once
local measured = 0
local measure = UIL.MeasureText
UIL.MeasureText = function(t, f) measured = measured + 1; return measure(t, f) end
local cells = W.sector_cells
W:Rebuild()
assert(W.sector_cells == cells and measured == 0, "cells kept, nothing measured")
CurrentMap.City.MapSectors[1][1].status = "deep scanned"
W:Rebuild()
assert(#W.shades == 2, "status read every scan")
W.text_sizes, W.sector_key = false, false -- as after a UI scale change
W:Rebuild()
assert(W.sector_cells ~= cells and measured == 4, "new font: measured again, once per name")
W:Rebuild()
assert(measured == 4)
UIL.MeasureText = measure
-- the timing log names the parts of the scan
assert(W.stats:find("setup %d+, sectors %d+, domes %d+, buildings %d+, units %d+"), W.stats)
CurrentModOptions.ShowSectors = false
W:Rebuild()
assert(#W.frames == 0)
CurrentModOptions.ShowSectors = nil

----- cables and pipes: one dot per pixel, rescanned when the area changes or every 10 scans

local cables = {}
for i = 0, 99 do cables[#cables + 1] = obj("Cable", 3000 + i * 10, 3000, 0) end -- 1000 world = 20 px
local pipes = { obj("Pipe", 3000, 6000, 0), obj("Pipe", 900000, 900000, 0) }     -- second one off the map
local scans = 0
function CurrentMap:MapGet(where, class)
	assert(where == W.area, "only the shown area")
	scans = scans + 1
	return class == "ElectricityGridElement" and cables or class == "LifeSupportGridElement" and pipes or {}
end
local counts = 0
function CurrentMap:MapCount(where, class)
	assert(where == W.area)
	counts = counts + 1
	return #(class == "ElectricityGridElement" and cables or class == "LifeSupportGridElement" and pipes or {})
end
W.grid_key = false
W.scans = 1 -- the next scan is number 2; number 11 counts again
W:Rebuild()
local n = #W.grid_boxes / 2
assert(n >= 20 and n <= 22, "about one dot per pixel, got " .. n)
assert(scans == 2, "read both kinds once")
for _ = 1, 8 do W:Rebuild() end
assert(scans == 2, "not read again within 10 scans")
local counted = counts
for _ = 1, 2 do W:Rebuild() end
assert(counts == counted + 2 and scans == 2, "counted after 10 scans; same count: not read again")
cables[#cables + 1] = obj("Cable", 3000, 4000, 0) -- a cable was built
for _ = 1, 10 do W:Rebuild() end
assert(scans == 4, "count changed: read again")
assert(#W.grid_boxes / 2 == n + 1, "the new piece is drawn")
CurrentModOptions.ShowGrids = false
W:Rebuild()
assert(not W.grid_boxes)
CurrentModOptions.ShowGrids = nil

----- a long scan in the window's thread goes on in the next frame; outside it, it never waits

slow_ticks = true
waits = 0
W:Rebuild()
assert(waits == 0, "not yieldable: no wait")
W.grid_key = false
W:Rebuild(true)
assert(waits > 0, "yieldable: waits for the next frame")
slow_ticks = false

----- redraw only when something changed (the window is shown: no infopanel over it)

local visible = true
W.parent = { Mode = "selection" }
W.box = mkbox(98, 98, 302, 302)
W.GetVisible = function() return visible end
W.SetVisible = function(_, v) visible = v end
local panel
function GetDialog(id) return id == "Infopanel" and panel or nil end

local invalidated = 0
W.Invalidate = function() invalidated = invalidated + 1 end
W.problems = {}
W.tick, W.dirty = 1, false
W:Update()
assert(invalidated == 1, "first tick: camera is new")
W:Update()
assert(invalidated == 1, "nothing changed: no redraw")
cam_la = point(5100, 4000, 0)
W:Update()
assert(invalidated == 2, "camera moved")
W.problems = { box(0, 0, 1, 1) }
W.tick = 3
W:Update()
assert(invalidated == 3, "blink phase changed (3 -> 4)")
W:Update()
assert(invalidated == 3, "same blink phase (4 -> 5)")
W.tick = 9
W:Update()
assert(invalidated == 4, "blink phase changed (9 -> 10)")
W.Invalidate = function() end
-- the window moved: new boxes at the next tick
W.need_rebuild = false
W.content_box = mkbox(110, 100, 310, 300)
W:DrawContent()
assert(W.need_rebuild, "rect changed")
W.content_box = mkbox(100, 100, 300, 300)
W:Rebuild()

----- hidden while an infopanel reaches over it

W.Invalidate = function() end
local function mkpanel(y2) return { window_state = "open", box = mkbox(60, 80, 400, y2), GetVisible = function() return true end } end
panel = mkpanel(90) -- short panel above the minimap
W:Update()
assert(visible, "panel above: shown")
panel = mkpanel(150) -- reaches down over it
W.need_rebuild = false
W:Update()
assert(not visible and W.need_rebuild, "covered: hidden, and no scan while hidden")
CurrentModOptions.AutoHide = false
W:Update()
assert(visible, "option off: shown")
CurrentModOptions.AutoHide = nil
W:Update()
assert(not visible)
panel.window_state = "closing"
W:Update()
assert(visible, "panel closed: shown again")
panel = mkpanel(98) -- touches the edge only
W:Update()
assert(visible, "only touching: shown")
panel = nil
W.parent.Mode = "overview"
W:Update()
assert(not visible, "overview: hidden")
W.parent.Mode = "selection"
W:Update()
assert(visible)

----- timing: slow draws are logged at most once a minute; LogTiming logs every 50 ticks

printed = {}
slow_ticks = true
W.tick = 1
now = 100000
W:DrawContent()
assert(#printed == 1 and printed[1]:find("redraw took"), "slow draw logged")
now = now + 30000
W:DrawContent()
assert(#printed == 1, "not again within a minute")
now = now + 31000
W:DrawContent()
assert(#printed == 2, "again after a minute")
slow_ticks = false
printed = {}
CurrentModOptions.LogTiming = true
W.tick = 50
W:DrawContent()
assert(#printed == 1, "LogTiming")
W.tick = 51
W:DrawContent()
assert(#printed == 1, "only every 50 ticks")
CurrentModOptions.LogTiming = nil

----- zoom to colony

CurrentMap.City.MapSectors = nil
CurrentMap.City.labels.Building = { dome, building }
CurrentModOptions.FitColony = true
W:Rebuild()
local a = W.area
assert(a.x1 == 2000 and a.y1 == 2000 and a.x2 == 12000 and a.y2 == 7000, "clamped to the whole area")

-- a small colony far inside a big map: a square of 600 m (60000) around it, kept inside the map
CurrentMap.ConstructableArea = mkbox(0, 0, 1000000, 800000)
CurrentMap.City.labels.Building = { obj("Building", 500000, 400000, 1000), obj("Building", 520000, 410000, 1000) }
CurrentMap.City.labels.Dome = {}
W:Rebuild()
a = W.area
assert(a:sizex() == 60000 and a:sizey() == 60000, "minimum size " .. a:sizex())
assert(a.x1 == 510000 - 30000 and a.y1 == 405000 - 30000, ("centred %d %d"):format(a.x1, a.y1))
x, y, w, h = W:GetMapRect()
assert(w == 200 and h == 200, "square area fills the square window")

-- a bigger colony: its extent (40000 + 2000 radius) + 2 * 15000 margin
CurrentMap.City.labels.Building[3] = obj("Building", 540000, 400000, 1000)
W:Rebuild()
assert(W.area:sizex() == 72000, "grows with the colony " .. W.area:sizex())

-- near the map edge: shifted inside
CurrentMap.City.labels.Building = { obj("Building", 1000, 1000, 100) }
W:Rebuild()
assert(W.area.x1 == 0 and W.area.y1 == 0 and W.area.x2 == 60000, "kept inside the map")

-- no buildings: the whole area
CurrentMap.City.labels.Building = {}
W:Rebuild()
assert(W.area.x2 == 1000000)

----- hidden in overview mode: the game sends UIModeChange

local igi = { Mode = "selection" }
local vis
igi.idMinimapTnt = { SetVisible = function(_, v) vis = v end }
function GetInGameInterface() return igi end
CurrentModOptions.Show = true
igi.Mode = "overview"; OnMsg.UIModeChange("overview")
assert(vis == false, "hidden in overview")
igi.Mode = "selection"; OnMsg.UIModeChange("selection")
assert(vis == true, "shown again")

----- placement: both distances are options, 0 and 0 is the corner

do
	local made
	local old_new = rawget(MinimapTntWindow, "new")
	local old_win = igi.idMinimapTnt
	igi.idMinimapTnt = nil
	MinimapTntWindow.new = function(_, props)
		made = props
		return { Open = function() end, SetVisible = function() end, box = box(0, 0, 1, 1) }
	end
	local function margins(right, bottom)
		CurrentModOptions.RightOffset, CurrentModOptions.BottomOffset = right, bottom
		MinimapTntRefresh()
		local m = made.Margins
		return m.x1 .. "," .. m.y1 .. "," .. m.x2 .. "," .. m.y2
	end
	assert(margins(nil, nil) == "0,0,20,130", "same place as before by default")
	assert(margins(0, 0) == "0,0,0,0", "in the corner")
	CurrentModOptions.RightOffset, CurrentModOptions.BottomOffset = nil, nil
	MinimapTntWindow.new = old_new
	igi.idMinimapTnt = old_win
end

----- Ctrl + left drag moves the window: shifted while it moves, kept on the screen, remembered

do
	local function make_window()
		local win
		MinimapTntWindow.new = function(_, props, parent)
			win = setmetatable({ Margins = props.Margins, measure_width = 200 + props.Margins.x2,
				measure_height = 200 + props.Margins.y2, box = box(0, 0, 0, 0), content_box = box(0, 0, 0, 0), parent = parent,
				desktop = { SetMouseCapture = function(d, w)
					local old = d.capture
					d.capture = w
					if old and old ~= w then old:OnCaptureLost() end -- as XDesktop
				end },
				scale = point(1000, 1000), Invalidate = function() end, SetVisible = function() end,
				GetVisible = function() return true end, Open = function() end, GetThread = function() end,
				GetEffectiveMargins = function(w) local m = w.Margins return m.x1, m.y1, m.x2, m.y2 end,
				SetBox = function(w, x, y, width, height)
					w.box = box(x, y, x + width, y + height)
					w.content_box = w.box
				end,
			}, { __index = MinimapTntWindow })
			win.InvalidateLayout = function(w)
				local s = w.parent.content_box
				w:SetLayoutSpace(s.x1, s.y1, s:sizex(), s:sizey())
			end
			return win
		end
		MinimapTntRefresh()
		MinimapTntWindow.new = nil
		win:Rebuild() -- the first scan comes before the first layout: the window has no size yet
		assert(not win.drawn_rect and not win:GetShift(0, 0, 10, 10))
		win:InvalidateLayout()
		return win
	end
	XWindow.SetLayoutSpace = function(w, x, y, width, height) -- right, bottom
		local _, _, r, b = w:GetEffectiveMargins()
		w:SetBox(x + width - w.measure_width, y + height - w.measure_height, w.measure_width - r, w.measure_height - b)
	end
	local function at(win, x, y, what)
		assert(math.abs(win.box.x1 - x) <= 1 and math.abs(win.box.y1 - y) <= 1 and win.box:sizex() == 200 and win.box:sizey() == 200,
			("%s: at %s,%s size %s x %s"):format(what, win.box.x1, win.box.y1, win.box:sizex(), win.box:sizey()))
	end
	local old_win = igi.idMinimapTnt
	igi.idMinimapTnt = nil
	igi.content_box = box(0, 0, 1920, 1080)
	local M = make_window()
	at(M, 1700, 750, "the options' place")
	M:Rebuild()

	-- a camera drag still moves the camera, not the window
	local eye = cam_eye
	M:OnMouseButtonDown(point(1750, 800), "L"); M:OnMousePos(point(1760, 810)); M:OnMouseButtonUp(point(1760, 810), "L")
	at(M, 1700, 750, "left drag"); assert(cam_eye ~= eye and saves == 0)

	-- Ctrl: the other way round
	ctrl, eye = true, cam_eye
	M:OnMouseButtonDown(point(1750, 800), "L")
	ctrl = false -- letting go of Ctrl first does not matter
	M:OnMousePos(point(1050, 500))
	at(M, 1000, 450, "moved with the mouse"); assert(cam_eye == eye, "the camera stays")
	local x, y, w, h = M:GetMapRect()
	local from, to = M:GetShift(x, y, w, h)
	assert(from and to.x1 - from.x1 == -700 and to.y1 - from.y1 == -300 and to:sizex() == from:sizex(), "the drawing is shifted along")
	M.need_rebuild = true; M:Update()
	assert(M.need_rebuild, "no scan while it moves")
	M:OnMousePos(point(5000, 5000)); at(M, 1720, 880, "stops in the corner")
	M:OnMousePos(point(-500, -500)); at(M, 0, 0, "stops in the other corner")
	M:OnMousePos(point(1050, 500))
	assert(saves == 0, "saved when it is let go, not at every step")
	M:OnMouseButtonUp(point(1050, 500), "L")
	assert(saves == 1 and not M.moving and not M.desktop.capture)
	M:Rebuild(); assert(not M:GetShift(M:GetMapRect()), "made again in the new place")
	M:OnMousePos(point(100, 100)); at(M, 1000, 450, "stays after the release")

	-- a Ctrl click without a move saves nothing
	ctrl = true; M:OnMouseButtonDown(point(1050, 500), "L"); M:OnMouseButtonUp(point(1050, 500), "L"); ctrl = false
	assert(saves == 1)

	-- the next game, also with another resolution: the same part of the screen, never outside it
	igi.idMinimapTnt = nil
	at(make_window(), 1000, 450, "remembered")
	igi.content_box = box(0, 0, 1280, 720)
	local R = make_window()
	at(R, 628, 266, "smaller screen")
	igi.content_box = box(0, 0, 1920, 1080)

	-- other options applied: the place stays; a distance changed: the options decide again
	igi.idMinimapTnt = nil
	MinimapTntWindow.new = function() return { Open = function() end, SetVisible = function() end, box = box(0, 0, 1, 1) } end
	OnMsg.ApplyModOptions("MinimapTnt")
	assert(CurrentModStorageTable.place, "kept")
	CurrentModOptions.RightOffset = 0
	OnMsg.ApplyModOptions("MinimapTnt")
	assert(not CurrentModStorageTable.place, "dropped")
	at(make_window(), 1720, 750, "the new distance")
	CurrentModOptions.RightOffset = nil

	-- Ctrl + middle click puts it back
	M = make_window()
	ctrl = true
	M:OnMouseButtonDown(point(1750, 800), "L"); M:OnMousePos(point(300, 300)); M:OnMouseButtonUp(point(300, 300), "L")
	at(M, 250, 250, "moved again")
	M:OnMouseButtonDown(point(300, 300), "M")
	at(M, 1700, 750, "back"); assert(not CurrentModStorageTable.place)
	ctrl = false
	MinimapTntWindow.new = nil
	igi.idMinimapTnt = old_win
end


----- wheel zoom, hover text, right click

CurrentModOptions.FitColony = false
CurrentModOptions.ShowSectors = true
local hub = obj("Building", 300000, 300000, 2000)
hub.GetDisplayName = function() return "Drone Hub" end
local drone = obj("Drone", 600000, 600000, 10)
CurrentMap.ConstructableArea = mkbox(0, 0, 1000000, 1000000)
CurrentMap.City.labels = { Building = { hub }, Drone = { drone }, Dome = {},
	ResearchBuildings = {}, Rover = {} }
CurrentMap.City.MapSectors = { { { area = mkbox(0, 0, 1000000, 1000000), status = "scanned", id = "D3" } } }
function CurrentMap:MapGet() return {} end
function CurrentMap:MapCount() return 0 end
function IsT() return false end
function IsKindOfClasses(o, ...) for _, c in ipairs({ ... }) do if o.kind == c then return true end end end
local Z = setmetatable({ content_box = mkbox(100, 100, 300, 300), desktop = { SetMouseCapture = function() end },
	Invalidate = function() end, scale = point(1000, 1000), GetThread = function() end },
	{ __index = MinimapTntWindow })
Z:Rebuild()
local hx, hy = Z:WorldToScreen(300000, 300000, Z:GetMapRect())
assert(Z:ObjectAt(point(hx, hy)) == hub, "hub under the mouse")
local dx_, dy_ = Z:WorldToScreen(600000, 600000, Z:GetMapRect())
assert(Z:ObjectAt(point(dx_, dy_)) == nil, "drones are not pointed at")
assert(Z:HoverText(point(hx, hy)) == "Drone Hub - D3", Z:HoverText(point(hx, hy)))
assert(Z:HoverText(point(dx_, dy_)) == "D3", "only the sector off a dot")
Z:OnMousePos(point(hx, hy))
assert(Z.hover == "Drone Hub - D3" and Z.hover_size[1] > 0)
draws = {}
Z:DrawContent()
local tipped = false
for _, d in ipairs(draws) do if d[1] == "text" and d[2] == "Drone Hub - D3" then tipped = true end end
assert(tipped, "hover text drawn")
Z:OnMouseLeft(point(0, 0))
assert(Z.hover == false, "cleared when the mouse leaves")

-- right click: fly to and select the building; elsewhere move the camera
local selected
function ViewAndSelectObject(o) selected = o end
Z:OnMouseButtonDown(point(hx, hy), "R")
assert(selected == hub, "right click selects")
selected = nil
Z:OnMouseButtonDown(point(hx + 7, hy), "R")
assert(selected == hub, "just beside the small dot: still selected (regression: it only moved the camera)")
selected = nil
local cam_before = cam_la
Z:OnMouseButtonDown(point(hx + 40, hy + 40), "R")
assert(selected == nil and cam_la == cam_before, "nothing near: right click does nothing")
Z:OnMouseButtonDown(point(200, 200), "L")
Z:OnMouseButtonUp(point(200, 200), "L")
assert(selected == nil and cam_la._x == 500000, "left click moves the camera and selects nothing")
-- overlapping: the dot under the mouse wins over a nearer edge, the nearest centre among several
local big = obj("Dome", 0, 0, 0)
local hits_before = Z.hits
Z.hits = { 150, 150, 20, big, 160, 150, 2, hub }
assert(Z:ObjectAt(point(160, 150)) == hub and Z:ObjectAt(point(145, 150)) == big, "building inside a dome")
Z.hits = hits_before

-- wheel: zooms around the camera's spot, and the zoomed view follows the camera (regression: it stood still)
Z.parent = { Mode = "selection" }
Z.GetVisible = function() return true end
Z.SetVisible = function() end
Z.tick = 1 -- not a regular scan
local function centre() return (Z.area:minx() + Z.area:maxx()) / 2, (Z.area:miny() + Z.area:maxy()) / 2 end
cam_eye, cam_la = point(400000, 400000, 3000), point(400000, 450000, 0)
for _ = 1, 3 do Z:OnMouseWheelForward(point(hx, hy)) end
assert(Z.zoom == 512000 and Z.need_rebuild, "zoomed in " .. tostring(Z.zoom))
Z:Update()
local cx, cy = centre()
assert(Z.area:sizex() == 512000 and cx == 400000 and cy == 450000, ("around the camera %s %s"):format(cx, cy))
cam_eye, cam_la = point(600000, 500000, 3000), point(600000, 550000, 0)
Z:Follow()
Z:Update()
cx, cy = centre()
assert(cx == 600000 and cy == 550000, ("follows the camera %s %s"):format(cx, cy))
local before = Z.scans
Z:Update()
assert(Z.scans == before, "camera still: no extra scan")
assert(not Z:Follow(), "camera still: nothing to move")
draws = {}
Z:DrawContent()
assert(count("push") == 0, "nothing shifted")
-- a small camera move is a shift of the same boxes, without a scan (regression: the zoomed map moved in jerks)
cam_eye, cam_la = point(625600, 500000, 3000), point(625600, 550000, 0) -- 1/20 of the width: 10 px
assert(Z:Follow(), "moved with the camera")
Z.tick = 1
Z:Update()
assert(Z.scans == before, "small move: no scan")
draws = {}
Z:DrawContent()
assert(count("push") == 1 and count("pop") == 1, "shifted while drawing")
for _, d in ipairs(draws) do
	if d[1] == "push" then
		local from, to = d[2].originalRect, d[2].targetRect
		assert(from.x1 == 100 and from.x2 == 300 and to.x1 == 110 and to.x2 == 310 and to.y1 == from.y1,
			("10 px to the right (+x is left): %s %s"):format(to.x1, to.y1))
	end
end
-- the engine shifts the clip rect too: shifted, it must be the window (regression: the map was drawn beside its frame)
local function check_clip(what)
	draws = {}
	Z:DrawContent()
	local clips, shifted = {}, false
	for _, d in ipairs(draws) do
		if d[1] == "clip" then
			clips[#clips + 1] = d[2]
		elseif d[1] == "unclip" then
			assert(#clips > 0, "nothing to pop")
			clips[#clips] = nil
		elseif d[1] == "push" then
			shifted = true
			assert(#clips == 1, "only the shifted clip rect")
			local c, from, to = clips[1], d[2].originalRect, d[2].targetRect
			local sx, sy = to:sizex() / from:sizex(), to:sizey() / from:sizey()
			local got = { to.x1 + (c.x1 - from.x1) * sx, to.y1 + (c.y1 - from.y1) * sy,
				to.x1 + (c.x2 - from.x1) * sx, to.y1 + (c.y2 - from.y1) * sy }
			for i, want in ipairs({ 100, 100, 300, 300 }) do
				assert(math.abs(got[i] - want) <= 1, ("%s: edge %d at %s, not %d"):format(what, i, got[i], want))
			end
		elseif d[1] == "pop" then
			shifted = false
		elseif d[1] == "line" and d[4] == RGBA(255, 255, 255, 230) then
			assert(not shifted and clips[1].x1 == 100 and clips[1].x2 == 300, "camera frame clipped to the window")
		end
	end
	assert(#clips == 0, "clip rects balanced")
end
check_clip("camera moved")
Z:OnMouseWheelBack(point(200, 200))
check_clip("zoomed out, not scanned yet")
Z:OnMouseWheelForward(point(200, 200))
-- the mouse points at what is seen, not at where the boxes were made
hub.pos = point(600000, 550000, 0)
Z:Rebuild()
cam_eye, cam_la = point(651200, 500000, 3000), point(651200, 550000, 0)
Z:Follow()
assert(Z:ObjectAt(point(220, 200)) == hub and Z:ObjectAt(point(210, 200)) == nil, "hover follows the shift")
hub.pos = point(300000, 300000, 0)
-- a move out of what was prepared: scanned again
cam_eye, cam_la = point(600000, 300000, 3000), point(600000, 350000, 0)
Z:Follow()
before, Z.tick = Z.scans, 1
Z:Update()
assert(Z.scans == before + 1, "long move: scanned again")
cam_eye, cam_la = point(600000, 500000, 3000), point(600000, 550000, 0)
Z:Follow()
Z.tick = 1
Z:Update()
-- dragging: the view stands still under the mouse and follows after the button is released
Z:OnMouseButtonDown(point(120, 120), "L")
Z:Rebuild()
cx, cy = centre()
assert(cx == 600000 and cy == 550000, "stands still while dragging")
Z:OnMouseButtonUp(point(120, 120), "L")
Z.tick = 1
Z:Follow()
Z:Update()
cx, cy = centre()
assert(cx == Z.area:minx() + 256000 and (cx ~= 600000 or cy ~= 550000), "follows after the drag")
-- at the edge: kept inside the map
cam_eye, cam_la = point(0, 0, 3000), point(0, 1000, 0)
Z.tick = 1
Z:Follow()
Z:Update()
assert(Z.area:minx() == 0 and Z.area:miny() == 0 and Z.area:sizex() == 512000, "inside the map")
for _ = 1, 30 do Z:OnMouseWheelForward(point(hx, hy)) end
assert(Z.zoom >= 20000 and Z.zoom < 25100, "stops near 200 m " .. Z.zoom)
for _ = 1, 40 do Z:OnMouseWheelBack(point(hx, hy)) end
assert(Z.zoom == 1000000, "whole map at most")
Z:OnMouseButtonDown(point(hx, hy), "M")
assert(Z.zoom == false, "middle click: back to the default")

-- terrain: slopes lit from the top left, on every orientation, inside the frame, kept until the view leaves it
local ground
terrain.GetHeight = function(_, wx, wy) return ground(wx, wy) end
terrain.GetAreaHeight = function() return 500000, 0, 1000000 end
Z.zoom, Z.view = false, false
Z:Rebuild()
local function shade_sum(t, c1, c2) -- brightness of the boxes over columns c1..c2; the base colour for the rest
	local sum = 0
	for r = 1, t.rows do
		for c = c1, c2 do
			local color, cx = t.base, (c - 0.5) * 8
			for i = 1, #t.lines[r], 2 do
				if cx > t.lines[r][i].x1 and cx < t.lines[r][i].x2 then color = t.lines[r][i + 1] end
			end
			sum = sum + color // 2^24
		end
	end
	return sum
end
-- a ridge down the middle of the screen: its left side faces the light
for up, height in pairs({
	["+y"] = function(wx) return 500000 - math.abs(wx - 500000) end,
	["-y"] = function(wx) return 500000 - math.abs(wx - 500000) end,
	["+x"] = function(_, wy) return 500000 - math.abs(wy - 500000) end,
	["-x"] = function(_, wy) return 500000 - math.abs(wy - 500000) end,
}) do
	ground, Z.up = height, up
	local t = Z:MakeTerrain()
	local colors = {}
	for _, line in ipairs(t.lines) do for i = 2, #line, 2 do colors[line[i]] = true end end
	assert(next(colors, next(colors)), "several different colours")
	assert(t.rows >= 55 and t.rows <= 57, "about 56 squares: " .. t.rows)
	assert(shade_sum(t, 5, 20) > shade_sum(t, 37, 52) * 1.5, up .. ": left side of the ridge is the light one")
end
Z.up = "+y"
ground = function() return 500000 end
Z.terrain = Z:MakeTerrain()
local n_boxes = 0
for _, line in ipairs(Z.terrain.lines) do n_boxes = n_boxes + #line end
assert(n_boxes == 0, "flat ground is one box")
ground = function(wx, wy) return (wx // 50000 + wy // 50000) % 2 * 100000 end
Z.terrain = false
assert(Z:NeedsTerrain(), "missing")
Z.terrain = Z:MakeTerrain()
assert(not Z:NeedsTerrain(), "made")
draws = {}
Z:DrawContent()
local clips, pushed = {}, 0
for _, d in ipairs(draws) do
	if d[1] == "clip" then clips[#clips + 1] = d[2] elseif d[1] == "unclip" then clips[#clips] = nil end
	if d[1] == "push" then
		pushed = pushed + 1
		local from, to, c = d[2].originalRect, d[2].targetRect, clips[#clips]
		local left = to.x1 + (c.x1 - from.x1) * (to.x2 - to.x1) / (from.x2 - from.x1)
		local right = to.x1 + (c.x2 - from.x1) * (to.x2 - to.x1) / (from.x2 - from.x1)
		assert(math.abs(left - 100) <= 1 and math.abs(right - 300) <= 1, "terrain stays in the frame")
	end
end
assert(pushed == 1 and #clips == 0, "terrain drawn, clip rects balanced")
-- zoomed: made with a margin, kept for a small move, made again after a long one, a zoom step or a new map
cam_eye, cam_la = point(500000, 400000, 3000), point(500000, 500000, 0)
Z:SetZoom(400000)
assert(Z:NeedsTerrain(), "too coarse for the zoom")
Z.terrain = Z:MakeTerrain()
assert(Z.terrain.area:sizex() >= 590000 and Z.terrain.area:sizex() <= 620000, "with a margin")
assert(not Z:NeedsTerrain())
cam_la = point(530000, 500000, 0); Z:Follow()
assert(not Z:NeedsTerrain(), "small move")
cam_la = point(620000, 500000, 0); Z:Follow()
assert(Z:NeedsTerrain(), "long move")
Z.terrain = Z:MakeTerrain()
cam_la = point(1000000, 1000000, 0); Z:Follow()
Z.terrain = Z:MakeTerrain()
assert(not Z:NeedsTerrain(), "at the map's edge: not made again and again")
now = now + 200000
assert(Z:NeedsTerrain(), "refreshed after a while")
Z.terrain = Z:MakeTerrain()
local waited = waits
slow_ticks = true
Z:MakeTerrain(true)
slow_ticks = false
assert(waits > waited, "spread over frames")
CurrentModOptions.ShowTerrain = false
assert(not Z:NeedsTerrain(), "switched off")
CurrentModOptions.ShowTerrain = nil
Z.terrain = false
Z:SetZoom(false)

-- sizes follow the object's radius (regression: the scale was an integer division, so everything had its smallest size)
CurrentMap.City.labels.Dome = { obj("Dome", 500000, 500000, 100000) }
CurrentMap.City.labels.Building = { obj("Building", 200000, 200000, 20000) }
Z:Rebuild()
assert(Z.dome_fills[1]:sizex() == 28, "dome of 20 px radius: " .. Z.dome_fills[1]:sizex())
assert(Z.dots[1]:sizex() == 9, "building of 4 px half size: " .. Z.dots[1]:sizex())
CurrentMap.City.labels.Dome, CurrentMap.City.labels.Building = {}, { hub }

-- a moved view reuses the positions of the cables, a map with a wide border shows only the sectors
local reads = 0
function CurrentMap:MapGet(_, class)
	reads = reads + 1
	return class == "ElectricityGridElement" and { obj("Cable", 300000, 300000, 0) } or {}
end
function CurrentMap:MapCount(_, class) return class == "ElectricityGridElement" and 1 or 0 end
CurrentModOptions.ShowGrids = true
Z.scans, Z.grid_key = 1, false
Z.zoom = 400000
cam_eye, cam_la = point(300000, 250000, 3000), point(300000, 300000, 0)
Z:Rebuild()
assert(reads == 2 and #Z.grid_boxes == 2, "cable read and drawn")
cam_eye, cam_la = point(350000, 250000, 3000), point(350000, 300000, 0)
Z:Rebuild()
assert(reads == 2 and #Z.grid_boxes == 2, "moved view: not read again")
Z.zoom = false
CurrentMap.City.MapArea = mkbox(200000, 200000, 800000, 800000)
Z:Rebuild()
assert(Z.area:minx() == 200000 and Z.area:sizex() == 600000, "only the sectors")

io.write("ok\n")

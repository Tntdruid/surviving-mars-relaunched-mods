-- Minimap (Surviving Mars: Relaunched)
--
-- A schematic map of the colony in the bottom-right corner of the in-game interface. Objects are read from the city's
-- labels once a second (cables and pipes every 10 seconds) and drawn from that cache; only the camera frame and the
-- blinking of broken buildings change between scans. Left click or drag moves the camera to that spot.
--
-- The map is turned like the game's overview (which differs from map to map, see OverviewOrientation): the overview's
-- viewing direction is up. Seen from above the game's world has +x to the left of +y (a left-handed view: when +y is up,
-- +x is to the left), so right on screen is (-up.y, up.x).

-- The game's Lua divides two integers to an integer (7 / 2 is 3): write "* 1.0 /" where a fraction is needed.

local floor = math.floor
local sqrt = math.sqrt
local abs = math.abs

local WINDOW_ID = "idMinimapTnt"
local TICK = 200            -- ms between redraws (camera frame, blinking)
local REBUILD_TICKS = 5     -- redraws between object scans
local GRID_SCANS = 10       -- object scans between counts of the cable and pipe pieces
local SLOW_DRAW_US = 1500   -- a redraw slower than this is logged (at most once a minute)
local SLOW_SCAN_US = 5000

local COLOR_BG = RGBA(12, 14, 22, 200)
local COLOR_AREA = RGBA(70, 40, 30, 120)
local COLOR_BORDER = RGBA(120, 230, 255, 220)
local COLOR_CAMERA = RGBA(255, 255, 255, 230)
local COLOR_UNEXPLORED = RGBA(0, 0, 0, 110)
local COLOR_SCANNED = RGBA(0, 0, 0, 45)
local COLOR_SECTOR_LINE = RGBA(255, 255, 255, 40)
local COLOR_SECTOR_TEXT = RGBA(255, 255, 255, 90)
local COLOR_CABLE = RGBA(170, 150, 60, 200)
local COLOR_PIPE = RGBA(60, 140, 160, 200)
local COLOR_DOME = RGBA(110, 190, 255, 255)
local COLOR_DOME_FILL = RGBA(110, 190, 255, 45)
local COLOR_PROBLEM = RGBA(255, 50, 40, 255)
local COLOR_PROBLEM_DIM = RGBA(120, 20, 20, 255)
local COLOR_ROCKET = RGBA(255, 255, 255, 255)
local COLOR_TIP_BG = RGBA(0, 0, 0, 170)
local COLOR_TIP_TEXT = RGBA(255, 255, 255, 230)

-- the terrain: squares coloured by height and by light from the top left, darkest to lightest
local TERRAIN_CELLS = 56       -- squares across the shown area
local TERRAIN_MARGIN = 0.25    -- made this part of the view's width further out on each side
local TERRAIN_UNIT = 8         -- size of a square in the layer's own coordinates (the engine scales it to the screen)
local TERRAIN_MAX_AGE = 120000 -- ms: made again after this time (landscaping and terraforming change the ground)
local TERRAIN_SHADES = {}
for i = 1, 10 do
	local f = (i - 1) / 9.0
	TERRAIN_SHADES[i] = RGBA(floor(34 + 100 * f), floor(19 + 62 * f), floor(16 + 42 * f), 240)
end

local ZOOM_STEP = 0.8       -- the wheel shows this part of the width per step forward
local ZOOM_MIN_SIZE = 200   -- m: the narrowest area the wheel zooms to
local VIEW_MARGIN = 0.5     -- a zoomed view is prepared this part of its width further out on each side ...
local VIEW_SHIFT = 0.2      -- ... and prepared again when the camera moved it this part of its width
local HIT_SLACK = 8         -- px on a 240 px map: how far outside a dot the mouse still points at it

-- building colours by kind, first match wins (classes that exist in the game; a missing class never matches)
local BUILDING_KINDS = {
	{ "ElectricityProducer", RGBA(255, 210, 60, 255) },
	{ "ElectricityStorage",  RGBA(255, 210, 60, 255) },
	{ "WaterProducer",       RGBA(80, 200, 240, 255) },
	{ "AirProducer",         RGBA(80, 200, 240, 255) },
	{ "Mine",                RGBA(190, 125, 75, 255) },
	{ "Factory",             RGBA(230, 150, 200, 255) },
	{ "DroneControl",        RGBA(140, 230, 140, 255) },
	{ "StorageDepot",        RGBA(150, 150, 150, 255) },
}
local COLOR_RESEARCH = RGBA(190, 140, 255, 255)
local COLOR_BUILDING = RGBA(225, 225, 225, 255)

-- label, colour, min/max half size in pixels (size follows the object's radius), option that hides it;
-- "under" layers are drawn below domes and buildings, the rest above them
local LAYERS = {
	{ label = "SubsurfaceDeposit", color = RGBA(90, 200, 110, 255), min = 1, max = 2, option = "ShowDeposits", under = true },
	{ label = "TerrainDeposit",    color = RGBA(90, 200, 110, 255), min = 1, max = 3, option = "ShowDeposits", under = true },
	{ label = "Anomaly",           color = RGBA(200, 120, 255, 255), min = 2, max = 2, option = "ShowDeposits", under = true },
	{ label = "Drone",             color = RGBA(255, 150, 50, 255), min = 1, max = 1, option = "ShowDrones", under = true, no_hit = true },
	{ label = "Rover",             color = RGBA(255, 230, 60, 255), min = 2, max = 2 },
	{ label = "AllRockets",        color = COLOR_ROCKET, min = 3, max = 4 },
}

local function Opt(id, default)
	local options = CurrentModOptions
	local value = options and options[id]
	if value == nil then
		return default
	end
	return value
end

-- true when the two boxes share more than an edge
local function Overlaps(a, b)
	return a:minx() < b:maxx() and b:minx() < a:maxx() and a:miny() < b:maxy() and b:miny() < a:maxy()
end

-- a building's infopanel (or any other panel opened as "Infopanel") that reaches down over the minimap
local function IsCoveredByInfopanel(win)
	local get = rawget(_G, "GetDialog")
	local panel = get and get("Infopanel")
	return panel and panel ~= win and panel.window_state == "open" and panel:GetVisible() and panel.box and win.box
		and Overlaps(panel.box, win.box) or false
end

local function ShouldShow(igi, win)
	if not Opt("Show", true) or not igi or igi.Mode == "overview" then
		return false
	end
	return not (win and Opt("AutoHide", true) and IsCoveredByInfopanel(win))
end

local function Ticks()
	return GetPreciseTicks and GetPreciseTicks(1000000) or 0
end

-- the world box the minimap shows: the 10 x 10 sectors, else the buildable area (which on some maps reaches far
-- outside the sectors), else the whole map
local function GetWorldArea(map)
	local area = map and map.City and map.City.MapArea
	if area and area:sizex() > 0 and area:sizey() > 0 then
		return area
	end
	area = map and map.ConstructableArea
	if area and area:sizex() > 0 and area:sizey() > 0 then
		return area
	end
	local sx, sy = terrain.GetMapSize(map)
	if (sx or 0) > 0 and (sy or 0) > 0 then
		return box(0, 0, sx, sy)
	end
end

local COLONY_MARGIN = 150 -- m around the outermost buildings
local COLONY_MIN_SIZE = 600 -- m: the smallest area shown, so a new colony is not one big blob

-- a square around the colony's buildings with a margin, kept inside the whole area
local function FitToColony(full, labels)
	local minx, miny, maxx, maxy
	for _, obj in ipairs(labels and labels.Building or empty_table) do
		if IsValid(obj) and IsValidPos(obj) then
			local x, y = obj:GetVisualPos():xy()
			local r = obj:GetRadius() or 0
			if not minx then
				minx, miny, maxx, maxy = x - r, y - r, x + r, y + r
			else
				minx, miny = Min(minx, x - r), Min(miny, y - r)
				maxx, maxy = Max(maxx, x + r), Max(maxy, y + r)
			end
		end
	end
	if not minx then
		return full
	end
	local margin = COLONY_MARGIN * guim
	local size = Max(maxx - minx, maxy - miny) + 2 * margin
	size = Max(size, COLONY_MIN_SIZE * guim)
	local cx, cy = (minx + maxx) / 2, (miny + maxy) / 2
	local w, h = Min(size, full:sizex()), Min(size, full:sizey())
	local x1 = Clamp(floor(cx - w / 2), full:minx(), full:minx() + full:sizex() - w)
	local y1 = Clamp(floor(cy - h / 2), full:miny(), full:miny() + full:sizey() - h)
	return box(x1, y1, x1 + w, y1 + h)
end

-- the view moved inside the whole area, and no larger than it
local function ClampView(view, full)
	local w, h = Min(view:sizex(), full:sizex()), Min(view:sizey(), full:sizey())
	local x1 = Clamp(view:minx(), full:minx(), full:maxx() - w)
	local y1 = Clamp(view:miny(), full:miny(), full:maxy() - h)
	return box(x1, y1, x1 + w, y1 + h)
end

-- the zoomed view: a square of the given size around the spot the camera looks at, kept inside the whole area
local function CameraView(size, full, old)
	local cx, cy
	local eye, la
	if cameraRTS and cameraRTS.GetPosLookAt then
		eye, la = cameraRTS.GetPosLookAt()
	end
	if la and la ~= InvalidPos() then
		cx, cy = la:xy()
	else
		old = old or full
		cx, cy = (old:minx() + old:maxx()) / 2, (old:miny() + old:maxy()) / 2
	end
	local x1, y1 = floor(cx - size / 2), floor(cy - size / 2)
	return ClampView(box(x1, y1, x1 + size, y1 + size), full)
end

-- the world direction that is up in the game's overview of this map: "+y", "-y", "+x" or "-x"
local function OverviewUp(map)
	local calc = rawget(_G, "CalcOverviewCameraPos")
	if not calc or not map then
		return "+y"
	end
	local ok, pos, lookat = pcall(calc, 45 * 60, map) -- 45 degrees: the overview's starting angle
	if not ok or not pos or not lookat then
		return "+y"
	end
	local dx, dy = lookat:x() - pos:x(), lookat:y() - pos:y()
	if abs(dy) >= abs(dx) then
		return dy >= 0 and "+y" or "-y"
	end
	return dx >= 0 and "+x" or "-x"
end

-- buildings named in one of the game's own warnings on this map (the "Important" and "Critical" notifications: not
-- working, no drone service, storage full, input shortage, power or water shortage ...), read from the notification
-- lists instead of asking every building (GetUIWarning builds texts and is slow)
local function CollectProblems(map)
	local set = {}
	local all = rawget(_G, "Notifications")
	local presets = rawget(_G, "NotificationPresets")
	if type(all) ~= "table" then
		return set
	end
	local get_map = rawget(_G, "GetNotificationMap")
	for id, list in pairs(all) do
		local preset = presets and presets[id]
		local template = preset and preset.NotificationTemplate
		if type(template) == "string" and (template:find("Important", 1, true) or template:find("Critical", 1, true))
			and type(list) == "table" then
			for _, n in ipairs(list) do
				local objects = type(n) == "table" and n.objects
				if objects then
					local nmap = map
					if get_map then
						local ok, m = pcall(get_map, n)
						nmap = ok and m or map
					end
					if nmap == map then
						for _, obj in ipairs(objects) do
							set[obj] = true
						end
					end
				end
			end
		end
	end
	return set
end

local function BuildingColor(obj, research)
	if research[obj] then
		return COLOR_RESEARCH
	end
	for _, kind in ipairs(BUILDING_KINDS) do
		if IsKindOf(obj, kind[1]) then
			return kind[2]
		end
	end
	return COLOR_BUILDING
end

DefineClass.MinimapTntWindow = {
	__parents = { "XWindow" },
	HandleMouse = true,
	DrawOnTop = true,
	HAlign = "right",
	VAlign = "bottom",
	area = false,         -- world box shown
	drawn_area = false,   -- world box the prepared boxes were made for (a scan can take several frames)
	view = false,         -- world box shown while zoomed: follows the camera every frame, between the scans
	zoom = false,         -- width in world units chosen with the wheel; false: the colony or the whole map
	hits = false,         -- flat: x, y, radius, object (what the mouse can point at)
	hover = false,        -- text shown at the top while the mouse is over the minimap
	hover_size = false,   -- { width, height } of the hover text
	up = "+y",            -- world direction drawn upwards
	up_logged = false,
	-- what is drawn, in screen coordinates, made by Rebuild for the map rect in rect_key
	rect_key = false,
	drawn_rect = false,   -- that map rect as a box: a moved window shifts the prepared boxes along
	shades = false,       -- flat: box, colour (sectors)
	frames = false,       -- boxes (sector borders)
	texts = false,        -- flat: text, box
	grid_boxes = false,   -- flat: box, colour (cables, pipes)
	under = false,        -- flat: box, colour (deposits, anomalies, drones)
	dome_fills = false,   -- boxes
	dome_lines = false,   -- flat: point, point
	dots = false,         -- flat: box, colour (buildings, rovers, rockets)
	problems = false,     -- boxes (blinking)
	grid_key = false,     -- area and rect the grid boxes were made for
	grid_points = false,  -- flat: world x, y, colour of every cable and pipe piece
	grid_map = false,     -- map they were read from
	grid_count = false,   -- number of cable and pipe pieces when they were read
	sector_key = false,   -- area, direction and rect the sector cells were made for
	sector_source = false,
	sector_cells = false,
	text_sizes = false,   -- sector name -> { width, height } in the current font
	scans = 0,
	tick = 0,
	dirty = true,
	need_rebuild = false,
	last_eye = false,
	last_lookat = false,
	font_id = false,
	dragging = false,
	place = false,        -- { x, y }: where the player put it, in 1/10000 of the free screen; false: the options' place
	moving = false,       -- { x, y }: where in the window it was grabbed
	slow_logged = -60000,
	terrain = false,      -- the terrain layer, see MakeTerrain
	stats = false,        -- counts for the timing log
}

local function BlinkPhase(tick)
	return floor(tick / 2) % 2
end

function MinimapTntWindow:Open(...)
	XWindow.Open(self, ...)
	self:CreateThread("update", function(self)
		while self.window_state ~= "destroying" do
			self:Update()
			Sleep(TICK)
		end
	end, self)
	self:CreateThread("terrain", function(self)
		while self.window_state ~= "destroying" do
			if self:GetVisible() and self:NeedsTerrain() then
				local layer = self:MakeTerrain(true)
				if layer then
					self.terrain = layer
					self:Invalidate()
				end
			end
			Sleep(TICK)
		end
	end, self)
	self:CreateThread("follow", function(self)
		while self.window_state ~= "destroying" do
			if self:Follow() then
				WaitNextFrame()
			elseif self.zoom then
				WaitNextFrame(2) -- standing still: only looks whether the camera moved
			else
				Sleep(TICK)
			end
		end
	end, self)
end

-- moves the zoomed view with the camera; the prepared boxes are only shifted when drawn, not made again
function MinimapTntWindow:Follow()
	if not self.zoom or self.dragging or not self.area or not self:GetVisible() then
		return false
	end
	local full = GetWorldArea(CurrentMap)
	local view, old = full and CameraView(self.zoom, full, self.view or self.area), self.view
	if not view or old and old:minx() == view:minx() and old:miny() == view:miny() and old:sizex() == view:sizex() then
		return false
	end
	self.view = view
	self:Invalidate()
	return true
end

-- the world box on screen now
function MinimapTntWindow:ShownArea()
	return self.zoom and self.view or self.drawn_area or self.area
end

-- one tick: hide under an infopanel, scan when due, and redraw only when something on the minimap changed
function MinimapTntWindow:Update()
	if self.moving then
		return -- only shifted while the player moves the window
	end
	local show = ShouldShow(self.parent, self)
	if show ~= self:GetVisible() then
		self:SetVisible(show)
	end
	if not show then
		self.need_rebuild = true -- no scans while hidden: a fresh one when it shows again
		self.tick = self.tick + 1
		return
	end
	local view, drawn = self.zoom and self.view, self.drawn_area
	if view and drawn then
		local limit = drawn:sizex() * VIEW_SHIFT
		if view:sizex() ~= drawn:sizex() or abs(view:minx() - drawn:minx()) > limit
			or abs(view:miny() - drawn:miny()) > limit then
			self.need_rebuild = true -- the view is about to leave what was prepared
		end
	end
	if self.tick % REBUILD_TICKS == 0 or self.need_rebuild then
		self.need_rebuild = false
		self:Rebuild(true)
	end
	local tick = self.tick + 1
	if #(self.problems or empty_table) > 0 and BlinkPhase(tick) ~= BlinkPhase(self.tick) then
		self.dirty = true
	end
	self.tick = tick
	if cameraRTS and cameraRTS.GetPosLookAt then
		local eye, lookat = cameraRTS.GetPosLookAt()
		if eye ~= self.last_eye or lookat ~= self.last_lookat then
			self.last_eye, self.last_lookat = eye, lookat
			self.dirty = true
		end
	end
	if self.dirty then
		self.dirty = false
		self:Invalidate()
	end
end

function MinimapTntWindow:OnScaleChanged(...)
	self.font_id = false
	self.text_sizes = false
	self.sector_key = false
	return XWindow.OnScaleChanged(self, ...)
end

-- horizontal and vertical world extent as drawn (swapped when x is up)
function MinimapTntWindow:GetDrawnSize()
	local area = self.area
	if self.up == "+x" or self.up == "-x" then
		return area:sizey(), area:sizex()
	end
	return area:sizex(), area:sizey()
end

-- the drawing box: centred in the window, keeping the area's aspect ratio
function MinimapTntWindow:GetMapRect()
	local b = self.content_box
	if not self.area or b:sizex() <= 0 or b:sizey() <= 0 then
		return
	end
	local w, h = b:sizex(), b:sizey()
	local aw, ah = self:GetDrawnSize()
	if aw * h > ah * w then
		h = floor(w * ah / aw)
	else
		w = floor(h * aw / ah)
	end
	local x = b:minx() + floor((b:sizex() - w) / 2)
	local y = b:miny() + floor((b:sizey() - h) / 2)
	return x, y, w, h
end

function MinimapTntWindow:WorldToScreen(wx, wy, x, y, w, h, area)
	local up = self.up
	area = area or self.area
	local a, b, A, B -- across (to the right) and down, with their full extents
	if up == "+y" then     -- right is -x
		a, b, A, B = area:maxx() - wx, area:maxy() - wy, area:sizex(), area:sizey()
	elseif up == "-y" then -- right is +x
		a, b, A, B = wx - area:minx(), wy - area:miny(), area:sizex(), area:sizey()
	elseif up == "+x" then -- right is +y
		a, b, A, B = wy - area:miny(), area:maxx() - wx, area:sizey(), area:sizex()
	else                   -- right is -y
		a, b, A, B = area:maxy() - wy, wx - area:minx(), area:sizey(), area:sizex()
	end
	return x + floor(a * w / A), y + floor(b * h / B)
end

-- the world point a to the right of and b below the top left corner of the area as drawn
local function Unproject(area, up, a, b)
	if up == "+y" then
		return area:maxx() - a, area:maxy() - b
	elseif up == "-y" then
		return area:minx() + a, area:miny() + b
	elseif up == "+x" then
		return area:maxx() - b, area:miny() + a
	end
	return area:minx() + b, area:maxy() - a
end

function MinimapTntWindow:ScreenToWorld(sx, sy)
	local x, y, w, h = self:GetMapRect()
	if not x then
		return
	end
	local A, B = self:GetDrawnSize()
	local a = floor(Clamp(sx - x, 0, w) * A / w)
	local b = floor(Clamp(sy - y, 0, h) * B / h)
	return Unproject(self:ShownArea(), self.up, a, b)
end

local SLICE_US = 1500 -- a scan longer than this goes on in the next frame, so it never makes one frame slow

local DOME_SEGMENTS = 20
local CIRCLE = {}
for i = 0, DOME_SEGMENTS do
	local a = 2 * math.pi * i / DOME_SEGMENTS
	CIRCLE[i] = { math.cos(a), math.sin(a) }
end

local function RectKey(x, y, w, h)
	return x and (x * 1000003 + y * 1009 + w * 7 + h) or false
end

-- reads the map and makes the screen boxes; in the window's thread (yieldable) it spreads the work over frames
function MinimapTntWindow:Rebuild(yieldable)
	local slice = Ticks()
	local active = 0
	local count = 0
	local function step()
		count = count + 1
		if yieldable and count % 32 == 0 then
			local t = Ticks()
			if t - slice > SLICE_US then
				active = active + (t - slice)
				WaitNextFrame()
				slice = Ticks()
			end
		end
	end
	-- time per part of the scan (without the waits), for the timing log
	local phases, last = {}, 0
	local function mark(name)
		local t = active + Ticks() - slice
		phases[#phases + 1] = string.format("%s %d", name, t - last)
		last = t
	end

	local map = CurrentMap
	local city = map and map.City or UICity
	local labels = city and city.labels
	local area = GetWorldArea(map)
	if area and self.zoom then
		-- follows the camera, but stands still under the mouse while dragging
		if not self.dragging or not self.view then
			self.view = CameraView(self.zoom, area, self.view or self.area)
		end
		area = self.view
	elseif area and Opt("FitColony", true) then
		area = FitToColony(area, labels)
	end
	self.area = area or false
	local up = OverviewUp(map)
	if up ~= self.up or not self.up_logged then
		self.up_logged = true
		print(string.format("[Minimap] %s is up (overview orientation %s)", up,
			tostring(map and map.mapdata and map.mapdata.OverviewOrientation)))
	end
	self.up = up
	mark("setup")

	local shades, frames, texts, under, dome_fills, dome_lines, dots, problems = {}, {}, {}, {}, {}, {}, {}, {}
	local hits = {}
	local function hit(obj, b)
		local n = #hits
		hits[n + 1], hits[n + 2] = (b:minx() + b:maxx()) / 2, (b:miny() + b:maxy()) / 2
		hits[n + 3], hits[n + 4] = Max(b:sizex(), b:sizey()) / 2, obj
	end
	local x, y, w, h = self:GetMapRect()
	if x and labels then
		local scale = w * 1.0 / (self:GetDrawnSize())  -- pixels per world unit
		local function to_screen(wx, wy)
			return self:WorldToScreen(wx, wy, x, y, w, h)
		end
		local function dot_box(obj, size)
			local sx, sy = to_screen(obj:GetVisualPos():xy())
			return box(sx - size, sy - size, sx + size + 1, sy + size + 1)
		end
		local function size_of(obj, min, max)
			return Clamp(floor((obj:GetRadius() or 0) * scale + 0.5), min, max)
		end
		local function append(list, a, b)
			local n = #list
			list[n + 1], list[n + 2] = a, b
		end

		if Opt("ShowSectors", true) then
			-- the sector grid only changes with the area, the direction or the window: kept between scans
			local sectors = city.MapSectors or empty_table
			local key = string.format("%s,%s,%s,%s,%s,%s,%d", area:minx(), area:miny(), area:maxx(), area:maxy(), up,
				RectKey(x, y, w, h), #sectors)
			if key ~= self.sector_key or sectors ~= self.sector_source then
				self.sector_key, self.sector_source = key, sectors
				self.sector_cells = self:MakeSectorCells(sectors, to_screen, x, y, w, h, step)
			end
			for _, cell in ipairs(self.sector_cells or empty_table) do
				local status = cell[1].status
				if status == "unexplored" then
					append(shades, cell[2], COLOR_UNEXPLORED)
				elseif status == "scanned" then
					append(shades, cell[2], COLOR_SCANNED)
				end
				frames[#frames + 1] = cell[2]
				if cell[3] then
					append(texts, cell[3], cell[4])
				end
			end
		end
		mark("sectors")

		for _, dome in ipairs(labels.Dome or empty_table) do
			if IsValid(dome) and IsValidPos(dome) then
				local sx, sy = to_screen(dome:GetVisualPos():xy())
				local r = Max(3, floor((dome:GetRadius() or 0) * scale + 0.5))
				local f = floor(r * 0.7)
				dome_fills[#dome_fills + 1] = box(sx - f, sy - f, sx + f, sy + f)
				hit(dome, box(sx - r, sy - r, sx + r, sy + r))
				local prev
				for j = 0, DOME_SEGMENTS do
					local p = point(sx + floor(CIRCLE[j][1] * r + 0.5), sy + floor(CIRCLE[j][2] * r + 0.5))
					if prev then
						append(dome_lines, prev, p)
					end
					prev = p
				end
			end
			step()
		end
		mark("domes")

		local research = {}
		for _, obj in ipairs(labels.ResearchBuildings or empty_table) do
			research[obj] = true
		end
		local problem_set = Opt("ShowProblems", true) and CollectProblems(map)
		for _, obj in ipairs(labels.Building or empty_table) do
			if IsValid(obj) and not IsKindOf(obj, "Dome") and IsValidPos(obj) then
				local size = size_of(obj, 1, 6)
				local b
				if problem_set and (obj.is_malfunctioned or problem_set[obj]) then
					b = dot_box(obj, Max(size, 2))
					problems[#problems + 1] = b
				else
					b = dot_box(obj, size)
					append(dots, b, BuildingColor(obj, research))
				end
				hit(obj, b)
			end
			step()
		end
		mark("buildings")

		for _, layer in ipairs(LAYERS) do
			if not layer.option or Opt(layer.option, true) then
				local list = layer.under and under or dots
				for _, obj in ipairs(labels[layer.label] or empty_table) do
					if IsValid(obj) and IsValidPos(obj) then
						local b = dot_box(obj, size_of(obj, layer.min, layer.max))
						append(list, b, layer.color)
						if not layer.no_hit then
							hit(obj, b)
						end
					end
					step()
				end
			end
		end
		mark("units")
	end

	self.scans = self.scans + 1
	local grid_key = x and string.format("%s,%s,%s,%s,%s,%s", area:minx(), area:miny(), area:maxx(), area:maxy(),
		self.up, RectKey(x, y, w, h)) or false
	if not Opt("ShowGrids", true) then
		self.grid_boxes = false
	elseif grid_key ~= self.grid_key or self.scans % GRID_SCANS == 1 then
		-- counting is done by the engine and cheap: read the pieces again only when some were built or removed.
		-- Their world positions are kept, so a view that follows the camera only turns them into boxes again.
		local read = false
		if x and (not self.grid_key or map ~= self.grid_map or self.scans % GRID_SCANS == 1) then
			local full = GetWorldArea(map)
			local grid_count = self:CountGrids(map, full)
			if map ~= self.grid_map or grid_count ~= self.grid_count then
				self.grid_points = self:ReadGrids(map, full, step)
				self.grid_map, self.grid_count = map, grid_count
				read = true
			end
		end
		if read or grid_key ~= self.grid_key then
			self.grid_boxes = self:MakeGridBoxes(area, x, y, w, h, step)
			self.grid_key = grid_key
			mark("grids")
		end
	end

	self.shades, self.frames, self.texts, self.under = shades, frames, texts, under
	self.dome_fills, self.dome_lines, self.dots, self.problems = dome_fills, dome_lines, dots, problems
	self.hits = hits
	self.drawn_area = self.area
	self.rect_key = RectKey(x, y, w, h)
	self.drawn_rect = x and box(x, y, x + w, y + h) or false -- the first scan can come before the first layout
	self.dirty = true
	self.stats = string.format("%d dots, %d problems, %d grid dots, %d domes; us: %s", (#dots + #under) / 2,
		#problems, #(self.grid_boxes or empty_table) / 2, #dome_fills, table.concat(phases, ", "))
	self:CheckTiming("scan", active + Ticks() - slice, SLOW_SCAN_US)
end

-- the sector cells inside the map rect: { sector, rect, name, name box }; the name's size is measured once per font
function MinimapTntWindow:MakeSectorCells(sectors, to_screen, x, y, w, h, step)
	local cells = {}
	local margin = self.zoom and VIEW_MARGIN or 0
	local mx, my = w * margin, h * margin
	local font = self:GetFont()
	local sizes = self.text_sizes or {}
	self.text_sizes = sizes
	for _, row in ipairs(sectors) do
		for _, sector in ipairs(row) do
			local a = sector.area
			if a then
				local x1, y1 = to_screen(a:minx(), a:miny())
				local x2, y2 = to_screen(a:maxx(), a:maxy())
				if x1 > x2 then x1, x2 = x2, x1 end
				if y1 > y2 then y1, y2 = y2, y1 end
				if x2 > x - mx and x1 < x + w + mx and y2 > y - my and y1 < y + h + my then
					local cell = { sector, box(x1, y1, x2, y2) }
					local id = sector.id or sector.display_name
					if font and id and x2 - x1 >= 28 then
						local size = sizes[id]
						if not size then
							size = { UIL.MeasureText(id, font) }
							sizes[id] = size
						end
						if size[1] and size[2] then
							cell[3], cell[4] = id, box(x1 + 3, y1 + 2, x1 + 3 + size[1], y1 + 2 + size[2])
						end
					end
					cells[#cells + 1] = cell
				end
			end
			step()
		end
	end
	return cells
end

-- cables and pipes, at most one dot per minimap pixel
local GRID_CLASSES = { "LifeSupportGridElement", "ElectricityGridElement" }

-- cable and pipe pieces inside the shown area
function MinimapTntWindow:CountGrids(map, area)
	if not map or not map.MapCount then
		return false
	end
	local n = 0
	for _, class in ipairs(GRID_CLASSES) do
		n = n + (map:MapCount(area, class) or 0)
	end
	return n
end

-- world positions of the cable and pipe pieces, flat: x, y, colour
function MinimapTntWindow:ReadGrids(map, area, step)
	local points = {}
	if not map or not map.MapGet then
		return points
	end
	for _, class in ipairs(GRID_CLASSES) do
		local color = class == "LifeSupportGridElement" and COLOR_PIPE or COLOR_CABLE
		for _, obj in ipairs(map:MapGet(area, class) or empty_table) do
			if IsValid(obj) then
				local n = #points
				points[n + 1], points[n + 2] = obj:GetPos():xy()
				points[n + 3] = color
			end
			step()
		end
	end
	return points
end

function MinimapTntWindow:MakeGridBoxes(area, x, y, w, h, step)
	local boxes = {}
	if not x then
		return boxes
	end
	local seen = {}
	local points = self.grid_points or empty_table
	local margin = self.zoom and VIEW_MARGIN or 0
	local mx, my = area:sizex() * margin, area:sizey() * margin
	local minx, miny, maxx, maxy = area:minx() - mx, area:miny() - my, area:maxx() + mx, area:maxy() + my
	for i = 1, #points, 3 do
		local px, py = points[i], points[i + 1]
		if px >= minx and px <= maxx and py >= miny and py <= maxy then
			local sx, sy = self:WorldToScreen(px, py, x, y, w, h)
			local key = sx * 65536 + sy
			if not seen[key] then
				seen[key] = true
				local n = #boxes
				boxes[n + 1], boxes[n + 2] = box(sx, sy, sx + 1, sy + 1), points[i + 2]
			end
		end
		step()
	end
	return boxes
end

function MinimapTntWindow:CheckTiming(what, us, slow)
	local now = RealTime and RealTime() or 0
	if Opt("LogTiming", false) and self.tick % 50 == 0 or us > slow and now - self.slow_logged > 60000 then
		if us > slow then
			self.slow_logged = now
		end
		print(string.format("[Minimap] %s took %d us (%s)", what, us, self.stats or ""))
	end
end

function MinimapTntWindow:GetFont()
	if not self.font_id then
		local style = TextStyles and (TextStyles.HUDStatSmall or TextStyles.HUDStat)
		local ok, font = pcall(function() return style:GetFontIdHeightBaseline(self.scale:y()) end)
		self.font_id = ok and font or -1
	end
	return self.font_id ~= -1 and self.font_id
end

-- the ground the camera sees, roughly: a trapezoid around the look-at point, wider at the far side
local function CameraQuad()
	if not cameraRTS or not cameraRTS.GetPosLookAt then
		return
	end
	local eye, la = cameraRTS.GetPosLookAt()
	if not eye or not la or eye == InvalidPos() or la == InvalidPos() then
		return
	end
	local ex, ey, ez = eye:xyz()
	local lx, ly, lz = la:xyz()
	local dx, dy = lx - ex, ly - ey
	local len2d = sqrt(dx * dx + dy * dy)
	if len2d < 1 then
		dx, dy, len2d = 0, 1, 1  -- looking straight down: any direction will do
	end
	local dz = (ez or 0) - (lz or 0)
	local dist = sqrt(dx * dx + dy * dy + dz * dz)
	local fx, fy = dx / len2d, dy / len2d   -- forward
	local rx, ry = -fy, fx                  -- sideways
	local near, far = dist * 0.45, dist * 0.9
	local near_w, far_w = dist * 0.5, dist * 1.0
	local nx, ny = lx - fx * near, ly - fy * near
	local fx2, fy2 = lx + fx * far, ly + fy * far
	return {
		nx - rx * near_w, ny - ry * near_w,
		nx + rx * near_w, ny + ry * near_w,
		fx2 + rx * far_w, fy2 + ry * far_w,
		fx2 - rx * far_w, fy2 - ry * far_w,
	}
end

----- terrain

-- whether the terrain layer is missing, old, too coarse or fine for the zoom, or about to be left by the view
function MinimapTntWindow:NeedsTerrain()
	local map, shown = CurrentMap, self:ShownArea()
	local full = map and GetWorldArea(map)
	if not Opt("ShowTerrain", true) or not shown or not full or not terrain.GetHeight then
		return false
	end
	local t = self.terrain
	if not t or t.map ~= map or t.up ~= self.up or RealTime() - t.time > TERRAIN_MAX_AGE then
		return true
	end
	local size = Max(shown:sizex(), shown:sizey())
	if size > t.view_size * 1.4 or size < t.view_size * 0.7 then
		return true
	end
	local m, a = size * TERRAIN_MARGIN / 3, t.area
	return shown:minx() - m < a:minx() and a:minx() > full:minx()
		or shown:miny() - m < a:miny() and a:miny() > full:miny()
		or shown:maxx() + m > a:maxx() and a:maxx() < full:maxx() - t.step
		or shown:maxy() + m > a:maxy() and a:maxy() < full:maxy() - t.step
end

-- reads the heights around the view and makes the terrain layer: rows of boxes in the layer's own coordinates, with
-- neighbouring squares of the same colour joined. The squares lie on a grid fixed to the map, so a new layer after a
-- camera move has the same squares. Returns nothing when the map changed meanwhile.
function MinimapTntWindow:MakeTerrain(yieldable)
	local map, up, shown = CurrentMap, self.up, self:ShownArea()
	local full = GetWorldArea(map)
	local start = Ticks()
	local slice, active = start, 0
	local function pause()
		local t = Ticks()
		if yieldable and t - slice > SLICE_US then
			active = active + t - slice
			WaitNextFrame()
			slice = Ticks()
		end
		return CurrentMap == map
	end

	local view_size = Max(shown:sizex(), shown:sizey())
	local step = Max(1, floor(view_size / TERRAIN_CELLS))
	local m = view_size * TERRAIN_MARGIN
	local nx, ny = floor(full:sizex() / step), floor(full:sizey() / step)
	local i1 = Clamp(floor((shown:minx() - m - full:minx()) / step), 0, nx - 1)
	local j1 = Clamp(floor((shown:miny() - m - full:miny()) / step), 0, ny - 1)
	local i2 = Clamp(floor((shown:maxx() + m - full:minx()) / step) + 1, i1 + 1, nx)
	local j2 = Clamp(floor((shown:maxy() + m - full:miny()) / step) + 1, j1 + 1, ny)
	local area = box(full:minx() + i1 * step, full:miny() + j1 * step, full:minx() + i2 * step, full:miny() + j2 * step)
	local cols, rows = i2 - i1, j2 - j1
	if up == "+x" or up == "-x" then
		cols, rows = rows, cols
	end

	local heights = {}
	local GetHeight = terrain.GetHeight
	for r = 1, rows do
		local row = {}
		local b = floor((r - 0.5) * step)
		local wx, wy = Unproject(area, up, floor(0.5 * step), b)
		local wx2, wy2 = Unproject(area, up, floor(0.5 * step) + step, b)
		local dx, dy = wx2 - wx, wy2 - wy
		for c = 1, cols do
			row[c] = GetHeight(map, wx, wy) or 0
			wx, wy = wx + dx, wy + dy
		end
		heights[r] = row
		if not pause() then
			return
		end
	end

	local _, hmin, hmax = terrain.GetAreaHeight(map)
	hmin = hmin or 0
	local range = Max((hmax or hmin) - hmin, 1)
	local shades, used = {}, {}
	local count = #TERRAIN_SHADES
	for r = 1, rows do
		local row, above, below = heights[r], heights[Max(r - 1, 1)], heights[Min(r + 1, rows)]
		local line = {}
		for c = 1, cols do
			-- ground that rises to the right and downwards faces the light in the top left
			local slope = 6 * (row[Min(c + 1, cols)] - row[Max(c - 1, 1)] + below[c] - above[c]) / (2.0 * step)
			local v = 0.5 + 0.4 * slope / (1 + abs(slope)) + 0.35 * ((row[c] - hmin) * 1.0 / range - 0.5)
			local shade = Clamp(floor(v * count) + 1, 1, count)
			line[c] = shade
			used[shade] = (used[shade] or 0) + 1
		end
		shades[r] = line
		if not pause() then
			return
		end
	end

	-- the most common colour is drawn as one box behind the rest
	local base = 1
	for shade = 1, count do
		if (used[shade] or 0) > (used[base] or 0) then
			base = shade
		end
	end
	local lines, boxes = {}, 0
	for r = 1, rows do
		local line, shade_row = {}, shades[r]
		local c = 1
		while c <= cols do
			local shade, first = shade_row[c], c
			while c <= cols and shade_row[c] == shade do
				c = c + 1
			end
			if shade ~= base then
				local n = #line
				line[n + 1] = box((first - 1) * TERRAIN_UNIT, (r - 1) * TERRAIN_UNIT, (c - 1) * TERRAIN_UNIT, r * TERRAIN_UNIT)
				line[n + 2] = TERRAIN_SHADES[shade]
				boxes = boxes + 1
			end
		end
		lines[r] = line
		if not pause() then
			return
		end
	end
	if Opt("LogTiming", false) then
		print(string.format("[Minimap] terrain took %d us (%d x %d squares, %d boxes)", active + Ticks() - slice, cols, rows,
			boxes))
	end
	return { map = map, up = up, area = area, step = step, view_size = view_size, time = RealTime(), lines = lines,
		rows = rows, base = TERRAIN_SHADES[base], rect = box(0, 0, cols * TERRAIN_UNIT, rows * TERRAIN_UNIT) }
end

----- drawing

-- where the prepared area was drawn and where it belongs in the view shown now; nothing when they are the same
function MinimapTntWindow:GetShift(x, y, w, h)
	local drawn, shown, rect = self.drawn_area, self:ShownArea(), self.drawn_rect
	local same_place = not rect or rect:minx() == x and rect:miny() == y and rect:sizex() == w and rect:sizey() == h
	if not drawn or not shown or same_place and drawn:minx() == shown:minx() and drawn:miny() == shown:miny()
		and drawn:sizex() == shown:sizex() and drawn:sizey() == shown:sizey() then
		return
	end
	return rect or box(x, y, x + w, y + h), self:AreaOnScreen(drawn, x, y, w, h)
end

-- the box a world box covers on the screen in the view shown now
function MinimapTntWindow:AreaOnScreen(area, x, y, w, h)
	local shown = self:ShownArea()
	local x1, y1 = self:WorldToScreen(area:minx(), area:miny(), x, y, w, h, shown)
	local x2, y2 = self:WorldToScreen(area:maxx(), area:maxy(), x, y, w, h, shown)
	return box(Min(x1, x2), Min(y1, y2), Max(x1, x2), Max(y1, y2))
end

-- the point that a shift from one box to another moves to px, py
local function Unshift(px, py, from, to)
	return from:minx() + (px - to:minx()) * from:sizex() * 1.0 / to:sizex(),
		from:miny() + (py - to:miny()) * from:sizey() * 1.0 / to:sizey()
end

-- from here to EndShift the engine moves and scales what is drawn from one box to another. It moves the clip rect
-- along, so that is replaced by the one that ends up on the window (clip)
local function BeginShift(clip, from, to)
	UIL.PopClipRect()
	local x1, y1 = Unshift(clip:minx(), clip:miny(), from, to)
	local x2, y2 = Unshift(clip:maxx(), clip:maxy(), from, to)
	UIL.PushClipRect(box(floor(x1 + 0.5), floor(y1 + 0.5), floor(x2 + 0.5), floor(y2 + 0.5)), false)
	local top = UIL.ModifiersGetTop()
	UIL.PushModifier({
		modifier_type = const.modInterpolation,
		type = const.intRect,
		start = 0,
		duration = 0,
		originalRect = from,
		targetRect = to,
	})
	return top
end

local function EndShift(clip, top)
	UIL.ModifiersSetTop(top)
	UIL.PopClipRect()
	UIL.PushClipRect(clip, true)
end

function MinimapTntWindow:DrawTerrain(x, y, w, h)
	local t = self.terrain
	if not t or t.map ~= CurrentMap or t.up ~= self.up then
		return
	end
	local to = self:AreaOnScreen(t.area, x, y, w, h)
	if to:sizex() <= 0 or to:sizey() <= 0 then
		return
	end
	local map_rect = box(x, y, x + w, y + h)
	local DrawSolidRect = UIL.DrawSolidRect
	DrawSolidRect(map_rect, t.base)
	local top = BeginShift(map_rect, t.rect, to)
	local row_height = to:sizey() * 1.0 / t.rows
	local first = Max(floor((y - to:miny()) / row_height) + 1, 1)
	local last = Min(floor((y + h - to:miny()) / row_height) + 1, t.rows)
	for r = first, last do
		local line = t.lines[r]
		for i = 1, #line, 2 do
			DrawSolidRect(line[i], line[i + 1])
		end
	end
	EndShift(self.content_box, top)
	return true
end

-- a point on the screen in the coordinates of the prepared boxes
function MinimapTntWindow:ToPrepared(pt)
	local px, py = pt:xy()
	local x, y, w, h = self:GetMapRect()
	if x then
		local from, to = self:GetShift(x, y, w, h)
		if from and to:sizex() > 0 and to:sizey() > 0 then
			return Unshift(px, py, from, to)
		end
	end
	return px, py
end

-- draws the prepared boxes; only the camera frame is computed here
function MinimapTntWindow:DrawContent(clip_box)
	local start = Ticks()
	local DrawSolidRect, DrawLine = UIL.DrawSolidRect, UIL.DrawLine
	local b = self.content_box
	DrawSolidRect(b, COLOR_BG)
	local x, y, w, h = self:GetMapRect()
	if x then
		if RectKey(x, y, w, h) ~= self.rect_key then
			self.need_rebuild = true -- the window moved or resized: new boxes at the next tick
		end
		UIL.PushClipRect(b, true)
		if not self:DrawTerrain(x, y, w, h) then
			DrawSolidRect(box(x, y, x + w, y + h), COLOR_AREA)
		end
		local function draw_pairs(list)
			for i = 1, #list, 2 do
				DrawSolidRect(list[i], list[i + 1])
			end
		end
		-- a zoomed view moved since the boxes were made: the engine shifts (or, just after a wheel step, scales) them
		local top
		local from, to = self:GetShift(x, y, w, h)
		if from and to:sizex() > 0 and to:sizey() > 0 then
			top = BeginShift(b, from, to)
		end
		draw_pairs(self.shades or empty_table)
		local transparent = RGBA(0, 0, 0, 0)
		for _, rect in ipairs(self.frames or empty_table) do
			UIL.DrawBorderRect(rect, 1, 1, COLOR_SECTOR_LINE, transparent)
		end
		local font = self:GetFont()
		local texts = self.texts or empty_table
		if font then
			for i = 1, #texts, 2 do
				UIL.StretchText(texts[i], texts[i + 1], font, COLOR_SECTOR_TEXT, 0)
			end
		end
		draw_pairs(self.grid_boxes or empty_table)
		draw_pairs(self.under or empty_table)
		for _, rect in ipairs(self.dome_fills or empty_table) do
			DrawSolidRect(rect, COLOR_DOME_FILL)
		end
		local lines = self.dome_lines or empty_table
		for i = 1, #lines, 2 do
			DrawLine(lines[i], lines[i + 1], COLOR_DOME)
		end
		draw_pairs(self.dots or empty_table)
		local color = BlinkPhase(self.tick) == 0 and COLOR_PROBLEM or COLOR_PROBLEM_DIM
		for _, rect in ipairs(self.problems or empty_table) do
			DrawSolidRect(rect, color)
		end
		if top then
			EndShift(b, top)
		end
		local quad = CameraQuad()
		if quad then
			local pts = {}
			for i = 1, 8, 2 do
				local sx, sy = self:WorldToScreen(quad[i], quad[i + 1], x, y, w, h, self:ShownArea())
				pts[#pts + 1] = point(sx, sy)
			end
			for i = 1, 4 do
				DrawLine(pts[i], pts[i % 4 + 1], COLOR_CAMERA)
			end
		end
		local tip, tip_size = self.hover, self.hover_size
		if tip and font and tip_size then
			DrawSolidRect(box(x, y, x + w, y + tip_size[2] + 4), COLOR_TIP_BG)
			UIL.StretchText(tip, box(x + 3, y + 2, x + 3 + tip_size[1], y + 2 + tip_size[2]), font, COLOR_TIP_TEXT, 0)
		end
		UIL.PopClipRect()
	end
	UIL.DrawBorderRect(b, 1, 1, COLOR_BORDER, RGBA(0, 0, 0, 0))
	self:CheckTiming("redraw", Ticks() - start, SLOW_DRAW_US)
end

-- moves the camera so it looks at the world point under the screen point, keeping its height and direction
function MinimapTntWindow:MoveCamera(pt)
	if CameraTransitionThread or not cameraRTS or not cameraRTS.GetPosLookAt then
		return
	end
	local wx, wy = self:ScreenToWorld(pt:xy())
	if not wx then
		return
	end
	local eye, la = cameraRTS.GetPosLookAt()
	if not eye or not la or la == InvalidPos() then
		return
	end
	local target = point(wx, wy):SetTerrainZ(CurrentMap)
	cameraRTS.SetCamera(target - (la - eye), target, 0)
	self:Invalidate()
end

-- the object the screen point is on, else the nearest one a few pixels away (the dots are small)
function MinimapTntWindow:ObjectAt(pt)
	local px, py = self:ToPrepared(pt)
	local hits = self.hits or empty_table
	local slack = Max(HIT_SLACK, floor(self.content_box:sizex() / 30))
	local best, best_edge, best_d
	for i = 1, #hits, 4 do
		local dx, dy = hits[i] - px, hits[i + 1] - py
		local d = sqrt(dx * dx + dy * dy)
		local edge = Max(d - hits[i + 2], 0) -- 0: on the dot
		if edge <= slack and (not best or edge < best_edge or edge == best_edge and d < best_d) and IsValid(hits[i + 3]) then
			best, best_edge, best_d = hits[i + 3], edge, d
		end
	end
	return best
end

-- the sector cell under the screen point
function MinimapTntWindow:SectorAt(pt)
	local px, py = self:ToPrepared(pt)
	for _, cell in ipairs(self.sector_cells or empty_table) do
		local b = cell[2]
		if px >= b:minx() and px < b:maxx() and py >= b:miny() and py < b:maxy() then
			return cell[1]
		end
	end
end

local function NameOf(obj)
	local ok, name = pcall(function()
		local n = obj:GetDisplayName()
		if IsT(n) then
			n = _InternalTranslate(n)
		end
		return n
	end)
	return ok and type(name) == "string" and name ~= "" and name or obj.class
end

-- what the mouse points at: "Drone Hub - D3", or just the sector
function MinimapTntWindow:HoverText(pt)
	local obj = self:ObjectAt(pt)
	local sector = self:SectorAt(pt)
	local id = sector and (sector.id or sector.display_name)
	local name = obj and NameOf(obj)
	if name and id then
		return name .. " - " .. id
	end
	return name or id or false
end

function MinimapTntWindow:SetHover(text)
	text = text or false
	if text == self.hover then
		return
	end
	self.hover = text
	local font = text and self:GetFont()
	self.hover_size = font and { UIL.MeasureText(text, font) } or false
	self:Invalidate()
end

----- moving the window: Ctrl + left drag, Ctrl + middle click puts it back

-- the place the player chose; the distance options win again when they are changed afterwards
local function LoadPlace()
	local saved = CurrentModStorageTable and CurrentModStorageTable.place
	if saved and saved.right == Opt("RightOffset", 20) and saved.bottom == Opt("BottomOffset", 130) then
		return { x = saved.x, y = saved.y }
	end
	return false
end

local function SavePlace(place)
	if not CurrentModStorageTable then
		return
	end
	CurrentModStorageTable.place = place and { x = place.x, y = place.y,
		right = Opt("RightOffset", 20), bottom = Opt("BottomOffset", 130) } or nil
	local err = WriteModPersistentStorageTable()
	if err then
		print("[Minimap] could not save the place: " .. tostring(err))
	end
end

-- a part of the free space, so the window stays on the screen in any resolution, size and UI scale
function MinimapTntWindow:SetLayoutSpace(space_x, space_y, space_width, space_height)
	local place = self.place
	if not place then
		return XWindow.SetLayoutSpace(self, space_x, space_y, space_width, space_height)
	end
	local left, top, right, bottom = self:GetEffectiveMargins() -- part of the measured size
	local width = Min(self.measure_width, space_width) - left - right
	local height = Min(self.measure_height, space_height) - top - bottom
	self:SetBox(space_x + floor((space_width - width) * place.x / 10000.0 + 0.5),
		space_y + floor((space_height - height) * place.y / 10000.0 + 0.5), width, height)
end

function MinimapTntWindow:MoveWindow(pt)
	local px, py = pt:xy()
	local space, b = self.parent.content_box, self.box
	local free_x, free_y = space:sizex() - b:sizex(), space:sizey() - b:sizey()
	if free_x <= 0 or free_y <= 0 then
		return
	end
	local x = Clamp(px - self.moving.x - space:minx(), 0, free_x)
	local y = Clamp(py - self.moving.y - space:miny(), 0, free_y)
	if x == b:minx() - space:minx() and y == b:miny() - space:miny() then
		return
	end
	self.place = { x = floor(x * 10000.0 / free_x + 0.5), y = floor(y * 10000.0 / free_y + 0.5) }
	self.moving.moved = true
	self:InvalidateLayout()
	self:Invalidate()
end

function MinimapTntWindow:EndMove()
	local moving = self.moving
	self.moving = false
	if moving and moving.moved then
		self.need_rebuild = true
		SavePlace(self.place)
		print(string.format("[Minimap] moved to %d, %d", self.box:minx(), self.box:miny()))
	end
end

function MinimapTntWindow:OnMouseButtonDown(pt, button)
	local ctrl = terminal.IsKeyPressed(const.vkControl)
	if Opt("LogTiming", false) then
		print("[Minimap] mouse button " .. tostring(button) .. (ctrl and " with Ctrl" or ""))
	end
	if button == "L" and ctrl then
		local px, py = pt:xy()
		self.moving = { x = px - self.box:minx(), y = py - self.box:miny() }
		self:SetHover(false)
		self.desktop:SetMouseCapture(self)
		return "break"
	elseif button == "M" and ctrl then
		self.place = false
		self.need_rebuild = true
		SavePlace(false)
		self:InvalidateLayout()
		self:Invalidate()
		return "break"
	elseif button == "L" then
		self.dragging = true
		self.desktop:SetMouseCapture(self)
		self:MoveCamera(pt)
		return "break"
	elseif button == "R" then
		-- fly to the object named at the top of the map and select it; nothing there: do nothing (left click moves)
		local obj = self:ObjectAt(pt)
		if Opt("LogTiming", false) then
			print("[Minimap] right click: " .. (obj and tostring(obj.class) or "nothing there"))
		end
		if obj then
			ViewAndSelectObject(obj)
		end
		return "break"
	elseif button == "M" then
		self:SetZoom(false)
		return "break"
	end
end

function MinimapTntWindow:OnMousePos(pt)
	if self.moving then
		self:MoveWindow(pt)
		return "break"
	end
	if self.dragging then
		self:MoveCamera(pt)
		return "break"
	end
	self:SetHover(self:HoverText(pt))
end

function MinimapTntWindow:OnMouseLeft(pt, child)
	self:SetHover(false)
	return XWindow.OnMouseLeft(self, pt, child)
end

-- a new width to show (false: the default view); the minimap shows it from the next tick
function MinimapTntWindow:SetZoom(size)
	self.zoom = size or false
	local full = size and GetWorldArea(CurrentMap)
	if not full then
		self.view = false
	elseif not self.dragging or not self.view then
		self.view = CameraView(size, full, self.view or self.area)
	end
	self.need_rebuild = true
	self:Invalidate()
	local thread = self:GetThread("update")
	if thread then
		Wakeup(thread)
	end
end

-- zooms by factor (below 1: in) around the spot the camera looks at
function MinimapTntWindow:ZoomBy(factor)
	local full = GetWorldArea(CurrentMap)
	if not full or not self.area then
		return
	end
	local size = floor((self.zoom or Max(self.area:sizex(), self.area:sizey())) * factor)
	if factor < 1 and size < ZOOM_MIN_SIZE * guim then
		return
	end
	self:SetZoom(Min(size, Max(full:sizex(), full:sizey())))
end

function MinimapTntWindow:OnMouseWheelForward(pt)
	self:ZoomBy(ZOOM_STEP)
	return "break"
end

function MinimapTntWindow:OnMouseWheelBack(pt)
	self:ZoomBy(1 / ZOOM_STEP)
	return "break"
end

function MinimapTntWindow:OnMouseButtonUp(pt, button)
	if button == "L" and self.moving then
		self:EndMove()
		self.desktop:SetMouseCapture()
		return "break"
	end
	if button == "L" and self.dragging then
		self.dragging = false
		self.desktop:SetMouseCapture()
		return "break"
	end
end

function MinimapTntWindow:OnCaptureLost()
	self:EndMove()
	self.dragging = false
end

----- creation and visibility

function MinimapTntRefresh()
	local igi = GetInGameInterface and GetInGameInterface()
	if not igi then
		return
	end
	local win = igi[WINDOW_ID]
	if win then
		win:delete()
	end
	if not Opt("Show", true) then
		return
	end
	local size = Opt("Size", 240)
	win = MinimapTntWindow:new({
		Id = WINDOW_ID,
		MinWidth = size, MaxWidth = size,
		MinHeight = size, MaxHeight = size,
		Margins = box(0, 0, Opt("RightOffset", 20), Opt("BottomOffset", 130)),
		Padding = box(2, 2, 2, 2),
	}, igi)
	win.place = LoadPlace()
	win:Open()
	win:SetVisible(ShouldShow(igi, win))
end

function OnMsg.InGameInterfaceCreated(igi)
	MinimapTntRefresh()
end

-- the game's own InGameInterface:SetMode sends UIModeChange (CommonLua's IGIModeChanged is not sent)
function OnMsg.UIModeChange(mode)
	local igi = GetInGameInterface and GetInGameInterface()
	local win = igi and igi[WINDOW_ID]
	if win then
		win:SetVisible(ShouldShow(igi, win))
	end
end

function OnMsg.CurrentMapChangeDone()
	local igi = GetInGameInterface and GetInGameInterface()
	local win = igi and igi[WINDOW_ID]
	if win then
		win:Rebuild()
		win:Invalidate()
	end
end

function OnMsg.ApplyModOptions(mod_id)
	if mod_id == CurrentModId then
		if CurrentModStorageTable and CurrentModStorageTable.place and not LoadPlace() then
			SavePlace(false) -- the distances were changed: they decide again
		end
		MinimapTntRefresh()
	end
end

-- the mod list was changed while a game is running: the interface already exists
CreateRealTimeThread(function()
	if rawget(_G, "GetInGameInterface") and GetInGameInterface() then
		MinimapTntRefresh()
	end
end)

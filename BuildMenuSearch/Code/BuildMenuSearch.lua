-- Build Menu Search (Surviving Mars: Relaunched)
--
-- A search field in the build menu, to the right of the category name. While there is text in it, the row of buildings
-- shows the matches from every category and submenu. The items come from the game's own UIItemMenu, so prices, locks,
-- prefabs and the click itself are the game's. Clearing the text shows the category again.

local LOCK_REASON = "BuildMenuSearch"
local MAX_RESULTS = 40 -- every button is about 25 windows
local FIELD_WIDTH = 250
local FIELD_OFFSET = 165 -- from the middle of the screen: past half of the 300 wide category name

---- matching

local function PlainName(item)
	local name = item.display_name
	if not name or name == "" then
		return ""
	end
	return (string.gsub(TTranslate(name, item, false) or "", "<[^>]*>", ""))
end

-- 1: the name starts with the text, 2: a word in it does, 3: found inside a word; nil: a word of the text is missing
local function MatchRank(name, words)
	local rank = 1
	for i, word in ipairs(words) do
		local pos = string.find(name, word, 1, true)
		if not pos then
			return
		end
		if pos ~= 1 or i > 1 then
			local at_word = pos == 1 or string.find(" " .. name, " " .. word, 1, true)
			rank = Max(rank, at_word and 2 or 3)
		end
	end
	return rank
end

local function FindItems(items, text)
	local words = {}
	for word in string.gmatch(string.lower(text), "%S+") do
		words[#words + 1] = word
	end
	local by_rank = { {}, {}, {} }
	for _, item in ipairs(items) do
		local rank = MatchRank(string.lower(item.BuildMenuSearch_name), words)
		if rank then
			table.insert(by_rank[rank], item)
		end
	end
	local found = {}
	for _, list in ipairs(by_rank) do
		for _, item in ipairs(list) do
			found[#found + 1] = item
		end
	end
	-- the game's own search (used on the research screen) also handles typos and upper case in other alphabets
	local fuzzy = #found == 0 and rawget(_G, "Utf8FuzzySearchCurrentLanguage")
	if fuzzy then
		for _, item in ipairs(items) do
			if fuzzy(text, item.BuildMenuSearch_name) then
				found[#found + 1] = item
			end
		end
	end
	return found
end

---- all buildings in the menu

local function CollectCategory(category_id, result, visited, seen)
	visited[category_id] = true
	for _, item in ipairs((UIItemMenu(category_id, "create"))) do
		-- submenus, also the ones the game makes in code (Cables, Pipes, Passages), have no building template
		local submenu = (BuildMenuSubcategories[item.Id] or not BuildingTemplates[item.Id]) and item.name
		if submenu and submenu ~= category_id then -- "Cables" in the submenu Cables is the cable itself
			if not visited[submenu] then
				CollectCategory(submenu, result, visited, seen)
			end
		elseif not seen[item.Id] then
			seen[item.Id] = true
			item.BuildMenuSearch_category = category_id
			item.BuildMenuSearch_name = PlainName(item)
			result[#result + 1] = item
		end
	end
end

local function CollectItems(menu)
	local result, visited, seen = {}, {}, {}
	local blocked = g_Tutorial and g_Tutorial.BuildMenuCategoryBlacklist or empty_table
	for _, category in ipairs(menu.cat_items) do
		if not blocked[category.id] and not visited[category.id] then
			CollectCategory(category.id, result, visited, seen)
		end
	end
	return result
end

---- the search. Its fields on the menu use rawset: the debug game asserts when an object gets an unknown member

local function GetField(menu)
	return rawget(menu, "BuildMenuSearch_edit")
end

local function IsSearching(menu)
	return rawget(menu, "BuildMenuSearch_text")
end

local function ReleaseCamera()
	if IsCameraLocked(LOCK_REASON) then
		UnlockCamera(LOCK_REASON)
	end
end

-- gives the keyboard back to the menu; the field must not get it again when another window closes
local function LeaveField(menu)
	local edit = GetField(menu)
	if edit then
		local focused = edit:IsFocused()
		edit:SetFocus(false) -- also takes it out of the desktop's list of windows to go back to
		if focused then
			menu:SetFocus()
		end
	end
	ReleaseCamera()
end

local function ForgetSearch(menu)
	rawset(menu, "BuildMenuSearch_text", false)
	rawset(menu, "BuildMenuSearch_items", false)
	menu.idContainer:SetMinWidth(0)
	local edit = GetField(menu)
	if edit and edit:GetText() ~= "" then
		edit:SetText("")
	end
end

-- without the opening animation, which would run again at every key
local function FillInstantly(menu, fill, ...)
	if RolloverControl == menu.idContainer then
		XDestroyRolloverWindow()
	end
	menu.context.instant = true
	fill(menu, ...)
	menu.context.instant = nil
end

-- mod code is loaded before the classes are built: inherited methods are not in XBuildMenu yet
local orig_SelectCategory = XBuildMenu.SelectCategory or ItemMenuBase.SelectCategory

local function EndSearch(menu)
	ForgetSearch(menu)
	FillInstantly(menu, orig_SelectCategory, menu.category)
end

local function Search(menu, text)
	if not string.find(text, "%S") then
		if IsSearching(menu) then
			EndSearch(menu)
		end
		return
	end
	rawset(menu, "BuildMenuSearch_items", rawget(menu, "BuildMenuSearch_items") or CollectItems(menu))
	rawset(menu, "BuildMenuSearch_text", text)
	menu.category_id = false -- the results have different categories, see RefreshBuilldMenuItem
	FillInstantly(menu, menu.FillCategoryItems, menu.category)
	local found = #menu.items > 0
	menu.idContainer:SetMinWidth(found and 0 or 500) -- an empty row has no width
	menu.selected_category_name = found and T(351427820906, "Search") or Untranslated("No matches")
	menu.idCategoryList.idSelectedCat:SetText(menu.selected_category_name)
end

local function PressFirstResult(menu)
	for _, item in ipairs(menu.items) do
		if item.enabled then
			item.idButton:Press()
			return
		end
	end
end

local function CreateResultButtons(menu)
	local buttons = {}
	for i, found in ipairs(FindItems(rawget(menu, "BuildMenuSearch_items"), rawget(menu, "BuildMenuSearch_text"))) do
		if i > MAX_RESULTS then
			break
		end
		local item = {} -- the table becomes the button, and the list is used again at the next key
		for k, v in pairs(found) do
			item[k] = v
		end
		item.open_as_popup = false
		local action = item.action
		item.action = action and function(...)
			LeaveField(menu) -- the keys belong to the placement now
			return action(...)
		end
		item.SelectButton = function(this)
			HexButtonItemBuildMenu.SelectButton(this)
			menu.LastSelectedButton = this
		end
		local button = HexButtonItemBuildMenu:new(item, menu.idButtonsList)
		button:SetMargins(box(0, 15, 0, 0))
		buttons[i] = button
	end
	return buttons
end

---- the field

local function SetupField(menu, edit)
	edit:SetMaxLen(40)
	edit.Hint = T(351427820906, "Search")
	edit.HintColor = RGBA(255, 255, 255, 130)
	edit.OnTextChanged = function(self)
		if menu.window_state ~= "destroying" then
			Search(menu, self:GetText())
		end
	end
	-- the camera reads its keys (WASD) past the interface
	edit.OnSetFocus = function(self, ...)
		LockCamera(LOCK_REASON)
		return XEdit.OnSetFocus(self, ...)
	end
	edit.OnKillFocus = function(self, ...)
		ReleaseCamera()
		return XEdit.OnKillFocus(self, ...)
	end
	edit.OnKbdKeyDown = function(self, key, ...)
		if key == const.vkEsc and self:GetText() ~= "" then
			LeaveField(menu)
			EndSearch(menu)
			return "break"
		elseif key == const.vkEnter then
			if IsSearching(menu) then
				PressFirstResult(menu)
			end
			return "break"
		end
		return XEdit.OnKbdKeyDown(self, key, ...)
	end
end

local function AddField(menu)
	local list = rawget(menu, "idCategoryList")
	if not list or UseGamepadUI() then
		return
	end
	local row = list.idSelectedCat.parent
	local field = XWindow:new({
		Id = "idBuildMenuSearch",
		IdNode = true,
		-- the row is as wide as the screen: centered, and the margin moves it half its size to the right
		HAlign = "center",
		Margins = box(2 * FIELD_OFFSET + FIELD_WIDTH, 0, 0, 0),
		VAlign = "center",
		MinWidth = FIELD_WIDTH,
		MaxWidth = FIELD_WIDTH,
		MinHeight = 42,
		MaxHeight = 42,
		FadeInTime = 200,
		HandleMouse = true,
	}, row)
	XFrame:new({
		Dock = "box",
		Image = "UI/CommonRemaster/rollover_background_s.png",
		FrameBox = box(36, 0, 36, 0),
	}, field)
	XImage:new({
		Margins = box(12, 0, 4, 0),
		Dock = "left",
		VAlign = "center",
		MinWidth = 28,
		MinHeight = 28,
		MaxWidth = 28,
		MaxHeight = 28,
		Image = "UI/Icons/Research/rm_magnifying_glass.png",
		ImageFit = "smallest",
	}, field)
	local wrap = MarsEdit:new({
		Dock = "box",
		HAlign = "stretch",
		VAlign = "center",
		MinWidth = 0,
		MaxWidth = 1000000,
		MinHeight = 0,
	}, field)
	local edit = wrap:ResolveId("idEdit")
	field.OnMouseButtonDown = function(_, _, button) -- the glass and the edge
		if button == "L" then
			edit:SetFocus()
			return "break"
		end
	end
	rawset(menu, "BuildMenuSearch_field", field)
	rawset(menu, "BuildMenuSearch_edit", edit)
	SetupField(menu, edit)
end

---- the build menu

local orig_Init = XBuildMenu.Init
function XBuildMenu:Init(...)
	orig_Init(self, ...)
	AddField(self)
end

local orig_Done = XBuildMenu.Done
function XBuildMenu:Done(...)
	ReleaseCamera()
	return orig_Done(self, ...)
end

local orig_SetVisible = XBuildMenu.SetVisible
function XBuildMenu:SetVisible(visible, ...)
	if visible then
		rawset(self, "BuildMenuSearch_items", false) -- something was built: what is available may have changed
	else
		ReleaseCamera()
	end
	return orig_SetVisible(self, visible, ...)
end

function XBuildMenu:SelectCategory(...)
	if IsSearching(self) then
		ForgetSearch(self)
	end
	if GetField(self) then
		LeaveField(self)
	end
	return orig_SelectCategory(self, ...)
end

-- Esc, right-click and "back": the search first, then the menu
local orig_SelectParentCategory = XBuildMenu.SelectParentCategory or ItemMenuBase.SelectParentCategory
function XBuildMenu:SelectParentCategory(...)
	if IsSearching(self) then
		LeaveField(self)
		EndSearch(self)
		return
	end
	return orig_SelectParentCategory(self, ...)
end

local orig_GetItems = XBuildMenu.GetItems
function XBuildMenu:GetItems(...)
	if IsSearching(self) then
		rawset(self, "BuildMenuSearch_items", rawget(self, "BuildMenuSearch_items") or CollectItems(self))
		return CreateResultButtons(self)
	end
	return orig_GetItems(self, ...)
end

-- the variants to switch between while placing ([ and ]): as from the submenu the building is in
local orig_GetSubCategoryTemplates = XBuildMenu.GetSubCategoryTemplates
function XBuildMenu:GetSubCategoryTemplates(category_id, ...)
	if not IsSearching(self) then
		return orig_GetSubCategoryTemplates(self, category_id, ...)
	end
	local subcategory = BuildMenuSubcategories[category_id]
	if not subcategory or not subcategory.allow_template_variants then
		return
	end
	local variants = {}
	for _, item in ipairs(rawget(self, "BuildMenuSearch_items") or CollectItems(self)) do
		if item.BuildMenuSearch_category == category_id and item.enabled then
			variants[#variants + 1] = item.name
		end
	end
	return variants
end

-- closing the menu animates the buttons and doesn't expect a row without any
local orig_EaseInButtons = XBuildMenu.EaseInButtons
function XBuildMenu:EaseInButtons(buttons, ...)
	if #buttons > 0 then
		return orig_EaseInButtons(self, buttons, ...)
	end
end

local orig_CloseItemsInterpolation = XBuildMenu.CloseItemsInterpolation
function XBuildMenu:CloseItemsInterpolation(...)
	local field = rawget(self, "BuildMenuSearch_field")
	if field then
		LeaveField(self)
		field:SetVisible(false)
	end
	return orig_CloseItemsInterpolation(self, ...)
end

-- the game refreshes every button with the category that is open; the limit on Domes depends on it
local orig_RefreshItem = RefreshBuilldMenuItem
function RefreshBuilldMenuItem(item, building_template, category, ...)
	category = rawget(item, "BuildMenuSearch_category") or category
	return orig_RefreshItem(item, building_template, category, ...)
end

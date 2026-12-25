-- Mod Options Button (Surviving Mars: Relaunched)
--
-- Adds MOD OPTIONS next to OPTIONS in the in-game menu (Escape) and in the main menu's bottom bar. It opens the
-- game's own Options dialog straight on the mod list (the "mod_choice" mode of OptionsContentWindow), so the
-- detour through Options - Mod Options is gone. BACK from the mod list returns to the menu it was opened from.

local ACTION_ID = "idModOptionsDirect"
local ACTION_NAME = T(12551, "MOD OPTIONS") -- the game's own text, so it is translated

local function FindWindow(win, pred)
	if pred(win) then
		return win
	end
	for _, child in ipairs(win) do
		local found = FindWindow(child, pred)
		if found then
			return found
		end
	end
end

local function IsOptionsDialog(win)
	return IsKindOf(win, "XDialog") and win.window_state == "open"
		and MatchDialogMode("mod_choice", win.InternalModes) and win.Mode == "options"
end

-- opens Options on the menu dialog and switches its inner dialog to the mod list
function ModOptionsButtonOpen(host)
	local dlg = IsKindOf(host, "XDialog") and host or GetParentOfKind(host, "XDialog")
	if not dlg then
		return
	end
	dlg:SetMode("Options") -- forwarded upwards to the menu that knows the "Options" mode
	CreateRealTimeThread(function()
		-- the Options dialog is spawned at the next layout pass
		for _ = 1, 50 do
			local options = FindWindow(terminal.desktop, IsOptionsDialog)
			if options then
				local category = table.find_value(OptionsCategories, "id", "ModOptions")
				options:SetMode("mod_choice", category)
				-- drop the "options" step, so BACK goes where BACK from the Options list goes
				table.remove(options.mode_log)
				return
			end
			Sleep(10)
		end
	end)
end

local function NewAction(parent, toolbar, context)
	local host = GetActionsHost(parent, true)
	local existing = host and host:ActionById(ACTION_ID)
	if existing then
		return existing, host
	end
	local action = XAction:new({
		ActionId = ACTION_ID,
		ActionName = ACTION_NAME,
		ActionIcon = "UI/Icons/main_menu_options.png",
		ActionToolbar = toolbar,
		OnAction = function(self, host, source, ...)
			ModOptionsButtonOpen(source or host)
		end,
	}, parent, context)
	return action, host
end

---- in-game menu (Escape): an entry right after OPTIONS

local function AddIngameEntry(list, context)
	for _, child in ipairs(list) do
		if child.action and child.action.ActionId == ACTION_ID then
			return
		end
	end
	local options_idx
	for i, child in ipairs(list) do
		if child.action and child.action.ActionId == "idOptions" then
			options_idx = i
			break
		end
	end
	if not options_idx then
		return
	end
	local action = NewAction(list, "", context)
	local entry = MenuEntrySmall:new({ Margins = box(10, 0, 0, 0) }, list, context)
	entry:SetText(action.ActionName)
	entry.action = action
	table.remove_entry(list, entry)
	table.insert(list, options_idx + 1, entry)
	-- not opened here: the game opens all children after spawning them
	list:InvalidateLayout()
end

local orig_XIGMenu_Init = XIGMenu.Init
function XIGMenu:Init(parent, context)
	orig_XIGMenu_Init(self, parent, context)
	local list = FindWindow(self, function(win) return win.Id == "idList" and win.SpawnChildWindows end)
	if not list then
		return
	end
	local orig_spawn = list.SpawnChildWindows
	list.SpawnChildWindows = function(list, context, ...)
		orig_spawn(list, context, ...)
		AddIngameEntry(list, context)
	end
	if #list > 0 then -- already spawned
		AddIngameEntry(list, context)
	end
end

---- main menu: a button in the bottom bar right after OPTIONS

local orig_PGBottomButtons_Init = PGBottomButtons.Init
function PGBottomButtons:Init(parent, context)
	local action, host = NewAction(parent, "bottombuttonlist", context)
	if host then
		local actions = host:GetActions()
		local options_idx = table.find(actions, "ActionId", "idOptions")
		local idx = table.find(actions, action)
		if options_idx and idx and idx ~= options_idx + 1 then
			table.remove(actions, idx)
			options_idx = table.find(actions, "ActionId", "idOptions")
			table.insert(actions, options_idx + 1, action)
		end
	end
	return orig_PGBottomButtons_Init(self, parent, context)
end

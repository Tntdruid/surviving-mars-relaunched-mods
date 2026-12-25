-- Research Path (Surviving Mars: Relaunched)
--
-- Shift+click (or the keys chosen in the mod options) a technology on the research screen to put it and everything missing on the way to it on the wishlist.
-- The base game only adds the technology itself, which then waits until a connected one has been researched.
--
-- A technology unlocks when one of its own RequireTech connections is researched (Tech:CheckUnlockPrerequisites), so
-- the path is searched backwards from the target to the nearest technology that can be researched already.

ResearchPath = {}

-- technologies already on the wishlist are paid for anyway: prefer them, but don't take pointless detours through them
local COST_NEW = 1000
local COST_LISTED = 1

-- returns the technologies to research in order, ending with tech_id (nil if there is no way yet)
function ResearchPath.Find(player, tech_id)
	if IsTechResearched(tech_id) or not player:CanWishlistTech(tech_id) then
		return
	end
	local function StepCost(id)
		return player:IsTechWishlisted(id) and COST_LISTED or COST_NEW
	end
	local cost = { [tech_id] = StepCost(tech_id) }
	local next_step = {} -- id -> the technology it leads to
	local best, best_cost
	local queue, head = { tech_id }, 1
	while queue[head] do
		local id = queue[head]
		head = head + 1
		local id_cost = cost[id]
		if not best_cost or id_cost < best_cost then
			if GetTechState(id, player) == "enabled" then
				best, best_cost = id, id_cost
			else
				for _, connection in ipairs(Techs[id].RequireTech or empty_table) do
					local other = GetObjConnnectedTo(connection)
					if other and Techs[other] and IsConnectionVisible(id, other)
						and not IsTechResearched(other) and player:CanWishlistTech(other)
					then
						local new_cost = id_cost + StepCost(other)
						if not cost[other] or new_cost < cost[other] then
							cost[other] = new_cost
							next_step[other] = id
							queue[#queue + 1] = other
						end
					end
				end
			end
		end
	end
	if not best then
		return
	end
	local path = {}
	local id = best
	while id do
		path[#path + 1] = id
		id = next_step[id]
	end
	return path
end

-- returns the number of technologies on the path that are not on the wishlist yet (0 if there is no path), and the path
function ResearchPath.CountMissing(player, tech_id)
	local path = ResearchPath.Find(player, tech_id)
	local missing = 0
	for _, id in ipairs(path or empty_table) do
		if not player:IsTechWishlisted(id) then
			missing = missing + 1
		end
	end
	return missing, path
end

-- puts the missing technologies on the wishlist, each before the ones that need it; one Undo removes them all
function ResearchPath.Add(player, tech_id)
	local missing, path = ResearchPath.CountMissing(player, tech_id)
	if missing == 0 then
		return false
	end
	player.TechWishlist = player.TechWishlist or array_set()
	local wishlist = player.TechWishlist
	local added = {}
	local insert_at = #wishlist + 1
	for i = #path, 1, -1 do
		local id = path[i]
		if wishlist[id] then
			insert_at = Min(insert_at, table.find(wishlist, id))
		else
			table.insert(wishlist, insert_at, id) -- array_set's own insert only adds at the end
			wishlist[id] = true
			added[#added + 1] = id
		end
	end
	for i, id in ipairs(added) do
		player:AddResearchUndoEntry(id, "add", { data_type = "wishlist" }, i > 1 and "group_with_last" or nil)
	end
	player:NotifyWishlistedTechs()
	ObjModified(player)
	return true
end

-- the choices of the ClickKeys option (items.lua) -> the game's name for the click (MouseShortcut: Ctrl-, Alt-, Shift-).
-- Ctrl+click alone is taken by the base game (top of the wishlist).
ResearchPath.DefaultKeys = "Shift + click"
ResearchPath.Shortcuts = {
	["Shift + click"] = "Shift-MouseL",
	["Alt + click"] = "Alt-MouseL",
	["Ctrl + Shift + click"] = "Ctrl-Shift-MouseL",
	["Ctrl + Alt + click"] = "Ctrl-Alt-MouseL",
	["Alt + Shift + click"] = "Alt-Shift-MouseL",
}

-- read at every use, so a change in the mod options works at once
function ResearchPath.GetShortcut()
	local keys = CurrentModOptions.ClickKeys
	return ResearchPath.Shortcuts[keys] or ResearchPath.Shortcuts[ResearchPath.DefaultKeys]
end

local orig_OnShortcut = XTechNode.OnShortcut
function XTechNode:OnShortcut(shortcut, source, ...)
	if shortcut == ResearchPath.GetShortcut() then
		local added = ResearchPath.Add(UIPlayer, self.context.id)
		PlayFX(added and "EnqueueResearch" or "UIDisabledButtonPressed", "start")
		return
	end
	return orig_OnShortcut(self, shortcut, source, ...)
end

local orig_GetRolloverHint = XTechNode.GetRolloverHint
function XTechNode:GetRolloverHint(...)
	local hint = orig_GetRolloverHint(self, ...)
	local tech_id = self.context.id
	if not hint or UIPlayer:CanResearchSim(tech_id) then
		return hint
	end
	local missing, path = ResearchPath.CountMissing(UIPlayer, tech_id)
	if missing == 0 or #path < 2 then
		return hint
	end
	local keys = ResearchPath.GetShortcut():gsub("MouseL", "<left_click>"):gsub("-", "+")
	return hint .. "<newline>" .. Untranslated(keys .. " Add the path to the wishlist (" .. missing .. " new)")
end

return PlaceObj('ModDef', {
	'title', "Call Commander",
	'description', "Explores the underground for you. An RC Explorer in Automated Mode drives into unexplored areas and analyzes the anomalies it finds. When it is stopped by a cave-in or a collapsed tunnel it gets help: an available RC Commander drives there, clears the rubble with its Drones and drives back. The Explorer then goes on by itself.\n\nThe mod finds the rubble that actually blocks the way. When the Explorer has nothing left to analyze or explore, the nearest blockade is cleared to open a new area. If there is another blockade behind it, the RC Commander takes that one too.\n\nNeeded: the Rover Command AI tech, an RC Explorer in Automated Mode, and an RC Commander with Drones, both underground. Collapsed tunnels also need Low-G Excavation Permits, as in the base game.\n\nAn RC Commander does not answer when at least half of its Drones are working, and any order you give it cancels the call. Each RC Commander has a button to turn this off, which also shows what is going on. Clearing you have cancelled yourself is left alone.\n\nUnder Options - Mod Options - Call Commander you can turn the mod off, turn off exploring, only clear blockades in front of revealed anomalies, or let the RC Commander stay at the blockade.\n\nWorks with new games and savegames, and can be removed at any time.",
	'short_description', "Automated RC Explorers explore the underground, and an RC Commander clears the rubble that stops them.",
	'tags', set( "TagGameplay" ),
	'image', "Mod/CallCommanderTnt/Images/Logo.png",
	'last_changes', "First version.",
	'id', "CallCommanderTnt",
	'author', "Tntdruid",
	'version_major', 1,
	'version', 1,
	'lua_revision', 350453,
	'saved_with_revision', 413407,
	'code', {
		"Code/CallCommander.lua",
	},
	'default_options', {
		Enabled = true,
		Explore = true,
		OpenNewAreas = true,
		ReturnHome = true,
	},
})

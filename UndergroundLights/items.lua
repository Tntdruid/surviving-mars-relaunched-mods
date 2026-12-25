return {
	PlaceObj('ModItemOptionNumber', {
		'name', "Reserve",
		'DisplayName', "Polymers to keep",
		'Help', "No new light is started when fewer Polymers than this would be left underground.",
		'DefaultValue', 0,
		'MaxValue', 200,
		'StepSize', 5,
	}),
	PlaceObj('ModItemOptionNumber', {
		'name', "PerTrip",
		'DisplayName', "Polymers per trip",
		'Help', "How many Polymers the RC Constructor fetches at a time. Each light needs 1.",
		'DefaultValue', 10,
		'MinValue', 1,
		'MaxValue', 50,
		'StepSize', 1,
	}),
	PlaceObj('ModItemOptionToggle', {
		'name', "AnySponsor",
		'DisplayName', "RC Constructor for every sponsor",
		'Help', "On: every sponsor can order the RC Constructor from Earth, and build it with the technology for printing rovers. Off: only ISRO, as in the base game.",
		'DefaultValue', true,
	}),
	PlaceObj('ModItemCode', {
		'name', "UndergroundLights",
		'CodeFileName', "Code/UndergroundLights.lua",
	}),
}

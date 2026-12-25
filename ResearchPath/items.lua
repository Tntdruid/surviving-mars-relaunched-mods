return {
	PlaceObj('ModItemOptionChoice', {
		'name', "ClickKeys",
		'DisplayName', "Add the whole path with",
		'Help', "The keys to hold while clicking a technology on the research screen. Choose another combination if a different mod already uses Shift + click.",
		'DefaultValue', "Shift + click",
		'ChoiceList', {
			"Shift + click",
			"Alt + click",
			"Ctrl + Shift + click",
			"Ctrl + Alt + click",
			"Alt + Shift + click",
		},
	}),
	PlaceObj('ModItemCode', {
		'name', "ResearchPath",
		'CodeFileName', "Code/ResearchPath.lua",
	}),
}
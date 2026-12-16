--!strict
-- What visitors say in their little speech bubbles. Edit freely. Some lines are Tagalog
-- (Cam's idea): they're mixed in with the English ones at Config.Visitors.Chatter.TagalogShare.
-- Each list has English lines (En) and Tagalog lines (Tl, with the English meaning noted).

local VisitorLines = {}

-- Watching an enclosure.
VisitorLines.Watch = {
	En = { "So cute!", "Look at that one!", "Aww!", "I love it here!", "They look so happy!", "Can we stay all day?", "Best zoo ever!" },
	Tl = {
		"Ang cute!", -- so cute!
		"Ang ganda!", -- so beautiful!
		"Tingnan mo!", -- look!
		"Ang saya dito!", -- it's so fun here!
		"Ang galing!", -- amazing!
	},
}

-- Watching an enclosure with a Rare, Epic or Legendary animal.
VisitorLines.Rare = {
	En = { "Whoa, a rare one!", "I've never seen one before!", "No way!", "Quick, take a picture!" },
	Tl = {
		"Grabe!", -- wow! / no way!
		"Astig!", -- cool!
		"Wow, ang bihira niyan!", -- wow, that one's rare!
	},
}

-- When the zoo's missing something they need (see Config.Amenities.Needs).
VisitorLines.Needs = {
	Toilet = {
		En = { "Where are the toilets?", "I need the loo..." },
		Tl = { "Nasaan ang CR?" }, -- where's the toilet? (CR = comfort room)
	},
	Food = {
		En = { "I'm getting hungry...", "Is there a snack stall?", "Ice cream, please!" },
		Tl = { "Gutom na ako...", "Merienda muna!" }, -- I'm hungry... / snack time first!
	},
	Drink = {
		En = { "I'm so thirsty!", "Is there anything to drink?", "Lemonade would be lovely..." },
		Tl = { "Nauuhaw ako...", "May inumin ba?" }, -- I'm thirsty... / is there a drink?
	},
	Clean = {
		En = { "The paths are a bit messy.", "Who dropped that?" },
		Tl = { "Ang kalat..." }, -- so messy...
	},
} :: { [string]: { En: { string }, Tl: { string } } }

return VisitorLines

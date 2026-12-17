--!strict
-- Everything Zookeeper Nikki says, and the objective shown at the top of the screen.
-- Edit the words freely. %s in a line is replaced with the player's name.

local Story = {}

-- When a new player arrives in the car park.
Story.Intro = {
	"Oh! You must be %s. Welcome to Tiny Zoo! I'm Nikki, the zookeeper.",
	"Your grandmother looked after this zoo for years and years... and she left it to you.",
	"It's gone a bit quiet since then. But I just know the two of us can restore it to its glory days.",
	"Let's start small. Pick an enclosure on one of the empty plots, then find an animal to live in it.",
	"Follow the little sparkly trail on the path. I'll be right here if you need me!",
}

-- After the first animal has moved in.
Story.FirstAnimal = {
	"Look at them! They're settling in already.",
	"Now let's open the gates. Buy the ticket office at the entrance and visitors will start to arrive.",
}

-- After the ticket office is built.
Story.TicketOffice = {
	"Wonderful, we're open! Visitors pay a little at the ticket office to come in...",
	"...and a little more for every animal they see. Rarer animals earn the most.",
	"The more enclosures and animals you have, the higher your zoo rating, and the more visitors come each minute.",
	"No rush, though. Grow the zoo however you like. Your grandmother would be so proud.",
}

-- If the ticket office costs more than the player has left, she pays the difference.
Story.ChippedIn = "Nikki chipped in the rest. Thank you, Grandma's tin!"

-- What she says if you talk to her again, by current objective.
Story.Hints = {
	BuildPen = { "Pick any empty plot with a + on it and choose an enclosure. Follow the trail!" },
	GetAnimal = { "Walk up to your new enclosure and press E to find an animal for it." },
	TicketOffice = { "The ticket office goes right by the entrance arch. Then the visitors can come in!" },
} :: { [string]: { string } }

-- Once the intro is done, she says one of these.
Story.Chat = {
	"The animals look so happy here.",
	"Rare animals bring in the most visitors. Keep trying your luck!",
	"Every enclosure you build makes the zoo rating go up.",
	"Your grandmother always said a zoo is about the animals first.",
	"Have you seen the visitors' faces? They love it here.",
	"I like to pop round and check on the animals. They're all doing beautifully.",
	"I'll be by the entrance most of the time, saying hello to the visitors.",
}

-- If the player hasn't tried build mode after a while (Config.Zookeeper.BuildNudgeAfter),
-- she walks over and says this.
Story.BuildNudge = {
	"Hi %s! Have you tried decorating the enclosures yet?",
	"Tap the Build button on the right of the screen. You can add dens, climbing blocks, flowers and more.",
	"The animals love a cosy home, and the visitors love seeing it!",
}

-- An enclosure with animals has had no path beside it for a while (Config.Land.NoPathNudgeAfter):
-- Nikki walks over and explains (Cam, 16 Dec round 4).
Story.NeedsPath = {
	"%s! Your %s looks lovely, but the visitors can't get to it.",
	"Lay a path right up to one side of it. Tap Build, then Paths.",
	"Once visitors can walk up and see the animals, they'll pay to watch them!",
}

-- The first time visitors get unhappy because there are no toilets (Cam, 16 Dec): Nikki
-- walks over, explains the Build menu's buildings and suggests a toilet block.
Story.ToiletTip = {
	"%s! Have you noticed? Some of our visitors are hopping from foot to foot...",
	"There's nowhere for them to go to the loo! Unhappy visitors don't pay as much.",
	"Tap the Build button on the right, then Buildings. Toilets, snack stalls, drinks carts... they're all in there.",
	"Pop a toilet block somewhere near the paths, and watch the smiles come back!",
}

-- Feature tips (Cam, 17 Dec): once the tutorial is over, Nikki tells each new keeper about
-- the daily gift, then the passport, and about Auto-roll after they've spun a lot. Once each.
Story.GiftTip = {
	"%s! Psst... I've left a little present for you. 🎁",
	"See the gift button on the left of the screen? There's a new one every day.",
	"Some days it doubles your whole zoo's earnings for a while. Other days it makes your next few spins extra lucky!",
	"So pop in every day and open it. I like spoiling our keepers.",
}

Story.PassportTip = {
	"Oh, %s! Have you got your Zoo Passport yet? It's the little book button on the left of the screen.",
	"Fly to another keeper's zoo with the airplane in the car park, and you'll get a stamp.",
	"Every few stamps, the zoo gives you a reward: double earnings for ten whole minutes!",
	"And Zoo Island counts too. Collect them all!",
}

Story.AutoRollTip = {
	"Wow, %s, you've been spinning a LOT! My thumbs ache just watching. 😅",
	"Did you know there's an Auto button in the gacha box?",
	"With Auto-roll it keeps spinning for you, and stops when the enclosure's full or the coins run out.",
	"Then you can sit back and watch the animals roll in!",
}

-- The line shown at the top of the screen (with the guidance trail) for each objective.
Story.Objectives = {
	MeetKeeper = "Say hello to Zookeeper Nikki",
	BuildPen = "Build your first enclosure",
	GetAnimal = "Get your first animal",
	TicketOffice = "Buy the ticket office",
} :: { [string]: string }

return Story

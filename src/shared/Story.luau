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
	"Now let's get some visitors in. Open the ticket office at the entrance and they'll start to arrive.",
}

-- After the ticket office is built.
Story.TicketOffice = {
	"Wonderful, we're open! Visitors pay a little at the ticket office to come in...",
	"...and a little more for every animal they see. Rarer animals earn the most.",
	"The more enclosures and animals you have, the higher your zoo rating, and the more visitors come each minute.",
	"No rush, though. Grow the zoo however you like. Your grandmother would be so proud.",
}

-- The ticket office is free: she pays for it out of Grandma's tin.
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

-- Chatting with Nikki once the tutorial is over (Cam, 20 Dec: "more natural language
-- dialogue... like Animal Crossing, Stardew Valley"). Each chat is a hello, one topic, and
-- sometimes a goodbye. Topics that mention the zoo are filled in by ZookeeperService:
-- %s is the player's name in Hello/Again; the Zoo lines say what each %s is.
Story.Talk = {
	Hello = {
		"Oh, hi %s!",
		"Hey there, %s!",
		"%s! Good timing, I was just thinking about you.",
		"Oh! You made me jump. Hi, %s!",
		"Hello hello, %s!",
		"Hiya, %s! Lovely day for it, isn't it?",
		"%s! Come here, come here, I've got something to tell you.",
	},
	-- Talking to her again within a couple of minutes.
	Again = {
		"Back again, %s? I don't mind one bit.",
		"You're very chatty today, %s! I love it.",
		"Hmm? Did you forget something, %s?",
		"Oh, it's you again! Hello again, %s.",
	},
	-- Little things about Nikki and the zoo.
	Musings = {
		{ "I tried to teach the frogs a song this morning.", "They only know one note. But they sing it with feeling." },
		{ "Do you ever wonder what the animals dream about?", "I reckon it's snacks. It's always snacks." },
		{ "I found one of your grandmother's old notebooks in the shed.", "Every page is just animal doodles and 'remember to buy more hay'. She was so organised." },
		{ "Some mornings I get here early, before anyone else.", "It's so quiet you can hear the animals yawning. Best part of my day." },
		{ "A little girl asked me today if the animals have names.", "I told her they all do. Then I spent my lunch break making them up." },
		{ "I've been practising my animal noises.", "Ahem... *hoot*. Hmm. That was meant to be a frog." },
		{ "Your grandmother used to say you can tell a good zoo by its happiest animal.", "I think ours is doing just fine." },
		{ "I keep a jar of treats in my apron pocket.", "Don't tell the visitors. They'll want some too." },
		{ "Do you know what I love most about this place?", "Every day is a little bit different. Just like the animals." },
		{ "If you ever need a break, the benches by the paths are very comfy.", "I've 'tested' them all. For science." },
		{ "The visitors keep asking me which animal is my favourite.", "I always say whichever one is looking at me right now." },
		{ "I like to hum while I sweep the paths.", "The birds have started humming back. Or maybe they're complaining." },
	},
	-- December (UTC), mixed in with the musings.
	Winter = {
		{ "Brrr, it's getting chilly!", "I knitted a few of the little ones tiny scarves. They mostly chewed them, but it's the thought that counts." },
		{ "It's nearly the holidays!", "Your grandmother used to hang lights on every fence post. Maybe we should too?" },
		{ "Have you got your cosy socks out yet?", "I'm wearing two pairs. Zookeeping is cold work." },
	},
	-- About the zoo. Each %s is filled in as the comment says.
	Newest = { -- the newest animal's name
		{ "Have you said hello to the %s yet?", "I think they're still getting used to everything. Give them a little wave!" },
		{ "The %s keeps following me round the fence when I walk past.", "I think we're friends now." },
	},
	Rarest = { -- the rarest animal's name, then its rarity in lower case
		{ "I still can't believe we have a %s.", "A %s one! Your grandmother would have dropped her watering can." },
		{ "The visitors go all quiet when they see the %s.", "That's how you know it's %s. They just stare." },
	},
	Count = { -- how many animals live in the zoo
		{ "We're looking after %s animals now!", "I've given every single one a nickname. Don't tell anyone." },
		{ "%s animals! When I started here, it was just me and a very grumpy goose.", "Look how far we've come." },
	},
	Enclosures = { -- how many enclosures there are
		{ "%s enclosures, and every one of them is someone's home.", "That's a lot of homes to be proud of." },
	},
	Visitors = { -- no fill
		{ "Did you see that family by the entrance?", "The little one wouldn't stop pointing at everything. That's the best kind of visitor." },
		{ "A visitor told me this is their favourite zoo.", "I said, 'Mine too!' and they laughed. I wasn't joking." },
	},
	NoVisitors = { -- the ticket office isn't open yet
		{ "It's peaceful without any visitors...", "But I can't wait to see people's faces when we open the gates!" },
	},
	Busy = { -- the zoo's rating is high (Config.Zookeeper.BusyRating)
		{ "We're getting so popular! The queue at the gate went all the way to the car park.", "Well. Nearly. It felt like it, anyway." },
	},
	Likes = { -- how many likes the zoo has had
		{ "Guess what? %s keepers have liked our zoo!", "I printed them out and stuck them on the fridge. Metaphorically." },
	},
	Stamps = { -- how many passport stamps the player has
		{ "You've got %s stamps in your passport now!", "Where's your favourite place you've flown to? Not counting here, obviously." },
	},
	NoToilets = { -- the zoo has visitors but no toilets
		{ "Erm, %s...", "I don't want to be rude, but a few visitors are doing a funny little dance. A toilet block might help!" },
	},
	-- Sometimes she finishes with one of these.
	Bye = {
		"Anyway, I'd better get back to it. Give me a shout if you need me!",
		"Right! These buckets won't fill themselves. See you, %s!",
		"Okay, I'll let you get on. Have fun!",
		"Oh! I think I hear the feeding bell. Gotta dash!",
	},
}

-- Back after a while away (server OfflineEarnings): what the zoo made, and for how long.
-- WelcomeBackFull is added when they were away longer than she can keep it going.
Story.WelcomeBack = {
	"Welcome back, %s! We made %s coins while you were away.",
	"That's from %s of visitors. The coins are already in your pocket!",
}
Story.WelcomeBackFull = "I can only run the zoo on my own for %s at a time, so pop back soon!"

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
	"It makes every spin extra lucky for five whole minutes, so rarer animals turn up more often!",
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
	TicketOffice = "Open the ticket office",
} :: { [string]: string }

return Story

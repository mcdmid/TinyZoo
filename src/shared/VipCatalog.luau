--!strict
-- The 10 VIP visitors (Cam, 21 Dec): Id is the model in Assets > Visitors, from
-- blender/kit/vip_visitors.py (same order). A VIP visit brings one of them at random, each as
-- likely as the next (VisitorService), and the Shop shows those odds before anyone pays
-- (UI/VipOdds). If the pick ever stops being an equal one, change what the Shop says too.

export type Vip = { Id: string, Name: string, Line: string }

local VipCatalog: { Vip } = {
	{ Id = "Vip_01", Name = "Business woman", Line = "I'm thinking of investing in a zoo just like this one!" },
	{ Id = "Vip_02", Name = "Pop singer", Line = "This zoo is so cute, I might write a song about it!" },
	{ Id = "Vip_03", Name = "Pro golfer", Line = "What a lovely day for a walk round the zoo. Fore!" },
	{ Id = "Vip_04", Name = "Movie star", Line = "Darling, this zoo is simply fabulous!" },
	{ Id = "Vip_05", Name = "Rock star", Line = "This zoo rocks! Let's see those animals!" },
	{ Id = "Vip_06", Name = "Celebrity chef", Line = "Five stars! Now, where's the snack stall?" },
	{ Id = "Vip_07", Name = "Astronaut", Line = "I've seen the whole world from space, and this zoo is the best bit!" },
	{ Id = "Vip_08", Name = "Wildlife TV presenter", Line = "And here we are, at one of the finest zoos in the land!" },
	{ Id = "Vip_09", Name = "Football star", Line = "Goal! What a brilliant zoo!" },
	{ Id = "Vip_10", Name = "Magician", Line = "Ta-da! I couldn't magic up a better zoo than this!" },
}

return VipCatalog

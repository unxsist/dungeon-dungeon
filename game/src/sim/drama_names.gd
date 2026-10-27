class_name DramaNames
extends RefCounted
## DRAMA: the name pools and job titles of the personnel files (OfficeDrama picks from them with
## its own rng, so names never shift the simulation's random numbers).
##
## NAMES: Defs.Creature name -> full names (heroes share HEROES). TITLES: job nouns per kind; the
## rank in front follows the level (RANKS), so a level-up reads like a promotion: "Junior Bean
## Counter" -> "Associate Vice Bean Counter". When a pool runs dry, FIRST + LAST make up more.

## Rank per level (1..10).
const RANKS: Array[String] = ["Junior", "Associate", "Senior", "Lead", "Principal", "Head", "Associate Vice", "Vice",
	"Senior Vice", "Executive Vice"]

const NAMES := {
	"IMP": ["Beelzebob", "Gnasher Tuesday", "Pitt Stopp", "Clod Hopper", "Grub Hubbs", "Smudge Coalson", "Pickett Lyons",
		"Rocky Bottom", "Spark Plugg", "Molten Malone", "Scorchy McGee", "Fizzwick", "Kevin from Digging", "Nibs O'Hellahan",
		"Sooty Sue", "Clinker Jones", "Dusty Shafts", "Gravel Gertie", "Pitch Black", "Lumpy Lavaro", "Burnadette",
		"Skitter Pyle", "Crispin Charr", "Flicker Finnegan", "Ashley Embers", "Rubble Rouser", "Digby Downunder",
		"Toasty Tobias", "Smelter Skelton", "Furnace Frank", "Wick Waxley", "Grit Gritterson", "Crumbs McCavern",
		"Nugget Nuggins", "Sulfur Sam", "Hob Nobb", "Brick Brackett", "Cinder Ella", "Shovelle Grimsby", "Mole Patrol Pete",
		"Tiny Tim Brimstone", "Ember Lee", "Chip Chiselworth", "Lumpkin"],
	"HELLHOUND": ["Barkley Brimstone", "Cerberus Jr.", "Fido Infernoso", "Rover of the Abyss", "Lassie Cinders",
		"Growlin' Graham", "Spot (On Fire)", "Rex Ragnarok", "Bitey McBiteface", "Snarls Barkley", "Fetch Fireworth",
		"Scratch Diablo", "Hot Dog Harris", "Kibbles Pyre", "Muttley Molten", "Smokey Bones", "Fang Shui", "Chewbarker",
		"Pupper Scorchington", "Bark Twain", "Woofgang Puck", "Furball Flamewood", "Ruff Riderson", "Sniffy Sulphur",
		"Biscuit the Unholy", "Toast", "Ember Paws", "Charcoal Charlie", "Waggy Wrathbone", "Dogmatic Dave", "Snoot Infernal",
		"Gnawbert", "Pawl Revere", "Sir Barksalot", "Lava Lad", "Houndini", "Droolius Caesar", "Bork Lazarus",
		"Meatball Mephisto", "Puddles of Fire", "Heckle Pup", "Sir Woofs-a-Lot"],
	"SUCCUBUS": ["Lucy Fur", "Lilith Larkspur", "Desiree Doomwell", "Scarlett Brimstone", "Vixen Valdez", "Candy Inferno",
		"Ruby Wrathmore", "Ember Sinclair", "Temptress Tina", "Velvet Doom", "Rosie Hellfire", "Cherry Bomb Sanchez",
		"Jezebel Jones", "Delilah Damnation", "Persuasia Pitt", "Allure Ashworth", "Charmaine Charr", "Seductia Smythe",
		"Lola Lavalier", "Raven Torment", "Sin-dy Lauper", "Hexie Hart", "Brimstone Brenda", "Salome Scorch",
		"Coco Combustion", "Amber Alert", "Mona Lisa Inferno", "Sizzle Sinatra", "Flirtatia Flame", "Venus Volcano",
		"Belle Zebub", "Malice in Wonderland", "Morticia Mingle", "Siren Smoulder", "Dolly Darkheart", "Pandora Box",
		"Wanda Wickedly", "Kiki Kindling", "Tempest Tantalus", "Fiona Firestarter"],
	"TROLL": ["Grumbold Ironfist", "Big Steve Boulderson", "Gnarl Marx", "Unionized Ulf", "Bridgette Underpass",
		"Rocky Strikesworth", "Clank Hammerton", "Lumpy Picketts", "Moss Grindle", "Gristle McGrudge", "Boulder Dash",
		"Thudrick", "Stoney Overtime", "Craig from the Bridge", "Grout Wrenchley", "Hammer Time Harold", "Slab Johnson",
		"Granite Greg", "Tollbooth Tim", "Mortar Mike", "Pebble Pete", "Lugnut Larry", "Crag Wellington", "Shale Shapiro",
		"Big Bertha Bedrock", "Smash Sullivan", "Overtime Otto", "Grievance Gary", "Lunchbreak Lars", "Rubble Ruth",
		"Collective Colin", "Grunt Grumbleton", "Knuckles Bargainer", "Sledge Hamilton", "Cobble Coleman", "Basalt Barry",
		"Picket Fence Pam", "Gravelock", "Tea Break Terry", "Brenda Bedrock"],
	"GOBLIN": ["Penny Grubb", "Ledger Lugworth", "Tally Snatchett", "Audit Andy", "Nickel Nackle", "Bean Countington",
		"Receipt Rita", "Fiscal Fizzwig", "Gnash Flow", "Debit Dobbs", "Margin McNasty", "Grubby Bookworth",
		"Spreadsheet Sid", "Taxable Trevor", "Coinsworth Gribble", "Compound Ingrid", "Petty Cash Patty", "Shekel Shank",
		"Invoice Ivy", "Overdraft Ollie", "Accrual Al", "Quarterly Quentin", "Sniggle Sums", "Abacus Abernathy",
		"Wormwood Ledger", "Budget Bagsworth", "Greedle Pocketts", "Copper Cobb", "Mammon Jr.", "Skimmer Slyke",
		"Rounding Error Rupert", "Fee Fumble", "Cashflow Kenneth", "Profit Pip", "Embezzle Ezra", "Grabby Gilt",
		"Nix Nickelby", "Ka-ching Kowalski", "Sum Total Sally", "Tax Return Tamsin"],
	"VAMPIRE": ["Count Billington", "Vlad the Litigator", "Draculaw, Esq.", "Nosfer Atu, Esq.", "Lestat Liability",
		"Carmilla Clause", "Bloodworth Brief", "Fang Affidavit", "Mina Motion", "Countess Contract", "Sir Sue-a-Lot",
		"Vic Tort", "Batsy Barrister", "Hemoglobin Hughes", "Cape Fearsome", "Habeas Corpuscle", "Lady Litigation",
		"Garlicky Gary", "Deposition Drake", "Plasma Plaintiff", "Coffin Counsel", "Vlad Vellum", "Dusk Deposition",
		"Pro Bono Bathory", "Nightshade Notary", "Orlok Objection", "Subpoena Sanguine", "Claws Clause",
		"Midnight Mandamus", "Belladonna Bail", "Sanguinella Settle", "Fangsworth Fees", "Bloodsucker Billings",
		"Count Fee-ula", "Ichor Injunction", "Verdict Von Bite", "Batrice Retainer", "Lord Loophole", "Fine Print Finnegan",
		"Necksworth Notwithstanding"],
	"MINOTAUR": ["Bullington Synergy", "Moo-ler Reports", "Taurus Timesheet", "Kevin Circleback", "Minnie Tour",
		"Horned Harold", "Agenda Asterion", "Ted Stakeholder", "Bull Market Barry", "Hoofington Huddle", "Labyrinth Lou",
		"Bovine Brainstorm", "Steer Committee", "Gary Bandwidth", "Brandon Bottleneck", "Doug Deliverables",
		"Rodeo Robertson", "Chuck Bulletpoint", "Bullet Point Bev", "Cud Calendar", "Snort Sprint", "Brenda Benchmark",
		"Horns Hornby", "Synergy Sam", "Stampede Steve", "Ox Oxley", "Ken Kanban", "Paddock Pete", "Bull Pen Bob",
		"Graze Grayson", "Moodwin Metrics", "Toro Touchbase", "Stan Standup", "Dave Deep-Dive", "Brisket Bullard",
		"Matador Mike", "KPI Kyle", "Moomentum Max", "Low-Hanging Lowell", "Holistic Horace"],
	"GREMLIN": ["Glitch Gilroy", "Byte Bitterly", "Reboot Rudy", "Kernel Panic Kim", "Patch Adamsworth", "Ctrl-Alt-Dee",
		"Sudo Sue", "Bugsy Malware", "Ping Pongerton", "Firewall Phil", "Cache Money Carl", "Spam Spamley",
		"Null Pointer Nick", "Wi-Fido", "Ethernet Ethel", "Blue Screen Barney", "Have-You-Tried Hal", "Modem Mo",
		"Lag Lagrange", "Router Ruth", "Pixel Pickles", "Daemon Dan", "Overclock Olive", "Dongle Doug", "Captcha Cathy",
		"Script Kiddo", "Backslash Bart", "Bitrot Bob", "Packet Loss Pam", "Gigabyte Gus", "Torrent Tess", "Debug Dougal",
		"USB Ursula", "Ticket #666", "Static Stan", "Firmware Fern", "Cookie Crumbleton", "Hotfix Harriet",
		"Short Circuit Sid", "Sparky Server"],
	"SKELETON": ["Temp #4471", "Bonejamin Franklin", "Rib Tickler", "Skelly Kelly", "Marrow Morris", "Tibia Thompson",
		"Femur Fitzgerald", "Clavicle Clive", "Bony Maroney", "Skull Sully", "Calcium Carl", "Rattles McGee",
		"Sternum Steve", "Jawbone Joe", "Patella Pat", "Mandible Mandy", "Pelvis Presley", "Spinal Tap Tony",
		"Hollow Holloway", "Grave Graves", "Ossie Ossuary", "Bonita Bones", "Crypt Kevin", "Cranium Crane", "Mr. Bones",
		"Ulna Underwood", "Metacarpal Mel", "Phalange Phil", "Scapula Scott", "Radius Ray", "Sacrum Sam",
		"Vertebrae Vera", "Humerus Hugh", "Knuckles Ossman", "Boneanza Bill", "Ribsy Rodriguez", "Lumbar Lou",
		"Fibula Fran", "Temp #0013", "Skeletony"],
	"HEROES": ["Gabriel Goodwin", "Saint Bernard", "Halo Halloran", "Seraphina Sharp", "Michael Compliance",
		"Uriel Underwriter", "Raphael Redtape", "Harpo Harper", "Nimbus Norris", "Grace Underpressure", "Faith Formfiller",
		"Hope Handbook", "Chastity Checkbox", "Purity Paperwork", "Saint Audit", "Pious Pete", "Holier-Than-Thou Hal",
		"Clement Clipboard", "Blessington", "Virtue Vance", "Prudence Procedure", "Righteous Rick", "Gloriana Glee",
		"Hallelujah Hank", "Amen Amundsen", "Celestia Complyworth", "Haloise", "Wingston Churchill", "Feathers Fairweather",
		"Cloud Cuckoo-Lander", "Pearl Gateman", "Heavenly Hugh", "Divine Devon", "Nicholas Nitpick", "Beatrice Beatific",
		"Choirboy Charlie", "Trumpet Trevor", "Psalm Samuels", "Ethereal Ed", "Lux Lawson", "Benedict Bylaw",
		"Cherish Cherub", "Angelica Audit", "Saint Footnote"],
}

## Job nouns per kind (one picked per hire; the rank goes in front).
const TITLES := {
	"IMP": ["Imp", "Pickaxe Operative", "Digging Associate", "Hauling Specialist", "Tunnel Consultant",
		"Rock Relations Officer"],
	"HELLHOUND": ["Hellhound", "Barking Officer", "Security Hound", "Growling Executive", "Perimeter Sniffer",
		"Snack Security Officer"],
	"SUCCUBUS": ["Succubus", "Temptation Consultant", "Wailing Coordinator", "People & Culture Partner",
		"Charm Officer", "Engagement Specialist"],
	"TROLL": ["Troll", "Grievance Officer", "Picket Line Manager", "Heavy Lifting Engineer", "Workshop Steward",
		"Hammer Technician"],
	"GOBLIN": ["Goblin", "Bean Counter", "Ledger Gnasher", "Gnashing Executive", "Receivables Goblin",
		"Fiscal Despair Analyst"],
	"VAMPIRE": ["Vampire", "Counsel", "Litigator", "Contracts Bloodhound", "Fine Print Specialist", "Liability Partner"],
	"MINOTAUR": ["Minotaur", "Synergy Manager", "Meeting Facilitator", "Stakeholder Wrangler", "Process Owner",
		"Calendar Tyrant"],
	"GREMLIN": ["Gremlin", "IT Technician", "Helpdesk Gremlin", "Network Wrangler", "Systems Saboteur",
		"Reboot Specialist"],
	"SKELETON": ["Temp", "Seasonal Temp", "Contractor", "Bone-Fide Temp", "Agency Temp", "Interim Skeleton"],
}

## Spare parts for when a pool runs dry.
const FIRST: Array[String] = ["Ash", "Blaze", "Cinder", "Dante", "Ember", "Flint", "Gnash", "Hex", "Ivy", "Jinx", "Kindle",
	"Lava", "Mephisto", "Nyx", "Obsidian", "Pyre", "Quill", "Rasp", "Sulfur", "Torment", "Umber", "Vex", "Wick", "Zed"]
const LAST: Array[String] = ["Brimstone", "Infernoso", "Pheles-Jones", "Ashworth", "Cinderby", "Doomwell", "Embers",
	"Firebrand", "Grimsby", "Hellman", "Kindleworth", "Lavalle", "Moltenberg", "Pitt", "Scorch", "Smoulder", "Sulphur",
	"Torchwood", "Wrathbone", "Underhill"]


## The key of a creature kind in NAMES / TITLES ("HEROES" for every hero).
static func pool_key(kind: int) -> String:
	if Defs.is_hero(kind):
		return "HEROES"
	return String(Defs.Creature.find_key(kind))


## A job title: the rank for the level in front of the noun ("Senior Bean Counter").
static func title(noun: String, level: int) -> String:
	if noun == "":
		return ""
	return "%s %s" % [RANKS[clampi(level, 1, RANKS.size()) - 1], noun]

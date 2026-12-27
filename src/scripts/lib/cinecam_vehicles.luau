--!nonstrict
-- Per-model body catalog for the VISE vehicle list.
-- Bodies drive burnout family, collision keep-out and vehicle behavior.
-- They never write camera distance, height, pitch, FOV, smoothing, effects or the active preset.
-- The camera fits the named preset to the measured box at pose time. The preset pose
-- frames the body. The Height slider then moves the camera up and down, and pitch stays
-- on the Pitch slider. The body profile is the fallback when that box cannot be read.
--
-- Installed VISE Menu catalog: 329 base models. Police, taxi, military and wrap presets
-- reuse the same model hash, so they inherit the base body. Spawn pages can show more
-- rows than unique models.

local Vehicles = {}

Vehicles.BODIES = {
	"super",
	"sports",
	"sports_classic",
	"muscle",
	"coupe",
	"compact",
	"sedan",
	"suv",
	"pickup",
	"van",
	"offroad",
	"buggy",
	"cart",
	"quad",
	"motorcycle",
	"offroad_motorcycle",
	"scooter",
	"bicycle",
	"large",
	"boat",
	"aircraft",
}

Vehicles.LABELS = {
	super = "Super",
	sports = "Sports",
	sports_classic = "Sports Classic",
	muscle = "Muscle",
	coupe = "Coupe",
	compact = "Compact",
	sedan = "Sedan",
	suv = "SUV",
	pickup = "Pickup",
	van = "Van",
	offroad = "Off-road",
	buggy = "Buggy",
	cart = "Cart",
	quad = "Quad",
	motorcycle = "Motorcycle",
	offroad_motorcycle = "Off-road motorcycle",
	scooter = "Electric scooter",
	bicycle = "Bicycle",
	large = "Large",
	boat = "Boat",
	aircraft = "Aircraft",
}

-- model name -> body. Hash lookup is built from the stored 1.0.2.1 hashes.
local BY_NAME: { [string]: string } = {
	emerus = "super", -- veh_cat_super
	furia = "super", -- veh_cat_super
	italirsx = "super", -- veh_cat_super
	ragno = "super", -- veh_cat_super
	tempesta = "super", -- veh_cat_super
	thrax = "super", -- veh_cat_super
	vitello = "super", -- veh_cat_super
	zorrusso = "super", -- veh_cat_super
	akane = "sports", -- veh_cat_sports
	animus = "sports", -- veh_cat_sports
	banshee = "sports", -- veh_cat_sports
	carbonizzare = "sports", -- veh_cat_sports
	chavosxs = "sports", -- veh_cat_sports
	comet7 = "sports", -- veh_cat_sports
	coquette = "sports", -- veh_cat_sports
	coquette4 = "sports", -- veh_cat_sports
	cypher = "sports", -- veh_cat_sports
	drafter = "sports", -- veh_cat_sports
	elegy = "sports", -- veh_cat_sports
	fr36 = "sports", -- veh_cat_sports
	futo = "sports", -- veh_cat_sports
	grouse = "sports", -- veh_cat_sports
	growler = "sports", -- veh_cat_sports
	jugular = "sports", -- veh_cat_sports
	neon = "sports", -- veh_cat_sports
	paragon = "sports", -- veh_cat_sports
	penumbra = "sports", -- veh_cat_sports
	penumbraff = "sports", -- veh_cat_sports
	raiden = "sports", -- veh_cat_sports
	schafter3 = "sports", -- veh_cat_sports
	schafters = "sports", -- veh_cat_sports
	spritz = "sports", -- veh_cat_sports
	sugoi = "sports", -- veh_cat_sports
	sultan = "sports", -- veh_cat_sports
	tailgater2 = "sports", -- veh_cat_sports
	vectre = "sports", -- veh_cat_sports
	vstr = "sports", -- veh_cat_sports
	wymankitcar = "sports", -- veh_cat_sports
	blista2 = "sports_classic", -- veh_cat_sports_classics
	cheetah2 = "sports_classic", -- veh_cat_sports_classics
	cometretro = "sports_classic", -- veh_cat_sports_classics
	coquette2 = "sports_classic", -- veh_cat_sports_classics
	infernus2 = "sports_classic", -- veh_cat_sports_classics
	mambagt = "sports_classic", -- veh_cat_sports_classics
	sentinelclassic2 = "sports_classic", -- veh_cat_sports_classics
	sungrazer = "sports_classic", -- veh_cat_sports_classics
	transgressor = "sports_classic", -- veh_cat_sports_classics
	bogan = "muscle", -- veh_cat_muscle
	buccaneer = "muscle", -- veh_cat_muscle
	buffalo = "muscle", -- veh_cat_muscle
	buffalo6 = "muscle", -- veh_cat_muscle
	chino = "muscle", -- veh_cat_muscle
	devanity = "muscle", -- veh_cat_muscle
	deviant = "muscle", -- veh_cat_muscle
	dominator = "muscle", -- veh_cat_muscle
	dominator7 = "muscle", -- veh_cat_muscle
	dominator9 = "muscle", -- veh_cat_muscle
	dominatorclassic = "muscle", -- veh_cat_muscle
	gauntlet4 = "muscle", -- veh_cat_muscle
	gauntlet5 = "muscle", -- veh_cat_muscle
	hermes = "muscle", -- veh_cat_muscle
	hustler = "muscle", -- veh_cat_muscle
	impaler5 = "muscle", -- veh_cat_muscle
	impaler6 = "muscle", -- veh_cat_muscle
	manana = "muscle", -- veh_cat_muscle
	phoenix = "muscle", -- veh_cat_muscle
	picador = "muscle", -- veh_cat_muscle
	ruiner = "muscle", -- veh_cat_muscle
	slamvan = "muscle", -- veh_cat_muscle
	stallion = "muscle", -- veh_cat_muscle
	stanier55 = "muscle", -- veh_cat_muscle
	tulip = "muscle", -- veh_cat_muscle
	tulip2 = "muscle", -- veh_cat_muscle
	vamos = "muscle", -- veh_cat_muscle
	vigero3 = "muscle", -- veh_cat_muscle
	pmp700 = "coupe", -- veh_cat_coupes
	shifter = "coupe", -- veh_cat_coupes
	windsor2 = "coupe", -- veh_cat_coupes
	zion2 = "coupe", -- veh_cat_coupes
	arcturus = "sedan", -- veh_cat_sedans
	asterope2 = "sedan", -- veh_cat_sedans
	clarion = "boat", -- veh_cat_sedans
	emperor = "sedan", -- veh_cat_sedans
	feroci = "sedan", -- veh_cat_sedans
	intruder = "sedan", -- veh_cat_sedans
	lasso = "sedan", -- veh_cat_sedans
	meritlx = "sedan", -- veh_cat_sedans
	moocher = "sedan", -- veh_cat_sedans
	parkland = "sedan", -- veh_cat_sedans
	primo = "sedan", -- veh_cat_sedans
	stanier = "sedan", -- veh_cat_sedans
	stanierg2 = "sedan", -- veh_cat_sedans
	trotter = "sedan", -- veh_cat_sedans
	willard = "sedan", -- veh_cat_sedans
	woodland = "sedan", -- veh_cat_sedans
	aphid = "compact", -- veh_cat_compacts
	greta = "compact", -- veh_cat_compacts
	iota = "compact", -- veh_cat_compacts
	lowline = "compact", -- veh_cat_compacts
	tao = "boat", -- veh_cat_compacts
	vivanite = "compact", -- veh_cat_compacts
	aleutian = "suv", -- veh_cat_suvs
	allander = "suv", -- veh_cat_suvs
	astron = "suv", -- veh_cat_suvs
	baller2 = "suv", -- veh_cat_suvs
	baller8 = "suv", -- veh_cat_suvs
	cavalcade3 = "suv", -- veh_cat_suvs
	dorado = "suv", -- veh_cat_suvs
	dubsta = "suv", -- veh_cat_suvs
	granger = "suv", -- veh_cat_suvs
	granger3600lx = "suv", -- veh_cat_suvs
	gresleyxt = "suv", -- veh_cat_suvs
	jubilee = "suv", -- veh_cat_suvs
	landstalker2 = "suv", -- veh_cat_suvs
	mesa = "suv", -- veh_cat_suvs
	montagne = "suv", -- veh_cat_suvs
	montagnexl = "suv", -- veh_cat_suvs
	patriot3 = "suv", -- veh_cat_suvs
	reblagts = "suv", -- veh_cat_suvs
	schutzen = "suv", -- veh_cat_suvs
	toros = "suv", -- veh_cat_suvs
	xls = "suv", -- veh_cat_suvs
	bandito = "buggy", -- veh_cat_offroad
	bfinjection4 = "buggy", -- veh_cat_offroad
	blast = "offroad", -- veh_cat_offroad
	blazer4 = "quad", -- veh_cat_offroad
	crawler = "offroad", -- veh_cat_offroad
	dominatorbuggy = "buggy", -- veh_cat_offroad
	dzy200 = "aircraft", -- veh_cat_offroad
	dzy80 = "aircraft", -- veh_cat_offroad
	hellion = "offroad", -- veh_cat_offroad
	kamacho = "offroad", -- veh_cat_offroad
	marshall = "large", -- veh_cat_offroad
	outlaw = "buggy", -- veh_cat_offroad
	rancher = "offroad", -- veh_cat_offroad
	rebel = "offroad", -- veh_cat_offroad
	riata = "offroad", -- veh_cat_offroad
	riataclassic = "offroad", -- veh_cat_offroad
	swamp = "offroad", -- veh_cat_offroad
	verus = "quad", -- veh_cat_offroad
	wastelander = "large", -- veh_cat_offroad
	bison = "pickup", -- veh_cat_pickups
	bison1800 = "pickup", -- veh_cat_pickups
	bison3800 = "pickup", -- veh_cat_pickups
	bison4 = "pickup", -- veh_cat_pickups
	bison900 = "pickup", -- veh_cat_pickups
	bobcatxl = "pickup", -- veh_cat_pickups
	caracara4x4 = "pickup", -- veh_cat_pickups
	contender = "pickup", -- veh_cat_pickups
	declasse500 = "pickup", -- veh_cat_pickups
	ganado = "pickup", -- veh_cat_pickups
	guardiantx2 = "pickup", -- veh_cat_pickups
	montagnepu = "pickup", -- veh_cat_pickups
	reclaimer = "pickup", -- veh_cat_pickups
	reclaimerclassic = "pickup", -- veh_cat_pickups
	sandking_4dr = "pickup", -- veh_cat_pickups
	sandkingxt = "pickup", -- veh_cat_pickups
	walton = "pickup", -- veh_cat_pickups
	yosemite = "pickup", -- veh_cat_pickups
	yosemite1500 = "pickup", -- veh_cat_pickups
	boxville = "van", -- veh_cat_vans
	burrito = "van", -- veh_cat_vans
	journey = "van", -- veh_cat_vans
	minivan = "van", -- veh_cat_vans
	rumpo = "van", -- veh_cat_vans
	speedo = "van", -- veh_cat_vans
	taco = "van", -- veh_cat_vans
	youga2 = "van", -- veh_cat_vans
	yougaxl = "van", -- veh_cat_vans
	alvinov1 = "motorcycle", -- veh_cat_motorcycles
	avarus = "motorcycle", -- veh_cat_motorcycles
	blade500 = "motorcycle", -- veh_cat_motorcycles
	carbonrs = "motorcycle", -- veh_cat_motorcycles
	cliffhanger = "offroad_motorcycle", -- veh_cat_motorcycles
	double = "motorcycle", -- veh_cat_motorcycles
	enduro = "offroad_motorcycle", -- veh_cat_motorcycles
	esskey = "motorcycle", -- veh_cat_motorcycles
	fcr = "motorcycle", -- veh_cat_motorcycles
	lectro = "motorcycle", -- veh_cat_motorcycles
	manchez = "offroad_motorcycle", -- veh_cat_motorcycles
	nightblade2 = "motorcycle", -- veh_cat_motorcycles
	nimbe = "motorcycle", -- veh_cat_motorcycles
	pulsebike = "motorcycle", -- veh_cat_motorcycles
	sanchez = "offroad_motorcycle", -- veh_cat_motorcycles
	sfb1000 = "motorcycle", -- veh_cat_motorcycles
	sovereign107 = "motorcycle", -- veh_cat_motorcycles
	zombieb = "motorcycle", -- veh_cat_motorcycles
	bmx = "bicycle", -- veh_cat_bicycles
	cruiser = "bicycle", -- veh_cat_bicycles
	crusher = "bicycle", -- veh_cat_bicycles
	eboost = "scooter", -- Shift-E FAN-E electric kick scooter
	erode = "bicycle", -- veh_cat_bicycles
	lombike = "bicycle", -- veh_cat_bicycles
	mobilityscooter = "scooter", -- Maibatsu Boomazoom electric mobility scooter
	scorcher = "bicycle", -- veh_cat_bicycles
	tribike = "bicycle", -- veh_cat_bicycles
	wheelchair = "bicycle", -- veh_cat_bicycles
	airgator = "boat", -- veh_cat_boats
	azure = "boat", -- veh_cat_boats
	bombora = "boat", -- veh_cat_boats
	calder = "boat", -- veh_cat_boats
	crake = "boat", -- veh_cat_boats
	cretacean = "boat", -- veh_cat_boats
	dibnah = "boat", -- veh_cat_boats
	dinghy = "boat", -- veh_cat_boats
	flatdeck = "boat", -- veh_cat_boats
	fortune = "boat", -- veh_cat_boats
	hemming = "boat", -- veh_cat_boats
	inflatableflamingo = "boat", -- veh_cat_boats
	inflatabletowring = "boat", -- veh_cat_boats
	jetmax = "boat", -- veh_cat_boats
	kayak = "boat", -- veh_cat_boats
	lurepredator = "boat", -- veh_cat_boats
	marquis = "boat", -- veh_cat_boats
	nepa = "boat", -- veh_cat_boats
	pontoon = "boat", -- veh_cat_boats
	rhode = "boat", -- veh_cat_boats
	seacab = "boat", -- veh_cat_boats
	seaenchantress = "boat", -- veh_cat_boats
	seashark = "boat", -- veh_cat_boats
	sedna = "boat", -- veh_cat_boats
	shasa = "boat", -- veh_cat_boats
	skivvy = "boat", -- veh_cat_boats
	speeder700gt = "boat", -- veh_cat_boats
	squalo = "boat", -- veh_cat_boats
	torlan = "boat", -- veh_cat_boats
	voyager = "boat", -- veh_cat_boats
	yakuruna = "boat", -- veh_cat_boats
	annihilator = "aircraft", -- veh_cat_helicopters
	buzzard = "aircraft", -- veh_cat_helicopters
	cargobob = "aircraft", -- veh_cat_helicopters
	maverick = "aircraft", -- veh_cat_helicopters
	seasparrow = "aircraft", -- veh_cat_helicopters
	supervolito = "aircraft", -- veh_cat_helicopters
	swift = "aircraft", -- veh_cat_helicopters
	volatus = "aircraft", -- veh_cat_helicopters
	["216cstreamer"] = "aircraft", -- veh_cat_planes
	airmule = "aircraft", -- veh_cat_planes
	dodo = "aircraft", -- veh_cat_planes
	duster = "aircraft", -- veh_cat_planes
	duster2 = "aircraft", -- veh_cat_planes
	jet = "aircraft", -- veh_cat_planes
	jet2 = "aircraft", -- veh_cat_planes
	mallard = "aircraft", -- veh_cat_planes
	mammatus = "aircraft", -- veh_cat_planes
	nimbus = "aircraft", -- veh_cat_planes
	shamal = "aircraft", -- veh_cat_planes
	ambulance = "large", -- veh_cat_emergency
	ambulance2 = "large", -- veh_cat_emergency
	coastguard = "boat", -- veh_cat_emergency
	firetruk2 = "large", -- veh_cat_emergency
	polmav = "aircraft", -- veh_cat_emergency
	riot = "large", -- veh_cat_emergency
	apc = "large", -- veh_cat_military
	brigade = "large", -- veh_cat_military
	lazer = "aircraft", -- veh_cat_military
	rhino = "large", -- veh_cat_military
	ridgway = "large", -- veh_cat_military
	valkyrie = "aircraft", -- veh_cat_military
	benson = "large", -- veh_cat_commercial
	biff = "large", -- veh_cat_commercial
	hauler = "large", -- veh_cat_commercial
	mb210 = "large", -- veh_cat_commercial
	mule = "large", -- veh_cat_commercial
	packer = "large", -- veh_cat_commercial
	phantom3 = "large", -- veh_cat_commercial
	stockade = "large", -- veh_cat_commercial
	bulldozer = "large", -- veh_cat_industrial
	crane = "large", -- veh_cat_industrial
	digger = "large", -- veh_cat_industrial
	dump = "large", -- veh_cat_industrial
	forklift = "large", -- veh_cat_industrial
	rubble = "large", -- veh_cat_industrial
	telehandler = "large", -- veh_cat_industrial
	tiptruck = "large", -- veh_cat_industrial
	airbus = "large", -- veh_cat_service
	bus2 = "large", -- veh_cat_service
	coach = "large", -- veh_cat_service
	rentalbus = "large", -- veh_cat_service
	shuttle = "large", -- veh_cat_service
	airtug = "cart", -- veh_cat_utility
	caddy = "cart", -- veh_cat_utility
	caddy2 = "cart", -- veh_cat_utility
	furrowtc2350 = "large", -- veh_cat_utility
	golfcarthotrod = "cart", -- veh_cat_utility
	muckspreader = "large", -- veh_cat_utility
	ripley = "large", -- veh_cat_utility
	sprayer = "large", -- veh_cat_utility
	spreader = "large", -- veh_cat_utility
	towtruck = "large", -- veh_cat_utility
	tractor2 = "large", -- veh_cat_utility
	baletrailer = "large", -- veh_cat_trailers
	freighttrailer = "large", -- veh_cat_trailers
	graintrailer = "large", -- veh_cat_trailers
	quadtrailer = "large", -- veh_cat_trailers
	traileradvert = "large", -- veh_cat_trailers
	trailerbaggage1 = "large", -- veh_cat_trailers
	trailerbaggage2 = "large", -- veh_cat_trailers
	trailerboats1 = "large", -- veh_cat_trailers
	trailerboats2 = "large", -- veh_cat_trailers
	trailerboats3 = "large", -- veh_cat_trailers
	trailerboats4 = "large", -- veh_cat_trailers
	trailerboats5 = "large", -- veh_cat_trailers
	trailerbox = "large", -- veh_cat_trailers
	trailercar = "large", -- veh_cat_trailers
	trailerfood = "large", -- veh_cat_trailers
	trailerfuel = "large", -- veh_cat_trailers
	trailergenerator = "large", -- veh_cat_trailers
	trailergooseneck = "large", -- veh_cat_trailers
	trailerjetfuel = "large", -- veh_cat_trailers
	trailerlivestock = "large", -- veh_cat_trailers
	trailermotorbike = "large", -- veh_cat_trailers
	trailers = "large", -- veh_cat_trailers
	trailersmall = "large", -- veh_cat_trailers
	trailersmoker = "large", -- veh_cat_trailers
	trailertip = "large", -- veh_cat_trailers
	traileruld1 = "large", -- veh_cat_trailers
	traileruld2 = "large", -- veh_cat_trailers
	trailerwyman = "large", -- veh_cat_trailers
	freight = "large", -- veh_cat_trains
	freightcar = "large", -- veh_cat_trains
	freightgrain = "large", -- veh_cat_trains
	metromule = "large", -- veh_cat_trains
	metrotrain2 = "large", -- veh_cat_trains
	tankercar = "large", -- veh_cat_trains
	train = "large", -- veh_cat_trains
	traincar2 = "large", -- veh_cat_trains
	bus2_dmg = "large", -- veh_cat_variants
	bus2_frag = "large", -- veh_cat_variants
}

local HASH_OF: { [string]: string } = {
	emerus = "0x9132B1FA6B156C7C",
	furia = "0x53A3F4AE497E0C3B",
	italirsx = "0xFC18EF4CCE88602D",
	ragno = "0x5CC62112F58B4E42",
	tempesta = "0xC5DFEB180225A12A",
	thrax = "0x98616824B640027A",
	vitello = "0xB6D4DCD1E5ACCBE0",
	zorrusso = "0xE2DB600C92AC9F01",
	akane = "0x81C17FD1616D25F4",
	animus = "0xDA58F0E6EFC40711",
	banshee = "0x4892BE1F9E76DE37",
	carbonizzare = "0xAB50F48174204E80",
	chavosxs = "0x08B52B6B0C6D8F2C",
	comet7 = "0xF061C09618DF81F2",
	coquette = "0xEAAF21F38026627D",
	coquette4 = "0x96F79E5E3405B7E9",
	cypher = "0x321B763D05866BAD",
	drafter = "0x23C17EE8ED35894A",
	elegy = "0xD3A19CECE719C563",
	fr36 = "0xD8AD81C94214C243",
	futo = "0x4C4015FEB328AF2C",
	grouse = "0xD9B8ECE077B55D68",
	growler = "0x45F41128D3E3CCE2",
	jugular = "0x910B1F8191B0BE04",
	neon = "0xE37CF089BDAFE9F0",
	paragon = "0xD97CB42A0C5CC67D",
	penumbra = "0xF213540D1A44A7F7",
	penumbraff = "0xAB82B7E169E2278E",
	raiden = "0xF2126B1FE8E6E83C",
	schafter3 = "0x503D4B6178ED53FF",
	schafters = "0xFC18BB001EEEAB2F",
	spritz = "0xCECE28CC3ED61D3E",
	sugoi = "0x370BE17E0B6B7ED5",
	sultan = "0x17E47FD641C94862",
	tailgater2 = "0x973E6181F0D879DD",
	vectre = "0xCAD62DB35E82D608",
	vstr = "0xFD47A5EC186F2E11",
	wymankitcar = "0x4D7D198C1208432D",
	blista2 = "0x2C2AED8CDC208C27",
	cheetah2 = "0xA7F6AF9F0637077C",
	cometretro = "0xD13C87879EDBAE35",
	coquette2 = "0xD71B36A1BD18A62C",
	infernus2 = "0x541613F9417C82BA",
	mambagt = "0x7BC49229355A3150",
	sentinelclassic2 = "0x4956E53AFB9AE09A",
	sungrazer = "0x4491DD0C59FF2889",
	transgressor = "0x72439F02BA1A9AC3",
	bogan = "0xF2AE22B4FF884488",
	buccaneer = "0x5E9E7A5F19DC7A1A",
	buffalo = "0x4A107770FE63D53A",
	buffalo6 = "0x006FB8715D528CAE",
	chino = "0x6B51DDE796318472",
	devanity = "0xE0E74980BEB45423",
	deviant = "0xA6476A758597B199",
	dominator = "0x01A1AE9AB2380F78",
	dominator7 = "0xC9B18CF6B7CCF553",
	dominator9 = "0x72D7BF7ED381CA0C",
	dominatorclassic = "0x5C47104599AA0B25",
	gauntlet4 = "0x1E4C5B339626C217",
	gauntlet5 = "0x89A0FB6C8537830E",
	hermes = "0xD15B07BA93B816BD",
	hustler = "0x2F81C06CC0A606B0",
	impaler5 = "0xA8F68CE7E46E0D83",
	impaler6 = "0x263BED25BE0A4AFA",
	manana = "0x3FF96578A9E94CCE",
	phoenix = "0x7D409A35DAD5745B",
	picador = "0x0BF60E4074345147",
	ruiner = "0xFD7543F31248CA3A",
	slamvan = "0xC5101D817A676095",
	stallion = "0x48AE8B3AD2BCF538",
	stanier55 = "0xE5735C4129014981",
	tulip = "0x3D45E1E69EC09232",
	tulip2 = "0x606B327520962239",
	vamos = "0x4D2A4F546914F0A4",
	vigero3 = "0x30034415462A23E1",
	pmp700 = "0x3907B800D6180FB1",
	shifter = "0x72B512241F9BB986",
	windsor2 = "0xE35F4C932B2E9C3F",
	zion2 = "0x460AE9E4BC7992D1",
	arcturus = "0x6CA96923A869BA29",
	asterope2 = "0x3E06C57806FDECD2",
	clarion = "0xE8C66FF6F335D9C2",
	emperor = "0x8DB3B5E206EACA67",
	feroci = "0x096412BE222F408B",
	intruder = "0xF859BABFBA9680C7",
	lasso = "0xEBFC100021CE01E2",
	meritlx = "0xD955DFF62D34D472",
	moocher = "0x071F190F26C024CC",
	parkland = "0xB0BE6E84D970FC62",
	primo = "0x334A71C4C0F2E29E",
	stanier = "0x72373068D9E0599E",
	stanierg2 = "0xBF0A70C52349C98F",
	trotter = "0x2559BA9E0E35B891",
	willard = "0xB30F87FE30CA5AC0",
	woodland = "0x78BDE0055076A5DE",
	aphid = "0x64C00B97DCD65192",
	greta = "0x1A57DBC37E9F7092",
	iota = "0x585D8E38D55ED8B4",
	lowline = "0xE72C86983FEF4C16",
	tao = "0xFA7E8F53297907DC",
	vivanite = "0xBCAF15C845737BDD",
	aleutian = "0x96CED66C211414ED",
	allander = "0xF6A2671DB763F034",
	astron = "0x233129AD7F008CCF",
	baller2 = "0xAC66DA55BED1EB5F",
	baller8 = "0x40992EE4E6B8203D",
	cavalcade3 = "0xE10EC77986103679",
	dorado = "0x109C27150483CB0F",
	dubsta = "0x2E0B7176D1978A5C",
	granger = "0x1226EFAFEE3CCE80",
	granger3600lx = "0xEAA63C6E490A96D5",
	gresleyxt = "0x879E06ECBD2569E2",
	jubilee = "0xDFEDAFE6AF0544CA",
	landstalker2 = "0x0969E976D376E60B",
	mesa = "0xBFB1B6CF400D352A",
	montagne = "0xAB8A9425D879B1C4",
	montagnexl = "0xA50F1E0137DD851F",
	patriot3 = "0x4F973E5E23201EB3",
	reblagts = "0x98DF87F7F6F8963D",
	schutzen = "0x2334AD44ED971FF4",
	toros = "0xA01897A6CC17886A",
	xls = "0x4BAA0F622BBAB2AD",
	bandito = "0xAE4C6DB4025AB2FE",
	bfinjection4 = "0xE1548070616D0EAA",
	blast = "0xFDA9BEA1D416F987",
	blazer4 = "0xF72D33977C9E3BBB",
	crawler = "0xAEBBE86DFF3FAC68",
	dominatorbuggy = "0x10B562DEC1E138AA",
	dzy200 = "0xA63BAA8E11CBBCFF",
	dzy80 = "0x82626DC593D0A997",
	hellion = "0xFDF0D712CD97F52C",
	kamacho = "0x42DC813EB4C33611",
	marshall = "0x218ED6596DF2B209",
	outlaw = "0x047F7E807B407545",
	rancher = "0xFDC2384703533C75",
	rebel = "0xE6D023B848F1A02C",
	riata = "0x1798B68C10F9C5D6",
	riataclassic = "0xFD9FB6022CD2E727",
	swamp = "0x1064EA864C37F874",
	verus = "0x4B82320CC5293143",
	wastelander = "0x37BBC46694970469",
	bison = "0x81BDC927EE9C8D03",
	bison1800 = "0x090032E09079F6FE",
	bison3800 = "0x8F3AF4A6D6096AE5",
	bison4 = "0x6034E585C058FD02",
	bison900 = "0x9F29DF31FB88898F",
	bobcatxl = "0x5003005B5D442414",
	caracara4x4 = "0x72FF33CB56CBAFCB",
	contender = "0xDEAC79748CD8CB2C",
	declasse500 = "0xB9B9435DF4F32CE5",
	ganado = "0x65A46D35B8A9CFAD",
	guardiantx2 = "0xA3BA78A119B73731",
	montagnepu = "0xF8725D4D916C3935",
	reclaimer = "0x2C53994D504CB073",
	reclaimerclassic = "0x272CFEA2B47C0A26",
	sandking_4dr = "0x5414B212485DF7C9",
	sandkingxt = "0x0BC314DB3E5FF14F",
	walton = "0xB74B3DC9EF39491E",
	yosemite = "0x3A3B70BC9FAEDEE9",
	yosemite1500 = "0x896C98E9E590C2EB",
	boxville = "0xEFBDE46D13A6E565",
	burrito = "0x6D2E53BDC0867BE1",
	journey = "0x21D5061307A28EDC",
	minivan = "0xAFB9906D03F76A66",
	rumpo = "0xF1F7FF01F23FE089",
	speedo = "0xFBE64412FD712CE6",
	taco = "0x17CBD2686317A450",
	youga2 = "0x9694FFEC76339500",
	yougaxl = "0x96E180FBD7265F71",
	alvinov1 = "0x303FCE14BF767611",
	avarus = "0x94A0AD092C470C9D",
	blade500 = "0x0AF5430C4343839E",
	carbonrs = "0x736D06980A834213",
	cliffhanger = "0x0664E3ECEF2012C2",
	double = "0xBBE573F0B7DA49A8",
	enduro = "0xC63881012176A9D4",
	esskey = "0x87B6C9B709DD0B2F",
	fcr = "0xC7F646CD87F9A2F4",
	lectro = "0x3E6C5CF47EB6609D",
	manchez = "0x502184DCCEADEC47",
	nightblade2 = "0xA31EFFE428B7274C",
	nimbe = "0xA4E829B7E368EF47",
	pulsebike = "0x036FE6FD0A3959A0",
	sanchez = "0x10D323D555AC74DB",
	sfb1000 = "0x074C429DDE950BC5",
	sovereign107 = "0x9E726DFFC8D22DEC",
	zombieb = "0xABC6A0AF403D7B74",
	bmx = "0x70D54E4D43616BCB",
	cruiser = "0xC90B5928E300DA7F",
	crusher = "0x475005FA83394E3E",
	eboost = "0x8EA8FC103C513F9A",
	erode = "0x80E3E11FE143AFD4",
	lombike = "0x51FE21298AB08763",
	mobilityscooter = "0x3CBD42C50F146E14",
	scorcher = "0xB8A9409BD69C586C",
	tribike = "0xC6886898E7AAE4AF",
	wheelchair = "0x7F6580222551992E",
	airgator = "0x10880FEC5B245C35",
	azure = "0x56A1339AB42CC155",
	bombora = "0xC82C4ABAAC7897A2",
	calder = "0x7929BE798B1D0469",
	crake = "0x785D0AEFE4DFABBB",
	cretacean = "0xEB823EA1DAEE0460",
	dibnah = "0x253F459366E7DC59",
	dinghy = "0xCA0D7CD291657C2A",
	flatdeck = "0xC5BD523449A93C6F",
	fortune = "0x14B868D41CBF2B96",
	hemming = "0x743D62FABE07D567",
	inflatableflamingo = "0x3B2B126772B99471",
	inflatabletowring = "0xB65A13C589DAA389",
	jetmax = "0x71C465A140565342",
	kayak = "0x590417B30B283C70",
	lurepredator = "0x4788466D317AC90C",
	marquis = "0xBACEFD457E065833",
	nepa = "0x32C29D59D28ACF7A",
	pontoon = "0x786497C08FD081F8",
	rhode = "0x9B5FFA9D722EF2D7",
	seacab = "0x00408EADCA42BEF4",
	seaenchantress = "0x1D607A69053F1E1D",
	seashark = "0x22E9AE3CD4DC5EFF",
	sedna = "0x5C11A6E01395A464",
	shasa = "0x59428F74A4FF74E6",
	skivvy = "0xAF87F68524660D3C",
	speeder700gt = "0xEED924E131E0F119",
	squalo = "0x1894B0C683E7E218",
	torlan = "0x132AA45AE110FEDB",
	voyager = "0x2D3AD15FD56BCBC0",
	yakuruna = "0x13BE53D008CE965F",
	annihilator = "0x1D2791CEE56C976B",
	buzzard = "0x964E35F77D2E6F77",
	cargobob = "0x27169B29EB40B641",
	maverick = "0x7261F9EAA39B720E",
	seasparrow = "0xA71A14DE62ABC578",
	supervolito = "0x1B71D2901009EB57",
	swift = "0x82DB2B6C2C21A79A",
	volatus = "0xD1AC77F0E14DBC67",
	["216cstreamer"] = "0xA10BB1F7EDA7D841",
	airmule = "0x36D5B35F2DB4DECF",
	dodo = "0xAFBE251620DAF34D",
	duster = "0xA44599A225B944EE",
	duster2 = "0x01707A893E970344",
	jet = "0x719E595BD68E4625",
	jet2 = "0xC4B9356855245200",
	mallard = "0xF9C61F0E90752BED",
	mammatus = "0x67A1CBFE0ADDFD54",
	nimbus = "0xE083106878133705",
	shamal = "0xA12D0ADFB58E0BC1",
	ambulance = "0x3B0670BEA7102573",
	ambulance2 = "0x4987C27AFC041E6D",
	coastguard = "0x12AD0BECCB5DE87C",
	firetruk2 = "0x9F174535F0776A5B",
	polmav = "0x58FC7079F9A30ABA",
	riot = "0x0BB9FDEFC4BDE3DB",
	apc = "0x3E44C05A19E2EBBD",
	brigade = "0x813B4B530E463889",
	lazer = "0x6C0088BE0B1440A1",
	rhino = "0x833F7939ECB6A4E3",
	ridgway = "0x4F0A932DE35A0E73",
	valkyrie = "0x8BE72B3190F3264E",
	benson = "0xB1AABBE379E6C06B",
	biff = "0xDDEF8843112B2F92",
	hauler = "0xA2D98D0BFF75BABB",
	mb210 = "0x449A8943A9DA8B26",
	mule = "0x2E5F37F8732E594F",
	packer = "0xD9DFB2A33DCC6CD0",
	phantom3 = "0xEFA16C1FC306C197",
	stockade = "0xBD6121AD56729DC4",
	bulldozer = "0xDB4399E43A1C19DE",
	crane = "0xF93024C990FA5BEE",
	digger = "0xC5D7B9CD1CA9D5DE",
	dump = "0x14A504B2366C4081",
	forklift = "0x1E24E10BAA8F013A",
	rubble = "0xA8E5B3B75595F855",
	telehandler = "0xE335F1738A073FEB",
	tiptruck = "0x81641535832FBD74",
	airbus = "0xEEBAE6AD3830E800",
	bus2 = "0x684A6B97B6B0AC27",
	coach = "0x49BCB0CD2D5CEE43",
	rentalbus = "0x8FDCF2BD589C7CA0",
	shuttle = "0xC38702A78B32861B",
	airtug = "0xF5CCDB992CA0BFD0",
	caddy = "0x7859CDC26928CE2D",
	caddy2 = "0xB961DE72C18EDF77",
	furrowtc2350 = "0xEF09B242B682B9A9",
	golfcarthotrod = "0xB59FFDA014CF5C1A",
	muckspreader = "0xF3482F1C2BBA4F6F",
	ripley = "0x61E7A0A5901B7F5C",
	sprayer = "0x87B4C6DC5B0F23AE",
	spreader = "0x93081C85322F5E40",
	towtruck = "0x3F0D910B190DB6FC",
	tractor2 = "0x384976E3228FB145",
	baletrailer = "0x36A5593334CF0B3A",
	freighttrailer = "0x1D8B67FC5923E749",
	graintrailer = "0xE629C6719A92536F",
	quadtrailer = "0x2E6077A8514A5F6C",
	traileradvert = "0x812159B63354BDF5",
	trailerbaggage1 = "0x95419D130DB9CFC8",
	trailerbaggage2 = "0x5206C866C9A12887",
	trailerboats1 = "0xC6046E50D9AAB079",
	trailerboats2 = "0xB237161F01B3A9AD",
	trailerboats3 = "0x3D4C96A3B2BD14FE",
	trailerboats4 = "0x5E5E5958D4AD69D2",
	trailerboats5 = "0xE9C20F736C4ECA84",
	trailerbox = "0x8AB3B730A31FA764",
	trailercar = "0x1AE7FB9402B19C09",
	trailerfood = "0xC7D11853C8F8DDBD",
	trailerfuel = "0x4B07DB8965F39AB4",
	trailergenerator = "0x482842F930E9CB85",
	trailergooseneck = "0x524EE43F28963650",
	trailerjetfuel = "0xDB8CB92A4CBA3353",
	trailerlivestock = "0x590D9A862B150F3B",
	trailermotorbike = "0xDDAEB6DEB3F0CBDA",
	trailers = "0xFE29572E616C25AD",
	trailersmall = "0x7D26ACDBD3BCB481",
	trailersmoker = "0xFD51227D82ADB62F",
	trailertip = "0x8FFF5E427EB5B1CE",
	traileruld1 = "0x8970C692A0DAE75C",
	traileruld2 = "0x15A062E3FD993486",
	trailerwyman = "0x7B4E1D9F1CB85552",
	freight = "0x9C1EF98E53D915CF",
	freightcar = "0x9D6CE81487AAFE39",
	freightgrain = "0x64784D26585B4C19",
	metromule = "0xFC6D3606FCE5C4B4",
	metrotrain2 = "0x0D9CA116D9C1B64A",
	tankercar = "0xDDED95FD84DEC483",
	train = "0xB93E52D4DD9036FF",
	traincar2 = "0x2B33B0680B745963",
	bus2_dmg = "0x04183F18C5BB63B7",
	bus2_frag = "0x8B94586263CA99C1",
}

local BY_HASH: { [string]: string } = {}
local NAME_BY_HASH: { [string]: string } = {}
local hashed = false

-- Open motorboats, speedboats and jet skis. Yachts, kayaks and work boats stay on the global look.
local RIDER_BOAT: { [string]: boolean } = {
	airgator = true,
	azure = true,
	blade500 = true,
	bombora = true,
	clarion = true,
	coastguard = true,
	crake = true,
	dinghy = true,
	hemming = true,
	jetmax = true,
	lurepredator = true,
	nepa = true,
	rhode = true,
	seacab = true,
	seaenchantress = true,
	seashark = true,
	sedna = true,
	shasa = true,
	skivvy = true,
	speeder700gt = true,
	squalo = true,
	tao = true,
}
local RIDER_BOAT_LENGTH = 10.0
local RIDER_BOAT_TOP = 2.4

local function normalize_hash(model: any): string?
	if type(model) == "number" then
		return string.format("0x%016X", model)
	end
	if type(model) ~= "string" or model == "" then
		return nil
	end
	local hex = string.match(model, "^0[xX](%x+)$")
	if hex ~= nil then
		hex = string.upper(hex)
		while #hex < 16 do
			hex = "0" .. hex
		end
		return "0x" .. hex
	end
	return string.lower(model)
end

local function ensure_hashes()
	if hashed then
		return
	end
	hashed = true
	for name, body in BY_NAME do
		local stored = HASH_OF[name]
		if stored ~= nil then
			BY_HASH[stored] = body
			local stored_key = normalize_hash(stored)
			if stored_key ~= nil then
				NAME_BY_HASH[stored_key] = name
			end
			NAME_BY_HASH[stored] = name
		end
		if vise.mm3_64 ~= nil then
			local ok, hash = pcall(vise.mm3_64, name)
			if ok then
				local key = normalize_hash(hash)
				if key ~= nil then
					BY_HASH[key] = body
					NAME_BY_HASH[key] = name
				end
			end
		end
	end
end

function Vehicles.count(): number
	local n = 0
	for _ in BY_NAME do
		n += 1
	end
	return n
end

function Vehicles.names(): { string }
	local out = {}
	for name in BY_NAME do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

function Vehicles.body_for_name(name: string?): string?
	if type(name) ~= "string" then
		return nil
	end
	return BY_NAME[string.lower(name)]
end

function Vehicles.hash_for_name(name: string?): string?
	if type(name) ~= "string" then
		return nil
	end
	return HASH_OF[string.lower(name)]
end

function Vehicles.lookup(model: any): string?
	ensure_hashes()
	local key = normalize_hash(model)
	if key == nil then
		return nil
	end
	if BY_HASH[key] ~= nil then
		return BY_HASH[key]
	end
	return BY_NAME[key]
end

function Vehicles.name_for_model(model: any): string?
	ensure_hashes()
	local key = normalize_hash(model)
	if key == nil then
		return nil
	end
	if NAME_BY_HASH[key] ~= nil then
		return NAME_BY_HASH[key]
	end
	if BY_NAME[key] ~= nil then
		return key
	end
	return nil
end

-- Temporary camera exclusions. The preset bodies "aircraft" and "large" also
-- contain helicopters, buses and emergency vehicles that still use CineCam.
local vanilla_models = {
	["216cstreamer"] = true, airmule = true, dodo = true, duster = true, duster2 = true,
	jet = true, jet2 = true, mallard = true, mammatus = true, nimbus = true, shamal = true, lazer = true,
	benson = true, biff = true, hauler = true, mb210 = true, mule = true, packer = true,
	phantom3 = true, stockade = true,
	bulldozer = true, crane = true, digger = true, dump = true, forklift = true,
	rubble = true, telehandler = true, tiptruck = true,
	furrowtc2350 = true, muckspreader = true, ripley = true, sprayer = true,
	spreader = true, towtruck = true, tractor2 = true,
}

function Vehicles.vanilla_only(model: any, class: number?, plane: boolean, heli: boolean, big: boolean): boolean
	local name = Vehicles.name_for_model(model)
	if plane or (name ~= nil and vanilla_models[name]) then
		return true
	end
	if heli or name ~= nil then
		return false
	end
	-- Unknown/add-on vehicles: utility includes small carts, so require size there.
	return class == 16 or class == 10 or class == 20 or (class == 11 and big)
end

-- Motorcycles, off-road motorcycles, petrol scooters and bicycles use Rider far as their default view.
function Vehicles.rider_bike(body: string?): boolean
	return body == "motorcycle" or body == "offroad_motorcycle" or body == "bicycle"
end

-- Shift-E FAN-E and Maibatsu Boomazoom use the Scooter look.
function Vehicles.rider_scooter(body: string?): boolean
	return body == "scooter"
end

-- Motorboats, speedboats and jet skis use Rider close as their default view.
-- A catalog yacht or work boat stays on the global preset. An unknown small boat counts too.
function Vehicles.rider_boat(model: any, body: string?, length: number?, top: number?): boolean
	if body ~= "boat" then
		return false
	end
	local name = Vehicles.name_for_model(model)
	if name ~= nil then
		if RIDER_BOAT[name] then
			return true
		end
		if BY_NAME[name] == "boat" then
			return false
		end
	end
	return type(length) == "number" and type(top) == "number" and length <= RIDER_BOAT_LENGTH and top <= RIDER_BOAT_TOP
end

-- GET_VEHICLE_CLASS fallback for unknown models and add-ons.
function Vehicles.body_from_class(vclass: number?): string?
	if type(vclass) ~= "number" then
		return nil
	end
	local map = {
		[0] = "compact",
		[1] = "sedan",
		[2] = "suv",
		[3] = "coupe",
		[4] = "muscle",
		[5] = "sports_classic",
		[6] = "sports",
		[7] = "super",
		[8] = "motorcycle",
		[9] = "offroad",
		[10] = "large",
		[11] = "large",
		[12] = "van",
		[13] = "bicycle",
		[14] = "boat",
		[15] = "aircraft",
		[16] = "aircraft",
		[17] = "large",
		[18] = "sedan",
		[19] = "large",
		[20] = "large",
		[21] = "large",
		[22] = "buggy",
		[23] = "cart",
		[29] = "pickup",
	}
	return map[vclass]
end

-- Sedan-tuned preset numbers stay the baseline. A measured box scales that look for the
-- current car. Body multipliers are the fallback when the box read fails.
-- Rider close and Rider far skip the sedan pull-in on rider_native bodies.
-- On a motorcycle, Rider close, Rider far and Street chase keep the preset
-- distance, height, pitch and FOV. On a motorboat they keep the Rider distance
-- and only clear the stern. An electric scooter keeps the preset distance and height.
Vehicles.REF_BACK = 2.3
Vehicles.REF_TOP = 1.5
Vehicles.REF_LENGTH = 4.6
Vehicles.BIKE_BACK = 1.4
Vehicles.BIKE_TOP = 1.4
Vehicles.BIKE_LENGTH = 2.7
Vehicles.FOCUS_UP = 0.6
Vehicles.FRAME_ASPECT = 16 / 9
Vehicles.FRAME_MARGIN = 0.04
Vehicles.RIDER_TOP = 1.7
Vehicles.BOAT_CLEAR = 0.35 -- extra metres behind a rider-boat stern, clear of pitch and keep-out
Vehicles.BIKE_CLEAR = 0.22 -- extra metres behind a motorcycle, so a lean or a drift does not snap keep-out

local FRAME: { [string]: { dist_mul: number, height_mul: number, pitch_add: number, fov_add: number, rider_native: boolean? } } = {
	sedan = { dist_mul = 1.00, height_mul = 1.00, pitch_add = 0, fov_add = 0 },
	sports = { dist_mul = 0.98, height_mul = 0.96, pitch_add = 0, fov_add = 0 },
	sports_classic = { dist_mul = 1.00, height_mul = 0.98, pitch_add = 0, fov_add = 0 },
	muscle = { dist_mul = 1.02, height_mul = 0.98, pitch_add = 0, fov_add = 0 },
	coupe = { dist_mul = 0.98, height_mul = 0.96, pitch_add = 0, fov_add = 0 },
	compact = { dist_mul = 0.90, height_mul = 0.94, pitch_add = 0, fov_add = 2 },
	super = { dist_mul = 0.96, height_mul = 0.90, pitch_add = 1, fov_add = 0 },
	suv = { dist_mul = 1.06, height_mul = 1.08, pitch_add = -1, fov_add = 0 },
	pickup = { dist_mul = 1.08, height_mul = 1.06, pitch_add = -1, fov_add = 0 },
	van = { dist_mul = 1.10, height_mul = 1.12, pitch_add = -2, fov_add = 2 },
	offroad = { dist_mul = 1.06, height_mul = 1.08, pitch_add = -1, fov_add = 0 },
	buggy = { dist_mul = 0.92, height_mul = 0.90, pitch_add = 0, fov_add = 2 },
	cart = { dist_mul = 0.85, height_mul = 0.88, pitch_add = 0, fov_add = 3 },
	quad = { dist_mul = 0.78, height_mul = 0.82, pitch_add = 1, fov_add = 2 },
	motorcycle = { dist_mul = 0.70, height_mul = 0.78, pitch_add = 1, fov_add = 2, rider_native = true },
	offroad_motorcycle = { dist_mul = 0.72, height_mul = 0.80, pitch_add = 1, fov_add = 2, rider_native = true },
	scooter = { dist_mul = 0.62, height_mul = 0.82, pitch_add = 1, fov_add = 2, rider_native = true },
	bicycle = { dist_mul = 0.68, height_mul = 0.80, pitch_add = 1, fov_add = 3, rider_native = true },
	large = { dist_mul = 1.18, height_mul = 1.15, pitch_add = -3, fov_add = 4 },
	boat = { dist_mul = 1.15, height_mul = 1.10, pitch_add = -2, fov_add = 3 },
	aircraft = { dist_mul = 1.20, height_mul = 1.18, pitch_add = -3, fov_add = 4 },
}

function Vehicles.frame(body: string?)
	if type(body) == "string" and FRAME[body] ~= nil then
		return FRAME[body]
	end
	return FRAME.sedan
end

function Vehicles.rider_preset(key: string?): boolean
	return key == "b:rider_close" or key == "b:rider_far" or key == "b:scooter"
end

function Vehicles.flight_preset(key: string?): boolean
	return key == "b:fly_drone" or key == "b:fly_drone_dyn" or key == "b:chopper_chase"
end

-- Flight views scale rest distance from the measured box. Pitch and FOV stay
-- the preset seeds. The flight solver looks at the car, so the sedan screen ratio is skipped.
-- Distance is scaled once here. The solver must not scale it again.
-- Chopper chase keeps the Height slider as an absolute 85 to 115 ft stand-off.
local function fit_flight(distance: number, height: number, pitch: number, fov: number, fit: any?, preset_key: string?): (number, number, number, number)
	local back = if type(fit) == "table" and type(fit.back) == "number" and fit.back > 0.2 then fit.back else Vehicles.REF_BACK
	local top = if type(fit) == "table" and type(fit.top) == "number" and fit.top > 0.2 then fit.top else Vehicles.REF_TOP
	local length = if type(fit) == "table" and type(fit.length) == "number" and fit.length > 0.4 then fit.length else Vehicles.REF_LENGTH
	local dist_scale = math.clamp(math.max(back / Vehicles.REF_BACK, length / Vehicles.REF_LENGTH), 0.45, 10)
	if preset_key == "b:chopper_chase" then
		-- Small bodies keep the full heli stand-off. A shorter boom at 100 ft
		-- drops the car out of the locked lens pitch.
		dist_scale = math.max(dist_scale, 1.0)
		return distance * dist_scale, height, pitch, fov
	end
	local height_scale = math.clamp(top / Vehicles.REF_TOP, 0.45, 8)
	return distance * dist_scale, height * height_scale, pitch, fov
end

function Vehicles.screen_y(dist: number, cam_z: number, point_z: number, pitch_deg: number, fov: number): number?
	local p = math.rad(pitch_deg)
	local cp, sp = math.cos(p), math.sin(p)
	local dz = point_z - cam_z
	local depth = dist * cp + dz * sp
	if depth <= 0.1 then
		return nil
	end
	local vert = dist * (-sp) + dz * cp
	local ty = math.tan(math.rad(fov) / 2) / Vehicles.FRAME_ASPECT
	return 0.5 - 0.5 * vert / (depth * ty)
end

local function aim_pitch(focus: number, height: number, dist: number, bias: number): number
	return math.deg(math.atan2(focus - height, math.max(dist, 0.2))) + bias
end

local function body_fits(dist: number, height: number, pitch: number, fov: number, top: number, bottom: number): boolean
	local margin = Vehicles.FRAME_MARGIN
	local roof = Vehicles.screen_y(dist, height, top, pitch, fov)
	local belly = Vehicles.screen_y(dist, height, bottom, pitch, fov)
	local focus = Vehicles.screen_y(dist, height, top * Vehicles.FOCUS_UP, pitch, fov)
	if roof == nil or belly == nil or focus == nil then
		return false
	end
	return roof >= margin and belly <= 1 - margin and focus >= margin and focus <= 1 - margin
end

-- Scale the sedan preset by the measured box. The preset pose still frames the body.
-- The live Height slider then moves that framed camera up and down, and pitch stays put.
local function fit_measured(preset_key: string?, body: string?, distance: number, height: number, pitch: number, fov: number, fit): (number, number, number, number)
	if Vehicles.flight_preset(preset_key) then
		return fit_flight(distance, height, pitch, fov, fit, preset_key)
	end
	local frame = Vehicles.frame(body)
	local rider_boat = fit.rider_boat == true and Vehicles.rider_preset(preset_key)
	local scooter = body == "scooter"
	local bike_body = body == "motorcycle" or body == "offroad_motorcycle" or body == "bicycle"
	-- Rider close, Rider far and Street chase were set on the motorcycle. The sedan
	-- scale pulls those shots in and rewrites pitch, height and FOV.
	local bike_native = bike_body and (Vehicles.rider_preset(preset_key) or preset_key == "b:street_chase")
	local rider = scooter or bike_native or ((frame.rider_native == true or rider_boat) and Vehicles.rider_preset(preset_key))
	local ref_back = if rider then Vehicles.BIKE_BACK else Vehicles.REF_BACK
	local ref_top = if rider then Vehicles.BIKE_TOP else Vehicles.REF_TOP
	local ref_length = if rider then Vehicles.BIKE_LENGTH else Vehicles.REF_LENGTH
	local back = if type(fit.back) == "number" and fit.back > 0.2 then fit.back else ref_back
	local top = if type(fit.top) == "number" and fit.top > 0.2 then fit.top else ref_top
	local bottom = if type(fit.bottom) == "number" then fit.bottom else -0.5
	local length = if type(fit.length) == "number" and fit.length > 0.4 then fit.length else ref_length
	-- Pitch was set on the scooter or the motorcycle, so aim from that box and keep the preset angle.
	if scooter or bike_native then
		ref_back = back
		ref_top = top
		ref_length = length
	end
	local gap = if type(fit.gap) == "number" then fit.gap else 0.48
	local look_fov = fov
	if not rider then
		look_fov = math.clamp(fov + frame.fov_add, 40, 90)
	end
	-- A motorboat is much longer than a bike. Scaling Rider close by that hull
	-- throws the camera far behind the stern.
	-- The Scooter look was tuned on the electric scooter, so that body keeps the preset span.
	-- Motorcycle Rider and Street chase keep the preset span the same way.
	local native_span = rider_boat or scooter or bike_native
	local dist_scale = if native_span then 1 else math.clamp(math.max(back / ref_back, length / ref_length), 0.45, 10)
	local height_scale = if native_span then 1 else math.clamp(top / ref_top, 0.45, 8)
	local dist = distance * dist_scale
	local up = height * height_scale
	-- Frame from the saved preset pose. A Height slider move must not rewrite this.
	local seed_distance = if type(fit.seed_distance) == "number" and fit.seed_distance > 0.2 then fit.seed_distance else distance
	local seed_height = if type(fit.seed_height) == "number" and fit.seed_height > 0.2 then fit.seed_height else height
	local frame_dist = seed_distance * dist_scale
	local frame_up = seed_height * height_scale
	-- A low hull with a rider still needs the camera above the helmet, unless the
	-- Height slider itself asked for a shot down at the bars. Rider close at 4 ft
	-- and Rider far at 4.5 ft stay at those heights.
	if fit.rider == true and top < 1.2 and height > 4.5 / 3.28084 + 0.02 then
		local rider_floor = Vehicles.RIDER_TOP + gap * 0.35
		up = math.max(up, rider_floor)
		frame_up = math.max(frame_up, rider_floor)
	end
	local floor = back + gap
	if rider_boat then
		floor += Vehicles.BOAT_CLEAR
	end
	if dist < floor then
		dist = floor
	end
	if frame_dist < floor then
		frame_dist = floor
	end
	-- Keep a mesh margin over the roof so a climb or bump cannot pop the body.
	-- Motorcycle Rider and Street chase keep the preset height. Camera keep-out
	-- still lifts a shot that would sit in the mesh.
	if not bike_native and not scooter and height >= top then
		up = math.max(up, top + 0.18)
		frame_up = math.max(frame_up, top + 0.18)
	end
	local ref_focus = ref_top * Vehicles.FOCUS_UP
	local bias = pitch - math.deg(math.atan2(ref_focus - seed_height, math.max(seed_distance, 0.2)))
	local focus = top * Vehicles.FOCUS_UP
	local look_pitch = math.clamp(aim_pitch(focus, frame_up, frame_dist, bias), -45, 18)
	if bike_native or scooter or rider_boat then
		look_pitch = pitch
	end
	-- Rider shots and motorcycle Street chase stay on their own span. Other bodies
	-- pull back until the roof and belly fit at the preset pose. The live Height
	-- slider does not drive that pull-back.
	if not rider then
		local framed = frame_dist
		for _ = 1, 10 do
			if body_fits(framed, frame_up, look_pitch, look_fov, top, bottom) then
				break
			end
			framed *= 1.08
			look_pitch = math.clamp(aim_pitch(focus, frame_up, framed, bias), -45, 18)
		end
		if frame_dist > 0.2 then
			dist *= framed / frame_dist
		end
	end
	-- Rider close stays eye-level, then opens or tucks with the measured bike.
	-- On a motorcycle the preset height stays, so Rider close sits at 4 ft.
	if preset_key == "b:rider_close" and (bike_native or scooter) then
		local ref_len = if scooter then 1.65 else Vehicles.BIKE_LENGTH
		local ref_up = if scooter then 1.55 else Vehicles.BIKE_TOP
		local size = math.clamp(math.max(length / ref_len, top / ref_up), 0.82, 1.32)
		dist *= size
		if not bike_native then
			up = math.max(0.40, up * math.clamp(top / ref_up, 0.90, 1.16))
		end
		if dist < floor then
			dist = floor
		end
	end
	return dist, up, look_pitch, look_fov
end

-- Returns the pose targets for this body. Config and the active preset stay as they are.
-- `fit` carries the measured box. Without a box, the body profile is the fallback.
function Vehicles.adapt_look(body: string?, preset_key: string?, distance: number, height: number, pitch: number, fov: number, fit: any?): (number, number, number, number)
	if Vehicles.flight_preset(preset_key) then
		return fit_flight(distance, height, pitch, fov, fit, preset_key)
	end
	if type(fit) == "table" and fit.measured == true then
		return fit_measured(preset_key, body, distance, height, pitch, fov, fit)
	end
	local frame = Vehicles.frame(body)
	local dist = distance
	local up = height
	local look_pitch = pitch
	local look_fov = fov
	local rider_boat = type(fit) == "table" and fit.rider_boat == true and Vehicles.rider_preset(preset_key)
	local scooter = body == "scooter"
	local street_bike = (body == "motorcycle" or body == "offroad_motorcycle") and preset_key == "b:street_chase"
	if not (scooter or street_bike or ((frame.rider_native or rider_boat) and Vehicles.rider_preset(preset_key))) then
		dist = distance * frame.dist_mul
		up = height * frame.height_mul
		look_pitch = math.clamp(pitch + frame.pitch_add, -45, 18)
		look_fov = math.clamp(fov + frame.fov_add, 40, 90)
	end
	if type(fit) == "table" then
		local extra_back = if rider_boat then 0 elseif type(fit.extra_back) == "number" then fit.extra_back else 0
		local extra_up = if rider_boat then 0 elseif type(fit.extra_up) == "number" then fit.extra_up else 0
		dist += extra_back
		up += extra_up
		local back = if type(fit.back) == "number" then fit.back else Vehicles.REF_BACK
		local gap = if type(fit.gap) == "number" then fit.gap else 0.48
		local floor = back + gap
		if rider_boat then
			floor += Vehicles.BOAT_CLEAR
		end
		if dist < floor then
			dist = floor
		end
	end
	return dist, up, look_pitch, look_fov
end

function Vehicles.family(body: string?): string
	if body == "suv" or body == "pickup" or body == "van" or body == "offroad" then
		return "mid"
	end
	if body == "large" or body == "boat" or body == "aircraft" then
		return "far"
	end
	return "close"
end

function Vehicles.category_id(body: string?): string
	if type(body) ~= "string" or Vehicles.LABELS[body] == nil then
		return "vehicle.sedan"
	end
	return "vehicle." .. body
end

function Vehicles.body_from_category(id: string?): string?
	if type(id) ~= "string" then
		return nil
	end
	local body = string.match(id, "^vehicle%.(.+)$")
	if body ~= nil and Vehicles.LABELS[body] ~= nil then
		return body
	end
	return nil
end

function Vehicles.label(body: string?): string
	if type(body) == "string" and Vehicles.LABELS[body] ~= nil then
		return Vehicles.LABELS[body]
	end
	return "Sedan"
end

return Vehicles

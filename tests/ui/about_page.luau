-- About page
start_driving()

require("cinecam_menu").open("about")
tick(2)
local about_text = ""
for _ = 1, 10 do
	for s in draws.strings do
		about_text ..= s .. "\n"
	end
	press(0x28)
end
check(draws.strings["HungryBamba"] == true, "About credits HungryBamba")
check(string.find(about_text, "@etaif725 on GitHub", 1, true) ~= nil, "About shows the GitHub handle")
check(string.find(about_text, "VISE by letilav0", 1, true) ~= nil, "About credits VISE")
check(string.find(about_text, "skuza", 1, true) == nil, "About does not credit skuza")
check(string.find(about_text, "PEVsufferer", 1, true) ~= nil, "About says ViceCam was created by PEVsufferer")
check(string.find(about_text, "controller", 1, true) ~= nil, "About says CineCam is controller-first")
check(string.find(about_text, "simulated", 1, true) ~= nil, "About explains simulated mouse and keyboard input")
check(string.find(about_text, "planned", 1, true) ~= nil, "About mentions planned input improvements")
check(draws.strings["V2.2.0"] == true, "About shows the Studio version")
local Hud = require("cinecam_hud")
local image, portrait = Hud.image, false
Hud.image = function(path,...)
	if path == "cinecam_ui/studio/author.png" then
		portrait = true
		return false
	end
	return image(path,...)
end
tick(2)
check(portrait and draws.strings.HB and draws.strings.HungryBamba, "Missing GitHub portrait falls back to initials beside the author's name")
Hud.image = image
require("cinecam_menu").close()

-- About page
start_driving()

require("cinecam_menu").open("about")
tick(2)
local about_text = ""
for s in draws.strings do
	about_text ..= s .. "\n"
end
check(draws.strings["HungryBamba"] == true, "About credits HungryBamba")
check(string.find(about_text, "@etaif725 on GitHub", 1, true) ~= nil, "About shows the GitHub handle")
check(string.find(about_text, "VISE by letilav0", 1, true) ~= nil, "About credits VISE")
check(string.find(about_text, "skuza", 1, true) == nil, "About does not credit skuza")
check(string.find(about_text, "PEVsufferer", 1, true) ~= nil, "About says ViceCam was created by PEVsufferer")
check(string.find(about_text, "controller", 1, true) ~= nil, "About says CineCam is controller-first")
check(string.find(about_text, "MKB", 1, true) ~= nil, "About says MKB support may be lacking for the time being")
check(string.find(about_text, "planned for", 1, true) ~= nil and string.find(about_text, "the future", 1, true) ~= nil, "About says better MKB support is planned for the future")
check(draws.strings["V2.1.2"] == true, "About keeps the V2.1.2 header version")
require("cinecam_menu").close()

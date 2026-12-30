"""Replay Studio's real Luau overlay calls with Pillow. No game or installer needed."""
from functools import lru_cache
from pathlib import Path
import subprocess
import sys
import tempfile

from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageOps

import run

SCRIPTS = Path(run.SCRIPTS)
CAPTURE = r"""
local out = false
local function emit(op, ...)
    if out then print("HUD", op, ...) end
end
local id = 0
vise.ui.load_font = function(path, px)
    id += 1
    print("HUD","font",id,path,px)
    return id
end
vise.ui.measure_text = nil
vise.ui.draw_text = function(...) emit("text",...) end
vise.ui.draw_line = function(...) emit("line",...) end
vise.ui.draw_rect = function(...) emit("rect",...) end
vise.ui.push_clip_rect = function(...) emit("clip",...) end
vise.ui.pop_clip_rect = function() emit("unclip") end
vise.ui.draw_image = function(...) emit("image",...) return true end
local function frame(name)
    tick(22)
    local v = Menu.view()
    out = true
    local area = v.strip or v
    emit("frame",name,area.x,area.y,area.w,area.h)
    Menu.draw()
    out = false
    Menu.close()
end
Config.set("ui_theme","newyear")
Config.set("units","metric")
Config.set("ui_button_style","pc")
Presets.apply("b:street_chase")
Config.set("cam_height",2.25)
Menu.open("presets")
frame("presets")
Menu.open()
press(0x26)
press(0x26)
frame("sidebar-focus")
Config.set("ui_theme","cinecam")
Config.set("ui_button_style","xbox")
Menu.open("picture")
press(0x26)
frame("picture")
Config.set("ui_layout","compact")
Menu.open("display")
frame("compact-display")
for _,size in Config.schema("ui_text_size").options do
    Config.set("ui_text_size",size)
    Menu.open("display")
    frame("compact-display-"..size)
end
Config.set("ui_text_size","normal")
start_driving("auto")
Presets.apply("b:street_chase")
Menu.open()
press(0x20)
frame("preview-camera")
for _,style in Config.schema("ui_layout").options do
    Config.set("ui_layout",style)
    Config.set("ui_theme",if style=="sidepanel" then "newyear" else "cinecam")
    Config.set("ui_button_style",if style=="blueprint" then "pc" elseif style=="apex" or style=="contact_sheet" then "xbox" else "ps5")
    if style=="contact_sheet" then
        Menu.open("presets")
        press(0x27)
    else
        Menu.open()
        for _=1,8 do
            local _,m = Menu.view()
            if m.rows[m.sel].id=="cam_height" then break end
            press(0x28)
        end
    end
    frame(style)
    for _,size in {"normal","large"} do
        Config.set("ui_text_size",size)
        Menu.open()
        press(0x28)
        frame(style.."-home-override-"..size)
        Menu.open()
        press(0x28)
        press(0x28)
        frame(style.."-home-drive-"..size)
    end
    Config.set("ui_text_size","normal")
    Menu.open("hud")
    frame(style.."-hud-studio")
    for _=1,6 do press(0x28) end
    frame(style.."-hud-navigation")
    Menu.open("drive")
    frame(style.."-drive")
    Menu.open("effects")
    frame(style.."-effects")
    Menu.open()
    frame(style.."-home")
end
Config.set("ui_layout","sidepanel")
Config.set("ui_button_style","pc")
Config.set("ui_text_size","large")
assert(require("cinecam_preset_actions").run("camera","new",nil,{name="Night drive"}))
Menu.open()
press(0x20)
press(0x28)
frame("preview-library")
Config.set("ui_button_style","ps5")
Menu.open()
press(0x20)
press(0x09)
press(0x27)
frame("preview-picture")
Config.set("ui_button_style","pc")
Config.set("ui_layout","compact")
Menu.open("presets")
frame("compact-presets-large")
Menu.open("framing")
frame("compact-framing-large")
Config.set("ui_layout","sidepanel")
Menu.preset_command("camera","delete")
for _=1,3 do press(0x28) end
frame("custom-delete")
Menu.open("override")
press(0x28)
frame("camera-override")
Config.set("ui_text_size","normal")
for _,style in Config.schema("ui_layout").options do
    Config.set("ui_layout",style)
    for _,page in {"camera","picture","navigation","settings"} do
        Menu.open(page)
        if page=="camera" then press(0x28) end
        frame(style.."-"..page)
    end
end
Config.set("ui_layout","sidepanel")
Menu.preset_command("camera","edit")
frame("draft")
local function showConfirm(name)
    tick(22)
    local v = Menu.view()
    local b = v.modal
    out = true
    emit("frame",name,b.x-36,b.y-36,b.w+72,b.h+72)
    Menu.draw()
    out = false
    press(0x1B)
    Menu.close()
end
Config.set("ui_layout","sidepanel")
Config.set("ui_theme","cinecam")
Config.set("ui_text_size","normal")
Config.set("ui_lang","en")
Menu.open("saved")
for _=1,8 do
    local _,m = Menu.view()
    if m.rows[m.sel].id=="profile_load" then break end
    press(0x28)
end
press(0x0D)
showConfirm("confirm")
local night
for _,preset in require("cinecam_presets").list() do
    if preset.name=="Night drive" then night = preset.key end
end
assert(night and require("cinecam_presets").apply(night))
Menu.preset_command("camera","delete")
showConfirm("confirm-delete")
Config.set("ui_layout","compact")
Menu.open("saved")
for _=1,8 do
    local _,m = Menu.view()
    if m.rows[m.sel].id=="profile_load" then break end
    press(0x28)
end
press(0x0D)
showConfirm("confirm-compact")
Config.set("ui_layout","sidepanel")
Config.set("ui_theme","cinecam")
Config.set("smoke_left_color","#3E6AE1")
Menu.open("smoke_left")
frame("smoke-hex")
Menu.open("smoke_colors")
frame("smoke-colors")
"""

THEMES = r"""
Config.set("ui_button_style","pc")
Config.set("arrows_enabled",true)
for _,style in Config.schema("ui_layout").options do
    Config.set("ui_layout",style)
    for _,theme in Config.schema("ui_theme").options do
        Config.set("ui_theme",theme)
        for _,size in Config.schema("ui_text_size").options do
            Config.set("ui_text_size",size)
            Menu.open("navigation")
            frame(style.."_"..theme.."_"..size)
        end
    end
end
"""

SUPPORT = r"""
Config.set("ui_button_style","xbox")
for _,style in Config.schema("ui_layout").options do
    Config.set("ui_layout",style)
    for _,size in Config.schema("ui_text_size").options do
        Config.set("ui_text_size",size)
        Config.set("ui_theme",if size=="normal" then "cinecam" elseif size=="small" then "xmas" else "newyear")
        for _,page in {"help","debug","camera_debug","route_debug","reports","about"} do
            Menu.open(page)
            frame(style.."-"..size.."-"..page)
        end
        if style=="compact" then
            Menu.open("about")
            tick(2)
            press(0x28)
            frame(style.."-"..size.."-notes")
        end
    end
end
local Report = require("cinecam_report")
Report.start()
Menu.open("reports")
frame("recording")
Report.stop()
Menu.open("reports")
frame("stopped")
"""


MOTION = r"""
Menu.close()
Config.set("ui_layout","sidepanel")
Config.set("ui_theme","cinecam")
Config.set("ui_text_size","normal")
Config.set("ui_reduce_motion",false)
local function sample(action,key,frames)
    press(key)
    for i=1,frames do
        out = true
        emit("frame","motion-"..action..i,0,0,1920,1080)
        Menu.draw()
        out = false
        tick(2)
    end
end
sample("open",0x71,11)
sample("page",0x09,11)
sample("close",0x71,7)
"""


def trace(themes=False, support=False, motion=False):
    paths = [*SCRIPTS.glob("lib/*.luau"), *Path(run.TESTS).glob("vendor/*.luau"), SCRIPTS / "cinecam.luau"]
    modules = {p.stem: run.read(p) for p in paths}
    modules["cinecam_main"] = modules.pop("cinecam")
    body = "\n".join(f"__modules[{key!r}] = function()\n{code}\nend" for key, code in modules.items())
    with tempfile.TemporaryDirectory() as temp:
        fixture = Path(temp) / "preview.luau"
        fixture.write_text(CAPTURE + (THEMES if themes else "") + (SUPPORT if support else "")
                           + (MOTION if motion else ""), encoding="utf-8")
        script = Path(temp) / "scene.luau"
        script.write_text(run.bundle(str(fixture.with_suffix("")), run.read(Path(run.TESTS) / "world.luau"), body), encoding="utf-8")
        result = subprocess.check_output([Path(run.ROOT) / ".tools/luau.exe", script], encoding="utf-8")
    for line in result.splitlines():
        if line.startswith("HUD\t"):
            yield line.split("\t")[1:]


@lru_cache(maxsize=128)
def art(path, w, h):
    with Image.open(SCRIPTS / path) as im:
        return im.convert("RGBA").resize((w, h), Image.Resampling.LANCZOS)


def render(folder, themes=False, background=None, support=False, motion=False):
    folder.mkdir(exist_ok=True, parents=True)
    backdrop = Image.new("RGB", (1920, 1080), "#474948")
    if background:
        with Image.open(background) as image:
            backdrop = ImageOps.fit(image.convert("RGB"), backdrop.size)
    fonts, count = {}, 0
    frames, durations = [], []
    def save():
        if name.startswith("motion-"):
            frames.append(screen.resize((800,450),Image.Resampling.LANCZOS))
            durations.append(800 if name.endswith("11") else 400 if name == "motion-close7" else 33)
            return
        screen.crop(rect).save(folder / (name + ".png"))
        if name in ("compact", "compact-display"):
            screen.save(folder / (name + "-viewport.png"))
    for op, *args in trace(themes, support, motion):
        if op == "font":
            fonts[args[0]] = ImageFont.truetype(SCRIPTS / args[1], int(args[2]))
        elif op == "frame":
            if count:
                save()
            count += 1
            name, *rect = args
            x, y, w, h = (round(float(a)) for a in rect)
            screen = backdrop.copy()
            rect = (x, y, x+w, y+h)
            draw = ImageDraw.Draw(screen, "RGBA")
            clips = []
        elif op == "clip":
            clips.append(tuple(round(float(a)) for a in args))
        elif op == "unclip":
            clips.pop()
        elif op == "image":
            x, y, w, h = (round(float(a)) for a in args[1:5])
            im = art(args[0], max(1,w), max(1,h))
            # The HUD draws each gauge from a clipped region of a shared atlas.
            for left, top, width, height in clips:
                im = im.crop((left-x, top-y, left+width-x, top+height-y))
                x, y = left, top
            tint = tuple(round(float(c)*255) for c in args[5:9])
            if tint != (255,255,255,255):
                im = ImageChops.multiply(im, Image.new("RGBA", im.size, tint))
            screen.paste(im, (x,y), im)
        elif op == "text":
            font = fonts[args[7]]
            color = tuple(round(float(c)*255) for c in args[3:7])
            pos = (float(args[0]), float(args[1])+font.size/2)
            if color[3] == 255:
                draw.text(pos, args[2], font=font, fill=color, anchor="lm")
            elif color[3]:
                # Pillow's RGB text path otherwise ignores the transition alpha.
                x,y,right,bottom = draw.textbbox(pos,args[2],font=font,anchor="lm")
                tile = Image.new("RGBA",(int(right-x)+4,int(bottom-y)+4))
                ImageDraw.Draw(tile).text((pos[0]-x+2,pos[1]-y+2),args[2],font=font,fill=color,anchor="lm")
                screen.paste(tile,(round(x)-2,round(y)-2),tile)
        else:
            x,y,w,h,r,g,b,a,t = map(float, args)
            color = tuple(round(c*255) for c in (r,g,b,a))
            if op == "line":
                draw.line((x,y,w,h), color, max(1, round(t)))
            elif w > 0 and h > 0:
                draw.rounded_rectangle((x,y,x+w,y+h), t, fill=color)
    if count:
        save()
    if frames:
        frames[0].save(folder / "motion.gif",save_all=True,append_images=frames[1:],duration=durations,loop=0)
    sheet = Image.new("RGB",(1536,1800),"#393b3d")
    for i,style in enumerate(("sidepanel","compact","blueprint")):
        for j,page in enumerate(("camera","picture","navigation","settings")):
            with Image.open(folder / f"{style}-{page}.png") as panel:
                panel.thumbnail((376,350),Image.Resampling.LANCZOS)
                sheet.paste(panel,(j*384+(384-panel.width)//2,i*360+(360-panel.height)//2))
    sheet.save(folder / "workspaces.png")
    if themes:
        for size in ("small","normal","large"):
            sheet = Image.new("RGB",(1536,1620),"#393b3d")
            for i, style in enumerate(("sidepanel","compact","blueprint")):
                for j, theme in enumerate(("cinecam","xmas","newyear")):
                    with Image.open(folder / f"{style}_{theme}_{size}.png") as panel:
                        panel.thumbnail((506,318),Image.Resampling.LANCZOS)
                        sheet.paste(panel,(j*512+(512-panel.width)//2,i*324+(324-panel.height)//2))
            sheet.save(folder / f"navigation_{size}.png")
    print("Replayed", count, "Studio panels in", folder)


if __name__ == "__main__":
    background = sys.argv[sys.argv.index("--background") + 1] if "--background" in sys.argv else None
    render(Path(sys.argv[1]), "--themes" in sys.argv[2:], background, "--support" in sys.argv[2:],
           "--motion" in sys.argv[2:])

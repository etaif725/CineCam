"""Runs the CineCam tests with luau.exe. Every file in tests/<section>/ is one test.

python tests/run.py                       lists the sections and their tests, runs nothing
python tests/run.py handoff/phone         one test (phone on its own works when the name is unique)
python tests/run.py look presets          whole sections
python tests/run.py all                   everything, for a release
python tests/run.py --scripts-root dist/V3/src/scripts picture picture_presets

Each test gets a fresh game from tests/world.luau, so none of them depends on another, and they run
side by side. One test prints all its checks, several print the failures and the totals.
A path ending in .exe picks another luau.exe (default .tools/luau.exe, from
https://github.com/luau-lang/luau/releases).

Every native the scripts name must be in the game's native map, or the mock would happily
answer for a native the game does not have. The map is VISE's profiles/natives.<build>.json:
set VISE_NATIVES to it, or keep the VISE runner bundle beside this repository.
"""

import glob
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPTS = os.path.join(ROOT, "src", "scripts")
NATIVE_NAME = re.compile(r'"([A-Z0-9_]+::[A-Z0-9_]+)"')


def read(path: str) -> str:
    with open(path, encoding="utf-8") as f:
        return f.read()


def native_map() -> str | None:
    path = os.environ.get("VISE_NATIVES")
    if path:
        return path
    found = sorted(glob.glob(os.path.join(os.path.dirname(ROOT), "VISE-Runner-Bundle-*", "profiles", "natives.*.json")))
    return found[-1] if found else None


def check_natives(paths: list[str]) -> bool:
    path = native_map()
    if path is None:
        print("natives: no VISE native map found, names not checked (set VISE_NATIVES)")
        return True
    with open(path, encoding="utf-8") as f:
        known = {n["name"] for n in json.load(f)["natives"]}
    missing = []
    for p in paths:
        for line_no, line in enumerate(read(p).splitlines(), 1):
            for name in NATIVE_NAME.findall(line):
                # VISE registers its own VISE:: natives at runtime; they are not in the game's map.
                if not name.startswith("VISE::") and name not in known:
                    missing.append(f"{os.path.basename(p)}:{line_no}: {name}")
    for m in missing:
        print("natives: not in " + os.path.basename(path) + ": " + m)
    return not missing


# These fault inside GTA VI 1.0.2.1 and can hang the game. Both read a 64-bit model hash.
UNSAFE_NATIVES = ("VEHICLE::GET_CLOSEST_VEHICLE", "VEHICLE::GET_RANDOM_VEHICLE_IN_SPHERE")


def check_unsafe(paths: list[str]) -> bool:
    bad = [f"{os.path.basename(p)}: {n}" for p in paths for n in UNSAFE_NATIVES if f'"{n}"' in read(p)]
    for b in bad:
        print("natives: crashes the game: " + b)
    return not bad


UI_PATH = re.compile(r'"(cinecam_ui/[^"]+)"')


def check_ui_files(paths: list[str]) -> bool:
    """Every cinecam_ui image the scripts draw must ship in src/scripts/cinecam_ui."""
    missing = []
    # V3's Install-CineCamArt expands each packaged WebP to the same PNG path.
    installer = os.path.join(SCRIPTS, "..", "..", "install.ps1")
    expands_webp = os.path.isfile(installer) and "function Install-CineCamArt" in read(installer)
    for p in paths:
        for line_no, line in enumerate(read(p).splitlines(), 1):
            for rel in UI_PATH.findall(line):
                path = os.path.join(SCRIPTS, *rel.split("/"))
                if expands_webp and path.endswith(".png") and os.path.isfile(path[:-4] + ".webp"):
                    continue
                if not os.path.isfile(path):
                    missing.append(f"{os.path.basename(p)}:{line_no}: {rel}")
    for m in missing:
        print("ui: missing file: " + m)
    return not missing


# VISE refuses a required module over its source limit and keeps the old script
# running. 325301 bytes was refused. cinecam_camera.luau loads at about 152000.
MODULE_LIMIT = 200_000


def check_module_size(paths: list[str]) -> bool:
    big = [f"{os.path.basename(p)}: {os.path.getsize(p)} bytes" for p in paths if os.path.getsize(p) > MODULE_LIMIT]
    for b in big:
        print("modules: too large for VISE to load: " + b)
    return not big


def check_hud_art() -> bool:
    """VISE keeps an image by path until the game closes, so changed HUD art needs a new name."""
    stale = []
    for path in glob.glob(os.path.join(SCRIPTS, "cinecam_ui", "studio", "hud_parts", "*.png")):
        with open(path, "rb") as f:
            name = f"hud_{hashlib.sha1(f.read()).hexdigest()[:10]}.png"
        if os.path.basename(path) != name:
            stale.append(f"{os.path.basename(path)} should be {name}")
    for s in stale:
        print("hud art: run tools/import_hud_parts.py: " + s)
    return not stale


TESTS = os.path.join(ROOT, "tests")
LOADER = """local __modules = {}
local __cache = {}
local function require(name)
	if __cache[name] ~= nil then return __cache[name] end
	local f = __modules[name]
	if f == nil then error('no module ' .. name) end
	local v = f()
	__cache[name] = if v == nil then true else v
	return __cache[name]
end
"""


def all_tests() -> list[str]:
    files = glob.glob(os.path.join(TESTS, "*", "*.luau"))
    names = [os.path.relpath(f, TESTS)[:-5].replace(os.sep, "/") for f in files]
    return sorted(n for n in names if not n.startswith("vendor/"))


def pick(args: list[str], tests: list[str]) -> list[str]:
    """The tests the arguments name: all, a section, section/test, or a test name used once."""
    chosen: list[str] = []
    for arg in args:
        name = arg.replace("\\", "/").removeprefix("tests/").removesuffix(".luau").strip("/")
        if name == "all":
            found = tests
        elif name in tests:
            found = [name]
        else:
            found = [t for t in tests if t.startswith(name + "/")] or [t for t in tests if t.endswith("/" + name)]
            if len(found) > 1 and not found[0].startswith(name + "/"):
                sys.exit(f"{arg} is in more than one section: " + ", ".join(found))
        if not found:
            sys.exit("no such test or section: " + arg)
        chosen += [t for t in found if t not in chosen]
    return chosen


def bundle(name: str, world: str, modules: str) -> str:
    # A local function of its own keeps a test's locals out of the world's.
    body = read(os.path.join(TESTS, *name.split("/")) + ".luau")
    end = '\n\tend)()\n\tprint(string.format("\\n%d passed, %d failed", passed, failed))\nend\n'
    return LOADER + "local __harness = (function()\n" + world + "\n\t;(function()\n" + body + end + "end)()\n" + modules + "\n__harness(require)\n"


def run(name: str, luau: str, world: str, modules: str, folder: str) -> tuple[str, int, int, str, float]:
    """name, passed, failed, output, seconds. A test that stops early counts as one more failure."""
    path = os.path.join(folder, name.replace("/", "-") + ".luau")
    with open(path, "w", encoding="utf-8") as f:
        f.write(bundle(name, world, modules))
    start = time.time()
    p = subprocess.run([luau, path], capture_output=True, text=True, encoding="utf-8", errors="replace")
    out = p.stdout + p.stderr
    total = re.search(r"^(\d+) passed, (\d+) failed$", out, re.M)
    if total:
        return name, int(total[1]), int(total[2]), out, time.time() - start
    passed, failed = len(re.findall(r"^PASS", out, re.M)), len(re.findall(r"^FAIL", out, re.M))
    return name, passed, failed + 1, out + "\nFAIL  the test stopped early: " + p.stderr.strip()[:600], time.time() - start


def main() -> int:
    global SCRIPTS
    args = sys.argv[1:]
    if "--scripts-root" in args:
        index = args.index("--scripts-root")
        if index + 1 == len(args):
            sys.exit("--scripts-root needs a directory containing cinecam.luau")
        SCRIPTS = os.path.abspath(args[index + 1])
        del args[index:index + 2]
        if not os.path.isfile(os.path.join(SCRIPTS, "cinecam.luau")):
            sys.exit(f"no cinecam.luau under {SCRIPTS}")
        print("scripts:", SCRIPTS)
    luau = args.pop(0) if args and args[0].lower().endswith(".exe") else os.path.join(ROOT, ".tools", "luau.exe")
    tests = all_tests()
    if not args:
        for section in sorted({t.split("/")[0] for t in tests}):
            print(f"{section}: " + ", ".join(t.split("/")[1] for t in tests if t.startswith(section + "/")))
        print("\nName a test, a section, or all.")
        return 0
    chosen = pick(args, tests)

    own = glob.glob(os.path.join(SCRIPTS, "lib", "*.luau")) + [os.path.join(SCRIPTS, "cinecam.luau")]
    libs = [p for p in own if os.path.basename(p) != "cinecam.luau"]
    if not (check_natives(own) and check_unsafe(own) and check_ui_files(own) and check_module_size(libs) and check_hud_art()):
        return 1
    # VISE's own libraries the mod requires (menu_bridge.luau, MIT, from letilav0/VISE) are in tests/vendor.
    sources = {os.path.splitext(os.path.basename(p))[0]: read(p) for p in own + glob.glob(os.path.join(TESTS, "vendor", "*.luau"))}
    sources["cinecam_main"] = sources.pop("cinecam")
    modules = "\n".join(f"__modules[{n!r}] = function()\n{src}\nend" for n, src in sources.items())
    v3 = bool(re.search(r'local VERSION\s*=\s*"3\.', sources["cinecam_main"]))
    world = f"local TEST_V3 = {str(v3).lower()}\n" + read(os.path.join(TESTS, "world.luau"))

    start, passed, failed, times = time.time(), 0, 0, []
    with tempfile.TemporaryDirectory() as folder, ThreadPoolExecutor(os.cpu_count()) as pool:
        jobs = [pool.submit(run, t, luau, world, modules, folder) for t in chosen]
        for job in as_completed(jobs):
            name, ok, bad, out, took = job.result()
            passed, failed = passed + ok, failed + bad
            times.append((took, name))
            if len(chosen) == 1:
                print(out)
                continue
            print(f"{'ok  ' if bad == 0 else 'FAIL'} {name}: {ok} passed" + (f", {bad} failed" if bad else ""))
            for line in out.splitlines():
                if line.startswith("FAIL"):
                    print("     " + line[6:])
    if len(chosen) > 1:
        slow = ", ".join(f"{n} {t:.0f} s" for t, n in sorted(times, reverse=True)[:3])
        print(f"\n{len(chosen)} tests, {passed} passed, {failed} failed in {time.time() - start:.0f} s (slowest: {slow})")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

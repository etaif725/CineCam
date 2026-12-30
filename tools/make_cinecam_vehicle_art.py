"""Rebuild the Studio class diagrams and their release manifest (pip install pymupdf).

The original kit supplies Sports and the generic fallback. Keep these additional
sprites separate so a verified kit import never overwrites them.
"""
from pathlib import Path

import pymupdf


SCRIPTS = Path(__file__).resolve().parents[1] / "src/scripts"
PALETTES = {"black": ("#15181c", "#f6f6f2"), "white": ("#fafbfc", "#15181c")}


def path(d, fill="none", weight=2):
    return f'<path d="{d}" fill="{fill}" stroke-width="{weight}"/>'


def circle(x, y, radius, fill="ink", weight=2):
    return f'<circle cx="{x}" cy="{y}" r="{radius}" fill="{fill}" stroke-width="{weight}"/>'


def auto(shell, details, axles, radius=10):
    # A two-unit gap between the tire and its fender stays legible in the small cards.
    y = 87 - radius
    arches = "".join(
        f"L{x+radius+4} {y+2} Q{x} {y-2*radius-6} {x-radius-4} {y+2} "
        for x in reversed(axles)
    )
    return (path(shell + arches + "Z", "paper") + path(details)
            + "".join(circle(x, y, radius) for x in axles))


def wheels(rear, front, radius, weight=4):
    y = 88 - radius - weight / 2
    return "".join(circle(x, y, radius, "none", weight) for x in (rear, front))


# Side profiles face right. The contact patch is y=88 on a 154 x 92 canvas.
ART = {
    "super": auto(
        "M4 76L3 60 46 56Q75 37 106 59L137 65 151 76V79",
        "M55 56Q77 44 99 59Z M6 65H19 M130 68L145 72 M49 64L65 65 54 74Z M80 76H101",
        (32, 119)),
    "sports_classic": auto(
        "M4 75L6 66Q13 58 34 59Q56 30 85 57Q120 55 144 63L151 75 147 79",
        "M41 58Q59 37 78 57Z M57 48V57 M10 66H18 M91 63H108 M139 67H147 M52 72H96",
        (32, 120)),
    "muscle": auto(
        "M3 77V56L30 55 55 42H82L102 56H113L116 52H128V56L149 58 151 78",
        "M42 56L58 47H80L94 56Z M62 47V56 M4 62H22 M47 62H148 M139 68H150 M49 74H101",
        (31, 120), 11),
    "coupe": auto(
        "M11 77L10 58 32 56Q63 25 104 57L134 62 143 70V78",
        "M42 56Q66 35 96 57Z M62 49V56 M13 63H25 M130 66L140 68 M58 62H65 M55 74H94",
        (36, 114)),
    "compact": auto(
        "M23 77V57L33 38Q49 35 72 38L98 57 124 63 130 76 127 79",
        "M32 56L38 43H71L89 56Z M56 43V56 M24 61H32 M118 65H126 M61 62H67",
        (44, 107)),
    "sedan": auto(
        "M4 77V58L27 55 49 40Q65 38 84 40L108 56 144 61 150 70V78",
        "M35 56L51 45H83L100 56Z M65 45V56 M5 63H20 M133 65H147 M46 62H52 M73 62H79 M50 74H101",
        (30, 119)),
    "suv": auto(
        "M7 74V45L15 29H84L109 49 143 52 148 63V76",
        "M15 49L20 35H82L99 49Z M41 35V49 M67 35V49 M7 55H16V64H7 M132 57H144 "
        "M29 29V25H73V29 M48 56H54 M74 56H80 M51 71H97",
        (31, 119), 13),
    "pickup": auto(
        "M3 74V47H60L63 29H92L110 47 148 50V76",
        "M67 47L69 35H90L102 47Z M60 47V69 M66 54H72 M4 53H13V61H4 M136 55H148 M45 71H101",
        (27, 124), 13),
    "van": auto(
        "M9 76V31Q9 23 17 23H98Q108 23 112 30L128 54 143 60 146 77",
        "M91 53V30H105L120 53Z M85 30V71 M93 60H99 M19 32H75V53H19Z M9 56H16V66H9 M134 63H143",
        (33, 119), 11),
    "offroad": (
        path("M17 42H25V67H17Z", "ink")
        + auto("M23 68V43L27 24H89L101 44 131 46 134 69",
               "M31 44L34 30H56V44Z M62 44V30H85L93 44Z M64 51H70 M58 48V65 M122 52H132 "
               "M29 24H89 M21 63L30 54H52L62 66H89L99 54H120L131 64",
               (41, 110), 15)),
    "buggy": (
        path("M32 71L48 45 57 25H87L112 57 129 71 66 73Z", "paper")
        + path("M48 45L73 69 57 25 M87 25L78 69 M59 41L67 55H80 M94 46L85 53")
        + path("M19 51L40 48 66 61H90L102 51 134 55 122 63 96 66 86 75H56L42 61 23 60Z", "paper")
        + circle(34, 72, 15) + circle(119, 75, 12)),
    "cart": (
        path("M41 55L36 24H99L115 63 M107 69L94 48 M88 50L100 46")
        + path("M27 24Q28 19 36 19H99L106 24Z M45 43L51 56H68V61H47L40 44Z", "paper")
        + path("M24 75V56H42L49 61H69V70H90L97 55 125 61 130 77H112L103 76H40Z", "paper")
        + circle(44, 77, 10) + circle(111, 77, 10)),
    "quad": (
        path("M33 72H119L96 47H46Z", "paper")
        + path("M24 55L28 43H55L67 49H76L84 41 114 43 130 55 103 54 88 69H63L51 54Z", "paper")
        + path("M98 42L87 28H78 M24 38H51 M94 37H114", weight=3)
        + circle(42, 73, 14) + circle(113, 73, 14)),
    "motorcycle": (
        wheels(36, 118, 14, 5)
        + path("M36 71L77 63 50 50 M96 34L118 71 M89 35L98 31", weight=3)
        + path("M19 40L46 42 53 47H65Q73 34 91 41L102 30 114 44 98 51 86 72H65L52 57 32 51Z", "paper")
        + path("M63 47H95L83 54 M60 56L75 65 M29 78L63 68", weight=3)),
    "offroad_motorcycle": (
        wheels(34, 119, 15)
        + path("M34 71L72 65 49 44 M99 35L119 71 M100 37L94 22H83", weight=3)
        + path("M17 31L49 37 70 38 81 32 99 36 83 52 77 66H62L49 47 25 39Z", "paper")
        + path("M98 29L106 31 110 42 99 40Z", "paper")
        + path("M99 45L113 41H135 M40 39L71 44 90 37 M67 55L74 58", weight=3)),
    "scooter": (
        circle(46, 80, 7) + circle(108, 80, 7)
        + path("M46 80L54 74H96L104 65 M108 80L90 16H78", weight=4)
        + path("M34 78Q39 65 52 70 M88 16H97", weight=3)),
    "bicycle": (
        wheels(34, 120, 17, 3)
        + path("M34 69L58 40H98L70 69H34L58 40 54 30 M120 69L94 27H106L103 32 M46 30H62", weight=2.8)
        + circle(70, 69, 4, "paper") + path("M70 69L75 77H81")),
    "large": (
        path("M4 15H96V66H4Z M100 31H129L145 51 150 55V74H100Z", "paper")
        + path("M106 37H126L137 51H106Z M107 57H113 M142 62H150 M6 60H96 M6 72H105", weight=2.5)
        + circle(24, 77, 10) + circle(49, 77, 10) + circle(126, 77, 10)),
    "boat": (
        path("M26 61L37 46H70L59 32H76L101 46H116L140 54Z", "paper")
        + path("M72 46H101 M73 33L85 46 M5 62H18V78H8Z", "paper")
        + path("M16 56Q87 58 151 48L129 73 106 82H26Z", "paper")
        + path("M22 66Q85 70 139 61 M102 73H114 M7 84H133")),
    "aircraft": (
        path("M10 45L4 25H12L26 44 67 46 80 34H111Q128 34 145 54Q155 71 126 72H92Q76 72 66 55L21 50Z", "paper")
        + path("M84 41H98V57H84Z M105 41H120Q131 46 138 57H105Z", "paper")
        + path("M99 34V20 M42 20H150 M90 72L84 82 M124 72L130 82 M73 82H139L146 78", weight=3)
        + circle(15, 44, 10, "none") + path("M9 38L21 50 M9 50L21 38")),
}


def main():
    folder = SCRIPTS / "cinecam_ui/studio/diagram"
    folder.mkdir(parents=True, exist_ok=True)
    # The release builder follows literal PNG paths in required Luau modules.
    lines = ["-- Generated by tools/make_cinecam_vehicle_art.py. Sports uses the Studio car.", "return {"]
    for body, drawing in ART.items():
        lines.append(f'\t["vehicle.{body}"] = {{')
        for color, (ink, paper) in PALETTES.items():
            target = folder / f"{color}_{body}.png"
            svg = ('<svg xmlns="http://www.w3.org/2000/svg" width="154" height="92">'
                   f'<g stroke="{ink}" stroke-linejoin="round" stroke-linecap="round">'
                   + drawing.replace("ink", ink).replace("paper", paper) + "</g></svg>")
            with pymupdf.open(stream=svg.encode(), filetype="svg") as doc:
                doc[0].get_pixmap(matrix=pymupdf.Matrix(4, 4), alpha=True).save(str(target))
            lines.append(f'\t\t{color} = "{target.relative_to(SCRIPTS).as_posix()}",')
        lines.append("\t},")
    (SCRIPTS / "lib/cinecam_vehicle_art.luau").write_text(
        "\n".join(lines + ["}", ""]), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()

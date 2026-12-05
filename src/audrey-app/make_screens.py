#!/usr/bin/env python3
"""Render the exhibit's screens in Audrey's own look, from Audrey's own art.

Usage: python3 src/audrey-app/make_screens.py [--png DIR] [--only NAME ...]

The 3Com artwork (backgrounds, app headers, buttons, the channel filmstrip)
is copied out of the stock firmware into build/ui-reference/firmware/ by
extract_art.py (or the folder named by AUDREY_ART). It is 3Com's, so neither it nor the screens
made from it go into git: the BMPs land in src/audrey-app/exhibit/
(git-ignored). Text and layout are ours; facts come from VERIFIED rows of
docs/research.md. Look and layout follow the Audrey's manual and screen
photos: lowercase labels, #31485F ink, orange #FF9900 for "selected".

Needs rsvg-convert and ImageMagick (magick).
"""
from base64 import b64encode
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parents[2]
ART = Path(os.environ.get("AUDREY_ART", ROOT / "build/ui-reference/firmware"))
OUT = Path(__file__).resolve().parent / "exhibit"

INK = "#31485F"        # label ink
HEAD = "#5A738A"       # header titles
PALE = "#BED4E5"       # pale accent
PANEL = "#AEC1C5"      # base panel
SHADOW = "#697C80"
ORANGE = "#FF9900"
WHITE = "#F4F8F8"
FONT = "'Avenir Next', Avenir, Helvetica, sans-serif"   # stands in for Prima Sans

# Where the hard buttons meet the screen edge (from the manual's welcome guide)
RIGHT_BUTTONS = {"datebook": 40, "browser": 125, "address": 214, "actions": 332}
BOTTOM_BUTTONS = {"mail": 66, "channels": 331}

_cache = {}


def art(name):
    """A firmware GIF as a PNG data URI, with its size."""
    if name not in _cache:
        src = ART / f"{name}.gif"
        if not src.is_file():
            sys.exit(f"missing {src}: run extract_art.py first (see README)")
        png = subprocess.run(["magick", f"{src}[0]", "png:-"], check=True, capture_output=True).stdout
        size = subprocess.run(["magick", "identify", "-format", "%w %h", f"{src}[0]"],
                              check=True, capture_output=True, text=True).stdout.split()
        _cache[name] = ("data:image/png;base64," + b64encode(png).decode(), int(size[0]), int(size[1]))
    return _cache[name]


def img(name, x, y, w=None, h=None):
    uri, iw, ih = art(name)
    return (f'<image x="{x}" y="{y}" width="{w or iw}" height="{h or ih}" '
            f'preserveAspectRatio="none" href="{uri}"/>')


def text(x, y, s, size=16, weight="normal", fill=INK, anchor="start", style=""):
    return (f'<text x="{x}" y="{y}" font-family="{FONT}" font-size="{size}" font-weight="{weight}" '
            f'fill="{fill}" text-anchor="{anchor}" {style}>{escape(s)}</text>')


def lines(x, y, rows, size=16, gap=None, **kw):
    gap = gap or round(size * 1.3)
    return "".join(text(x, y + i * gap, r, size, **kw) for i, r in enumerate(rows))


def panel(x, y, w, h, fill=WHITE, r=8, stroke=SHADOW):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" stroke="{stroke}" stroke-width="1.5"/>'


def button(x, y, label, w=None, on=False, size=15):
    """A rounded, bevelled Audrey button: orange with a black outline when selected."""
    w = w or round(len(label) * size * 0.56 + 26)
    face, edge = (ORANGE, "#000") if on else (PANEL, SHADOW)
    return (f'<rect x="{x}" y="{y}" width="{w}" height="26" rx="6" fill="{face}" stroke="{edge}" stroke-width="1.5"/>'
            f'<path d="M{x + 6} {y + 2}H{x + w - 6}" stroke="#fff" stroke-opacity=".7" stroke-width="1.5"/>'
            + text(x + w / 2, y + 18, label, size, "600", "#000" if on else INK, "middle"))


def clock(s):
    return text(12, 470, s, 12, "bold")


# ---------------------------------------------------------------- screens

def boot():
    return img("about_audrey", 0, 0) + text(626, 466, "switched back on at the museum", 15, "500", INK, "end")


def welcome():
    p = [img("common_background", 0, 0), img("welcome_header", 0, 6)]
    p.append(lines(34, 168, ["Hello. I’m Audrey."], 26, weight="bold"))
    p.append(lines(34, 206, ["For years I sat in a box on a", "museum shelf. Today I’m",
                             "switched back on."], 18, 24))
    p.append(lines(34, 302, ["Press any of my buttons", "to look around."], 18, 24, weight="bold"))

    def right(key, title, rows, ty):
        by = RIGHT_BUTTONS[key]
        out = [text(600, ty, title, 15, "bold", anchor="end")]
        out.append(lines(600, ty + 18, rows, 14, 17, anchor="end"))
        ly = ty + 18 + 17 * (len(rows) - 1) - 4
        out.append(f'<path d="M606 {ly}H622V{by}H640" fill="none" stroke="{INK}" stroke-width="1.2"/>')
        return "".join(out)

    p.append(right("datebook", "Datebook", ["my story, day by day"], 30))
    p.append(right("browser", "Browser", ["the Internet, in the year 2000"], 112))
    p.append(right("address", "Address Book", ["who and what I’m made of"], 196))
    p.append(right("actions", "Actions Palette", ["how I’m running today"], 314))

    def bottom(key, title, rows, x):
        bx = BOTTOM_BUTTONS[key]
        top = 428 - 17 * (len(rows) - 1)
        return (text(x, top - 18, title, 15, "bold") + lines(x, top, rows, 14, 17)
                + f'<path d="M{bx} 450V480" stroke="{INK}" stroke-width="1.2"/>')

    p.append(bottom("mail", "Mail", ["a note from me"], 24))
    p.append(bottom("channels", "Channel Selector", ["turn me like an old TV,", "press me to come back here"], 262))
    return "".join(p)


def mail():
    """The mail screen as the manual shows it: create/get-new circles, the
    new/old/sent/sending-later tabs, the message table, then the open note."""
    p = [img("common_background", 0, 0), img("messages_headers", 0, 0)]
    p.append(img("create_button_off", 412, 6, 36, 35) + text(452, 30, "create mail", 15, "600"))
    p.append(img("get_new_mail_circle", 412, 44, 34, 34) + text(452, 66, "get new mail", 15, "600"))
    x = 18
    for name in ("new_activated", "old", "sent", "sending_later"):
        p.append(img(name, x, 100))
        x += art(name)[1] + 3
    # message table: delete, from, subject, date, time
    p.append(panel(18, 136, 604, 112, "#fff", 4))
    p.append(f'<rect x="19" y="137" width="602" height="20" fill="{PALE}"/>')
    for x, h in ((24, "delete"), (80, "from"), (210, "subject"), (470, "date"), (560, "time")):
        p.append(text(x, 152, h, 12, "600"))
    rows = [("Audrey", "I’m back on", "today", "", True),
            ("the museum", "found you on a shelf", "", "", False),
            ("3Com", "Welcome to Audrey", "10/17/00", "9:00a", False)]
    for i, (who, subj, d, t, sel) in enumerate(rows):
        y = 160 + i * 29
        if sel:
            p.append(f'<rect x="20" y="{y}" width="600" height="26" fill="{SHADOW}"/>')
        ink = "#fff" if sel else INK
        p.append(f'<rect x="38" y="{y + 7}" width="12" height="12" fill="#fff" stroke="{SHADOW}"/>')
        w = "bold" if sel else "normal"
        p.append(text(80, y + 18, who, 14, w, ink) + text(210, y + 18, subj, 14, w, ink)
                 + text(470, y + 18, d, 13, w, ink) + text(560, y + 18, t, 13, w, ink))
    # open message
    p.append(panel(18, 258, 604, 182, "#fff", 4))
    p.append(text(30, 280, "from:", 13, "600", HEAD) + text(80, 280, "Audrey", 14, "bold"))
    p.append(text(214, 280, "subject:", 13, "600", HEAD) + text(276, 280, "I’m back on", 14, "bold"))
    p.append(f'<path d="M28 290H612" stroke="{PALE}" stroke-width="2"/>')
    p.append(lines(30, 314, [
        "For years I sat in a box on a shelf here at the museum, switched",
        "off. Machines like me are meant to be switched on, so the museum",
        "brought me back to life, to show you what the Internet felt like",
        "in the year 2000. My mail light blinked like this when a note came.",
        "Thank you for stopping by.  — Audrey"], 15, 23))
    p.append(img("delete_checked", 14, 446, 160, 24))
    x = 622 - (100 + 104 + 147 + 8)
    for name in ("answer", "forward", "keep_as_new"):
        p.append(img(name, x, 444))
        x += art(name)[1] + 4
    return "".join(p)


def datebook():
    p = [img("common_background", 0, 0), img("datebook_headers", 0, 0)]
    p.append(text(430, 44, "year", 22, fill=INK, anchor="end"))
    p.append(img("year_circle", 434, 8) + img("month_circle_activated", 466, 8))
    p.append(text(530, 44, "month.day", 22))
    # mini month: October 2000 (Oct 1 2000 was a Sunday)
    p.append(panel(16, 116, 196, 196, PANEL, 6))
    p.append(f'<rect x="22" y="122" width="184" height="22" rx="4" fill="{WHITE}"/>')
    p.append(text(114, 139, "October 2000", 14, "bold", anchor="middle"))
    for i, d in enumerate(["S", "M", "T", "W", "Th", "F", "S"]):
        p.append(text(32 + i * 26, 160, d, 11, "bold", anchor="middle"))
    for day in range(1, 32):
        col, row = (day - 1) % 7, (day - 1) // 7
        x, y = 20 + col * 26, 166 + row * 26
        fill = ORANGE if day == 17 else WHITE
        p.append(f'<rect x="{x}" y="{y}" width="24" height="24" fill="{fill}" stroke="{SHADOW}" stroke-width=".8"/>')
        p.append(text(x + 3, y + 12, str(day), 10, "bold" if day == 17 else "normal"))
    p.append(button(40, 330, "go to today", 140))
    # list view
    p.append(f'<rect x="228" y="80" width="396" height="24" rx="4" fill="{SHADOW}"/>')
    p.append(text(236, 98, "Datebook:", 14, "bold", WHITE) + text(316, 98, "Audrey", 14, "normal", WHITE))
    p.append(panel(228, 112, 396, 300))
    events = [("Tue Oct 17, 2000", "3Com puts me on sale for $499,",
               "the only product of its “Ergo” line."),
              ("Jun 1, 2001", "After about seven and a half months,",
               "3Com stops selling me."),
              ("Aug 2001", "Hobbyists open me up and teach",
               "me new tricks."),
              ("Today", "Switched on again at the museum,", "for you.")]
    for i, (when, a, b) in enumerate(events):
        y = 116 + i * 74
        if i:
            p.append(f'<path d="M232 {y}H620" stroke="{PALE}" stroke-width="1.5"/>')
        p.append(text(240, y + 24, when, 14, "bold", HEAD))
        p.append(lines(240, y + 45, [a, b], 15, 19))
    p.append(button(400, 424, "schedule", 114) + button(522, 424, "list", 60, on=True))
    p.append(clock("October 17, 2000"))
    return "".join(p)


def address():
    """The address book pop-in: state tabs, catalog and category menus, the
    list, and the alphabet thumb tabs on the panel's right edge."""
    p = [img("common_background", 0, 0)]
    p.append(panel(12, 8, 566, 464, PANEL, 14))
    p.append(img("addressbook_headers", 22, 14))
    x = 24
    for tab in ("email", "phone", "websites", "snapshots"):
        p.append(button(x, 68, tab, on=(tab == "phone")))
        x += round(len(tab) * 15 * 0.56 + 26) + 4
    p.append(text(100, 120, "Address Book:", 14, "600", anchor="end")
             + panel(106, 104, 140, 22, "#fff", 3) + text(112, 120, "Audrey", 14) + img("pulldown_menu", 214, 102, 30, 24))
    p.append(text(100, 148, "Category:", 14, "600", anchor="end")
             + panel(106, 132, 140, 22, "#fff", 3) + text(112, 148, "All", 14) + img("pulldown_menu", 214, 130, 30, 24))
    for i, t in enumerate(("0_9_tab_button", "a_i_tab_button", "j_r_tab_button", "s_z_tab_button")):
        p.append(img(t, 584, 60 + i * 54))
    # name list, then the open card
    p.append(panel(24, 164, 222, 250, "#fff", 4))
    names = ["3Com", "AMD Geode GX1", "Audrey", "Kojak", "Palm handhelds", "QNX"]
    for i, n in enumerate(names):
        y = 168 + i * 28
        sel = n == "Audrey"
        if sel:
            p.append(f'<rect x="26" y="{y}" width="218" height="26" fill="{SHADOW}"/>')
        p.append(text(36, y + 19, n, 15, "bold" if sel else "normal", "#fff" if sel else INK))
    p.append(img("add_button", 24, 426) + img("close_button", 90, 426))
    # card
    p.append(panel(256, 104, 312, 356, "#fff", 4))
    p.append(text(272, 134, "3Com Ergo Audrey", 20, "bold"))
    p.append(text(272, 156, "codename “Kojak”", 15, fill=HEAD))
    p.append("<g transform='translate(-22 -26)'>")
    rows = [("processor", "200 MHz AMD Geode GX1"), ("memory", "32 MB, 16 MB flash"),
            ("screen", "640 x 480 touchscreen"), ("keyboard", "wireless infrared"),
            ("ports", "modem, 2 USB, CompactFlash"), ("software", "QNX"),
            ("weight", "4.1 pounds"), ("price", "$499, October 2000")]
    for i, (k, v) in enumerate(rows):
        y = 214 + i * 28
        p.append(text(294, y, k, 13, fill=HEAD) + text(374, y, v, 15))
    p.append("</g>")
    return "".join(p)


def browser():
    p = [img("common_background", 0, 0)]
    p.append(f'<rect x="0" y="0" width="640" height="80" fill="{PANEL}"/>')
    x = 6
    for name in ("back_button", "forward_button", "stop_button", "reload_button", "home_button", "bookmark_button"):
        p.append(img(name, x, 4))
        x += art(name)[1] + 3
    p.append(img("animation_frame1", 594, 4))
    p.append(text(12, 66, "url", 14, "bold") + panel(44, 50, 584, 24, "#fff", 4))
    p.append(text(52, 67, "http://www.go.com/", 14))
    p.append(f'<path d="M0 80H640" stroke="{SHADOW}" stroke-width="2"/>')
    p.append(f'<rect x="0" y="82" width="640" height="398" fill="#fff"/>')
    p.append(f'<rect x="0" y="82" width="640" height="56" fill="{HEAD}"/>')
    p.append(text(24, 120, "The Internet, on the counter", 26, "bold", "#fff"))
    p.append(lines(24, 172, ["Audrey was made for the kitchen, not the den:",
                             "no PC, no setup, just switch it on."], 17, 23))
    feats = ["Browse the web from the countertop",
             "Read and write email; the mail light blinks when it arrives",
             "Keep the family datebook and address book",
             "Sync with up to two Palm handhelds",
             "Turn the knob for news, weather and sports “channels”"]
    for i, f in enumerate(feats):
        y = 244 + i * 32
        p.append(f'<circle cx="32" cy="{y - 6}" r="5" fill="{ORANGE}"/>' + text(46, y, f, 17))
    p.append(text(24, 420, "Sold from October 2000 to June 2001.", 15, fill=HEAD))
    return "".join(p)


CHANNELS = ["AUDREY", "my story", "inside me", "the hackers", "the museum"]

# Channel pages: (title, paragraphs). Facts from VERIFIED rows of
# docs/research.md and the Audrey manual (3Com, 2000).
CHANNEL_PAGES = [
    ("the Ergo Audrey channel", [
        ["I was the first of 3Com’s Ergo line of Internet",
         "appliances, and, as it turned out, the only one."],
        ["“Ergo” means “therefore”. The idea was to ask",
         "people what they really want technology to do",
         "for them, and then build just that."],
        ["“You want it, therefore, we invent it.",
         "Simple really.”  — my manual, 2000"]]),
    ("my story", [
        ["2000. 3Com bets that the Internet belongs in the",
         "kitchen, and builds me: one cable, one button per job,",
         "a knob for channels, a light for new mail. $499."],
        ["2001. Sales are slow. After about seven and a half",
         "months, 3Com stops selling me, and the leftover",
         "Audreys find their way to tinkerers."],
        ["Today. The museum found me in a box on a shelf",
         "and switched me back on."]]),
    ("inside me", [
        ["A 200 MHz AMD Geode GX1 processor, 32 MB of",
         "memory and 16 MB of flash, running the QNX",
         "operating system."],
        ["A 640 x 480 touchscreen with a stylus, a wireless",
         "infrared keyboard, a modem, two USB ports and",
         "a CompactFlash slot."],
        ["4.1 pounds, made to stand on a kitchen counter",
         "or hang on the wall."]]),
    ("the hackers", [
        ["In August 2001 a hobbyist called Sowbug got a",
         "command shell on an Audrey, and a whole community",
         "grew up around audreyhacking.com."],
        ["People added web browsers, MP3 players and photo",
         "frames, and taught Audreys to start up from the",
         "CompactFlash slot."],
        ["That is how I am running today: from the card in",
         "my slot, with a small program written for me."]]),
    ("the museum", [
        ["Machines like me are meant to be switched on.",
         "A computer in a box can’t show you what it felt",
         "like to use."],
        ["So the museum brought me back to life. The",
         "pictures on my screen are drawn from my own",
         "original software, the way 3Com made them."],
        ["Press any of my buttons, or turn my knob."]]),
]


def strip(selected):
    """The channel filmstrip that pops up from the bottom when the knob turns."""
    p = [img("channel_fstrip_bground", 0, 400)]
    n = len(CHANNELS)
    for k in range(-2, 3):
        i = (selected + k) % n
        x = 260 + k * 126
        if CHANNELS[i] == "AUDREY":
            p.append(img("default_fs_graphic", x, 410))
        else:
            p.append(f'<rect x="{x}" y="410" width="120" height="60" fill="#fff" stroke="{SHADOW}"/>')
            p.append(img("default_fs_graphic", x + 2, 412, 30, 15).replace('preserveAspectRatio="none"', ''))
            p.append(text(x + 60, 448, CHANNELS[i], 15, "bold", INK, "middle"))
    p.append(f'<rect x="254" y="404" width="132" height="72" rx="4" fill="none" stroke="#000" stroke-width="3"/>')
    p.append(f'<rect x="256" y="406" width="128" height="68" rx="3" fill="none" stroke="{ORANGE}" stroke-width="4"/>')
    return "".join(p)


def channel(i, with_strip):
    """Channel page i, full screen; with_strip adds the filmstrip that pops up
    while the knob turns, the channel in its orange box."""
    title, paras = CHANNEL_PAGES[i]
    p = [f'<rect width="640" height="480" fill="#fff"/>',
         f'<rect width="640" height="64" fill="{HEAD}"/>',
         img("default_fs_graphic", 520, 2) if i == 0 else "",
         text(24, 44, title, 30, "bold", "#fff"),
         "" if i == 0 else text(616, 42, f"channel {i + 1}", 16, "500", PALE, "end")]
    y = 112
    for para in paras:
        p.append(lines(24, y, para, 19, 26))
        y += 26 * len(para) + 22
    if with_strip:
        p.append(strip(i))
    else:
        p.append(img("default_fs_graphic", 506, 404) if i else "")
        p.append(f'<path d="M0 395H640" stroke="{PALE}" stroke-width="2"/>' if i else "")
    return "".join(p)


def actions():
    """The Actions Palette as the manual shows it (cut/copy/paste/snapshot/
    print, the options buttons, Audrey options' grid of tiles), with About
    Audrey pressed and our note in its pop-in."""
    p = [img("common_background", 0, 0)]
    p.append(panel(8, 6, 624, 404, PANEL, 12))
    x = 16
    for name in ("cut_button", "copy_button", "paste_button", "snapshot_button", "print_button_inactive"):
        p.append(img(name, x, 18))
        x += art(name)[1] + 4
    p.append(img("email_button", 360, 10) + img("audrey_button_activated__000c1b48", 458, 10))
    tiles = ["internet_setup_icon", "internet_settings", "screen_button", "volume_button", "contrast_button",
             "contactinfo_button", "palminfo_button", "memory_button", "datetime_button", "download_button",
             "channel_button", "aboutaudrey_button_activate", "printericon_button", "password_button",
             "creditcard_button"]
    for i, t in enumerate(tiles):
        col, row = i % 5, i // 5
        p.append(img(t, 18 + col * 78, 60 + row * 78))
    p.append(img("connect_button", 16, 302) + img("disconnect_button_inactive", 82, 302))
    p.append(panel(166, 302, 120, 23, "#fff", 2) + text(174, 319, "Not Connected", 13, "bold"))
    # about pop-in
    p.append(panel(408, 58, 216, 344, "#fff", 10))
    p.append(text(420, 86, "about Audrey", 18, "bold"))
    p.append(f'<path d="M420 96H612" stroke="{PALE}" stroke-width="2"/>')
    p.append(lines(420, 120, ["This exhibit runs from", "my own flash memory.",
                              "The pictures are on the", "CompactFlash card in", "my slot."], 14, 19))
    p.append(lines(420, 224, ["My original 3Com", "software is kept safe,", "and can go back in", "any time."], 14, 19))
    p.append(lines(420, 312, ["The art you see is my", "own, copied from my", "original software."], 14, 19))
    p.append(img("hsm_okay_active", 540, 366) if (ART / "hsm_okay_active.gif").exists() else "")
    p.append(text(16, 440, "“Ergo” means “therefore”. You want it, therefore, we invent it.", 16, "600"))
    p.append(text(16, 462, "Simple really.  — the Audrey manual, 2000", 14, fill=HEAD))
    return "".join(p)


SCREENS = {
    "BOOT": boot, "WELCOME": welcome, "MAIL": mail, "DATEBOOK": datebook,
    "ADDRESS": address, "BROWSER": browser, "ACTIONS": actions,
}
for _i in range(len(CHANNEL_PAGES)):
    SCREENS[f"CH{_i + 1}"] = (lambda i: lambda: channel(i, False))(_i)
    SCREENS[f"CH{_i + 1}S"] = (lambda i: lambda: channel(i, True))(_i)


def to_bmp(png, bmp):
    """256-colour, uncompressed, bottom-up BMP (a third the size of 24-bit)."""
    subprocess.run(["magick", png, "-alpha", "off", "-dither", "None", "-colors", "256",
                    "-type", "Palette", "-compress", "None", f"BMP3:{bmp}"], check=True)
    h = bmp.read_bytes()[:54]
    width = int.from_bytes(h[18:22], "little", signed=True)
    height = int.from_bytes(h[22:26], "little", signed=True)
    bits = int.from_bytes(h[28:30], "little")
    comp = int.from_bytes(h[30:34], "little")
    if h[:2] != b"BM" or width != 640 or abs(height) != 480 or bits != 8 or comp != 0:
        sys.exit(f"{bmp.name}: not a 640x480 uncompressed 8-bit BMP "
                 f"({width}x{height}, {bits} bits, compression {comp})")


def main():
    args = sys.argv[1:]
    png_dir, only = None, None
    if args[:1] == ["--png"]:
        png_dir = Path(args[1]).resolve()
        png_dir.mkdir(parents=True, exist_ok=True)
        args = args[2:]
    if args[:1] == ["--only"]:
        only = set(args[1:])
        args = []
    if args:
        sys.exit(__doc__)
    OUT.mkdir(exist_ok=True)
    with TemporaryDirectory(prefix="audrey-screens-") as tmpdir:
        tmp = Path(tmpdir)
        for name, fn in SCREENS.items():
            if only and name not in only:
                continue
            svg = tmp / f"{name}.svg"
            svg.write_text('<svg xmlns="http://www.w3.org/2000/svg" width="640" height="480" '
                           'viewBox="0 0 640 480">' + fn() + "</svg>")
            png = (png_dir or tmp) / f"{name}.png"
            subprocess.run(["rsvg-convert", "-w", "640", "-h", "480", "-b", PANEL, "-o", png, svg], check=True)
            bmp = OUT / f"{name}.BMP"
            to_bmp(png, bmp)
            print(f"{bmp.name}: {bmp.stat().st_size} bytes")


if __name__ == "__main__":
    main()

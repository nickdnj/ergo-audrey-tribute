# Ergo Audrey: switched back on

**A museum tribute exhibit that runs on a real 3Com Ergo Audrey.**

The Audrey was 3Com's "Internet appliance" for the kitchen counter. It went on
sale on October 17, 2000 for $499 and was gone by the middle of 2001. This one
sat in a box on a museum shelf for years. We brought it back to life. It now
runs a small exhibit about itself, on its own screen, in its own original look.

![The welcome screen on the exhibit](docs/images/welcome.png)

The exhibit does not use the Audrey's original software or need the long-dead
3Com services. It runs a 5 KB DOS program, written for this exhibit, that draws
screens made from the Audrey's own interface art. Visitors use the real
buttons, the knob and the touchscreen.

## On display

<img src="docs/images/on-display.jpg" alt="The Audrey on its museum shelf, showing the welcome screen, next to its original box, manual and stylus" width="500">

The Audrey on its shelf at the museum, next to its original box, manual
and stylus.

## What visitors see

**Slideshow.** When nobody is using the Audrey, it shows every screen in turn:
the boot splash, mail, the datebook, the channels, and so on. The Mail light
blinks, as it did when new mail came in.

**Awake.** The first touch, on any button, the knob or the screen, brings up
the welcome screen. It is the button guide from the original manual, written in
Audrey's own voice. From there:

| Control | What it does |
|---|---|
| **Mail** button | a letter from Audrey, in the mail app |
| **Datebook** button | the Audrey's history as calendar entries |
| **Address Book** button | Audrey's own card: processor, memory, price |
| **Browser** button | "The Internet, on the counter" |
| **Actions** button (Setup) | the Actions Palette, with "about Audrey" open |
| **Turn the knob** | changes channel, like an old TV, with the channel filmstrip |
| **Press the knob** | back to the welcome screen |
| **Tap the screen** | keeps the Audrey awake |

After a minute with nobody touching it, the slideshow starts again.

## The screens

| | | |
|---|---|---|
| ![Boot splash](docs/images/boot.png) | ![Mail](docs/images/mail.png) | ![Datebook](docs/images/datebook.png) |
| Boot splash | Mail | Datebook |
| ![Address book](docs/images/address.png) | ![Browser](docs/images/browser.png) | ![Actions Palette](docs/images/actions.png) |
| Address book | Browser | Actions Palette |
| ![Channel 1 with the filmstrip](docs/images/ch1s.png) | ![Channel 2 with the filmstrip](docs/images/ch2s.png) | ![Channel 3](docs/images/ch3.png) |
| Channel 1, filmstrip up | Channel 2, filmstrip up | Channel 3: inside me |
| ![Channel 4](docs/images/ch4.png) | ![Channel 5](docs/images/ch5.png) | |
| Channel 4: the hackers | Channel 5: the museum | |

Backgrounds, headers, buttons, tabs and the filmstrip are the Audrey's
original artwork, copied byte for byte out of its stock firmware. The text,
layout and channel pages were written for this exhibit, following the 3Com
manual and screen photos from 2000. Avenir Next stands in for Prima Sans,
the Audrey's typeface.

## How it works

```
power on
  -> FlashBoot (from the PC/GEOS for Audrey kit)
  -> FreeDOS, with the kit's Audrey drivers: touch, IR keyboard,
     buttons and LEDs, LCD fix
  -> AUTOEXEC.BAT: if D:\KIOSK.BAT exists, run it instead of GEOS
  -> KIOSK.BAT: blink the Mail light, run AUDREY.COM
  -> AUDREY.COM reads SLIDES.TXT and shows the screens
```

- **Boot.** The [PC/GEOS for Audrey](https://hackaday.io/project/207190-coding-like-its-october-17-2000)
  kit boots FreeDOS and GEOS on the Audrey from a CompactFlash card, or from
  its internal flash once installed. `scripts/build-audrey-app.py` changes
  one thing in the kit's image: two lines in `AUTOEXEC.BAT` that run
  `D:\KIOSK.BAT` when it exists. D: is a FAT partition on the card, so the
  exhibit can be changed from any computer.
- **The program** is `src/audrey-app/exhibit/AUDREY.ASM`, about 5 KB of
  16-bit x86 assembly (nasm, a DOS `.COM`). It sets VESA mode 0111h (640x480,
  16-bit colour) and draws 256-colour BMPs through banked writes at A000h,
  converting each palette to RGB565 once per screen.
- **The buttons** reach DOS as keystrokes, through the kit's `BUTTONS.COM`:
  Mail F3, Browser F4, Address F5, Datebook F6, Setup F7. The knob sends
  Up/Down when turned and Enter when pressed. Esc on the infrared keyboard
  stops the exhibit and leaves you at the DOS prompt.
- **Taps** come through the DOS mouse driver (the kit's TOUCH plus
  CuteMouse), read with INT 33h.
- **Errors show.** A missing or broken screen shows a plain error for five
  seconds, and the show goes on. A mistake in `SLIDES.TXT` stops with its
  line number. There is no stand-in content.

The full build log, with the hardware findings (button scancodes, video
modes, the flash install, sound), is in [docs/build-notes.md](docs/build-notes.md).
Boot logs from the real Audrey are in [docs/hardware-logs/](https://github.com/nickdnj/ergo-audrey-tribute/tree/main/docs/hardware-logs).

## Changing the exhibit

Everything the exhibit shows is on the card's D: drive. Put the card in any
computer and edit `SLIDES.TXT`:

```
IDLE       60          ; seconds untouched before the slideshow comes back
TOUCH      1           ; 0 ignores the touchscreen

; BUTTON   SECONDS  FILE       [STRIP]
-          6        BOOT.BMP
HOME       14       WELCOME.BMP
MAIL       16       MAIL.BMP
CHANNEL    14       CH1.BMP    CH1S.BMP
```

`BUTTON` is `MAIL`, `BROWSER`, `ADDRESS`, `DATEBOOK`, `ACTIONS`, `CHANNEL`,
`HOME` or `-`. `SECONDS` is how long the screen stays up in the slideshow.
`FILE` is a 640x480 BMP, 256-colour or 24-bit, with a DOS 8.3 name. `STRIP`
is the same channel screen with the filmstrip showing, shown first for about
2.5 seconds. Add a BMP, add a line, save.

## Build your own

You need:

- An Ergo Audrey, and a CompactFlash card. The scripts are set up for the
  62,720-sector (32 MB) card used here; see below for other cards.
- A Mac (the flashing scripts use `diskutil`). The rest runs anywhere with
  Python 3.
- `brew install nasm mtools dosfstools librsvg imagemagick`
- The PC/GEOS for Audrey kit, `audrey-pcgeos-card.zip`, from the Files
  section of the [Hackaday project](https://hackaday.io/project/207190-coding-like-its-october-17-2000).
- The stock 3Com firmware image `kojak-1.02.08.01.afs` (SHA-256
  `b9eb0b8ecc927f92160d80b313cb867fe62ea226edf724803b0e2d16b672b56b`), for
  the artwork. It is 3Com's, so it is not in this repository. Put it in
  `build/firmware/`.

Then:

```bash
python3 -I src/audrey-app/extract_art.py        # 3Com art -> build/ui-reference/firmware/
python3 src/audrey-app/make_screens.py          # screens -> src/audrey-app/exhibit/*.BMP
python3 scripts/build-audrey-app.py build/firmware/audrey-pcgeos-card.zip exhibit
```

That writes `build/audrey-exhibit-62720.img`, the whole card.

**Writing the card erases it.** `scripts/flash-audrey.sh` is written for
one card. It refuses to write unless `/dev/disk6` is an external, removable,
whole disk of exactly 32,112,640 bytes. Run `diskutil list`, and if your card
is another disk or another size, change `disk`, `raw`, `expected_bytes` and
the checks in the script (and `SECTORS` in `build-audrey-app.py`) to match.
The kit's README explains how to make an image for other card sizes. Then:

```bash
bash scripts/flash-audrey.sh --app exhibit --check   # checks only, writes nothing
open scripts/flash-audrey-exhibit.command            # writes, in Terminal, with sudo
```

On the Audrey:

- **Try it from the card:** with the card in, hold **Datebook** and plug in
  the power. The internal flash is not touched.
- **Install it:** with the card in, hold **Datebook and Power** and plug in
  the power. This copies the system into the internal flash and **replaces
  the original 3Com software.** After that, a normal power-on starts the
  exhibit, which survives power cuts. **The card must stay in**: the exhibit
  lives on its D: drive. Without the card the Audrey starts the GEOS desktop.

To update the exhibit later without reflashing, mount the card and run:

```bash
bash scripts/update-audrey-card.sh
```

It assembles the program, copies only what changed, removes screens no longer
in the exhibit, and checks every file.

### Trying it without an Audrey

[DOSBox-X](https://dosbox-x.com) runs the exhibit. Copy the files from
`src/audrey-app/exhibit/` (with `AUDREY.COM` assembled by
`nasm -f bin -o AUDREY.COM AUDREY.ASM`) into a folder, then:

```bash
dosbox-x -defaultconf -set "dosbox machine=svga_s3" -set "cpu cycles=max" -c "mount d /path/to/folder" -c "d:" -c "AUDREY"
```

F3 to F7 are the buttons, the arrow keys are the knob, Enter goes home, a
mouse click is a tap, and Esc quits.

### Getting the original software back

Keep a copy of the Audrey's stock recovery card image. The kit's `mkcf.py`
can make a system-only card from it (see [docs/build-notes.md](docs/build-notes.md#getting-stock-qnx-back)
for why the full-flash image should not be written as it is), and
`scripts/flash-audrey-qnx-restore.command` writes it. Datebook and Power on
the Audrey then put QNX back.

## What's in this repository

```
src/audrey-app/exhibit/   AUDREY.ASM, KIOSK.BAT, SLIDES.TXT: the exhibit
src/audrey-app/           extract_art.py, make_screens.py, make_sounds.py
src/audrey-app/probe/     the first hardware probe (buttons, video modes)
scripts/                  build the card image, flash it, update it, verify it
docs/                     build notes, research, boot logs, screenshots
```

Not included, because they are 3Com's: the firmware, the artwork and the
screens made from it (except the screenshots above), and the Audrey's sounds.
The scripts make all of them from your own copy of the firmware.

## Status

Running on the museum's Audrey from its internal flash, with the card in.
Not yet checked on the hardware: whether every tap on the touchscreen reaches
the program (set `TOUCH 0` if the panel wakes the Audrey by itself), and how
one click of the knob maps to arrow keys.

Sound works (`make_sounds.py` copies the Audrey's own interface sounds out of
the firmware, and the program plays any it finds on D:), but the exhibit runs
silent by choice.

## Credits

- **PC/GEOS for Audrey**, the boot kit and drivers this stands on:
  [Hackaday project 207190](https://hackaday.io/project/207190-coding-like-its-october-17-2000).
  It includes [FreeDOS](https://www.freedos.org) and CuteMouse (GPL) and
  [PC/GEOS Ensemble](https://github.com/bluewaysw/pcgeos) (Apache 2.0).
- The **Audrey hacking community**, from Sowbug's first shell in 2001 on.
- [DigiBarn Computer Museum](https://digibarn.com/collections/systems/audrey/)
  for its Audrey photos, and the **3Com Audrey manual**, which the screens
  follow.

## License

The code and text in this repository are under the [MIT License](LICENSE).
The screenshots contain 3Com's Audrey artwork, which is not ours to
license. The PC/GEOS kit, FreeDOS and CuteMouse keep their own licenses.

3Com, Ergo, Audrey and the Audrey artwork are trademarks or property of
their owners. This is an independent tribute, not affiliated with or
endorsed by them.

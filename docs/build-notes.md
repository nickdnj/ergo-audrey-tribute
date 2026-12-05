# Audrey tribute app (custom DOS program)

## Mission

This Audrey sat in a box on a shelf at the museum. We brought it back to
life to show what these machines are like when they are switched on. It runs,
on its own screen, as a tribute to the device: what it was, why people loved
it, and what happened to it. It is a fun "hack". The exhibit is installed in the Audrey's internal
flash; the stock QNX software is kept in `build/firmware/` and can be
restored (see below).

## Decision (2026-12-05)

We chose a **custom full-screen DOS app** over the WebMagick browser kiosk:

- The touchscreen is too unreliable to be the main input.
- In GEOS, the Mail button exits to a DOS prompt.
- A browser page wastes the screen on chrome and allows only static content.

The app runs from FreeDOS, which the PC/GEOS boot kit already loads with the
Audrey's own drivers. It takes over the whole 640x480 screen, cycles through
the story by itself when idle ("attract mode"), and uses the hard buttons
(Mail, Browser, Address, Calendar, Setup, the knob, Volume +/-) to move
between chapters. The LEDs (`LED MAIL|TOP ON|OFF|FLASH`) can draw people in.

Content and the program live on the card's FAT `D:` drive, so a museum
volunteer can change slides from any computer without rebuilding the image.

## Installing into internal flash (decided 2026-12-05)

We replaced the stock QNX in internal flash without a backup: the unit
held only the stock image, which we have. Installing means power-on
starts the exhibit with no button held, so it survives museum power cuts.

- **What gets written:** Datebook + Power copies the card's system region
  (16,515,072 bytes: FlashBoot, FreeDOS, GEOS, and our AUTOEXEC hook) into
  flash. The kit states the top 256 KB firmware boot region is never
  touched, so card booting (Datebook only) keeps working afterwards.
- **The card stays in.** The slides and `KIOSK.BAT` live on its D: drive.
  FlashBoot serves a CompactFlash card as drive 81h (D:) in flash mode too
  (its own messages: "CompactFlash card, ... as drive 81h"). Unverified on
  hardware until the first flash boot. Without a card, the GEOS desktop starts.
- **Flash writes happen once.** In flash mode C: changes stay in a RAM
  overlay until `FLASHSAV` runs, and our startup path never runs it.

### First flash boot (2026-12-05): works, with the card in

Verified on hardware: after Datebook + Power, a plain power-on **with the
card in** starts the exhibit from flash, so FlashBoot does serve the card as
D: in flash mode. The first boot after the install went to the GEOS desktop
only because the card was out (expected: no `D:\KIOSK.BAT`, so AUTOEXEC
falls through to GEOS). The card must stay in the slot.

### Getting stock QNX back

`build/firmware/` (git-ignored; keep a copy somewhere safe) holds the stock
3Com recovery card `ergo.cf` (MD5 63243d45ede0103a94e067bcfbaba35c), the
PC/GEOS kit, and `kojak-1.02.08.01.afs`.

**Do not write `ergo.cf` to a card as-is.** Its trailer says 16,777,216
bytes: it is a full-flash card that also rewrites the top 256 KB boot
region. `build/audrey-qnx-restore-62720.img` was made from its first
16,515,072 bytes with the kit's `mkcf.py` for the 62,720-sector card; its
system region is byte-identical to stock, and its trailer is the
system-only type. Write it with `scripts/flash-audrey-qnx-restore.command`,
then Datebook + Power on the Audrey.

## How it boots

`scripts/build-audrey-app.py KIT NAME` makes one change to the kit's boot
region: in `AUTOEXEC.BAT`, right before the `NOGEOS.TXT` check, it adds

    if exist D:\KIOSK.BAT call D:\KIOSK.BAT
    if exist D:\KIOSK.BAT goto done

so a card with `D:\KIOSK.BAT` runs our program instead of GEOS, after all the
Audrey drivers (touch, IR keyboard, buttons/LEDs, LCDFIX) have loaded. Every
file in `src/audrey-app/NAME/` goes onto `D:` (`*.ASM` assembled with nasm).
Boot with **Datebook only**. `FLASHSAV` confirms a card boot keeps changes in
RAM only.

Flash with `scripts/flash-audrey.sh --app NAME` (or the `.command` wrapper in
Terminal, which uses macOS's own sudo prompt). It checks the card is the
external, removable, 32,112,640-byte disk before writing, then verifies the
boot region and trailer. The expected SHA-256 is read from the `.sha256` file
the build writes, so nothing needs hand-editing after a rebuild.

## Hardware facts so far

From the kit's tools and `docs/hardware-logs/2026-12-05-geos-single-boot.log`:

- Buttons known to `BUTTONS.COM`: Mail, Browser, Address, Calendar, Setup,
  Knob (press), KnobA/KnobB (turn), Sleep, Volume+, Volume-. They are sent
  as keystrokes through the keyboard controller.
- Video: VESA 640x480 at 75 Hz (as under QNX); GEOS ran 16-bit color with a
  frame buffer at 40800000h, pitch 1280.
- The kit already ships `KEYTEST`, `VGATEST`, `VIDTEST`, `PANEL`, `LED`.

## Step 1: hardware probe (`src/audrey-app/probe/`)

`KIOSK.BAT` asks for each button in order and logs `KEYTEST` scancodes,
`BUTTONS /S`, and `VESAINFO` (our mode lister, which also draws a 5-second
color test in the 640x480 16-bit mode through banked writes at A000h, the
method the app will use) to `D:\PROBE.LOG`. Verified end to end in DOSBox-X.

### Results on the Audrey (2026-12-05)

Logs: `docs/hardware-logs/2026-12-05-probe.log` and `-probe-boot.log`. Both
boots ran `KIOSK.BAT` instead of GEOS, with every driver loaded, so the
AUTOEXEC hook works on the real hardware.

Button scancodes, in the order they were pressed (set 1 make codes;
`BUTTONS /S` counted 6 presses and 14 keys):

| Button | Key sent | Scancode |
|---|---|---|
| Mail | F3 | 3D |
| Browser | F4 | 3E |
| Address | F5 | 3F |
| Calendar | F6 | 40 |
| Setup | F7 | 41 |
| Knob push | Enter | 1C |
| Knob turn right | Down arrow | E0 50 (4 events logged) |
| Knob turn left | Up arrow | E0 48 (4 events logged) |
| Volume +, Volume -, Sleep | nothing on port 60h | - |

The knob logged 4 events per direction; whether that is one detent or
several turns is unconfirmed. Volume and Sleep are handled inside
`BUTTONS.COM` (or were not pressed), so the app should not rely on them.

Video: VBE 2.0, 1984 KiB. Mode **0111h, 640x480 16-bit**, is supported with
banked 64 KiB windows at A000h and a linear frame buffer at 40800000h
(attribute 9Fh). VESAINFO set it and drew its test pattern without hanging;
the exhibit's screens later showed the colors are right.

## Step 2: the exhibit (`src/audrey-app/exhibit/`)

- **Audrey's own look (2026-12-05):** the screens are now built from the
  Audrey's real interface art. The stock firmware
  (`kojak-1.02.08.01.afs`) holds 511 GIFs: backgrounds, app headers,
  buttons, the channel filmstrip, the Actions Palette tiles. They are carved
  byte for byte into `build/ui-reference/firmware/` by `extract_art.py`.
  Layouts follow the 3Com manual (a printed copy, and the scan on
  manualslib) and screen photos from the time.
- `make_screens.py` composes the screens (SVG, then rsvg-convert, then a
  256-colour uncompressed BMP, 308 KB each, a third of 24-bit and
  indistinguishable: 55-61 dB PSNR) into `exhibit/` (git-ignored, 3Com's
  art): BOOT (the real splash), WELCOME (the manual's button guide in
  Audrey's voice, leader lines to the real buttons), MAIL, DATEBOOK
  (October 2000 and her history as a list), ADDRESS (her own card: specs),
  BROWSER, ACTIONS (Audrey options, About Audrey: how the exhibit runs), and
  five channels CH1-CH5, each also as CHnS with the filmstrip up. Channel
  names and pages are ours; third-party channel logos (ESPN etc.) are left
  out. Facts: VERIFIED rows of
  `docs/research.md` and the manual.
- `AUDREY.ASM` (about 5 KB as a .COM): reads `SLIDES.TXT`, shows 640x480
  8-bit (palette) or 24-bit BMPs in mode 0111h, advances on its own, and
  opens apps on the hard buttons (F3 Mail, F4 Browser, F5 Address,
  F6 Datebook, F7 Actions). The knob changes channels, as on the original:
  turn moves to the next/previous CHANNEL screen, shown first with its
  filmstrip for about 2.5 s, then full screen; one detent's burst of arrow
  keys is collapsed. Pressing the knob (Enter) goes home: the HOME screen,
  WELCOME, the button guide. Two modes. **Slideshow:**
  nobody is using Audrey and she shows every screen in turn. The first
  touch, any button, the knob, or a tap on the touchscreen, only wakes her:
  the welcome (HOME) screen comes up and visitors start there. **Awake:**
  buttons open apps, the knob changes channels, pressing it goes home, and a
  tap keeps her awake. After `IDLE` seconds untouched (60, set in
  `SLIDES.TXT`) the slideshow starts again from the boot splash. Taps come
  through the DOS mouse driver (TOUCH + CTMOUSE at boot); `TOUCH 0` in
  `SLIDES.TXT` turns them off if the panel wakes her by itself. Esc on the IR keyboard stops it. A missing or wrong screen shows a plain error for
  5 s and the show continues (a bad filmstrip file just skips to the
  channel); a bad `SLIDES.TXT` stops with its line number.
- `SLIDES.TXT`: `BUTTON SECONDS FILE [STRIP]` per line (BUTTON includes
  CHANNEL and HOME), with instructions
  for volunteers in its comments. Any computer can edit it and add BMPs.
- `KIOSK.BAT`: blinks the Mail LED (Audrey's old "new mail" light) for the
  whole show, then runs `AUDREY`.
- Tested in DOSBox-X (2026-12-05): 8-bit screens draw correctly; F3 opens
  Mail, F6 Datebook; Down shows the next channel with the filmstrip, which
  drops away to the channel page; Up goes back; Esc stops. With IDLE 10: a
  button or a mouse click during the slideshow brings up welcome (the
  button does nothing else); a click while awake restarts the idle time;
  idle returns to the boot splash. Not yet on the Audrey: whether the
  touchscreen's taps reach INT 33h there.

- Sound (added 2026-12-05): `python3 src/audrey-app/make_sounds.py` copies
  Audrey's own interface sounds, byte for byte, from the stock image
  (`build/firmware/kojak-1.02.08.01.afs`) to the exhibit folder (git-ignored,
  3Com's): WAKEUP at start, MENUOPEN on a chapter button, SCROLLDN/SCROLLUP
  on the knob. They are 16-bit 11,025 Hz; a first 8-bit conversion sounded
  grainy because the originals are quiet (MENUOPEN kept 11 of 256 levels).
  `AUDREY.COM` plays any PCM WAV through Sound Blaster 16 DMA (16-bit on the
  `BLASTER` H channel, 8-bit on D), and only 8-bit mono on an older Sound
  Blaster. It never hooks the sound IRQ (IRQ 7 is also the parallel port
  BUTTONS.COM uses); it pauses DMA and acknowledges the DSP before each
  sound. `KIOSK.BAT` writes `AUDREY /S` to `D:\SOUND.LOG` each boot: DSP
  version, each sound's format, and a test click timed to the DMA
  controller's terminal count. DOSBox-X: DSP 4.5, SB16 mode, all four
  loaded, test click finished in 1 tick. Not yet heard on the Audrey.
- On the Audrey (`docs/hardware-logs/2026-12-05-sound.log`): DSP 4.12, SB16
  mode, all four WAVs loaded. The `/S` test reported the DMA transfer did not
  finish within 3 s, yet the sounds played: the terminal-count check is
  not reliable on this chipset; trust ears over that line.
  `2026-12-05-boot-flash-mode.log` confirms a boot from flash ("LCDFIX:
  booted from the flash") with the card read as D:.
- **Sounds off (2026-12-05):** they worked on the Audrey, but did not
  suit the exhibit. The WAVs are no longer in the
  exhibit folder or on the card, and `KIOSK.BAT` no longer writes
  `SOUND.LOG`. `AUDREY.COM` still plays any of the four WAVs it finds on D:,
  so running `make_sounds.py` and updating the card turns them back on.
- The stock flash holds exactly 21 sounds, all WAV (searched the full 16 MB
  for WAV, AU, VOC, MIDI, AIFF, MP3); `/revenge.wav` is only a referenced
  path. All 21 are in `build/sounds/` (originals) for listening.
- `scripts/update-audrey-card.sh` copies changed D: files to the mounted
  card and verifies them, with no reflash (works after the flash install
  too, since the app lives on D:).

Build and flash:

    python3 src/audrey-app/make_screens.py
    python3 scripts/build-audrey-app.py /path/to/audrey-pcgeos-card.zip exhibit
    open scripts/flash-audrey-exhibit.command

Or, with the flash install done, only refresh the card:
`python3 src/audrey-app/make_screens.py && bash scripts/update-audrey-card.sh`.

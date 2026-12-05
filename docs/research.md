# Ergo / 3Com Audrey: research notes

Compiled 2026-11-22. Access date for every URL below is 2026-11-22.
Status key: **VERIFIED** = page text read directly by this session (via fetch). **SUMMARY** = only a search-engine summary, page not read. **MEMORY** = model recollection, no source read; treat as a lead, not a fact.

## Big gap, read this first
The best sources are not reachable from our tooling: `audrey.fandom.com` (HTTP 402), `files.audreyhacking.com/faq.html` (connection refused), `wiki.hackbox.be` (DNS fail), `web.archive.org` (fetch proxy refuses), `sowbug.com` (not tried). **Open these in a browser yourself** (the fandom wiki and the Unofficial FAQ have the power, shell and server details we could not read). Nothing below about power polarity, voltage, or the exact shell procedure is verified.

## Basics
| Claim | Status | Source |
|---|---|---|
| Released 2000-10-17, US$499; the only product under 3Com's "Ergo" initiative; codename "Kojak" | VERIFIED | https://en.wikipedia.org/wiki/3Com_Audrey (article tagged for missing citations / possible original research) |
| Discontinued 2001-06-01 (~7.5 months on sale); stock liquidated and taken up by hackers | VERIFIED | same |
| CPU 200 MHz AMD Geode GX1; 32 MB RAM; 16 MB flash | VERIFIED | same |
| 640x480 passive-matrix touchscreen LCD, stylus in holder, LED flashes for new mail | VERIFIED | same |
| Detachable infrared keyboard; side buttons for browser/email/calendar; bottom wheel for "channels" | VERIFIED | same |
| Built-in modem, 2 USB ports, CompactFlash slot (not usable for storage expansion per Wikipedia); USB Ethernet adapter commonly used by broadband users | VERIFIED | same |
| 9 x 11.8 x 3.0 in, 4.1 lb; AC adapter (no voltage given) | VERIFIED | same |
| OS is QNX (Neutrino/RTP with Photon GUI, "pterm" terminal), not Linux | VERIFIED as commenter claims; Wikipedia says QNX | https://hardware.slashdot.org/story/01/08/06/1720254/3coms-ergo-audrey-hacked ; https://linuxdevices.org/3com-says-yes-to-qnx-in-audrey-internet-appliance/index.html (SUMMARY) |
| Syncs with up to two Palm OS devices | VERIFIED | Wikipedia |
| Sibling devices: i-Opener, Virgin Webplayer, Gateway Touch Pad | VERIFIED | Wikipedia |
| Related: 3Com also killed Kerbango (internet radio) | SUMMARY | https://linuxdevices.org/3com-pulls-the-plug-on-kerbango-audrey |

## Hacking history
| Claim | Status | Source |
|---|---|---|
| Aug 2001: "Sowbug" got a shell on the Audrey; write-up at sowbug.com/audrey/hack.html; community site audreyhacking.com | VERIFIED (story text) | Slashdot link above |
| Method: web page placed on the CompactFlash card holding the Audrey OS; clicking a link opened a (Korn) shell in a terminal window | VERIFIED only as reader comments (unverified claims) | Slashdot link above |
| Memory map: `audrey.fs` (QNX embedded filesystem) at 0x00080000-0x00FBFFFF of flash | SUMMARY | https://audrey.fandom.com/wiki/Getting_shell (search snippet) |
| Fandom wiki describes sowbug's route as needing a CF card and "a lot of hardware juggling" | SUMMARY | https://audrey.fandom.com/wiki/Getting_shell |
| After the shell, root password in passwd can be edited by privilege escalation | VERIFIED (Wikipedia, uncited) | Wikipedia |
| Later: telnetd + inetd can be added fairly simply, giving telnet access | SUMMARY | http://files.audreyhacking.com/faq.html (Unofficial 3Com Audrey FAQ; snippet only) |
| Adapted QNX tools: Voyager browser, MP3 player, photo frame; unit can be set to boot OS from the CF slot, with replacement images circulated | VERIFIED (Wikipedia, uncited) | Wikipedia |
| An original dev-team commenter: image needed, not widely available | VERIFIED as an unverified comment | Slashdot link above |
| Default image uses DHCP via `dhcp.client` for the USB Ethernet adapter; wiki lists root-shell commands to restart io-net/dhcp | SUMMARY | https://audrey.fandom.com/wiki/Dhcp |
| Legal: a commenter says the FBI alleged DMCA violation by sowbug | Unverified comment (probably worth ignoring; do not repeat as fact) | Slashdot |

## Leads to open in a browser (unread by us)
- https://audrey.fandom.com/wiki/Getting_shell , /Dhcp , /Audrey_FAQ ("Audrey Hacking Wiki")
- http://files.audreyhacking.com/faq.html (Unofficial 3Com Audrey FAQ), http://www.audreyhacking.com/
- http://www.sowbug.com/audrey/hack.html (original hack, 2001)
- https://wiki.hackbox.be/index.php/Audrey
- 3Com final FAQ PDF: http://support.3com.com/infodeli/tools/consumer/audrey/finalfaq.pdf (cited in a Slashdot comment; likely dead)
- Official site snapshot: https://web.archive.org/web/20010124085100/http://consumer.3com.com/ia/ergoaudrey/
- PC Magazine review: https://www.pcmag.com/article2/0,1895,34321,00.asp ; CNET: https://www.cnet.com/culture/audreys-life-cut-short/

## Not found / unknown (do not assume)
- **Power adapter voltage, polarity, current, plug size.** Searches returned nothing Audrey-specific. Read the label on the unit and the adapter.
- Boot sequence details and what the screen shows at each stage.
- Serial/debug header (none found; one search found no serial-console route for the Audrey).
- What servers the stock firmware expects (it was built around dial-up to 3Com/Kerbango-era services, now dead: MEMORY, unverified) and whether a replacement server exists.
- Where firmware/flash images are archived today.
- Which USB Ethernet adapters work.
- Battery/capacitor failure specifics (general age risk only).

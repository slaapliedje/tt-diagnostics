# tools/notes/hires.py - H: monochrome monitor test
# Falcon equivalent: HIRES.S hires (TT version simpler, no blinking).

MODULE_DOC = {"hires": """
H: high-resolution (monochrome monitor) test.  Menu 'H', cartridge
jump table $FA0046.  Falcon equivalent: HIRES.S hires.
The operator is asked to connect a monochrome monitor; the test polls
MFP GPIP7 (monochrome monitor detect, 0 = mono connected) until it
reads 0 (ESC quits).  Meanwhile MFP channel 15 (GPIP7) is vectored to
hiresi ($FA107A), which on the monitor change waits for a VBL, writes
long $00000600 to $FF8260 ($FF8260 = 0, TT shift mode $FF8262 = $0600:
TT high 1280x960) and palette 0 = 3.  The test then draws a pattern at
$20000 (screen base $020000): one 160-byte TT-high line of $FFFF, then
4 lines of $F0F0 and 4 lines of $FFFF alternately up to $45800
($25800 = 153600 bytes = 1280 x 960 / 8).  If the previous mode
was ST high it waits for a key; otherwise it waits until GPIP7 reads 1
(monitor removed), then restores the shift mode and screen base $010000.
There is no pass/fail.  The string 'HIGH RESOLUTION TEST NOT IMPLAMENTED
AT THIS TIME' ($FAD033) is not referenced.  The Falcon-style VBL blink
routine vbhires ($FA42EC) is present but never installed.
"""}

NAMES = {
    0xFA4200: "hires",
    0xFA422E: "monotst",
    0xFA424A: "go_hi",
    0xFA4262: "mono0",
    0xFA426A: "mono1",
    0xFA4270: "mono2",
    0xFA427E: "mono3",
    0xFA42AA: "mono5",
    0xFA42C6: "nrmres",
    0xFA42E0: "nrmrs0",
    0xFA42EC: "vbhires",
    0xFA4310: "vbhrs",
    0xFAD033: "hinotimp",
    0xFAD067: "monomsg",
}

BLOCKS = {
    0xFA4200: """hires: H - monochrome monitor test (Falcon HIRES.S hires).
Installs hiresi ($FA107A) for MFP channel 15 (GPIP7, vector $13C),
saves ST shift mode bits 1-0 (resmod $4DA) and palette 0 (colsav $4BA).
Waits for GPIP7 = 0 (mono monitor connected); ESC returns at once.""",
    0xFA424A: """go_hi: draw the test pattern at $20000 and point the screen at it.
The mode switch itself is done by the GPIP7 interrupt (hiresi).""",
    0xFA428E: """Wait for the operator: from ST high, a key; otherwise GPIP7 = 1
(monitor unplugged).  The vblvec save/restore is a leftover of the
Falcon blink code; no VBL handler is installed.""",
    0xFA42C6: """nrmres: restore the default GPIP7 handler monomon ($FA1066, which
restarts the diagnostic on a monitor change), consol bit 7 unless
bit 4 is set, palette 0, IPL 4.""",
    0xFA42EC: """vbhires: Falcon VBL handler that inverts palette 0 every 120 VBLs
(templ $21E).  Unreferenced on the TT (dead code).""",
}

COMMENTS = {
    0xFA4200: "channel 15: GPIP7 monochrome detect",
    0xFA4202: "hiresi: switch to TT high on change",
    0xFA4208: "initint: vector $13C, enable",
    0xFA420C: "'Connect monochrome monitor'",
    0xFA4216: "ST shift mode",
    0xFA421E: "resmod",
    0xFA4222: "palette 0",
    0xFA422A: "colsav",
    0xFA422E: "GPIP7 = 0: mono monitor connected",
    0xFA4236: "constat",
    0xFA423E: "conin",
    0xFA4242: "ESC: quit",
    0xFA424A: "palette 0 = 3",
    0xFA4250: "pattern buffer",
    0xFA4256: "v_bas_h = 2: screen at $020000",
    0xFA425C: "v_bas_m = 0",
    0xFA4260: "80 words: one 1280-pixel line solid",
    0xFA426A: "320 words: 4 lines",
    0xFA4270: "vertical bars",
    0xFA4278: "320 words",
    0xFA427E: "solid",
    0xFA4286: "end of pattern",
    0xFA428E: "save VBL vector",
    0xFA4292: "previous mode ST high?",
    0xFA429A: "conin: wait for a key",
    0xFA42A2: "screen back at $010000",
    0xFA42A8: "always taken (Z=0 after move #1)",
    0xFA42AA: "wait for GPIP7 = 1: monitor removed",
    0xFA42B6: "wait",
    0xFA42BA: "restore ST shift mode",
    0xFA42C0: "screen back at $010000",
    0xFA42C6: "restore VBL vector",
    0xFA42CA: "monomon: default GPIP7 handler",
    0xFA42D2: "consol bit 4 set: several tests running",
    0xFA42DA: "consol bit 7: back to menu at once",
    0xFA42E0: "restore palette 0",
    0xFA42EE: "lcount = 0",
    0xFA42F2: "templ - 1",
    0xFA4300: "invert",
    0xFA4308: "120 VBLs",
}

VARS = {
    0x04DA: ("resmod", "b", "hires: saved ST shift mode (bits 1-0)"),
}

SHARED_VARS = {
    0x04BA: ("colsav", "w", "saved palette 0 (color, hires)"),
    0x021E: ("templ", "l", "temporary long / VBL countdown"),
    0x0299: ("consol", "b", "console/menu flags; bit 7 = no key wait"),
}

# tools/notes/color.py - C: colour display test
# Falcon equivalent: COLOR.S (colortst, chblank, savdsp/resdsp); the TT
# adds a TT-palette bank cycle, a smear-mode screen and a 256-colour screen.

MODULE_DOC = {"color": """
C: colour display test.  Visual only: never reports Pass/Fail.
Falcon equivalent: COLOR.S colortst (screen 1 and its timer-B handler
chblank, coltb0 table) plus TT-only screens 2 and 3.  Caches are turned
off (CACR=0) for the whole test.
 Screen 1 (ST low, 320x200x4, at $20000): 16 vertical bars (colour 0
   five groups wide, then colours 1-15).  Timer B (event count, every
   2nd display-enable edge) runs chblank from RAM at $1000 and writes
   one colour into all 16 ST palette registers, giving horizontal red,
   green, blue and grey ramps over the first 138 lines.  The VBL
   handler colvbl cycles the TT shift-mode palette bank 0-15 every VBL.
   Wait for SPACE.
 Screen 2 (TT shift mode $8100 = smear bit + ST medium, at $30000):
   TT palette 0=$555, 1=$000, 2=$555, 16..128 step 16 = $500; V-shaped
   lines drawn in plane 0 from both edges.  Wait for any key.
 Screen 3 (TT shift mode $0700 = TT low 320x480x256, at $30000):
   16x16 grid of 256 colour cells, TT palette loaded with 16-step ramps.
   Wait for any key, restore display, CACR, set consol bit 7 (autoky).
'No color--Monochrome monitor' exists but is never printed (no check).
"""}

NAMES = {
    0xFA22EC: "colortst",
    0xFA2316: "cpyhbl",
    0xFA2380: "ckeywt",
    0xFA238C: "cdelay",
    0xFA2390: "cdel0",
    0xFA2398: "cret",
    0xFA23FC: "smearscr",
    0xFA2408: "smclr",
    0xFA242C: "smpal",
    0xFA2448: "smcol",
    0xFA2452: "smline",
    0xFA2470: "savdsp",
    0xFA2496: "savpal",
    0xFA24A8: "resdsp",
    0xFA24B8: "resds0",
    0xFA24E2: "respal",
    0xFA24F0: "colbars",
    0xFA2510: "scrnln",
    0xFA2518: "color16",
    0xFA251A: "tstwrd",
    0xFA2524: "nxtwrd",
    0xFA253E: "ttlowscr",
    0xFA2556: "ttlowrow",
    0xFA2572: "colcells",
    0xFA25A6: "ttpalset",
    0xFA269A: "colvbl",
    0xFA26BE: "chblank",
    0xFA26D8: "colset",
    0xFA26DC: "colst0",
    0xFA2710: "chbquit",
    0xFA2726: "coltb0l",
    0xFA27B0: "coltb1l",
    0xFA283A: "coltb0",
    0xFA28C4: "coltb1",
    0xFAC189: "nocolor",
}

BLOCKS = {
    0xFA22EC: """colortst: C - colour display test (menu entry)
out: consol ($299) bit 7 set (autoky); no Pass/Fail
Registers touched: CACR, MFP IERA/IERB/ISRA/TBCR/TBDR, vectors $70 and
$120, video base $FFFF8201/8203 and byte $FFFF820C, ST palette
$FFFF8240-825E, ST shift mode $FFFF8260 (word write), TT shift mode
$FFFF8262, TT palette $00FF8400-$00FF85FE (24-bit absolute).""",
    0xFA2306: """Copy chblank (105 bytes from $FA26BE) to RAM at $1000 and point the
timer B vector there: the handler must be fast and ROM fetches are
slow with the caches off.  It still reads coltb0 from ROM.""",
    0xFA2330: """MFP: IERA=0 (all A-channel interrupts off), IERB=$40 (only the ACIA,
for the keyboard), TBDR=2, TBCR=8 (timer B event-count mode, input =
display enable), then enable channel 8 (timer B) in IERA and IMRA.""",
    0xFA2380: """Wait for SPACE.  The code at cdelay (Falcon: timed run in multi-test
mode) is never reached.""",
    0xFA2398: """Screen 1 done: disable timer B, restore IERA/IERB and vectors.
Screen 2: TT shift mode $8100 (bit 15 smear/sample-hold + mode 1, ST
medium), video base $030000, draw it, wait for a key.
Screen 3: TT shift mode $0700 (mode 7, TT low 256 colours), wait.""",
    0xFA23FC: """smearscr: build screen 2 at $30000 (ST medium layout, 160-byte
lines): clear 128K, TT palette 0=$555,1=0,2=$555, entries 16,32..128 =
$500; then 16-line diagonal strokes in plane 0 from the left and right
edges, stepping 4 bytes inward until they meet.""",
    0xFA2470: """savdsp: save video base (high/mid/byte $FFFF820C) to $4E8, the 16
ST palette registers to $4BA, ST shift mode to $4EC.
Note: reads byte $FFFF820C, not v_bas_l at $FFFF820D.""",
    0xFA24A8: """resdsp: wait for a VBL (lcount), restore ST shift mode, video base
(writes byte $FFFF820C) and the 16 ST palette registers.""",
    0xFA24F0: """colbars: build the screen-1 bar pattern at $30000
Clears $8001 longs from $30000, then 200 ST-low lines of 160 bytes:
5 groups of colour 0, then one 16-pixel group of each colour 1-15.
NOTE: the shifter is pointed at $020000 for screen 1 (Falcon drew and
displayed at $20000), so these bars are not what screen 1 shows.""",
    0xFA253E: """ttlowscr: build screen 3 at $30000 (TT low: 320 bytes per line,
8 interleaved planes): clear $9601 longs (153604 bytes), then 16 rows
x 16 lines, each line 16 cells of 16 pixels, colours 0..255.""",
    0xFA2572: """colcells: one line of 16 cells (16 bytes each) in colours d0..d0+15
by setting the planes whose bit is set in the colour number.""",
    0xFA25A6: """ttpalset: fill the 256 TT palette entries ($00FF8400) with ramps:
2 x (R, G, B, cyan, magenta, yellow) 16-step ramps with a $000/$222
offset, then $700+$11n, $070+$101n, $007+$110n, grey $111n; finally
entry 0 = $555.""",
    0xFA269A: """colvbl: VBL handler for screen 1
Clears lcount (timer-B line counter), increments $4E4 (0..15) and
writes it to the TT shift mode (ST low, palette bank n), then writes
word 0 to $FFFF8260 (ST shift mode low).""",
    0xFA26BE: """chblank: timer B handler, copied to and run from $1000
Every 2nd display-enable edge.  Lines 0..68 (lcount): busy-wait 76
dbra loops (to land in the horizontal blank), then write coltb0[collin]
to all 16 ST palette registers ($FFFF8240-825E) and step collin.
Clears MFP ISRA bit 0 (software end-of-interrupt) and counts lcount.
Falcon COLOR.S chblank (coldel=30; TT uses $4B).""",
    0xFA2726: """coltb0l/coltb1l: linear 4-bit-per-gun versions of coltb0/coltb1
(red, green, blue, white / cyan, magenta, yellow, white ramps).
Not referenced.  The first byte is copied with chblank (harmless).""",
    0xFA283A: """coltb0: colours for screen 1, STe nibble order (bit 3 = LSB):
red, green, blue, white ramps, 17 words each, plus a final 0.  Only
the first 69 words are used.  coltb1 (cyan, magenta, yellow, white) is
not referenced (the Falcon showed it on a second screen).""",
}

COMMENTS = {
    0xFA22EC: "save CACR",
    0xFA22F0: "in cacrsav",
    0xFA22F6: "CACR = 0: caches off",
    0xFA22FA: "palette bank counter for colvbl",
    0xFA22FE: "draw the bars (at $30000)",
    0xFA2302: "save video base, palette, shift mode",
    0xFA2306: "timer-B handler in ROM",
    0xFA230C: "copied to $1000",
    0xFA2312: "105 bytes",
    0xFA231C: "save VBL vector",
    0xFA2322: "save timer B vector ($120)",
    0xFA2328: "VBL -> colvbl",
    0xFA2336: "save IERA",
    0xFA233C: "save IERB",
    0xFA2342: "IERA = 0",
    0xFA2346: "IERB = $40: ACIA only",
    0xFA234C: "TBDR = 2: every 2nd event",
    0xFA2352: "TBCR = 8: event count mode",
    0xFA2358: "timer B vector -> RAM copy",
    0xFA2360: "MFP channel 8 = timer B",
    0xFA2362: "enabint: set IERA/IMRA bit",
    0xFA236A: "IPL 2: VBL and MFP on",
    0xFA2372: "video base high = $02",
    0xFA2378: "video base mid = 0",
    0xFA237C: "byte $FFFF820C (not v_bas_l $820D)",
    0xFA2380: "conin",
    0xFA2384: "SPACE?",
    0xFA238C: "unreachable (Falcon cdelay)",
    0xFA2390: "wait",
    0xFA2398: "IPL 4",
    0xFA239E: "disint: timer B off",
    0xFA23A6: "restore IERA",
    0xFA23AC: "restore IERB",
    0xFA23B2: "restore VBL vector",
    0xFA23B8: "restore timer B vector",
    0xFA23BE: "TT shift: smear (bit 15) + ST medium",
    0xFA23C4: "video base high = $03",
    0xFA23CA: "video base mid = 0",
    0xFA23CE: "draw screen 2",
    0xFA23D2: "wait for a key",
    0xFA23D6: "draw screen 3",
    0xFA23DA: "TT shift: mode 7, TT low 256 colours",
    0xFA23E0: "load the 256 TT palette entries",
    0xFA23E4: "wait for a key",
    0xFA23E8: "restore display",
    0xFA23EC: "restore CACR",
    0xFA23F4: "consol bit 7 (autoky)",
    0xFA2408: "clear 128K",
    0xFA240E: "TT palette $00FF8400",
    0xFA2416: "entry 0 = grey",
    0xFA241C: "entry 1 = black",
    0xFA2422: "entry 2 = grey",
    0xFA2428: "dark red",
    0xFA242C: "entries 16, 32, .. 128",
    0xFA2440: "left offset",
    0xFA2444: "right offset (last word of the line)",
    0xFA2448: "leftmost pixel",
    0xFA244C: "rightmost pixel",
    0xFA2452: "left stroke",
    0xFA2456: "right stroke",
    0xFA245A: "next line (160 bytes)",
    0xFA2466: "4 bytes = 16 pixels in 2 planes",
    0xFA2478: "video base high",
    0xFA247E: "video base mid",
    0xFA2484: "byte $FFFF820C (not $820D)",
    0xFA248C: "ST palette",
    0xFA2490: "saved at $4BA",
    0xFA249C: "save ST shift mode",
    0xFA24AC: "lcount = 1",
    0xFA24B4: "IPL 2: allow VBL",
    0xFA24B8: "wait for VBL",
    0xFA24C0: "restore ST shift mode",
    0xFA24C6: "restore video base high",
    0xFA24CC: "restore video base mid",
    0xFA24D2: "byte $FFFF820C",
    0xFA24D8: "restore 16 ST palette registers",
    0xFA24FC: "$8001 longs",
    0xFA2508: "200 lines",
    0xFA2512: "skip 5 groups of colour 0 (40 bytes)",
    0xFA251A: "plane d3 set for this colour?",
    0xFA251E: "16 pixels in this plane",
    0xFA2544: "$9601 longs",
    0xFA2556: "16 lines per row",
    0xFA255C: "next line (320 bytes)",
    0xFA2566: "next 16 colours",
    0xFA257C: "plane d1 set for this colour?",
    0xFA258A: "8 planes",
    0xFA2592: "next 16-pixel cell",
    0xFA25B4: "red ramp, keep G/B offset",
    0xFA25CC: "green ramp",
    0xFA25E4: "blue ramp",
    0xFA25FC: "cyan ramp",
    0xFA2614: "magenta ramp",
    0xFA262C: "yellow ramp",
    0xFA263E: "second set with offset $222",
    0xFA264A: "red to white",
    0xFA265C: "green to white",
    0xFA266E: "blue to white",
    0xFA2680: "grey ramp",
    0xFA2694: "entry 0 = grey",
    0xFA269A: "lcount = 0: top of frame",
    0xFA269E: "next palette bank",
    0xFA26B0: "TT shift: ST low, bank n",
    0xFA26B6: "ST shift mode (word write)",
    0xFA26C2: "past line 68*2?",
    0xFA26CC: "top of screen?",
    0xFA26D4: "collin = 0",
    0xFA26D8: "delay to reach horizontal blank",
    0xFA26E0: "end of ST palette ($FFFF8260)",
    0xFA26E6: "colour table in ROM",
    0xFA26FC: "fill palette 15..0 downwards",
    0xFA270C: "next colour",
    0xFA2716: "ISRA bit 0: end of timer-B interrupt",
    0xFA271C: "count events",
}

VARS = {
    0x04E0: ("ierbsav", "b", "colour test: saved MFP IERB"),
    0x04E1: ("ierasav", "b", "colour test: saved MFP IERA"),
    0x04E2: ("colors", "w", "colour test: screen number (cleared only)"),
    0x04E4: ("colbank", "w", "colour test: TT palette bank 0-15"),
    0x04E8: ("v_bas_sv", "l", "colour test: saved video base"),
    0x04E9: ("v_bas_svh", "b", "  high byte"),
    0x04EA: ("v_bas_svm", "b", "  mid byte"),
    0x04EB: ("v_bas_svl", "b", "  low byte (read from $FFFF820C)"),
    0x04EC: ("shfmodsv", "b", "colour test: saved ST shift mode"),
    0x0530: ("vblsav", "l", "colour test: saved VBL vector"),
    0x0534: ("tmbsav", "l", "colour test: saved timer B vector"),
}

SHARED_VARS = {
    0x0299: ("consol", "b", "console/test flags (Falcon DEFS.S)"),
    0x029E: ("lcount", "b", "VBL flag / timer-B line counter"),
    0x02A0: ("collin", "b", "colour test: coltb0 index (color, excep)"),
    0x04BA: ("colsav", "w", "16 saved ST palette words (color, hires)"),
    0x04DC: ("cacrsav", "l", "saved CACR (also in ram.py VARS)"),
}

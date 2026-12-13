# tools/notes/excep.py - exception and interrupt handlers (group A, "core")
# Falcon equivalent: EXCEP.S (TT version has the MFP USART handlers live).

MODULE_DOC = {"excep": """
Exception and interrupt handlers, installed by init (vecinit) from three
tables: vectb1 ($FAB8F0 -> $008-$02C), vectb2 ($FAB918 -> $060-$07C),
vectb3 ($FAB938 -> $100-$13C, MFP #1 with VR = $48).
CPU exceptions:
  $08 bus error      excep2: red, "EB Bus Error  Access Address: x
                     Program Counter: y", RTE (the cycle is rerun)
  $0C address error  excep3: same with "EA Address Error"
  $10 illegal        excep4: "E9 Bad instruction fetch", halt
  $14-$24 zero divide, CHK, TRAPV, privilege, trace: excep5 "E8", halt
  $28 line A, $2C line F: "E9", halt
A bus/address error at the same PC twice in a row stops (excdon loop).
If the E (examine memory) utility is active (wrflg), a bus/address error
returns to its prompt instead.
Autovectors: $60 spurious "E7 Spurious Interrupt"; $68 level 2 (HSYNC)
clears intflg; $70 level 4 (VSYNC) clears lcount; levels 1,3,5,6,7
"E6 Autovector error" (red, RTE).
MFP #1 channels: 0 centronics busy, 1 DCD, 2 CTS (clear intflg bits);
3 blitter done; 4/5/8/13 timers D/C/B/A (timerin: timing test);
6 ACIA (midikey: keyboard and MIDI receive); 7 FDC (dskint);
9-12 USART TX error/TX empty/RX error/RX full (serial test);
14 RI; 15 mono detect (monomon: restart the diagnostic at start).
All MFP handlers clear their in-service bit (MFP in software-EOI mode).
Not installed by init but used by other tests: hiresi ($FA107A, hires),
horizbl ($FA1112, timing), timer A count ($FA1576, timing).
Unreferenced: hblank colour-bar ISR ($FA1136) and timerav ($FA155E).
"""}

NAMES = {
    0xFA0F8A: "excep2",
    0xFA0F90: "excep2a",
    0xFA0FF8: "excep1",
    0xFA0FFA: "rpterr",
    0xFA1000: "excep3",
    0xFA1008: "excep4",
    0xFA1010: "excep5",
    0xFA1018: "excep10",
    0xFA1020: "excep11",
    0xFA1026: "fatexc",
    0xFA1034: "excdon",
    0xFA1036: "spuri",
    0xFA1048: "autov",
    0xFA105A: "vblank",
    0xFA1060: "hblanka",
    0xFA1066: "monomon",
    0xFA107A: "hiresi",
    0xFA1088: "hires1",
    0xFA10A8: "ringin",
    0xFA10B6: "rcvrint",
    0xFA10D4: "txrint",
    0xFA10EE: "txr1",
    0xFA10F6: "rxerror",
    0xFA1104: "txerror",
    0xFA1112: "horizbl",
    0xFA1128: "horizb1",
    0xFA1136: "hblank",
    0xFA114E: "setcol",
    0xFA1150: "setcol1",
    0xFA116C: "setclp",
    0xFA1176: "hbquit",
    0xFA118C: "coltbl",
    0xFA120C: "dskint",
    0xFA121A: "midikey",
    0xFA121E: "midiky2",
    0xFA124C: "midiky1",
    0xFA1252: "astatus",
    0xFA1276: "mk1",
    0xFA1282: "aciaexit",
    0xFA1284: "arcvrint",
    0xFA12AA: "keypak",
    0xFA12BA: "timpak",
    0xFA12BE: "datpak",
    0xFA12CA: "keycod0",
    0xFA12F0: "keycod1",
    0xFA1304: "keycod2",
    0xFA1318: "keycod3",
    0xFA1324: "itsakey",
    0xFA1334: "key1",
    0xFA133A: "key2",
    0xFA1348: "key3",
    0xFA1354: "key4",
    0xFA1360: "key5",
    0xFA137E: "brk1",
    0xFA1384: "askey",
    0xFA139A: "conin26",
    0xFA13A8: "conin1",
    0xFA13BA: "ariend",
    0xFA13BC: "midibyte",
    0xFA13CA: "mi13",
    0xFA13DC: "mi14",
    0xFA155E: "timerav",
    0xFA156A: "timera1",
    0xFA1576: "timerac",
    0xFA1582: "timerin",
    0xFA159E: "timein1",
    0xFA15BA: "timein2",
    0xFA15D4: "timein3",
    0xFA15E8: "timret",
    0xFA15F0: "gpudon",
    0xFA15F8: "ctsint",
    0xFA1606: "dcdint",
    0xFA1614: "cbusy",
    # data
    0xFAB8F0: "vectb1",
    0xFAB918: "vectb2",
    0xFAB938: "vectb3",
    0xFAB978: "autovm",
    0xFAB98E: "spurina",
    0xFAB9A6: "ex68k",
    0xFAB9BB: "illins",
    0xFAB9D7: "buserr",
    0xFAB9E7: "adderr",
    0xFAB9F9: "accadd",
    0xFABA0B: "pcmsg",
}

BLOCKS = {
    0xFA0F8A: """excep2: bus error handler, vector $08 (Falcon excep2).
Red screen, re-init the MFP USART, d7 = $FFFF (flag), print
"EB Bus Error  Access Address: <frame+$10>  Program Counter: <frame+2>".
68030 frame: +2 PC, +$A SSW, +$10 data fault address.
Same PC as the previous error (errorpc $200) -> print it and halt.
If wrflg ($288) is set (E utility): resume at the wr prompt with SSW
DF/RC/RB cleared, errorpc = 0.  Otherwise plain RTE: the 68030 reruns
the faulted cycle, which normally faults again -> second report, halt.
Init replaces this vector while probing (RAM sizing, VME, bus error).""",
    0xFA1000: """excep3: address error, vector $0C: as excep2 with "EA".""",
    0xFA1008: """excep4..excep11: vectors $10-$2C (illegal, zero divide, CHK, TRAPV,
privilege, trace, line A, line F): red, message, halt in excdon.
Unlike the Falcon no address is printed.""",
    0xFA1034: """excdon: endless loop: no return from these exceptions.""",
    0xFA1036: """spuri: spurious interrupt, vector $60 (no DTACK/VPA during the
interrupt acknowledge): red, "E7 Spurious Interrupt", RTE.""",
    0xFA1048: """autov: unexpected autovector (levels 1, 3, 5, 6, 7 at $64, $6C, $74,
$78, $7C): red, "E6 Autovector error", RTE.  The MFPs (level 6) and
the SCC (level 5) supply vectors, so they never come here.""",
    0xFA105A: """vblank: level 4 autovector ($70) = VSYNC: lcount ($29E) = 0.""",
    0xFA1060: """hblanka: level 2 autovector ($68) = HSYNC: intflg ($20C) = 0.
Interrupts run at IPL 4 after init, so this only fires when a test
lowers the mask.""",
    0xFA1066: """monomon: MFP #1 channel 15 (GPIP 7, mono monitor detect), vector
$13C, enabled by init.  Replaces the return PC with start: a monitor
change restarts the whole diagnostic.""",
    0xFA107A: """hiresi: interrupt used by the H (high-res) test (installed by hires
as MFP channel 15).  Waits for a VSYNC (lcount cleared by vblank, SR
lowered to $2200), then writes $00000600 to $FF8260: ST shift mode 0,
TT shift mode $0600 = TT high (1280x960).  Background colour = $003.""",
    0xFA10A8: """ringin: MFP channel 14 (RS232 RI): clear intflg bit 6.""",
    0xFA10B6: """rcvrint: MFP channel 12 (USART receive buffer full): OR RSR bits
4-6 (frame, parity, overrun) into rsistat ($28E), byte -> rcvbyt.""",
    0xFA10D4: """txrint: MFP channel 10 (USART transmit buffer empty): TSR ->
rsostat ($28F); send xmtbyt+1 until it reaches $FF.""",
    0xFA10F6: """rxerror: MFP channel 11 (USART receive error): RSR -> rsistat.""",
    0xFA1104: """txerror: MFP channel 9 (USART transmit error): TSR -> rsostat.""",
    0xFA1112: """horizbl: MFP channel 8 (timer B, display-enable count) handler for
the timing test: count intflg down; at zero disable timer B (IERA 0).""",
    0xFA1136: """hblank: colour-bar ISR (Falcon hblank, colour test).  Not
referenced anywhere in this ROM.  Every interrupt (lines 0-63) wait
34 DBRA loops, then load all 16 palette entries from coltbl.""",
    0xFA118C: """coltbl: colour ramps for hblank (red, green, blue, cyan, magenta,
yellow, white).""",
    0xFA120C: """dskint: MFP channel 7 (FDC/ACSI): clear intflg bit 0.  BCLR #$80 on
memory uses the bit number mod 8, so it clears ISRB bit 0, not bit 7
(same bug in the Falcon source).""",
    0xFA121A: """midikey: MFP channel 6 (IKBD and MIDI ACIAs), vector $118 (Falcon
midikey).  Services MIDI, then keyboard, clears ISRB bit 6, and
repeats while GPIP bit 4 (ACIA IRQ, active low) is still low.""",
    0xFA1252: """astatus: read the ACIA status (aciastat, midi module) into d7.
Bit 7 (IRQ) and bit 0 (RDRF): receive a byte.  On an error bit
(2-6), or IRQ without data, master-reset the ACIA and re-program it
to $96 (/64, 8N1, RX interrupt).""",
    0xFA1284: """arcvrint: read the ACIA data byte.  For the MIDI record just
buffer it; for the keyboard (kbufrec $466) decode IKBD packets:
$F0-$F3 completion code only in reset-test state, $FC time-of-day
(6 bytes -> timestat $282), $FD joystick (2 bytes -> $23A),
$F8-$FB mouse (2 bytes, header -> $49F).  Make codes become
scancode<<8 | ASCII in the keyboard buffer; break codes go to brkcod
($290) and the 8-byte queue $48C-$493.  Shift = $2A/$36.""",
    0xFA13BC: """midibyte: store d0 in the MIDI buffer record (a0).""",
    0xFA155E: """timerav: timer A ISR (Falcon timerav): count timout down, clear
timflg.  Not referenced anywhere in this ROM.""",
    0xFA1576: """timerac: timer A ISR used by the timing test ($FA3D02): count timer
A interrupts in timout ($20E) as a word.""",
    0xFA1582: """timerin: timer A/B/C/D ISR for the MFP timer test (Falcon timerin).
in : d0 = channel under test (13 A, 8 B, 5 C, else D)
Clears timflg bit 1 if that timer's in-service bit was set (and clears
it), always clears timflg bit 0 = "interrupt arrived".""",
    0xFA15F0: """gpudon: MFP channel 3 (blitter done): clear ISRB bit 3.""",
    0xFA15F8: """ctsint / dcdint / cbusy: MFP channels 2, 1, 0 (CTS, DCD, centronics
busy): clear intflg bit 2 / 1 / 0 and the ISRB bit.""",
    0xFAB8F0: """vectb1: vectors 2-11 ($08-$2C).""",
    0xFAB918: """vectb2: vectors 24-31 ($60-$7C): spurious + autovectors 1-7.""",
    0xFAB938: """vectb3: MFP #1 vectors 64-79 ($100-$13C), channel 0 first.""",
}

COMMENTS = {
    0xFA0F90: "red screen",
    0xFA0F96: "re-init MFP USART (rsinit)",
    0xFA0F9A: "flag for callers",
    0xFA0FAC: "frame +$10: data cycle fault address",
    0xFA0FBE: "frame +2: PC",
    0xFA0FC4: "same as last error?",
    0xFA0FCA: "errorpc",
    0xFA0FD6: "wrflg: E utility active?",
    0xFA0FDC: "resume at the wr prompt",
    0xFA0FE4: "SSW",
    0xFA0FE8: "clear DF, RC, RB: do not rerun the cycle",
    0xFA0FF0: "errorpc = 0",
    0xFA0FF8: "RTE: 68030 reruns the faulted cycle",
    0xFA0FFE: "halt",
    0xFA1026: "red screen",
    0xFA1036: "red screen",
    0xFA1048: "red screen",
    0xFA105A: "lcount = 0",
    0xFA1060: "intflg = 0",
    0xFA1066: "MFP ISRA bit 7: end of interrupt",
    0xFA1070: "return to start instead",
    0xFA107E: "let VSYNC (level 4) in",
    0xFA1082: "lcount = 1",
    0xFA1088: "wait for vblank to clear it",
    0xFA1090: "$FF8260 := 0, $FF8262 := $0600 (TT high)",
    0xFA1098: "background $003",
    0xFA109E: "end of interrupt",
    0xFA10A8: "intflg bit 6",
    0xFA10AE: "end of interrupt (channel 14)",
    0xFA10B8: "MFP RSR",
    0xFA10BC: "frame, parity, overrun error bits",
    0xFA10C0: "rsistat |= errors",
    0xFA10C4: "UDR -> rcvbyt",
    0xFA10CA: "end of interrupt (channel 12)",
    0xFA10D4: "TSR -> rsostat",
    0xFA10DA: "xmtbyt reached $FF: stop",
    0xFA10E8: "send next byte",
    0xFA10EE: "end of interrupt (channel 10)",
    0xFA10F6: "RSR -> rsistat",
    0xFA10FC: "end of interrupt (channel 11)",
    0xFA1104: "TSR -> rsostat",
    0xFA110A: "end of interrupt (channel 9)",
    0xFA1112: "intflg used as a down-counter",
    0xFA1120: "end of interrupt (channel 8)",
    0xFA1128: "IERA bit 0: stop timer B interrupts",
    0xFA112E: "end of interrupt",
    0xFA113A: "lcount > 63: past the bars",
    0xFA114A: "collin = 0 at the top",
    0xFA1150: "delay: change colour off screen",
    0xFA116C: "all 16 ST palette entries",
    0xFA1172: "collin += 2",
    0xFA117C: "MFP ISRA bit 0: end of interrupt",
    0xFA1182: "lcount + 1",
    0xFA120C: "intflg bit 0",
    0xFA1212: "bit number mod 8 = 0: clears ISRB bit 0!",
    0xFA121E: "MIDI ACIA",
    0xFA1222: "vmiderr (not used by astatus)",
    0xFA122A: "keyboard ACIA",
    0xFA122E: "vkbderr (not used by astatus)",
    0xFA123C: "ISRB bit 6: end of interrupt",
    0xFA1242: "GPIP bit 4: ACIA IRQ still low?",
    0xFA1252: "d7 = ACIA status",
    0xFA1256: "IRQ bit",
    0xFA125C: "RDRF: receive data register full",
    0xFA126E: "error bits 2-6",
    0xFA1276: "ACIA master reset",
    0xFA127C: "/64, 8N1, RTS low, RX interrupt",
    0xFA1286: "ACIA data",
    0xFA128A: "keyboard record?",
    0xFA1294: "kindex: packet bytes pending",
    0xFA12A6: "kstate = 0: packet complete",
    0xFA12AA: "kstate bit 1: time-of-day packet",
    0xFA12B4: "jstat1: joystick/mouse packet",
    0xFA12BA: "timestat",
    0xFA12D6: "$F0-$F3",
    0xFA12DC: "kstate bit 3: reset test expects completion",
    0xFA12F0: "$FC time-of-day header",
    0xFA12FC: "6 bytes follow",
    0xFA1304: "$FD joystick header",
    0xFA1310: "2 bytes follow",
    0xFA1318: "$F8-$FB mouse: 2 bytes follow",
    0xFA131E: "rmb: mouse buttons",
    0xFA1328: "left shift make",
    0xFA132E: "kbshift bit 7",
    0xFA133A: "right shift make",
    0xFA1348: "left shift break",
    0xFA1354: "right shift break",
    0xFA1360: "break code?",
    0xFA1366: "brkcod",
    0xFA136A: "brkptrh",
    0xFA1370: "end of the 8-byte queue",
    0xFA1378: "wrap",
    0xFA138C: "+128 if shifted",
    0xFA1394: "scancode to high byte",
    0xFA139A: "tail",
    0xFA13A0: "buffer size",
    0xFA13A8: "full when tail+2 = head",
    0xFA13BC: "tail",
    0xFA13CA: "full",
    0xFA155E: "timout",
    0xFA156A: "timflg = 0",
    0xFA156E: "ISRA bit 5: timer A end of interrupt",
    0xFA1576: "timout counts interrupts",
    0xFA157A: "ISRA bit 5: timer A end of interrupt",
    0xFA1582: "timer A?",
    0xFA1588: "ISRA bit 5 (timer A) in service?",
    0xFA1590: "clear error flag",
    0xFA159E: "timer B?",
    0xFA15A4: "ISRA bit 0 (timer B)",
    0xFA15BA: "timer C?",
    0xFA15C0: "ISRB bit 5 (timer C)",
    0xFA15D4: "ISRB bit 4 (timer D)",
    0xFA15E8: "timflg bit 0: interrupt seen",
    0xFA15F0: "ISRB bit 3: blitter done",
    0xFA15F8: "intflg bit 2",
    0xFA15FE: "ISRB bit 2: CTS",
    0xFA1606: "intflg bit 1",
    0xFA160C: "ISRB bit 1: DCD",
    0xFA1614: "intflg bit 0",
    0xFA161A: "ISRB bit 0: centronics busy",
}

VARS = {
    0x0200: ("errorpc", "l", "PC of the last bus/address error"),
    0x0282: ("timestat", "b", "IKBD time-of-day packet (6 bytes)"),
    0x0288: ("wrflg", "b", "$FF while the E utility is active"),
    0x0498: ("vmiderr", "l", "MIDI ACIA error vector (never set)"),
}

SHARED_VARS = {
    0x020C: ("intflg", "bw", "interrupt flag / down-counter"),
    0x020E: ("timout", "bw", "time-out counter"),
    0x023A: ("jstat1", "b", "joystick/mouse packet (2 bytes)"),
    0x028A: ("timflg", "b", "timer test flags"),
    0x028C: ("rcvbyt", "b", "USART received byte"),
    0x028D: ("xmtbyt", "b", "USART byte to send"),
    0x028E: ("rsistat", "b", "USART receiver status"),
    0x028F: ("rsostat", "b", "USART transmitter status"),
    0x0290: ("brkcod", "b", "last key break code"),
    0x029E: ("lcount", "bw", "VSYNC flag / line counter"),
    0x02A0: ("collin", "b", "colour index for hblank"),
    0x049F: ("rmb", "b", "mouse button header byte"),
}

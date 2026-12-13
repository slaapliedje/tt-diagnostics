# tools/notes/menu.py - main menu and test sequencer (group A, "core")
# Falcon equivalent: MENU.S (+ console input routines now in CONSOLE.S).

MODULE_DOC = {"menu": """
Main menu, entered from init (screen0) after power-up.
screen0: keyboard reset test (keybd keyres); if it fails the operator is
told to connect an RS232 terminal.  menu: clear screen, blue background,
disable mouse, stop sound, check for an RS232 loopback plug (send a byte,
wait 41 x wait, anything received = loopback, RS232 input disabled).
Banner (Rev 1.5 text, or the Rev 1.6 text in bch2016), "<n> Mbytes ST
RAM.  <n> Mbytes TT RAM.", keyboard revision, TOS version, the test menu.

Input (getbuf): letters + optional decimal cycle count + RETURN, e.g.
"RSM25"; 0 = run forever.  Immediate keys: ESC, HELP/? (help text),
E (examine/modify memory), B (RS232 rate), $ (version date; then ~ for
author), ! (toggle PSG port A bit 7, "select bit"), @ (clear it),
# (set it), ~ (undocumented: jumps to the address in d4).
Test letters (DFAB130, handler table DFAB156):
  R RAM  O ROM  C colour  K keyboard  M MIDI  S serial  A audio
  T timing  D DMA  P printer/joystick  H high-res  F floppy
  L real-time clock  I SCSI  V VME  J SCC  Q auto long  Z auto internal
Q runs R O L T F I V M D P S J; Z runs R O L T F I V.
Pass/fail: a test signals failure by leaving palette colour 0 = $500
(red).  After each test the sequencer sets $020 (green) if not red.
Cycle counter (BCD) at column 65, line 1.  ESC during a run: "Stopped.
Press RET to continue, other key to quit."  After a run, SPACE returns
to the menu.
Console input: keyboard (IKBD ACIA interrupt buffer) or the MFP USART
(polled), unless the loopback flag is set.
Falcon equivalent: MENU.S screen0..getbuf, CONSOLE.S constat/conin.
"""}

NAMES = {
    0xFA0828: "screen0",
    0xFA084C: "menu0",
    0xFA085C: "menu",
    0xFA0862: "clrkbuf0",
    0xFA088A: "menu1",
    0xFA089E: "wtrs",
    0xFA08B6: "menu2",
    0xFA091A: "syncmd",
    0xFA0952: "getkey",
    0xFA0972: "popkey",
    0xFA0984: "gtkey0",
    0xFA098E: "gtkey1",
    0xFA0996: "gtkey2",
    0xFA09A6: "savtst",
    0xFA09AA: "endlin",
    0xFA09C2: "endln1",
    0xFA09D2: "endln2",
    0xFA09EE: "endln3",
    0xFA09FC: "startcd",
    0xFA0A12: "strcd1",
    0xFA0A1C: "start0",
    0xFA0A22: "nxttst",
    0xFA0A30: "nxttst2",
    0xFA0A42: "gotcmd",
    0xFA0A5E: "gotcmd1",
    0xFA0A62: "gotcmd2",
    0xFA0A76: "rettst",
    0xFA0A82: "rettst1",
    0xFA0A96: "wtmsg",
    0xFA0A9A: "wtmsg0",
    0xFA0AA2: "inctst",
    0xFA0AB8: "nxtpas",
    0xFA0AD2: "alldone",
    0xFA0ADE: "alldn1",
    0xFA0AE8: "alldn2",
    0xFA0AEC: "qtest",
    0xFA0B04: "ztest",
    0xFA0B1A: "tst_mult",
    0xFA0B34: "qcycle",
    0xFA0B38: "nextq",
    0xFA0B4E: "nxtq",
    0xFA0B58: "gotq",
    0xFA0B7C: "gotq1",
    0xFA0B9E: "qcomp",
    0xFA0BDA: "allq",
    0xFA0BDE: "qdsp",
    0xFA0BE2: "qdsp1",
    0xFA0BF0: "clr2lin",
    0xFA0C06: "chkesc",
    0xFA0C16: "pause",
    0xFA0C42: "tstcont",
    0xFA0C48: "dspcycl",
    0xFA0C7C: "dspcyc1",
    0xFA0C88: "chkred",
    0xFA0C96: "getbuf",
    0xFA0C9A: "getbf0",
    0xFA0D04: "getbf2",
    0xFA0D0A: "getbf3",
    0xFA0D24: "getbf4",
    0xFA0D28: "getbf6",
    0xFA0D44: "getbf7",
    0xFA0D46: "w_r_mem",
    0xFA0D4E: "date",
    0xFA0D74: "dateX",
    0xFA0D76: "jmpd4",
    0xFA0D7C: "togsel",
    0xFA0DAA: "clrsel",
    0xFA0DC4: "setsel",
    0xFA0DDE: "mhelp",
    0xFA0DF0: "gb_ret",
    0xFA0DF4: "bpsrate",
    0xFA0E02: "bpsrate1",
    0xFA0E14: "bpsrate2",
    0xFA0E24: "bpsratex",
    0xFA0E26: "bpsrate3",
    0xFA0E44: "bpsfaster",
    0xFA0E50: "bpsset",
    0xFA0E5A: "cnvdec",
    0xFA0E5E: "div10",
    0xFA0E7E: "hexbcd2",
    0xFA0E8E: "ascdec",
    0xFA0E98: "ascdec2",
    0xFA0EAC: "ascdec1",
    0xFA0EAE: "ikbdptr",
    0xFA0EBC: "ikbdput",
    0xFA0EC4: "ikput0",
    0xFA0ED2: "ikput1",
    0xFA0EDA: "ikput3",
    0xFA0EE0: "ikput2",
    0xFA0EE6: "kbempty",
    0xFA0EF8: "constat",
    0xFA0F0C: "conrs",
    0xFA0F14: "rsstat",
    0xFA0F1E: "norsin",
    0xFA0F22: "conin",
    0xFA0F26: "cpoll",
    0xFA0F3E: "cpoll1",
    0xFA0F5E: "cwi1",
    0xFA0F6A: "cwi2",
    0xFA0F74: "cwi3",
    0xFA0F84: "cwi4",
    # data
    0xFAB130: "testl",
    0xFAB142: "qtbl",
    0xFAB14E: "ztbl",
    0xFAB156: "testad",
    0xFAB19E: "togselm",
    0xFAB1B1: "setselm",
    0xFAB1C1: "clrselm",
    0xFAB1D3: "stmbmsg",
    0xFAB1D4: "stmbmsg1",
    0xFAB1E5: "ttmbmsg",
    0xFAB1E6: "ttmbmsg1",
    0xFAB1F7: "hdrmsg",
    0xFAB23C: "datem",
    0xFAB24E: "myname",
    0xFAB25A: "bpsmsg",
    0xFAB273: "tosmsg",
    0xFAB27B: "kbrevm",
    0xFAB28B: "menumsg",
    0xFAB38D: "menumsg2",
    0xFAB446: "pasmsg",
    0xFAB44B: "falmsg",
    0xFAB45A: "qcomplt",
    0xFAB46C: "zcomplt",
    0xFAB47E: "keybdm",
    0xFAB4A8: "cyclem",
    0xFAB4B0: "stopm",
    0xFAB4E3: "fullbuf",
    0xFAB4FA: "help1",
}

BLOCKS = {
    0xFA0828: """screen0: arrive here from init (Falcon screen0).
Reset the keyboard (keybd keyres, $FA2CBA); if it fails with the kfail
bit (consol bit 0) set, print "Keyboard failed, connect RS232 terminal".""",
    0xFA084C: """menu0: disable mouse, pass/fail sound, keep the screen if it is red
(power-up error), otherwise fall into menu.""",
    0xFA085C: """menu: return point after every command (Falcon menu).
Clears keybuf/tstbuf/numbuf ($23D-$27C), clears the screen, blue
background, consol &= $C7, disables the mouse, stops sound.""",
    0xFA088A: """menu1: RS232 loopback check.  Flush the USART, send one byte, wait
41 x wait; if a byte came back the port has a loopback plug (or a
host echoing): consol bit 1 set = no console input from RS232.
Note: dsprs sends d1, not the CR loaded into d0 (also in the Falcon);
d1 still holds the IKBD command $12 here.""",
    0xFA08B6: """menu2: title and configuration.  Rev 1.5 prints hdrmsg; Rev 1.6
prints the new banner in bch2016 ($FAEDA0, "Rev. 1.6 ... Parts (c) 2016,
Black Cat Hardware").  ST RAM size = topram >> 20 printed with
$FA4858 (0-19 only).""",
    0xFA08E2: """TT RAM size = ($208 - $01000000) >> 20.  Rev 1.5 prints it with
$FA4858 (correct for 0-19 MB only) and " Mbytes TT RAM.".  Rev 1.6
replaces this with a call to $FA82A2 (bch2016), which prints any size
in decimal followed by "MBytes TT RAM." (and the 1.6 strings say
"MBytes" instead of "Mbytes").""",
    0xFA0952: """getkey: read a command line (getbuf) and split it (Falcon getkey).
Trailing digits -> numbuf (reversed); valid test letters -> tstbuf in
reverse order; anything else is dropped.""",
    0xFA09AA: """endlin: cycle count: none = 1, else decimal (0 = endless, really
2^32).  consol bit 5 = more than one cycle, bit 4 = more than one test,
autotst = $FF if any of bits 3-5 is set.""",
    0xFA0A1C: """start0: run the tests in tstbuf from the last entry down (= the
order typed), for each: clear screen on the first one (two lines are
kept for messages, scrtop = 2), else clear those lines; call the test.""",
    0xFA0A76: """rettst: pass/fail check after a test: if colour 0 is not red, set
it to $020 (green).  Between tests wait 301 x wait.""",
    0xFA0AB8: """nxtpas: one cycle done: show "Cycle: n", decrement togo, repeat
with a pass/fail sound, or finish.""",
    0xFA0AD2: """alldone: if consol bit 7 (autoky) was not set: sound, then wait for
SPACE before going back to the menu.""",
    0xFA0AEC: """qtest: Q = automatic long sequence R O L T F I V M D P S J.""",
    0xFA0B04: """ztest: Z = automatic internal sequence R O L T F I V.""",
    0xFA0B1A: """tst_mult: run the sequence in tst_tbl (tst_len tests), togo times
(Falcon tst_mult without the production-test code).  After each test:
green + "Pass" if not red, ESC check, 301 x wait, clear message lines.
At the end prints tst_msg; if other letters were typed too, carries on
with them (inctst).""",
    0xFA0BDE: """qdsp: wait 301 x wait, then clear the two message lines.""",
    0xFA0BF0: """clr2lin: save cursor, home, overwrite 145 characters with blanks
(lines 0 and most of 1, keeping the cycle count), restore cursor.""",
    0xFA0C06: """chkesc: drain pending keys; if one was ESC fall into pause.
out: Z set = continue, Z clear = quit.""",
    0xFA0C16: """pause: "Stopped. Press RET to continue, other key to quit.", wait
for a key, erase the line.  out: Z set if RETURN.""",
    0xFA0C48: """dspcycl: print "Cycle: " + 6-digit BCD cycle count at column 65,
line 1, then add 1 to the BCD count (3-byte ABCD chain via templ).""",
    0xFA0C88: """chkred: Z set if palette colour 0 (masked $777) is $500 = red, i.e.
some test has failed.  This colour is THE pass/fail flag.""",
    0xFA0C96: """getbuf: read keys into keybuf ($23D, 32 chars) until RETURN.
Immediate keys: ESC (stored), HELP scancode $62 / ?, E, B, $, ~, !,
@, #.  BS deletes.  After RETURN from the keyboard it waits for the
RETURN ($9C) or ENTER ($F2) break code (brkcod).
out: a4 -> end of input, d0 = 0 if empty, full, or an immediate key.""",
    0xFA0D46: """w_r_mem: E key - examine/modify memory (wr module).""",
    0xFA0D4E: """date: $ key - show the version date "OCT 18, 1991"; a following ~
shows " by T.F.".""",
    0xFA0D76: """jmpd4: ~ key at the command prompt: MOVEM.L D4,-(SP) / RTS jumps to
the address in d4, which getbuf does not set.  Purpose unknown (debug
hook?); in practice it jumps to whatever d4 holds.""",
    0xFA0D7C: """togsel: ! key - toggle PSG port A bit 7 (the SCC channel A LAN /
RS-232 select line), print " toggle select bit", wait for a key.
@ = clear the bit (scc $FA7CE0), # = set it (scc $FA7CC6).""",
    0xFA0DDE: """mhelp: HELP or ? - help screen, wait for a key.""",
    0xFA0DF4: """bpsrate: B key - set the RS232 (MFP USART) rate.  Shows the rate
(serial module), up arrow = faster (timer D data / 2, 1 wraps to
64), down arrow = slower (x 2, 64 wraps to 1), RETURN/SPACE = done.
Each change reprograms the USART at once (rsinit).""",
    0xFA0E5A: """cnvdec: d0.w binary -> d1.l BCD (Falcon cnvdec).""",
    0xFA0E8E: """ascdec: ASCII decimal digits (a0 = least significant .. a3) -> d2.""",
    0xFA0EAE: """ikbdptr: a0 = kbufrec ($466), a1 = keyboard ACIA ($FFFFFC00).""",
    0xFA0EBC: """ikbdput: send d1 to the IKBD.  Polls ACIA status bit 1 (TDRE).
The Falcon source says "moveq #200,d7"; MOVEQ sign-extends it to -56
and SUBQ.W counts from $FFC8, so the time-out is 65480 polls.
out: Z set = sent, Z clear = time-out.""",
    0xFA0EE6: """kbempty: empty the keyboard buffer, read the USART data register.""",
    0xFA0EF8: """constat: d0 = -1 if a key is buffered, else falls into conrs.""",
    0xFA0F0C: """conrs/rsstat: RS232 input waiting?  Not checked when consol bit 1
(loopback) is set.  rsstat polls MFP RSR bit 7 (buffer full).
out: d0 = $7F if a byte is waiting, else 0.""",
    0xFA0F22: """conin: wait for a key from the keyboard buffer or the MFP USART.
out: d0.b = ASCII (a-z folded to A-Z), d1.b = scancode (0 from RS232).""",
    0xFAB130: """testl: test letters; index = entry in testad (18 entries).""",
    0xFAB142: """qtbl / ztbl: letter sequences for Q (12) and Z (7).""",
    0xFAB156: """testad: test entry points, parallel to testl.""",
    0xFAB1F7: """hdrmsg: Rev 1.5 banner.  In Rev 1.6 the text is zeroed and menu2
points at the bch2016 banner instead.""",
}

COMMENTS = {
    0xFA0828: "driva = 0",
    0xFA082C: "drivb = 0",
    0xFA0830: "consol = 0",
    0xFA0834: "keyboard reset test (keybd)",
    0xFA083A: "kfail: keyboard unusable",
    0xFA084C: "IKBD $12: disable mouse",
    0xFA0852: "pass/fail sound (audio)",
    0xFA0856: "red screen from power-up?",
    0xFA0858: "keep it",
    0xFA085C: "clear keybuf, tstbuf, numbuf",
    0xFA086C: "kbempty",
    0xFA0870: "clear screen",
    0xFA0874: "background $003",
    0xFA087A: "clear test-mode flags (bits 3-5)",
    0xFA0880: "IKBD $12: disable mouse",
    0xFA0886: "sound off (audio)",
    0xFA088A: "assume no loopback",
    0xFA0890: "flush MFP USART receiver",
    0xFA0898: "dsprs: sends d1 (not this CR)",
    0xFA089C: "41 x wait for the echo",
    0xFA08A6: "rsstat: byte received?",
    0xFA08AC: "read it",
    0xFA08B0: "loopback: no RS232 console input",
    0xFA08B6: "banner (1.5 hdrmsg / 1.6 bch2016)",
    0xFA08C4: "topram",
    0xFA08CA: "bytes -> MB",
    0xFA08CC: "decimal, correct for 0-19 only",
    0xFA08E2: "TT RAM end",
    0xFA08E6: "minus TT RAM base",
    0xFA08EC: "1.5: bytes -> MB | 1.6: call bch2016 printer",
    0xFA08FE: "kbrev negative: no keyboard revision",
    0xFA090E: "keyboard revision",
    0xFA0912: "to BCD",
    0xFA0916: "print the low digit",
    0xFA0928: "TOS version (rom module)",
    0xFA0944: "kfail: keyboard dead",
    0xFA094C: "IKBD $1A: disable joysticks",
    0xFA0956: "empty or immediate command",
    0xFA095C: "cycle = 1 (BCD)",
    0xFA0964: "savscr: clear screen at first test",
    0xFA096A: "tstbuf",
    0xFA096E: "numbuf",
    0xFA09B0: "no digits typed",
    0xFA09B8: "togo = 1",
    0xFA09CA: "digits -> binary",
    0xFA09CE: "togo",
    0xFA09D2: "mltpas",
    0xFA09D8: "mlttst",
    0xFA09EE: "only one test letter?",
    0xFA09FC: "autotst = 0",
    0xFA0A0C: "autotst = $FF",
    0xFA0A18: "tstbufl -> first test",
    0xFA0A3C: "not a test letter (cannot happen)",
    0xFA0A4E: "scrtop = 2",
    0xFA0A68: "testad",
    0xFA0A74: "run the test",
    0xFA0A7C: "green: passed",
    0xFA0A96: "301 x wait between tests",
    0xFA0AA2: "next test in tstbuf",
    0xFA0ABC: "togo - 1",
    0xFA0ACA: "pass/fail sound",
    0xFA0AD2: "autoky: no wait for SPACE",
    0xFA0ADA: "pass/fail sound",
    0xFA0AE2: "wait for SPACE",
    0xFA0AF4: "12 tests",
    0xFA0B0C: "7 tests",
    0xFA0B1A: "autotst = $FF",
    0xFA0B20: "qztest: tests must not wait for keys",
    0xFA0B2E: "scrtop = 2",
    0xFA0B34: "alltst = 0",
    0xFA0B64: "run the test",
    0xFA0B6C: "green: passed",
    0xFA0B78: "print \"Pass\"",
    0xFA0B84: "301 x wait, clear message lines",
    0xFA0B88: "autoky",
    0xFA0B8E: "alltst + 1",
    0xFA0BA2: "\"Q/Z Tests Completed\"",
    0xFA0BA6: "other letters typed too?",
    0xFA0BB4: "togo - 1",
    0xFA0BCA: "green: passed",
    0xFA0BDE: "301 x wait",
    0xFA0BF8: "145 blanks",
    0xFA0C10: "ESC?",
    0xFA0C26: "cursor row",
    0xFA0C2C: "column 0",
    0xFA0C30: "erase to end of line",
    0xFA0C36: "RETURN = continue",
    0xFA0C4C: "column 65",
    0xFA0C4E: "line 1",
    0xFA0C5E: "cycle (BCD)",
    0xFA0C62: "6 hex digits = 6 BCD digits",
    0xFA0C6A: "templ = 1",
    0xFA0C7C: "cycle += 1 in BCD",
    0xFA0C88: "colour 0",
    0xFA0C90: "red?",
    0xFA0CA6: "HELP key scancode",
    0xFA0CAE: "'?'",
    0xFA0CB6: "'E'",
    0xFA0CBE: "'B'",
    0xFA0CC6: "'$'",
    0xFA0CCE: "'~'",
    0xFA0CD6: "'!'",
    0xFA0CDE: "'@'",
    0xFA0CE6: "'#'",
    0xFA0CEE: "backspace",
    0xFA0CFC: "erase character on screen",
    0xFA0D04: "RETURN",
    0xFA0D0E: "echo",
    0xFA0D12: "keybuf + 31",
    0xFA0D30: "from RS232: no break code to wait for",
    0xFA0D34: "RETURN break code",
    0xFA0D3C: "ENTER break code",
    0xFA0D60: "'~' shows the author",
    0xFA0D76: "push d4 ...",
    0xFA0D7A: "... and \"return\" to it",
    0xFA0D7C: "PSG reg 14 (port A)",
    0xFA0D82: "read port A",
    0xFA0D86: "toggle bit 7",
    0xFA0D8A: "PSG reg 14",
    0xFA0D90: "write port A",
    0xFA0DAA: "clear port A bit 7 (scc module)",
    0xFA0DC4: "set port A bit 7 (scc module)",
    0xFA0E04: "line 1",
    0xFA0E0C: "rsrate",
    0xFA0E10: "print the baud rate (serial module)",
    0xFA0E2A: "up arrow scancode",
    0xFA0E30: "down arrow scancode",
    0xFA0E36: "slower",
    0xFA0E38: "past 300 bps?",
    0xFA0E3E: "wrap to 19200 bps",
    0xFA0E44: "faster",
    0xFA0E4C: "wrap to 300 bps",
    0xFA0E50: "rsrate",
    0xFA0E54: "reprogram the MFP USART",
    0xFA0EB4: "keyboard ACIA",
    0xFA0EC2: "MOVEQ #200 sign-extends: 65480 polls",
    0xFA0EC4: "ACIA status bit 1: TX data register empty",
    0xFA0ED2: "ACIA data",
    0xFA0EE8: "kibufhead = 0",
    0xFA0EEC: "kibuftail = 0",
    0xFA0EF0: "read MFP USART data",
    0xFA0EFC: "kibufhead",
    0xFA0F00: "kibuftail",
    0xFA0F0C: "loopback: ignore RS232",
    0xFA0F14: "MFP RSR bit 7: receive buffer full",
    0xFA0F36: "MFP USART data",
    0xFA0F46: "mask interrupts",
    0xFA0F6E: "ASCII",
    0xFA0F72: "scancode",
    0xFA0F80: "to upper case",
}

VARS = {
    0x0216: ("togo", "l", "cycles still to run (0 = endless)"),
    0x0222: ("tstbufl", "l", "-> first test (last entry) in tstbuf"),
    0x0226: ("tstptr", "l", "-> current test in tstbuf"),
    0x022A: ("tst_tbl", "l", "-> Q/Z letter sequence"),
    0x022E: ("tst_msg", "l", "-> Q/Z completion message"),
    0x023D: ("keybuf", "b", "32-char command line (menu and wr)"),
    0x025D: ("tstbuf", "b", "16 test letters, reversed"),
    0x027D: ("tst_len", "b", "number of tests in tst_tbl"),
    0x0289: ("alltst", "b", "index into tst_tbl"),
}

SHARED_VARS = {
    0x021A: ("cycle", "l", "cycle count, BCD"),
    0x021E: ("templ", "l", "temporary long"),
    0x026D: ("numbuf", "b", "16 digits of the cycle count"),
    0x027E: ("driva", "b", "floppy A status"),
    0x027F: ("drivb", "b", "floppy B status"),
    0x0281: ("kbrev", "b", "keyboard revision, negative = unknown"),
    0x0290: ("brkcod", "b", "last key break code"),
    0x0291: ("autotst", "b", "$FF: more than one test/cycle"),
    0x0299: ("consol", "b", "b0 kfail b1 rsinp b3 qztest b4 mlttst "
                            "b5 mltpas b6 savscr b7 autoky"),
    0x02A4: ("scrtop", "w", "first line that scrolls"),
    0x02CC: ("v_cur_cy", "w", "cursor row"),
}

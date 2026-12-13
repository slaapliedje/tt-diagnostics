# Notes for module "vme" (V: VME bus tests), group F.
# Text $FA7DAC-$FA82A2, data $FADFBE-$FAE19A.  The interrupt handler table
# (xyvectb) and the expected-count table (xyexpcnt) sit at the end of the
# scc module's data ($FADF7E, $FADF9E); they are named in scc.py.
#
# Xycom card register map used here (VME A16, odd bytes, see vme.md):
#   chip 1: $FEFF0009 ch B ctrl, $FEFF000B ch B data,
#           $FEFF000D ch A ctrl, $FEFF000F ch A data
#   chip 2: $FEFF0001 ch B ctrl?, $FEFF0005 ch A ctrl? (data at +2, unused)
# The A/B assignment of chip 1 follows from the interrupt handlers: the
# Z8530 vector status 000..011 (channel B sources) handlers touch $09/$0B,
# 100..111 (channel A) touch $0D/$0F.

MODULE_DOC = {"vme": """
V: VME bus tests.  Two mutually exclusive tests, chosen by the flag that
init leaves in $238 (set when a word write to VME A24 $7F0000 at $FA0308
did not bus-error):

1. $238 <> 0: "VME RAM test".  Word pattern test ($AAAA/$5555 then
   $5555/$AAAA) of VME A24 $7F0000-$8EFFFF (CPU $FE7F0000-$FE8EFFFF)
   with the ram module's SFA1BB8; errors logged at $538-$5FF, printed
   by SFA1DE6 as "R1 RAM address=...".
2. $238 = 0: Xycom SCC card test.  Probe A16 $000D (bus error -> "No VME
   board found in system"), hardware-reset two Z8530s, program all four
   channels, put chip 1 channel A in local loopback at the card's own
   baud rate, vector base $C0 with status-low vector modification,
   enable SCU VME IRQ6, send $2000 bytes polled, count the vectored
   level-6 interrupts per vector, and expect exactly $2000 channel A
   receive interrupts and no others.

The strings "To complete this test ... Install the other VME test PCB"
($FAE098) and "This ends the VME tests" ($FAE132) are never referenced
(not in 1.4 either): the two-board procedure they describe is done by
hand.  No Falcon equivalent exists (the Falcon has no VME); only its
VAR.S keeps the variable block oldvecs/oldpsw/oldVIM/nPassNo/icnt0-7.
See docs/modules/vme.md for the complete VME access table.
"""}

NAMES = {
    0xFA7DAC: "vmetst",
    0xFA7E12: "vmeramr",
    0xFA7E1C: "xyctst",
    0xFA7E2E: "xycnobd",
    0xFA7E4A: "xycfound",
    0xFA7EAA: "xyini1",
    0xFA7EC0: "xyini2",
    0xFA7ED6: "xyini3",
    0xFA7EEC: "xyini4",
    0xFA7F04: "xysetvec",
    0xFA808E: "xyclrcnt",
    0xFA8098: "xytxloop",
    0xFA80BE: "xychkcnt",
    0xFA80CA: "xyfail",
    0xFA80D6: "xyprtcnt",
    0xFA80FE: "xypass",
    0xFA810C: "xyclean",
    0xFA81B4: "xyrstvec",
    0xFA81C2: "xytxb",
    0xFA81D2: "xystb",
    0xFA81E2: "xyspb",
    0xFA81E8: "xyrxb",
    0xFA81EC: "xyrxbf",
    0xFA820A: "xyrxbd",
    0xFA8214: "xytxa",
    0xFA8222: "xysta",
    0xFA8230: "xyspa",
    0xFA8236: "xyrxa",
    0xFA823A: "xyrxaf",
    0xFA8258: "xyrxad",
    0xFA8260: "xyidn",
    0xFA826A: "vhexl",
    0xFA8274: "vhexw",
    0xFA827E: "vhexb",
    0xFA8288: "vhexn",
    0xFA829A: "vhexout",
    # data
    0xFADFBE: "xycmsg",
    0xFADFF2: "xyinim",
    0xFAE008: "xyvecm",
    0xFAE029: "xylpbm",
    0xFAE042: "xyvecsm",
    0xFAE05E: "xyl6m",
    0xFAE07F: "xypassm",
    0xFAE088: "vmerammsg",
    0xFAE098: "vmeswapm",
    0xFAE132: "vmeendm",
    0xFAE152: "novmemsg",
    0xFAE171: "xyinitab",
}

BLOCKS = {
    0xFA7DAC: """vmetst: V - VME bus test (menu entry, also in the auto sequences)
in : $238 = VME RAM flag from init ($FA030A: low byte of $FA5E if the
     word write to A24 $7F0000 did not bus-error, else 0)
out: -  (PASS/FAIL printed; failure turns the background red)
If VME RAM was found, test it; otherwise run the Xycom SCC card test.
VME RAM test: A24 $7F0000-$8EFFFF (1 MB) with the ram module's word
pattern test SFA1BB8 (d7=1: $AAAA/$5555, then $5555/$AAAA, D16 word
cycles only).  Errors (max 20, 10 bytes each) are logged downwards from
$600 to $538 and printed by SFA1DE6.  No bus-error handler of its own:
a fault here goes to whatever busvec holds (normally LFA0F8A).
Fail if any word reads back different ($4a6 bit 0 set by SFA1DCC).""",
    0xFA7E12: """vmeramr: print PASS or "Fail at cycle:" and drop to IPL 4.""",
    0xFA7E1C: """xyctst: Xycom SCC card test (no VME RAM board present)
Probe: byte read of A16 $000D (CPU $FEFF000D) with busvec -> xycnobd.
NOTE: busvec is NOT restored on the success path, so for the rest of
this test (and afterwards) any bus error lands in xycnobd, which
reloads sp from a6 (still the sp of vmetst's entry) and returns to the
menu with "No VME board found in system".""",
    0xFA7E2E: """xycnobd: bus error on the VME probe (or any later VME access)
Restores sp and busvec, prints "No VME board found", red, returns.""",
    0xFA7E4A: """xycfound: card answered.  Reset both Z8530s: a dummy read of the
control port first (re-syncs the WR0 pointer), then WR9=$C0 (force
hardware reset) on $0D (chip 1) and on $05 (chip 2).""",
    0xFA7E9A: """Write the 40-byte xyinitab to each of the four control ports:
$0D (chip 1 ch A), $09 (chip 1 ch B), $05 and $01 (chip 2).  The
writes are back to back (no recovery NOPs).""",
    0xFA7EF2: """Save vectors $C0,$C2..$CE ($300,$308..$338) in oldvecs and install
xyvectb: one handler per Z8530 status-low vector (base $C0 | V3-V1).""",
    0xFA7F12: """Chip 1 channel A ($0D): local loopback at BRG rate.
WR14=$02 BRG off, src PCLK; WR3=$C0 Rx off; WR5=$E2 Tx off DTR RTS;
WR14=$12 local loopback; WR14=$13 + BRG on; WR3=$C1 Rx on 8 bit;
WR5=$EA Tx on 8 bit DTR RTS.  Two NOPs follow every write.""",
    0xFA7FC4: """Interrupts: WR2=$C0 vector base, WR1=$10 Rx int on all characters
or special condition (no Tx, no ext/status), WR15=$B8 (break, CTS,
sync, DCD ext/status sources; inert because WR1 bit 0 = 0),
WR9=$09 MIE + VIS (status low: vector bits 3-1 = source).""",
    0xFA802E: """Print "interrupt vector set to 0x" + RR2 read via channel A ($0D).
Channel A RR2 returns WR2 unmodified, so a working card shows C0.
The value is only displayed, never checked.""",
    0xFA804E: """Enable VME IRQ6 at the SCU: save svmeim in oldVIM, set bit 6
(init already wrote $40 there, so normally no change), save SR in
oldpsw and drop to IPL 1.  sim ($14: levels 2 and 4) is untouched,
so HBL (level 2) and VBL (level 4) interrupts keep firing too.
"Pass: 0x" prints nPassNo, which is cleared and never incremented.""",
    0xFA8086: """Clear the eight interrupt counters icnt0-icnt7.""",
    0xFA8094: """Send $2000 bytes on chip 1 channel A: wait for RR0 bit 2 (Tx buffer
empty) - NO TIMEOUT, a card that never shows TBE hangs here - then
write the low byte of d3 ($FF,$FE..$00, 32 times) to the A data port.
Each looped-back byte raises one level-6 vectored interrupt with
vector $CC -> xyrxa -> icnt6.""",
    0xFA80AC: """Short delay (SFA0810: 1000 x subq/bne) for the last bytes to arrive,
then compare icnt0-icnt7 with xyexpcnt: all 0 except icnt6 = $2000.
Timing: the last one or two characters are still being shifted when
the loop ends; the delay must cover them (see vme.md section 5).""",
    0xFA80CA: """xyfail: print the 8 counters as 8-digit hex, red, "Fail at cycle:".""",
    0xFA80FE: """xypass: print "Pass".""",
    0xFA810C: """xyclean: channel A WR9=0 (MIE off), WR1=0, WR15=0, WR14=$12, $02,
$03 (loopback off, BRG on); restore svmeim, SR and vectors $C0-$CE.""",
    0xFA81C2: """Xycom Z8530 interrupt handlers, installed at vectors $C0-$CE.
Each counts its source in icntN and clears the cause; all end at xyidn
which sends Reset Highest IUS to chip 1.  Only xyrxa should run.
xytxb: vector $C0, ch B Tx buffer empty -> icnt0, reset Tx int pending.""",
    0xFA81D2: """xystb: vector $C2, ch B external/status -> icnt1, reset ext/status.""",
    0xFA81E2: """xyspb: vector $C6, ch B special receive condition -> icnt3.""",
    0xFA81E8: """xyrxb: vector $C4, ch B receive character available -> icnt2.
Common B part: read RR1, error-reset if parity/overrun/framing, then a
dummy read of the B data port.""",
    0xFA8214: """xytxa: vector $C8, ch A Tx buffer empty -> icnt4.""",
    0xFA8222: """xysta: vector $CA, ch A external/status -> icnt5.""",
    0xFA8230: """xyspa: vector $CE, ch A special receive condition -> icnt7.""",
    0xFA8236: """xyrxa: vector $CC, ch A receive character available -> icnt6.
This is the only interrupt the test expects ($2000 of them).""",
    0xFA8260: """xyidn: WR0=$38 Reset Highest IUS (chip 1, via channel A), rte.""",
    0xFA826A: """vhexl/vhexw/vhexb/vhexn: print d5 as 8/4/2/1 hex digits
in : d5 = value     uses SFA49D2 (print char in d1)""",
    0xFAE098: """Unreferenced (also unreferenced in Rev 1.4): operator instructions
for the two-board procedure, and the closing message.""",
    0xFAE171: """xyinitab: (register, value) pairs written to every Xycom control port.
4,$44 x16 clock 1 stop no parity | 3,$C0 Rx 8 bit off
5,$E2 DTR, Tx 8 bit off, RTS     | 1,$44 W/REQ=request, parity special
6,0 / 7,0 sync chars             | 9,0 no MIE | 10,0 NRZ
11,$56 Rx+Tx clock = BRG, TRxC = BRG output
12,4 / 13,0 BRG time constant 4  | 14,2 BRG src PCLK | 14,3 BRG on
3,$C1 Rx on | 5,$EA Tx on DTR RTS | 15,0 | 0,$10 0,$10 reset ext/status
9,0 | 1,0 no interrupts.  The 41st byte (0) is alignment padding.""",
}

COMMENTS = {
    0xFA7DAC: "VME RAM flag from init",
    0xFA7DB4: "\"VME RAM test\"",
    0xFA7DBA: "clear screen, print test title",
    0xFA7DBE: "VBL handler: blink '*' every 30 VBLs",
    0xFA7DC8: "VBL countdown",
    0xFA7DD2: "IPL 2: VBL (level 4) allowed",
    0xFA7DD6: "start: VME A24 $7F0000",
    0xFA7DDC: "end (excl.): VME A24 $8F0000, 1 MB",
    0xFA7DE2: "clear error flags",
    0xFA7DE6: "error log low limit",
    0xFA7DEC: "error log pointer (grows down from $600)",
    0xFA7DF2: "word pattern test, d7=1 'R1'",
    0xFA7DF6: "print logged errors",
    0xFA7E00: "any miscompare?",
    0xFA7E06: "red background",
    0xFA7E16: "back to IPL 4",
    0xFA7E1C: "sp to restore after a bus error",
    0xFA7E1E: "bus error -> no board",
    0xFA7E26: "PROBE: A16 $000D byte read (chip1 A RR0)",
    0xFA7E30: "restore default bus-error handler",
    0xFA7E38: "\"No VME board found in system\"",
    0xFA7E42: "red background",
    0xFA7E4A: "\"Generate VMEbus Interrupts ...\"",
    0xFA7E54: "chip 1: dummy read, resyncs WR0 pointer",
    0xFA7E5E: "chip 1 WR0: point to WR9",
    0xFA7E6A: "chip 1 WR9=$C0: force hardware reset",
    0xFA7E72: "chip 2: dummy read of A16 $0005",
    0xFA7E7C: "chip 2 WR0: point to WR9",
    0xFA7E88: "chip 2 WR9=$C0: force hardware reset",
    0xFA7E90: "\" initializing 8530s\"",
    0xFA7EA0: "chip 1 ch A control",
    0xFA7EA6: "40 bytes = 20 register writes",
    0xFA7EAA: "A16 byte write",
    0xFA7EB6: "chip 1 ch B control",
    0xFA7EC0: "A16 byte write",
    0xFA7ECC: "chip 2 control (ch A?)",
    0xFA7ED6: "A16 byte write",
    0xFA7EE2: "chip 2 control (ch B?)",
    0xFA7EEC: "A16 byte write",
    0xFA7EF2: "8 vectors",
    0xFA7EF6: "save area",
    0xFA7EFA: "Xycom handler table",
    0xFA7F00: "vector $C0",
    0xFA7F04: "save old vector",
    0xFA7F06: "install handler",
    0xFA7F08: "next even vector (status in bits 3-1)",
    0xFA7F12: "\" interrupt vectors established\"",
    0xFA7F1C: "ch A: WR14",
    0xFA7F28: "= $02 BRG source PCLK, BRG off",
    0xFA7F34: "WR3",
    0xFA7F40: "= $C0 Rx 8 bit, Rx off",
    0xFA7F4C: "WR5",
    0xFA7F58: "= $E2 DTR, Tx 8 bit, RTS, Tx off",
    0xFA7F64: "WR14",
    0xFA7F70: "= $12 local loopback, PCLK",
    0xFA7F7C: "WR14",
    0xFA7F88: "= $13 local loopback, PCLK, BRG on",
    0xFA7F94: "WR3",
    0xFA7FA0: "= $C1 Rx 8 bit, Rx on",
    0xFA7FAC: "WR5",
    0xFA7FB8: "= $EA DTR, Tx 8 bit, Tx on, RTS",
    0xFA7FC4: "\" 8530 in loopback mode\"",
    0xFA7FCE: "ch A: WR2 (vector, shared by both channels)",
    0xFA7FDA: "= $C0 vector base",
    0xFA7FE6: "WR1",
    0xFA7FF2: "= $10 Rx int on all chars/special only",
    0xFA7FFE: "WR15",
    0xFA800A: "= $B8 ext/status sources (not enabled)",
    0xFA8016: "WR9",
    0xFA8022: "= $09 MIE + VIS, status low",
    0xFA802E: "\" interrupt vector set to 0x\"",
    0xFA8038: "point to RR2",
    0xFA8040: "read RR2 ch A: unmodified vector ($C0)",
    0xFA8046: "print 2 hex digits (not checked)",
    0xFA804E: "\" enable level 6 VME interrupts\"",
    0xFA8058: "save SCU VME interrupt mask",
    0xFA805E: "SCU: enable VME IRQ6 (1 = enabled)",
    0xFA8064: "save SR",
    0xFA8068: "IPL 1: accept levels 2-7",
    0xFA806C: "pass counter, never incremented",
    0xFA8074: "\"Pass: 0x\"",
    0xFA8082: "always prints 00000000",
    0xFA8094: "$2000 characters",
    0xFA8098: "ch A RR0 bit 2: Tx buffer empty? (no t-o)",
    0xFA80A2: "ch A data: send low byte of count",
    0xFA80AC: "~1000-iteration delay for the tail",
    0xFA80B8: "expected counts",
    0xFA80C0: "count matches?",
    0xFA80DC: "space",
    0xFA80EC: "red background",
    0xFA80F2: "\"Fail at cycle:\"",
    0xFA8102: "\"Pass\"",
    0xFA810C: "ch A: WR9",
    0xFA8118: "= 0 interrupts off (MIE clear)",
    0xFA8124: "WR1",
    0xFA8130: "= 0",
    0xFA813C: "WR15",
    0xFA8148: "= 0",
    0xFA8154: "WR14",
    0xFA8160: "= $12",
    0xFA816C: "WR14",
    0xFA8178: "= $02 loopback off",
    0xFA8184: "WR14",
    0xFA8190: "= $03 BRG on",
    0xFA819C: "restore SCU VME interrupt mask",
    0xFA81A2: "restore SR",
    0xFA81AA: "saved vectors",
    0xFA81B0: "vector $C0",
    0xFA81B4: "restore",
    0xFA81C2: "count ch B Tx empty",
    0xFA81C6: "ch B WR0=$28: reset Tx int pending",
    0xFA81D2: "count ch B ext/status",
    0xFA81D6: "ch B WR0=$10: reset ext/status ints",
    0xFA81E2: "count ch B special receive",
    0xFA81E8: "count ch B receive",
    0xFA81EE: "ch B: point to RR1",
    0xFA81F6: "read RR1",
    0xFA81FC: "framing, overrun, parity",
    0xFA8202: "ch B WR0=$30: error reset",
    0xFA820A: "ch B data: read and discard",
    0xFA8214: "count ch A Tx empty",
    0xFA8218: "ch A WR0=$28: reset Tx int pending",
    0xFA8222: "count ch A ext/status",
    0xFA8226: "ch A WR0=$10: reset ext/status ints",
    0xFA8230: "count ch A special receive",
    0xFA8236: "count ch A receive (expected)",
    0xFA823C: "ch A: point to RR1",
    0xFA8244: "read RR1",
    0xFA824A: "framing, overrun, parity",
    0xFA8250: "ch A WR0=$30: error reset",
    0xFA8258: "ch A data: read and discard",
    0xFA8260: "WR0=$38: reset highest IUS",
    0xFA8288: "low nibble",
    0xFA8290: "above '9'?",
    0xFA8296: "-> 'A'..'F'",
    0xFA829C: "print char",
}

VARS = {
    0x0830: ("oldvecs", "l", "8 saved vectors $C0..$CE (Atari VAR.S name)"),
    0x0850: ("oldpsw", "w", "SR saved by the Xycom test"),
    0x0852: ("oldVIM", "b", "saved SCU VME interrupt mask (svmeim)"),
    0x0854: ("nPassNo", "l", "Xycom pass number (cleared, never counted)"),
    0x0858: ("icnt0", "l", "Xycom ints: ch B Tx empty (vector $C0)"),
    0x085C: ("icnt1", "l", "Xycom ints: ch B ext/status ($C2)"),
    0x0860: ("icnt2", "l", "Xycom ints: ch B Rx char ($C4)"),
    0x0864: ("icnt3", "l", "Xycom ints: ch B special Rx ($C6)"),
    0x0868: ("icnt4", "l", "Xycom ints: ch A Tx empty ($C8)"),
    0x086C: ("icnt5", "l", "Xycom ints: ch A ext/status ($CA)"),
    0x0870: ("icnt6", "l", "Xycom ints: ch A Rx char ($CC), expect $2000"),
    0x0874: ("icnt7", "l", "Xycom ints: ch A special Rx ($CE)"),
}

SHARED_VARS = {
    0x0238: ("vmeramf", "b", "VME RAM found: $5E if word write to A24 "
             "$7F0000 did not bus-error, else 0 (init, vme)"),
    0x04F6: ("blinkcnt", "w", "VBL countdown for the '*' blinker (ram, vme)"),
    0x04F8: ("blinkst", "b", "'*' blinker state (ram, vme)"),
    0x04A6: ("erflg0", "b", "test error flags (many modules; Falcon name)"),
}

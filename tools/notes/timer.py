# tools/notes/timer.py - T: MFP timers, video sync, video counter, bus timing
# Falcon equivalent: TIMER.S ("FROM TIMER.TT").  Names follow TIMER.S.

MODULE_DOC = {"timer": """
T: MFP timers, Glue video timing, Memory Controller, bus timing, ROM wait
states.  Entered from the menu ('T', table $FAB156), from the cartridge
jump table ($FA002A) and from the power-up sequence ($FA0432).
Falcon equivalent: TIMER.S timtst ("FROM TIMER.TT"); T0-T6 are the same
code.  The TT adds a ROM read-time / wait-state test (not in Falcon).

Order:
 T0  MFP timers A, B, C, D: each at /200, data 4 (325.5 us), must
     interrupt within the timdel dbra loop, and the ISR must see its own
     in-service bit set (software end-of-interrupt mode).
 T1  vertical sync: level-4 VBL autovector clears lcount.  10 passes.
 T2  horizontal sync: level-2 HBL autovector clears intflg (IPL 0).
 T3  display enable: MFP timer B event count (TBI = DE) interrupts.
     NOTE: the T1-T3 time-outs never fire on the TT (timer A interrupt
     is disabled); a missing VBL/HBL/DE hangs the test.
 T4  video address counter: for screen bases $2000..$400000 below the top
     of ST RAM, the counter $FF8205/7/9 read after every 2nd DE edge must
     lie within the current 2-line window.
 T5  PSG write executed from RAM must not bus-error.
 T6  FDC (1772) status read executed from RAM must not bus-error.
 ROM read time: 512 KB of ROM at $E00000 summed with timer A ticking at
     24576 Hz; first with wait states on, then with bit 7 of the word at
     $FF8000 set ("wait states off").  Bit 7 must read back set, the four
     checksums must match, and the second count must be strictly smaller.
Error bits in erflg0 ($4A6): 0 T0, 1 T1, 2 T2, 3 T3, 4 T4, 5 T5/T6.
"""}

NAMES = {
    0xFA3826: "timtst",
    0xFA38FA: "sync",
    0xFA3900: "vtime",
    0xFA3916: "vloop",
    0xFA3922: "vserr",
    0xFA3936: "vb1",
    0xFA3952: "vb2",
    0xFA3960: "hblnk",
    0xFA3990: "hloop",
    0xFA39A8: "herr",
    0xFA39AE: "deerr",
    0xFA39BC: "hb1",
    0xFA39E8: "hb2",
    0xFA39F6: "vend",
    0xFA3A46: "vctst1",
    0xFA3A4C: "vert",
    0xFA3A88: "vert2",
    0xFA3A9E: "vert3",
    0xFA3AC8: "dsplin",
    0xFA3AFE: "memcntl",
    0xFA3B06: "memcnth",
    0xFA3B0E: "memcnte",
    0xFA3B40: "vcend",
    0xFA3C22: "cksfail",
    0xFA3C2E: "wsfail",
    0xFA3C3A: "mcufail",
    0xFA3C44: "timen1",
    0xFA3C50: "timen2",
    0xFA3C54: "timen3",
    0xFA3C62: "bustst",
    0xFA3C7C: "busret",
    0xFA3C8C: "buspas",
    0xFA3C8E: "bustim1",
    0xFA3C9C: "bustim2",
    0xFA3CA6: "bustm3",
    0xFA3CB2: "bustm4",
    0xFA3CB8: "vcntint",
    0xFA3CC6: "timdel",
    0xFA3CCE: "wtimer",
    0xFA3CDE: "nxtimer",
    0xFA3CE4: "romtime",
    0xFA3D24: "romtsync",
    # data
    0xFACD34: "mcubitm",
    0xFACD4C: "wsnotoffm",
    0xFACD6B: "romcksm",
    0xFACD84: "timmsg",
    0xFACDA6: "wsonm",
    0xFACDB8: "wsoffm",
    0xFACDCB: "romtimm",
    0xFACDE2: "mfptim",
    0xFACDF3: "vsmsg",
    0xFACE08: "hsmsg",
    0xFACE1F: "demsg",
    0xFACE35: "memcntm",
    0xFACE60: "bus1ms",
    0xFACE72: "bus2ms",
    0xFACE84: "vadtbl",
}

BLOCKS = {
    0xFA3826: """timtst: T - MFP timers, Glue video timing, MCU video counter, bus
timing, ROM wait states (Falcon TIMER.S timtst, "FROM TIMER.TT").
in : -
out: erflg0 ($4A6) bit0 T0, 1 T1, 2 T2, 3 T3, 4 T4, 5 T5/T6
Fail: red palette + "Fail"; Pass printed only if initflg ($23C) = $EA.
T0: each MFP timer at /200 with data 4 = 325.5 us must interrupt
before timdel's 65496-iteration dbra loop ends, and the ISR (timerin
$FA1582) must find its in-service bit set (MFP VR S bit = software
EOI).  Keyboard/MIDI ACIA interrupt (IMRB bit 6) masked for the test.""",
    0xFA38FA: """sync: T1-T3 are repeated 10 times (index1 $28B).
NOTE: the time-out flag timout ($20E) is only cleared by timerav
($FA155E), which is never installed; timer A's interrupt is disabled
(disint 13 at $FA389A) so T1-T3 can never report an error on a TT.  A
missing VBL, HBL or DE interrupt hangs here instead.""",
    0xFA3900: """vtime: T1 vertical sync.  Timer A /200, data 175 = 14.24 ms
(intended time-out, not effective).  IPL 2: VBL (level 4 autovector,
$FA105A clears lcount $29E) must occur.  Then waits for a second VBL.""",
    0xFA3960: """hblnk: T2 horizontal sync.  Timer B set to event count, data 1,
vector horizbl ($FA1112); IMRA bit 0 set but IERA bit 0 is still off,
so only the level-2 HBL autovector ($FA1060, clr.w intflg) can end the
wait.  Intended time-out: timer A /4, data 15 = 24.4 us (not effective).""",
    0xFA39BC: """hb1: T3 display enable.  IPL 4.  Timer B (event count on TBI =
display enable, data 1) interrupt enabled (IERA bit 0): horizbl
decrements intflg and disables itself.  Intended time-out timer A /200,
data 13 = 1.058 ms (IERA bit 5 set but IMRA bit 5 clear: never fires).""",
    0xFA3A18: """vctst: T4 video counter in the memory controller (Falcon vctst).
For each screen base in vadtbl (entry<<8) while its bits 23-16 are
below byte $205 (signed compare!): wait VBL, write v_bas_m/v_bas_h and
clear v_bas_l, wait VBL, then count DE with timer B (data 2, vector
vcntint, hcount += 2).  After each timer B interrupt read the counter
$FF8205/$FF8207/$FF8209 and require
  scrsta <= count <= scrsta + d5   (then scrsta += d5)
d5 = 160 bytes (ST high: 2 x 80) or 320 (other: 2 x 160).  Stops when
scrsta reaches start + $7BC0 (198 lines low/med, 396 lines high).""",
    0xFA3AFE: """memcntl/memcnth: T4 failure.  Prints the counter read, scrsta
and the other window limit as 8-digit hex.""",
    0xFA3B40: """vcend: restore screen base $010000, then T5/T6 bus timing:
bus error vector -> $FA0444 (sets d7=-1, resumes at a6, clears the
SSW rerun bits).  A bus error during the RAM-resident access = fail.""",
    0xFA3B8E: """TT only: ROM read time with wait states on, then off.
Results of the first run (count, 4 checksums) saved at $2000-$2013.
Bit 7 of the word at mconfig ($FFFF8000, i.e. bit 7 of $FF8001) is set
to turn wait states off; it must read back as 1 ("MCU msb (7) never
set" otherwise), the checksums must be equal ("checksums do not
match") and the tick count must be strictly lower ("wait states never
turned off").  On those two failures bit 7 is left SET.""",
    0xFA3C62: """bustst: copy d0+1 bytes from (a1) to $4000 and execute them there
(code runs from ST RAM).  The routine must return without a bus error
(d7 stays 0); else print (a5) and set erflg0 bit 5.
in : a1 = routine, d0 = length-1, a5 = message; busvec = $FA0444""",
    0xFA3C8E: """bustim1: T5 - select PSG register 0 and write 0 (byte writes to
$FF8800 and $FF8802).  Executed from RAM at $4000.""",
    0xFA3C9C: """bustim2: T6 - write $80 to the DMA mode register (select 1772
status register), wait 33 dbra, read $FF8604 (word), wait 33 dbra.
Executed from RAM at $4000.""",
    0xFA3CB8: """vcntint: timer B (DE event count) interrupt for T4: hcount += 2,
clear ISRA bit 0 (software end-of-interrupt).""",
    0xFA3CC6: """timdel: wait for a T0 timer interrupt, then stop that timer.
in : a0 = mfp, d1 = control register offset (24/26/28)
d2 = -41: dbra uses the low word $FFD7, so 65496 iterations.  timflg
($28A) = 3; timerin clears bit 0 on any entry and bit 1 if the expected
ISR bit was set.  timflg <> 0 after the loop -> erflg0 bit 0.""",
    0xFA3CE4: """romtime: TT only - time a byte-wise sum of the 512 KB TOS ROM.
Timer A: delay mode /100 (6), data 1 -> 24576 Hz, one tick = 40.69 us;
vector 13 = $FA1576 (addq.w #1,$20E).  $20E.w = $FFFF, then wait for
the first tick (byte $20E becomes 0) so counting starts on a tick edge.
sum: SFA2292 over $E00000, $20000 longs (4 word sums d1-d4); then stop
timer A.  Prints the ROM header, the 4 sums and the tick count ($20E.w,
16-bit, wraps after 2.67 s).
out: d1-d4 = checksums, $20E.w = ticks""",
}

COMMENTS = {
    0xFA382C: "dsptst: title line",
    0xFA3830: "wait: let RS232 output finish before timers change",
    0xFA383A: "TACR = 0: timer A stopped",
    0xFA383E: "TBCR = 0: timer B stopped",
    0xFA3842: "TCDCR = 0: timers C and D stopped",
    0xFA3846: "IMRB bit 6: mask keyboard/MIDI ACIA interrupt",
    0xFA384C: "TADR = 4",
    0xFA3852: "TBDR = 4",
    0xFA3858: "TCDR = 4",
    0xFA385E: "TDDR = 4 (4 x 200 / 2.4576 MHz = 325.5 us)",
    0xFA3864: "timerin: shared T0 timer ISR",
    0xFA386A: "$110 timer D vector",
    0xFA386E: "$114 timer C vector",
    0xFA3872: "$120 timer B vector",
    0xFA3876: "$134 timer A vector",
    0xFA387A: "read ACIA status: no pending IRQ",
    0xFA387E: "read ACIA data: empty the receive buffer",
    0xFA3882: "erflg0 = 0",
    0xFA3886: "channel 13 = timer A",
    0xFA3888: "enabint: IERA/IMRA bit 5",
    0xFA388C: "offset of TACR",
    0xFA388E: "TACR = 7: delay mode /200, start",
    0xFA3894: "timdel: wait for interrupt, stop timer",
    0xFA389A: "disint: clear IMR/IER/IPR/ISR bit",
    0xFA389E: "channel 8 = timer B",
    0xFA38A4: "offset of TBCR",
    0xFA38A6: "TBCR = 7: delay mode /200, start",
    0xFA38B6: "channel 5 = timer C",
    0xFA38BC: "offset of TCDCR",
    0xFA38BE: "TCDCR = $70: timer C /200, D stopped",
    0xFA38CE: "channel 4 = timer D",
    0xFA38D6: "TCDCR = 7: timer D /200, C stopped",
    0xFA38E6: "rsinit: reprogram timer D baud rate + USART",
    0xFA38EA: "any T0 error?",
    0xFA38F0: "'T0 MFP timer'",
    0xFA38FA: "index1 = 10 passes of T1-T3",
    0xFA3900: "TACR value /200 (12288 Hz)",
    0xFA3904: "TADR 175 -> 14.24 ms",
    0xFA3908: "setout: start timer A, timout = 1",
    0xFA390C: "lcount = 1; VBL handler clears it",
    0xFA3912: "IPL 2: VBL (level 4) allowed",
    0xFA3916: "VBL seen?",
    0xFA391C: "timout never clears on TT (no timer A int)",
    0xFA3922: "'T1 Vertical Sync'",
    0xFA3936: "stop timer A",
    0xFA393A: "TADR = 175",
    0xFA3940: "restart timer A /200 (14.24 ms)",
    0xFA3946: "wait for the next VBL",
    0xFA3960: "TBCR = 8: event count mode (TBI = DE)",
    0xFA3966: "TBDR = 1: every event",
    0xFA396C: "horizbl: dec intflg, disable at 0",
    0xFA3974: "IMRA bit 0: unmask timer B (IERA still off)",
    0xFA397A: "TACR value /4 (614400 Hz)",
    0xFA397E: "TADR 15 -> 24.4 us",
    0xFA3982: "intflg = 1; HBL autovector clears it",
    0xFA398C: "IPL 0: HBL (level 2) allowed",
    0xFA399C: "'T2 Horizontal Sync'",
    0xFA39AE: "'T3 Display Enable'",
    0xFA39BC: "IPL 4: HBL off, MFP (level 6) only",
    0xFA39C0: "stop timer A",
    0xFA39C4: "intflg = 1: next DE interrupt clears it",
    0xFA39D0: "TADR = 13 -> 1.058 ms",
    0xFA39D6: "TACR = 7: /200, start",
    0xFA39DC: "IERA bit 0: enable timer B (DE) interrupt",
    0xFA39E2: "IERA bit 5: timer A, but IMRA bit 5 is clear",
    0xFA39FA: "disable timer B",
    0xFA3A00: "disable timer A",
    0xFA3A06: "restore timerin as timer B vector",
    0xFA3A0E: "index1 - 1",
    0xFA3A18: "$FF8201",
    0xFA3A1C: "$FF8203",
    0xFA3A20: "$FF8205: counter high (+2 mid, +4 low)",
    0xFA3A24: "timer B vector: vcntint (hcount += 2)",
    0xFA3A2C: "IPL 2: VBL and MFP allowed",
    0xFA3A34: "shift mode bit 1 = ST high?",
    0xFA3A3E: "2 lines x 80 bytes",
    0xFA3A46: "2 lines x 160 bytes",
    0xFA3A54: "next base, address bits 23-8",
    0xFA3A5C: "bits 23-16 vs byte 1 of top of RAM",
    0xFA3A60: "signed: >= top (or >= $80 top) ends T4",
    0xFA3A64: "scrend",
    0xFA3A68: "scrsta",
    0xFA3A72: "+ 32000 - 320: end of screen - 2 lines",
    0xFA3A82: "lcount = 1: wait for VBL",
    0xFA3A8E: "v_bas_m",
    0xFA3A92: "v_bas_h",
    0xFA3A94: "$FF820D v_bas_l = 0",
    0xFA3A98: "wait VBL: new base loaded into the counter",
    0xFA3AA4: "hcount = 0",
    0xFA3AAA: "TBDR = 2: interrupt every 2nd DE",
    0xFA3AB0: "TBCR = 8: event count mode",
    0xFA3AB6: "IMRA bit 0: unmask timer B",
    0xFA3ABC: "IERA bit 0: enable timer B",
    0xFA3AC2: "unused (Falcon: 'WHAT's THIS FOR??')",
    0xFA3ACA: "wait for the next timer B interrupt",
    0xFA3AD0: "read $FF8205 counter high",
    0xFA3AD4: "read $FF8207 mid, $FF8209 low",
    0xFA3ADC: "count < start of window?",
    0xFA3AE2: "window += 2 lines",
    0xFA3AE6: "count > end of window?",
    0xFA3AF0: "end of screen?",
    0xFA3AF6: "next vadtbl entry",
    0xFA3B0E: "'T4 Video Counter in Memory Controller'",
    0xFA3B22: "dspadd: counter read",
    0xFA3B2E: "dspadd: window limit",
    0xFA3B38: "dspadd: other window limit",
    0xFA3B44: "disable timer B",
    0xFA3B4A: "v_bas_h = 1: screen back at $010000",
    0xFA3B4E: "v_bas_m = 0",
    0xFA3B52: "save bus error vector",
    0xFA3B56: "bus error -> d7 = -1, resume at a6",
    0xFA3B6A: "copy 15 bytes",
    0xFA3B70: "T5: PSG access from RAM",
    0xFA3B80: "copy 29 bytes",
    0xFA3B86: "T6: 1772 access from RAM",
    0xFA3B8A: "restore bus error vector",
    0xFA3B8E: "'Wait states on '",
    0xFA3B98: "time ROM read, wait states on",
    0xFA3BA2: "tick count",
    0xFA3BA6: "$2000: count, $2004-$2013: 4 checksums",
    0xFA3BAA: "read $FF8000 word (MCU)",
    0xFA3BAE: "bit 7 (= $FF8001 bit 7): wait states off",
    0xFA3BB2: "write $FF8000 word",
    0xFA3BC0: "read back",
    0xFA3BC4: "bit 7 must stick",
    0xFA3BCA: "time ROM read, wait states off",
    0xFA3BD2: "checksums must be unchanged",
    0xFA3BF8: "new count must be < old count",
    0xFA3BFE: "restore wait states: clear bit 7",
    0xFA3C10: "initflg: print Pass only if $EA",
    0xFA3C22: "'checksums do not match' (bit 7 left set)",
    0xFA3C2E: "'wait states never turned off' (bit 7 set)",
    0xFA3C3A: "'MCU msb (7) never set'",
    0xFA3C4A: "red background",
    0xFA3C50: "dsppf: Pass/Fail",
    0xFA3C56: "disable timer A",
    0xFA3C5A: "IMRB bit 6: unmask ACIA interrupt again",
    0xFA3C68: "lbmove: copy d0+1 bytes",
    0xFA3C6C: "bus error handler resumes here",
    0xFA3C72: "d7 = 0: no bus error yet",
    0xFA3C7A: "execute the copy at $4000",
    0xFA3C86: "erflg0 bit 5",
    0xFA3C8E: "PSG: select register 0",
    0xFA3C94: "PSG: write 0",
    0xFA3C9C: "DMA mode: select 1772 status register",
    0xFA3CA6: "settle: 33 dbra",
    0xFA3CAA: "read 1772 status ($FF8604)",
    0xFA3CB8: "hcount += 2",
    0xFA3CBE: "clear timer B in-service bit",
    0xFA3CC6: "low word $FFD7: 65496 iterations",
    0xFA3CC8: "timflg: bit0 = any int, bit1 = right ISR bit",
    0xFA3CD2: "both bits must be cleared by timerin",
    0xFA3CD8: "erflg0 bit 0: timer error",
    0xFA3CDE: "stop the timer",
    0xFA3CE4: "ROM header line (u601-u604)",
    0xFA3CEE: "'Calculated ROM checksums'",
    0xFA3CF8: "TADR = 1",
    0xFA3CFE: "channel 13 = timer A",
    0xFA3D02: "ISR: addq.w #1,$20E",
    0xFA3D08: "initint: install vector, enable",
    0xFA3D0C: "TOS ROM",
    0xFA3D12: "$20000 x 4 bytes = 512 KB",
    0xFA3D18: "first tick wraps $FFFF to 0",
    0xFA3D1E: "TACR = 6: /100, 24576 Hz (40.69 us/tick)",
    0xFA3D24: "sync to the first tick",
    0xFA3D2A: "sum ROM bytes into d1-d4",
    0xFA3D2E: "stop timer A",
    0xFA3D38: "print the 4 checksums",
    0xFA3D3C: "'Read time for ROM  =  '",
    0xFA3D46: "ticks of 40.69 us",
    0xFA3D4A: "dspwrd: 4 hex digits",
}

VARS = {
    0x0205: ("topramhi", "b", "bits 23-16 of top of ST RAM (byte 1 of $204)"),
    0x029C: ("hcount", "w", "T4: DE line count, +2 per timer B interrupt"),
    0x0518: ("scrsta", "l", "T4: start of current 2-line window"),
    0x051C: ("scrend", "l", "T4: end of screen - 2 lines"),
}

SHARED_VARS = {
    0x020C: ("intflg", "b", "interrupt flag; cleared/decremented by ISRs"),
    0x020E: ("timout", "bw", "time-out flag (b); ROM tick counter (w)"),
    0x023C: ("initflg", "b", "$EA when called from the power-up sequence"),
    0x028A: ("timflg", "b", "timer test flags, cleared by timerin"),
    0x028B: ("index1", "b", "loop counter"),
    0x029E: ("lcount", "b", "VBL flag/line counter; VBL handler clears it"),
    0x04A6: ("erflg0", "b", "error flags of the current test"),
    0x0204: ("topram", "l", "top of ST RAM"),
    0x2000: ("savbuf", "l", "scratch save area (timer, hflop, audio regs)"),
}

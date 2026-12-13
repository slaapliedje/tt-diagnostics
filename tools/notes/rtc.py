# tools/notes/rtc.py - L: MC146818 real-time clock test
# Falcon equivalent: RTC.S ("Stolen from rtc.tt"); the TT keeps the
# alarm/interrupt test that the Falcon version axed.

MODULE_DOC = {"rtc": """
L: real-time clock (MC146818A) test.  Menu 'L' ($FAB156).  Falcon
equivalent: RTC.S rtctst, savrtc, disturb, rtcbck, combin, settime,
setalr, chktime, itime1s, wait1s, resrtc, timer_a, dsp_er1.
Registers: address $FF8961 (rtcadd), data $FF8963 (rtcdat), byte
accesses, absolute long.
1. savrtc: save time registers 0,2,4,6,7,8,9 and NVRAM 14-63.
   initmfp2: MFP #2 cleared, VR = $58 (vectors $140-$17F, software EOI).
   Reg B = $82 (SET, 24 h), reg A = $6F (divider reset, rate 500 ms).
2. NVRAM 14-63: per cell, write 0/$FF with all other cells 0 and $FF
   (disturb), then walking 1 with a neighbour = $FF (combin).  Error ->
   'RTC RAM error' (bit 0).  Stops at the first bad cell.
3. Time/date roll-over: timer A at 192 Hz (2.4576 MHz/64/200), one
   wait1s = 193 ticks = 1.005 s.  Set 23:59:59 day 7 31.12.(19)99, wait,
   set it again, wait, expect 00:00:00 day 1 01.01.00; set 23:59:59
   day 1 09.02.89, wait, expect 00:00:00 day 2 10.02.89.  Error ->
   'RTC time/date error' (bit 1).
4. Interrupts: alarm 00:00:01; for reg B enables $40 (PIE), $20 (AIE),
   $10 (UIE): set 00:00:00, enable, wait 1.005 s; the RTC interrupt
   (MFP #2 GPIP6, channel 14, vector $178) must have set intflg.  Error
   -> 'RTC alarm error' (bit 2).
5. resrtc (time + NVRAM restored; regs A/B are not), timer A and MFP #2
   channel 14 disabled, Pass or error list.
"""}

NAMES = {
    0xFA4314: "rtctst",
    0xFA434A: "rtcram",
    0xFA4378: "frtcram",
    0xFA437E: "timdat",
    0xFA43C4: "rtctimf",
    0xFA43CA: "rtctst4",
    0xFA43E8: "rtints",
    0xFA4418: "nxtrti",
    0xFA4446: "rtcdone",
    0xFA4450: "rtcdone1",
    0xFA4452: "disturb",
    0xFA4472: "distx",
    0xFA4474: "rtcbck",
    0xFA4478: "dist2",
    0xFA4486: "dist1",
    0xFA449C: "combin",
    0xFA449E: "comb0",
    0xFA44B4: "comb1",
    0xFA44CC: "combx",
    0xFA44CE: "settime",
    0xFA44F0: "stime",
    0xFA451C: "setalr",
    0xFA453E: "salrm",
    0xFA454C: "chktime",
    0xFA4554: "chkuip",
    0xFA4566: "rdtime",
    0xFA456E: "ctime",
    0xFA457E: "ctdsp",
    0xFA4586: "dsptim",
    0xFA45A0: "ctimx",
    0xFA45A2: "itime1s",
    0xFA45CA: "wait1s",
    0xFA45CE: "wt1s",
    0xFA45D8: "savrtc",
    0xFA45EC: "svrtc",
    0xFA45F8: "svrtc1",
    0xFA4608: "resrtc",
    0xFA461C: "rsrtc",
    0xFA4628: "rsrtc1",
    0xFA4638: "rtcint",
    0xFA4658: "timer_a",
    0xFA4670: "timer_ax",
    0xFA4678: "dsp_er1",
    0xFA467C: "rtcer1",
    0xFA4680: "rtcer2",
    0xFA469C: "rtcer3",
    0xFAD0C6: "rtcreg",
    0xFAD0CD: "rtcalr",
    0xFAD0D4: "time0",
    0xFAD0DB: "time1",
    0xFAD0E2: "time2",
    0xFAD0E9: "time3",
    0xFAD0F0: "time4",
    0xFAD0F8: "rtcerr",
    0xFAD104: "rtcrmfm",
    0xFAD114: "rtctimm",
    0xFAD12A: "rtcalrm",
    0xFAD13C: "rtcmsg",
}

BLOCKS = {
    0xFA4314: """rtctst: L - MC146818A RTC test (Falcon RTC.S rtctst, plus the
alarm/interrupt test that the Falcon axed).
out: erflg0 bit0 RAM, bit1 time/date, bit2 interrupt ("alarm")
IPL is not changed here (the Falcon sets $2400); timer A and the RTC
interrupt need IPL < 6 from the caller.""",
    0xFA437E: """timdat: time/date roll-over.  settime releases the divider, the
first update comes 500 ms later; wait1s returns after 0..1.005 s the
first time (tim_al not cleared), so time0 is set twice: the second
wait is a full 193 ticks = 1.005 s.  The RTC must have advanced exactly
one second by then: exactly one update between the last register
write and the check 1.005 s later (MC146818: at 500 ms).""",
    0xFA43CA: """rtctst4: interrupt test (Falcon rtcint_tst, commented out there).
Alarm = 00:00:01 (setalr).  Vector $178 (MFP #2 channel 14, GPIP6 =
RTC IRQ, falling edge since AER = 0) = rtcint; enabint2 14.
For B = $42, $22, $12 (PIE, AIE, UIE; 24 h): intflg = 0, settime
time3 (00:00:00), write B, wait1s (1.005 s), intflg must be 1.
NOTE: rtcint reads register B, not C, so PF/AF/UF are never cleared;
each new edge comes from changing the enable bits (settime writes B =
$82).  The IRQ pin must follow IRQF = PF.PIE | AF.AIE | UF.UIE.""",
    0xFA4452: """disturb: target cell := filchr; background 0 then $FF (rtcbck).
in : target ($6AF), filchr ($6AE); a0 = rtcadd
out: ne if the target cell changed""",
    0xFA4474: """rtcbck: write bckgnd ($6B6) to cells 14-63 except target, then
read target back and compare with filchr.""",
    0xFA449C: """combin: walking 1 ($01..$80) in target; after each write cell 14
(or 15 when target = 14) := $FF; target must read back unchanged.""",
    0xFA44CE: """settime: set clock from 7 bytes at (a1) into regs rtcreg[]
(sec, min, hour, day of week, date, month, year; BCD).
B = $82 (SET), A = $6F (divider reset), write, B = $82, A = $2F
(32.768 kHz time base, 500 ms rate), B = $02 (run, 24 h, BCD).""",
    0xFA451C: """setalr: alarm regs 1, 3, 5 from (a1) (B = $82, A = $6F first;
the clock is left stopped until the next settime).""",
    0xFA454C: """chktime: wait while UIP (A bit 7) is set, at most 65536 reads,
then compare the 7 time registers with (a1).  Mismatch: print the 7
values read (hex) and return ne.""",
    0xFA45A2: """itime1s: timer A = 2457600 / 64 / 200 = 192 Hz, vector $134 =
timer_a, enabint 13, SCU VME mask bit 6 (MFP interrupt level 6) on.""",
    0xFA45CA: """wait1s: clear tim_ah and wait until timer_a increments it.  Does
not clear tim_al (the Falcon does), so the first call returns after
0..193 ticks.""",
    0xFA45D8: """savrtc: save regs 0,2,4,6,7,8,9 and NVRAM 14-63 to rtcbuf
($6B9, 57 bytes).""",
    0xFA4608: "resrtc: write rtcbuf back (time and NVRAM; not regs A/B).",
    0xFA4638: """rtcint: RTC interrupt (MFP #2 channel 14, vector $178).
intflg = 1, read register B (sic: register C would clear the flags),
clear ISRA bit 6 of MFP #2 (software end-of-interrupt).""",
    0xFA4658: """timer_a: 192 Hz tick.  tim_al counts to 193 then tim_ah += 1
(193 / 192 Hz = 1.0052 s).""",
    0xFA4678: """dsp_er1: print rtcerr[n] for each set bit n of d0 (loops 4 bits,
the table has 3 entries), then red palette and 'Fail'.""",
}

COMMENTS = {
    0xFA4314: "erflg0 = 0",
    0xFA431E: "dsptst: 'Testing RTC'",
    0xFA4322: "save time and NVRAM",
    0xFA4326: "initmfp2: clear MFP #2, VR = $58",
    0xFA432A: "$FF8961 address, $FF8963 data",
    0xFA4330: "select register B",
    0xFA4334: "$82: SET (updates stopped), 24 h",
    0xFA433A: "select register A",
    0xFA433E: "$6F: divider reset, rate 500 ms",
    0xFA4344: "target = first NVRAM cell 14",
    0xFA434A: "filchr = 0",
    0xFA4356: "filchr = $FF",
    0xFA4362: "walking 1",
    0xFA436E: "cells 14-63",
    0xFA4378: "erflg0 bit 0: RAM error",
    0xFA437E: "timer A 192 Hz",
    0xFA4388: "settime 23:59:59 day 7 31.12.99",
    0xFA438C: "wait1s: synchronise to timer tick",
    0xFA4396: "set again",
    0xFA439A: "wait1s: full 1.005 s",
    0xFA43A4: "expect 00:00:00 day 1 01.01.00",
    0xFA43B0: "settime 23:59:59 day 1 09.02.89",
    0xFA43B4: "wait 1.005 s",
    0xFA43BE: "expect 00:00:00 day 2 10.02.89",
    0xFA43C4: "erflg0 bit 1: time/date error",
    0xFA43D0: "alarm 00:00:01",
    0xFA43D4: "$178: MFP #2 channel 14 (RTC IRQ)",
    0xFA43DE: "enabint2: MFP #2 IERA/IMRA bit 6",
    0xFA43E2: "first enable bit: PIE",
    0xFA43E8: "intflg = 0",
    0xFA43F2: "settime 00:00:00 10.02.89",
    0xFA43F6: "select register B",
    0xFA43FE: "+ 24 h mode",
    0xFA4402: "enable one interrupt source",
    0xFA4406: "wait 1.005 s",
    0xFA440A: "rtcint must have run",
    0xFA4412: "erflg0 bit 2: 'alarm' error",
    0xFA4418: "next: AIE ($20), UIE ($10) (word shift)",
    0xFA4424: "restore time and NVRAM",
    0xFA442A: "disint: timer A",
    0xFA4430: "disint2: MFP #2 channel 14",
    0xFA4440: "print errors, Fail",
    0xFA4452: "select target cell",
    0xFA4456: "write filchr",
    0xFA445C: "background 0",
    0xFA4468: "background $FF",
    0xFA447E: "select background cell",
    0xFA4480: "write background",
    0xFA448E: "select target",
    0xFA4492: "read target",
    0xFA44A2: "write walking-1 value",
    0xFA44B4: "select neighbour cell",
    0xFA44B6: "neighbour = $FF",
    0xFA44C0: "read target back",
    0xFA44DC: "select register B",
    0xFA44E0: "$82: SET, 24 h",
    0xFA44E6: "select register A",
    0xFA44EA: "$6F: divider reset",
    0xFA44F2: "select time register",
    0xFA44F4: "write BCD value",
    0xFA44FC: "register B",
    0xFA4500: "$82: BCD, 24 h, still stopped",
    0xFA4506: "register A",
    0xFA450A: "$2F: 32.768 kHz base, rate 500 ms",
    0xFA4510: "register B",
    0xFA4514: "$02: run (first update after 500 ms)",
    0xFA452A: "register B",
    0xFA452E: "$82: SET",
    0xFA4534: "register A",
    0xFA4538: "$6F: divider reset",
    0xFA4540: "select alarm register 1/3/5",
    0xFA4542: "write alarm value",
    0xFA4552: "at most 65536 polls",
    0xFA4554: "register A",
    0xFA455C: "UIP: update in progress?",
    0xFA456E: "select time register",
    0xFA4570: "read",
    0xFA458C: "dspbyt",
    0xFA459C: "ne: error for caller",
    0xFA45A2: "$134 timer A vector",
    0xFA45AE: "TADR = 200",
    0xFA45B4: "TACR = 5: /64 -> 192 Hz",
    0xFA45BC: "enabint: IERA/IMRA bit 5",
    0xFA45C0: "$FF8E0D bit 6: allow MFP interrupts (IRQ6)",
    0xFA45CA: "tim_ah = 0 (tim_al not cleared)",
    0xFA45EC: "select register",
    0xFA45EE: "save",
    0xFA45F8: "select NVRAM cell",
    0xFA45FA: "save",
    0xFA461C: "select register",
    0xFA461E: "restore",
    0xFA4628: "select NVRAM cell",
    0xFA462A: "restore",
    0xFA463A: "intflg = 1",
    0xFA4640: "select register B (not C!)",
    0xFA4648: "read: does not clear the RTC flags",
    0xFA464E: "MFP #2 ISRA bit 6: end of interrupt",
    0xFA4658: "tim_al + 1",
    0xFA465E: "193 ticks = 1.0052 s",
    0xFA466A: "tim_ah + 1",
    0xFA4670: "end of timer A interrupt",
    0xFA468A: "red background",
}

VARS = {
    0x06AE: ("filchr", "b", "RTC test: fill byte for target cell"),
    0x06AF: ("target", "b", "RTC test: NVRAM cell under test"),
    0x06B0: ("rtcbint", "bw", "RTC test: reg B interrupt enable bit"),
    0x06B6: ("bckgnd", "b", "RTC test: background fill byte"),
    0x06B7: ("tim_al", "b", "RTC test: timer A ticks (0-192)"),
    0x06B8: ("tim_ah", "b", "RTC test: seconds (1.005 s)"),
    0x06B9: ("rtcbuf", "l", "RTC test: 57-byte save area"),
}

SHARED_VARS = {
    0x020C: ("intflg", "b", "interrupt flag; cleared/decremented by ISRs"),
    0x04A6: ("erflg0", "b", "error flags of the current test"),
}

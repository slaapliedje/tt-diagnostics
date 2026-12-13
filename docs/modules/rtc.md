# L: real-time clock test (MC146818A)

Source: `src/rtc.s` ($FA4314-$FA46AA, data $FAD0C6-$FAD14A). Notes in
`tools/notes/rtc.py`. Falcon equivalent: `RTC.S` ("Stolen from rtc.tt").
The TT still contains the interrupt ("alarm") test that the Falcon version
removed.

## 1. Purpose, how to run it, step order

Entry point: the menu key `L` (table $FAB156). There is no operator
interaction.

1. savrtc ($FA45D8) saves registers 0, 2, 4, 6, 7, 8, 9 and NVRAM 14-63 to
   rtcbuf ($6B9, 57 bytes).
2. initmfp2 ($FA0694) clears MFP #2 (IMR, IER, IPR, ISR, AER, DDR, GPIP)
   and sets VR = $58 (vectors $140-$17F, software EOI).
3. Register B = $82 (SET, 24 h) and register A = $6F (divider reset, rate
   500 ms) ($FA4330-$FA433E).
4. NVRAM test, cells 14-63 ($FA4344-$FA4376):
   - disturb with fill 0 and $FF, each against a background of 0 and $FF;
   - then combin (walking 1, with the neighbouring cell set to $FF);
   - the first error sets bit 0 and skips the remaining cells.
5. Time/date test ($FA437E-$FA43C8):
   - start timer A at 192 Hz;
   - set 23:59:59, day of week 7, 31-12-99; wait1s; set it again; wait1s;
   - expect 00:00:00, day 1, 01-01-00;
   - set 23:59:59, day 1, 09-02-89; wait1s; expect 00:00:00, day 2,
     10-02-89;
   - an error sets bit 1.
6. Interrupt test ($FA43CA-$FA4422):
   - alarm = 00:00:01;
   - vector $178 = rtcint; enable MFP #2 channel 14;
   - for register B = $42, $22, $12 (PIE, AIE, UIE): intflg = 0,
     settime(00:00:00 10-02-89), write B, wait1s; intflg must be 1;
   - an error sets bit 2.
7. resrtc restores the time registers and NVRAM, but **not registers A and
   B**: B is left at $12 (UIE on) and A at $2F. Then timer A and MFP #2
   channel 14 are disabled, and Pass or the error messages are shown.

## 2. Hardware accesses

All RTC accesses are bytes at **$FF8961 (select)** and **$FF8963 (data)**,
absolute long.

| Register | R/W | Value | Purpose | ROM |
|---|---|---|---|---|
| B ($0B) | W | $82 | SET, 24 h, BCD, interrupts off | $FA4334, $FA44E0, $FA4500, $FA452E |
| A ($0A) | W | $6F | DV = 110 divider reset, RS = 1111 (500 ms) | $FA433E, $FA44EA, $FA4538 |
| A | W | $2F | DV = 010 (32.768 kHz), RS = 1111 | $FA450A |
| B | W | $02 | run, 24 h, BCD | $FA4514 |
| B | W | $42 / $22 / $12 | + PIE / AIE / UIE | $FA4402 |
| A | R | bit 7 | UIP: wait while set (at most 65536 polls) | $FA4554 |
| 0, 2, 4, 6, 7, 8, 9 | W, R | BCD time | set and check | $FA44F4, $FA4570 |
| 1, 3, 5 | W | $01, $00, $00 | alarm 00:00:01 | $FA4542 |
| 14-63 | W, R | 0, $FF, walking 1 | NVRAM | $FA4452-$FA44CC |
| B | R | | read in the ISR (does **not** clear the flags) | $FA4648 |
| MFP TADR/TACR | W | 200, 5 (/64) | 192 Hz tick | $FA45AE, $FA45B4 |
| SCU svmeim $FF8E0D bit 6 | RMW | 1 | let MFP (IRQ6) interrupts through | $FA45C0 |
| MFP #2 $FFFA81.. | W | cleared; VR $58 | initmfp2 | $FA4326 |
| MFP #2 IERA/IMRA bit 6 | RMW | 1, later 0 | channel 14 (GPIP6 = RTC IRQ) | $FA43DE, $FA4430 |
| MFP #2 ISRA $FFFA8F bit 6 | W (bclr) | | end of interrupt | $FA464E |
| MFP ISRA bit 5 | W (bclr) | | timer A end of interrupt | $FA4670 |

## 3. Bus errors

None expected. The RTC must answer at $FF8961 and $FF8963 (odd bytes).

## 4. Interrupts

| Vector | Source | Handler |
|---|---|---|
| $134 (MFP timer A, level 6) | 2.4576 MHz / 64 / 200 = 192 Hz | timer_a $FA4658: tim_al++; at 193 it clears tim_al and increments tim_ah |
| $178 (MFP #2 channel 14, GPIP6, level 6) | RTC IRQ, falling edge (AER = 0) | rtcint $FA4638: intflg = 1, read register B, clear MFP #2 ISRA bit 6 |

- The IPL is not set by this test. The caller (menu) must leave it below 6.
- Both MFPs need SCU $FF8E0D bit 6 set.
- **IRQ behaviour required by the test.** The ISR never reads register C, so
  PF, AF and UF stay set. Each new falling edge on GPIP6 therefore has to come
  from IRQ being released when settime writes B = $82 (enables off) and
  re-asserted when the next enable bit is written. The RTC model must drive
  IRQ = (PF and PIE) or (AF and AIE) or (UF and UIE) combinationally, as the
  MC146818A does.
  - If IRQ is released only when register C is read, the AIE and UIE passes
    fail ("RTC alarm error").
  - The AIE pass is also satisfied by an AF left over from the PIE pass
    (time passes 00:00:01 during it).

## 5. Timing

- **The test's 1-second wait** (wait1s, $FA45CA) is 193 ticks of 192 Hz =
  **1.0052 s**, counted from the previous wrap of tim_al. wait1s does not
  clear tim_al, so the first call after timer start returns after 0 to
  1.005 s. time0 is set twice for exactly this reason. Every following wait
  is a full 1.005 s.
- **Time/date check window.** settime's final write (B = $02) starts the
  clock. Exactly 1.005 s later the time must have advanced by one second, and
  only one:
  - the first update must come after the B = $02 write and before 1.005 s
    (MC146818A: 500 ms after the divider is released);
  - the second update must come after 1.005 s (it would be at 1.5 s).
  - Rollover from 23:59:59 31-12-99 must give 01-01-00 with day of week
    7 -> 1. From 09-02-89 it must give 10-02-89 with day 1 -> 2.
- **Interrupt window.** Within 1.005 s after the B write, the RTC must have
  pulled IRQ low: periodic 500 ms (PIE); alarm at 00:00:01, about 500 ms
  (AIE); update-ended, about 500 ms (UIE).
- **UIP wait:** at most 65536 reads of register A.

## 6. Error messages

| Message | Condition | erflg0 bit |
|---|---|---|
| RTC RAM error | NVRAM cell 14-63 failed disturb or walking 1 | 0 |
| RTC time/date error | time registers differ after the roll-over. chktime also prints the 7 values read, in hex | 1 |
| RTC alarm error | any of PIE, AIE, UIE did not interrupt within 1.005 s | 2 |

Any error turns the palette red and prints "Fail at cycle:".

## 7. Differences from Falcon RTC.S

- The TT has the interrupt test; on the Falcon it is commented out.
- The TT does not test at 8 and 16 MHz.
- wait1s on the TT does not clear tim_al; the Falcon does, so it sets the
  time only once.
- The TT does not set IPL $2400.
- The TT has no clock display or setting, and no NVRAM pass/fail bits.
- The TT's itime1s also sets SCU $FF8E0D bit 6.

## 8. Unresolved

- Whether reading register B in rtcint ($FA4640) is a typo for register C
  cannot be decided from the code. The behaviour required is described in
  section 4.
- dsp_er1 ($FA4678) scans 4 bits against a 3-entry table. Bit 3 is never set
  on the TT, so this is harmless.

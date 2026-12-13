# T: MFP timers, video timing, video counter, bus timing, ROM wait states

Source: `src/timer.s` ($FA3826-$FA3D5C, data $FACD34-$FACEA2), notes in
`tools/notes/timer.py`. Falcon equivalent: `TIMER.S` timtst ("FROM TIMER.TT").
T0 to T6 are the same code. The ROM read-time/wait-state test exists only on the TT.

## 1. Purpose, how to run it, step order

There are three ways in:
- the menu key `T`, through the dispatch table at $FAB156;
- the cartridge jump table entry at $FA002A;
- the power-up sequence, which calls it at $FA0432. `initflg` ($23C) = $EA then
  allows the "Pass" message.

There is no operator interaction. The steps run in this order:

| Step | Address | What |
|---|---|---|
| T0 | $FA3834-$FA38F6 | MFP timers A, B, C, D each raise an interrupt |
| T1 | $FA3900-$FA395E | VBL (level 4 autovector) interrupts occur |
| T2 | $FA3960-$FA39BA | HBL (level 2 autovector) interrupt occurs |
| T3 | $FA39BC-$FA39F4 | MFP timer B event (TBI = display enable) interrupt occurs |
| T1-T3 loop | $FA39F6-$FA3A14 | repeated 10 times (`index1` $28B) |
| T4 | $FA3A18-$FA3B3C | video address counter tracks the screen base |
| T5 | $FA3B5E-$FA3B70 | PSG write executed from RAM must not bus-error |
| T6 | $FA3B74-$FA3B86 | 1772 status read executed from RAM must not bus-error |
| ROM time | $FA3B8E-$FA3C20 | ROM read time with wait states on, then off |
| end | $FA3C0A-$FA3C60 | Pass/Fail, ACIA interrupt unmasked |

## 2. Hardware accesses

| Address | Width | R/W | Value | Purpose / failure | ROM |
|---|---|---|---|---|---|
| MFP TACR $FFFA19 | b | W | 0, 7, 6 | timer A stop, /200, /100 | $FA383A, $FA388E, $FA3940, $FA39D6, $FA3D1E |
| MFP TBCR $FFFA1B | b | W | 0, 7, 8 | stop, /200 (T0), event count (T2-T4) | $FA383E, $FA38A6, $FA3960, $FA3AB0 |
| MFP TCDCR $FFFA1D | b | W | 0, $70, 7 | stop; timer C /200; timer D /200 | $FA3842, $FA38BE, $FA38D6 |
| MFP TADR/TBDR/TCDR/TDDR | b | W | 4 | T0 period 4 x 200 / 2.4576 MHz = 325.5 us | $FA384C-$FA385E |
| MFP TADR | b | W | $AF, $0D, $01 | 14.24 ms, 1.058 ms, ROM-time tick | $FA393A, $FA39D0, $FA3CF8 |
| MFP TBDR | b | W | 1, 2 | every DE event (T2/T3), every 2nd (T4) | $FA3966, $FA3AAA |
| MFP IMRB bit 6 | b | RMW | 0, then 1 | ACIA interrupt masked for the test, restored | $FA3846, $FA3C5A |
| MFP IMRA bit 0 | b | RMW | 1 | timer B unmasked | $FA3974, $FA3AB6 |
| MFP IERA bit 0 / bit 5 | b | RMW | 1 | timer B enabled (T3, T4); timer A enabled but masked (T3) | $FA39DC, $FA39E2, $FA3ABC |
| MFP IER/IMR/IPR/ISR | b | RMW | via enabint/disint ($FA0734/$FA06E8) | per-channel on/off | passim |
| MFP ISRA bit 0 | b | W (bclr) | | software EOI in vcntint | $FA3CBE |
| keyboard ACIA $FFFC00/$FFFC02 | b | R | | clear any pending ACIA IRQ | $FA387A, $FA387E |
| v_bas_h $FF8201, v_bas_m $FF8203 | b | W | screen base bits 23-16, 15-8 | T4 base; restored to 1/0 ($010000) | $FA3A8E, $FA3A92, $FA3B4A |
| v_bas_l $FF820D | b | W | 0 | T4 base low byte | $FA3A94 |
| vadcnth $FF8205, $FF8207, $FF8209 | b, movep.w | R | | video address counter | $FA3AD0, $FA3AD4 |
| v_shf_mod $FF8260 | b | R | bit 1 | ST high: 80 bytes/line, else 160 | $FA3A34 |
| PSG $FF8800, $FF8802 | b | W | 0, 0 | T5, executed from $4000 | $FA3C8E |
| DMA mode $FF8606 | w | W | $80 | T6: select 1772 status, from $4000 | $FA3C9C |
| FDC $FF8604 | w | R | | T6: read 1772 status | $FA3CAA |
| ROM $E00000-$E7FFFF | b | R | | 512 KB summed (4 word sums) for the read-time test | $FA3D0C, $FA2292 |
| mconfig $FFFF8000 | w | R/W | old \| $80, then old & ~$80 | bit 7 (= bit 7 of $FF8001): ROM wait states off | $FA3BAA-$FA3BB2, $FA3BC0, $FA3BFE |
| palette $FF8240 | w | W | $500 | red on failure | $FA3C4A |
| RAM $4000-$401C | | W, execute | | T5/T6 code is copied here and run | $FA3C62 |
| RAM $2000-$2013 | l | W/R | | count + 4 checksums from the first ROM run | $FA3BA6, $FA3BCE |

## 3. Bus errors

- T5/T6 ($FA3B52-$FA3B8A): the bus-error vector is set to $FA0444. That handler
  - points busvec back at the default handler;
  - sets d7 = -1;
  - stores a6 (= $FA3C7C) as the return PC;
  - clears SSW bits 13, 12 and 8 (FC, FB, DF) in the 68030 stack frame, so
    the faulted cycle is not rerun.
- Neither the PSG write nor the 1772 status read may bus-error. Both run from
  ST RAM at $4000. A bus error prints "T5 PSG Bus Test" or "T6 1772 Bus Test"
  and sets erflg0 bit 5.
- No other access in this module expects a bus error.

## 4. Interrupts

| Vector | Handler | Used for |
|---|---|---|
| $110/$114/$120/$134 (MFP timers D, C, B, A) | timerin $FA1582 | T0. It uses the interrupted code's d0 (13/8/5/4) to choose which ISR bit to check. It clears timflg bit 1 only if that bit is set, clears timflg bit 0 on any entry, and clears the ISR bit |
| $68 level 2 HBL autovector | $FA1060 `clr.w $20C` | T2 (IPL 0) |
| $70 level 4 VBL autovector | $FA105A `clr.b $29E` | T1 (IPL 2), T4 VBL sync |
| $120 timer B | horizbl $FA1112 | T3: decrements intflg; at 0 it clears IERA bit 0 |
| $120 timer B | vcntint $FA3CB8 | T4: hcount += 2 |
| $134 timer A | $FA1576 `addq.w #1,$20E` | ROM read time, installed with initint |

- The MFP must run in software end-of-interrupt mode (VR S bit, set at init).
  T0 fails if the in-service bit does not read 1 inside the handler.
- IPL during the test:
  - $2200 for T1;
  - $2000 for T2;
  - $2400 for T3, T5, T6 and the ROM time;
  - $2200 for T4.

## 5. Timing (most important for a reimplementation)

| Measurement | Counted | Reference | Pass condition | ROM |
|---|---|---|---|---|
| T0 MFP timers | the timer interrupt, before a delay loop runs out | timdel: `moveq #-41,d2; dbra` = **65496 iterations** with caches off (no CACR write anywhere) | each timer (/200, data 4 = 325.5 us) must interrupt before the loop ends, with the correct ISR bit set. A 2.4576 MHz MFP clock leaves a large margin | $FA3CC6 |
| T1 VBL | one VBL, then a second | intended: timer A 14.24 ms time-out | **not enforced**: the timer A interrupt is disabled (disint 13 at $FA389A), and `timout` is only cleared by $FA155E, which is never installed. A missing VBL hangs the test with no message | $FA3900-$FA395E |
| T2 HBL | one level-2 HBL | intended: timer A /4, data 15 = 24.4 us | not enforced (same reason). Timer B's IERA bit is off, so only the HBL autovector ends the wait | $FA3960-$FA399A |
| T3 DE | one timer B event-count interrupt (TBI) | intended: timer A /200, data 13 = 1.058 ms | not enforced: IERA bit 5 is set but IMRA bit 5 is clear | $FA39BC-$FA39F4 |
| T4 video counter | address counter read after every 2nd DE event (timer B event count, data 2) | window of 2 lines | for the k-th interrupt after the base reload: `S + 2B(k-1) <= count <= S + 2Bk`, where S = base and B = 80 (ST high) or 160 (otherwise) bytes/line. A missed interrupt (hcount stepping by 4) also fails, because the window advances once per observed interrupt. Runs until `S + 2Bk >= S + $7BC0` | $FA3AC8-$FA3AFA |
| ROM read time | timer A ticks at 2.4576 MHz / 100 / 1 = **24576 Hz (40.69 us)** while summing 512 KB of ROM byte by byte | count with wait states on (saved at $2000) | count with mconfig bit 7 set must be **strictly less** (`cmp.l (a0),d0; bge` fails). There is no absolute minimum or maximum. The count is 16-bit: a loop longer than 2.67 s wraps and gives wrong results | $FA3CE4, $FA3BF8 |
| T6 settle | `dbra` x 33 before and after the 1772 read | none | no check; it only has to complete without a bus error | $FA3CA2 |

The ROM-time sequence starts with $20E.w = $FFFF ($FA3D18) and waits until
its high byte becomes 0, which happens at the first tick. Counting therefore
starts on a tick edge. Timer A's interrupt overhead is included in the
measured time.

The T4 screen-base table vadtbl ($FACE84) lists bases $002000, $004000,
$008000, $010000, $020000, $030000, ..., $080000, $100000, $200000, $300000
and $400000. The loop stops when `(entry >> 8) >= byte $205` (bits 23-16 of
the top of ST RAM, compared **signed**):
- 2 MB ($20): bases up to $100000 are tested;
- 4 MB ($40): bases up to $300000 are tested;
- 8 MB or 10 MB ($80, $A0, negative as signed bytes): **T4 is skipped
  completely**;
- between 4 and 8 MB: the table runs off its end into dmatbl and the DMA
  strings (see section 8).

Each base takes two VBL waits (one before writing the base, one to load it),
then about 99 (low/medium) or 198 (high) timer B interrupts. The counter is
read with `move.b` plus `movep.w`, without the NOPs the Falcon added ($FA3AD0).

## 6. Error messages

| Message | Condition | erflg0 bit |
|---|---|---|
| T0 MFP timer | timflg not 0 after timdel for any timer | 0 |
| T1 Vertical Sync | VBL time-out (unreachable, see above) | 1 |
| T2 Horizontal Sync | HBL time-out (unreachable) | 2 |
| T3 Display Enable | DE time-out (unreachable) | 3 |
| T4 Video Counter in Memory Controller | counter outside the window. Prints the counter, the window limit and the other limit | 4 |
| T5 PSG Bus Test / T6 1772 Bus Test | bus error | 5 |
| MCU msb (7) never set | bit 7 of $FFFF8000 reads 0 after being set | none, but goes straight to Fail |
| checksums do not match | ROM sums differ between the two runs; bit 7 is left **set** | none, Fail |
| wait states never turned off | second count >= first; bit 7 is left **set** | none, Fail |
| Wait states on / Wait states off / Read time for ROM = nnnn | always printed (hex tick count) | |

Fail turns palette 0 red and prints "Fail at cycle:". Pass is printed only if
`initflg` = $EA.

## 7. Differences from the Falcon TIMER.S

- The TT adds the ROM read-time and wait-state test ($FA3B8E-$FA3C2C,
  $FA3CE4).
- T4 reads the counter with `movep.w` and no NOPs. The Falcon uses byte reads
  with 7 NOPs "to avoid counter critical area".
- timdel loops 65496 times. The Falcon loads 215, but its dbra also uses only
  the low word.
- T4 stops with `bge` against byte $205. The Falcon uses `bgt` against
  `topram`.

## 8. Unresolved

- The meaning of bit 7 of $FF8001 on the TT MCU is inferred from the
  messages only ("wait states off", "MCU msb"). Nothing in the corpus
  confirms it.
- Which TT video modes set v_shf_mod bit 1 when this test runs in a TT mode
  is not checked. T4 assumes ST low, medium or high geometry (200 or 400
  lines).
- With 4 to 8 MB of ST RAM, vadtbl runs past its end. Bases are then taken
  from dmatbl ($0000xx, $1000xx, ...) and from the "DMA Port Test" string
  until a word's high byte is >= the top byte. The intended behaviour is
  unknown.

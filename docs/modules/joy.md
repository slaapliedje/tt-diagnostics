# P: printer port and joystick port test

Source: `src/joy.s` ($FA3F9A-$FA4200, data $FACF54-$FAD033). Notes in
`tools/notes/joy.py`. Falcon equivalent: `JOY.S` portst, up to the
STE game-port, paddle and light-gun parts, which the TT lacks.

## 1. Purpose, how to run it, step order

- The menu key `P` enters at portst ($FA3F9A).
- The cartridge jump table at $FA0032 enters at **joytst ($FA401C)**. That
  skips the title, the IPL 7 setup, the clearing of the error flags and the
  setup of a0/a1. With a0/a1 not set, the following PSG writes go to
  arbitrary addresses (see section 8).
- Atari's port test fixture is required: printer data are looped back, BUSY
  is driven from the fixture, and printer data are fed to the joystick lines.

Steps:

1. **Printer data, IPL 7** ($FA3FC0-$FA3FEE). For each bit 1, 2, 4 ... $80:
   - reg 7 = $C0, port A = $27, port B = bit;
   - platch: pulse GPIP0 low then high as an output;
   - reg 7 = $40 (port B input), port A = 0 (strobe low);
   - read port B: it must equal the bit. If not, that bit is set in erflg0.
2. **BUSY** ($FA3FF0-$FA401A). tcbusy with $80: GPIP0 must read 0. tcbusy
   with 0: GPIP0 must read 1. Failures set erflg1 bits 0 and 1.
3. **Joysticks, IPL 4** ($FA401C):
   - send IKBD $15 (interrogation mode);
   - port B $80: fire bit 7 of $23B must be set (J3);
   - port B $40: bit 7 of $23A must be set (J4);
   - walking 1: port B = $F8..$FF from joytbl; `(low nibble of $23B) |
     (joytbl << 4)` must equal joyval = 1, 2, 4 ... $80 (J0/J1).
4. Send IKBD $1A (disable joysticks), then 301 x wait. Then the buggy
   `clr.w` writes to $FF8808/$FF880A (see section 8).
5. Report, then Pass or Fail.

## 2. Hardware accesses

| Address | Width | R/W | Value | Purpose / failure | ROM |
|---|---|---|---|---|---|
| PSG reg 7 | b | W | $C0 / $40 | ports A+B output / A output, B input | $FA3FC8, $FA41AA |
| PSG reg 14 (port A) | b | W | $27, $20, 0 | strobe high (bit 5) / strobe low | $FA3FD0, $FA41BC, $FA41B2 |
| PSG reg 15 (port B) | b | W | test pattern | printer data out | $FA3FD8, $FA4084 |
| PSG $FF8800 | b | R | must equal the pattern | printer data in (P0) | $FA3FE2 |
| MFP DDR $FFFA05 bit 0 | b | RMW | 1 then 0 | GPIP0 temporarily an output | $FA418E, $FA41A0 |
| MFP GPIP $FFFA01 bit 0 | b | RMW, R | low/high pulse; expect 0 after $80, 1 after 0 | latch strobe; BUSY input (P1) | $FA4194, $FA419A, $FA3FF8, $FA400E |
| ACIA $FFFC00/02 | b | via ikbdput | $15, $16, $1A | IKBD commands | $FA4022, $FA41E2, $FA40B0 |
| $FF8808, $FF880A | w | W | 0 | **accidental** (a0 = psgwr): PSG mirror writes | $FA40C0, $FA40C4 |
| palette | w | W | $500 | Fail | $FA4164 |

## 3. Bus errors

- None are expected.
- The PSG mirror addresses $FF8808 and $FF880A must not bus-error. Word
  writes select register 0 and write 0 to it.

## 4. Interrupts

- The printer part runs at IPL 7, so no interrupts.
- The joystick part needs the keyboard ACIA interrupt (MFP channel 6, IPL 4).
  The keyboard handler at $FA12B4 stores the IKBD $FD joystick report at
  $23A/$23B.

## 5. Timing

- joystat ($FA41D2) sets $23A.w = $FFFF, runs a **10001-iteration dbra**,
  sends $16, then runs **another 10001-iteration dbra**.
- The IKBD must have answered with its joystick report by then; otherwise J2
  "Joystick time-out".
- The window is purely CPU-speed dependent (caches off; about 1 to 2 ms on a
  TT). The IKBD at 7812.5 baud needs about 3.8 ms for the 3-byte report, and
  ikbdput's transmit wait is 65480 polls.
- Both delays are needed: the report must have arrived by the end of the
  second delay.
- After the test: 301 calls of wait ($FA0810, 1000 subq loops).

## 6. Error messages

| Message | Condition |
|---|---|
| P0 Printer port error bbbbbbbb | erflg0: bits that did not loop back ('1' = bad, bit 7 first) |
| P1 Busy line error | erflg1 |
| J3 Left button line error | $23B bit 7 clear with port B $80 |
| J4 Right button line error | $23A bit 7 clear with port B $40 |
| J0 Joystick Port 0 error | direction bit error, low nibble of erflg3 |
| J1 Joystick Port 1 error | high nibble of erflg3 |
| J2 Joystick time-out | ACIA send time-out or no report |

## 7. Differences from Falcon JOY.S

- The TT has no NOPs before joystat (the Falcon added them "for COPS
  keyboards").
- The TT has no ikbdptr call, which causes the $FF8808/$FF880A bug.
- The TT has no game-port, paddle, light-gun or genlock tests.

## 8. Unresolved

- What the jump-table entry at joytst ($FA0032) does with uninitialised
  a0/a1 is unknown. It is probably a bug.
- The fixture schematic is unavailable. The wiring is inferred from the code.

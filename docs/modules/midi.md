# M: MIDI loopback test (`midi`, $FA2DA4-$FA2F9A, data $FAC668-$FAC706)

## 1. Purpose and sequence

Menu key **M**. Entry `miditst` ($FA2DA4). Identical to the Falcon `MIDI.S`. It needs a cable from MIDI OUT to MIDI IN.

1. Copy `minit` (30 bytes) to the MIDI buffer record at **$650**.
2. MIDI ACIA: master reset, then configure.
3. 8 passes (`index1` $28B): for each d2 = $00..$FF, `midout` then `midin`, and compare.
4. Pass, or decode the error and Fail.

Buffer record at $650 (Falcon layout): +0 ibufptr = $550, +4 size $80, +6 head, +8 tail, +$A low $10, +$C high $30, +$E obufptr = $5D0, +$12 size $80, +$14 head, +$16 tail, +$18 $20, +$1A $60, +$1C status.

## 2. Hardware access table

| address | width | R/W | value | purpose |
|---|---|---|---|---|
| $FFFFFC04 | B | W | $03 | master reset ($FA2DC8) |
| $FFFFFC04 | B | W | $95 | RX interrupt on, TX interrupt off, RTS low, 8N1, clock /16 (500 kHz / 16 = 31250 baud) ($FA2DCE) |
| $FFFFFC04 | B | R | bit 1 TDRE | polled before each write, with no timeout (`midout` $FA2E9A) |
| $FFFFFC06 | B | W | $00..$FF | transmit ($FA2EA4) |
| $FFFFFC06 | B | R | echo | read by the ACIA interrupt handler (excep $FA121A) into the $550 ring |
| $FFFFFA1F (timer A data) | B | W | 0 | after each received byte ($FA2EE4). A Falcon leftover, but a real register write |
| $FFFFFC04 | B | R | bit 7 IRQ | on failure; if still set, write $03 (the ACIA stays in reset) ($FA2E82) |
| $FFFF8240 | W | W | $500 | failure |

Status bits used: 1 TDRE, 4 FE, 5 OVRN, 6 PE, 7 IRQ. The status byte is saved at record+$1C ($66C) by `aciastat` and by the interrupt handler.

## 3. Bus errors

None expected or handled.

## 4. Interrupts

Reception depends on MFP channel 6 (ACIA, $118) and the handler at $FA121A that init installs. The handler also polls the keyboard ACIA and loops while GPIP bit 4 is low. The test does not enable channel 6 itself: it assumes init or the keyboard code left it enabled.

## 5. Timing

`midin`: 10000 polls of `midstat` per byte (a loop count, CPU/ROM-speed dependent). One byte at 31250 baud takes 320 µs, so there is a large margin.

## 6. Errors (`erflg2` $4A8)

| code | bit | trigger |
|---|---|---|
| M0 MIDI not received | 4 | no byte within 10000 polls (or a status error with none of FE/OVRN/PE) |
| M1 data mismatch | 3 | echo <> sent byte |
| M2 framing | 2 | status bit 4 |
| M3 parity | 1 | status bit 6. The message pointer is loaded but **not printed** (also in Falcon, $FA2E44) |
| M4 overrun | 0 | status bit 5 |

## 7. Differences from Falcon

None (only addresses). `putchr`/`wrapout` are unused.

## 8. Notes

The 7 bytes at $FAC6FF (`bpstbl`: 1,2,4,8,16,32,64) after the M0 string are the Falcon `SERIAL.S` `bpstbl`, unreferenced. By content they belong to the serial module.

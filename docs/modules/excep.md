# excep: exception and interrupt handlers ($FA0F8A-$FA1622, data $FAB8F0-$FABA1E)

Falcon equivalent: `EXCEP.S`. Handler for handler the same, with the
Falcon names. Differences: the TT's MFP USART handlers are live (the
Falcon commented them out), the fatal exceptions do not print an address,
and the keyboard decoder has no Control table. The scancode tables
`keytbl_norm/shift/caps` ($FA13DE-$FA155E) also sit in this module.

## 1. Purpose

No test of its own. Init (`vecinit`, $FA0176) copies three tables:

| Table | Copied to | Contents |
|---|---|---|
| `vectb1` $FAB8F0 | $008-$02C | vectors 2-11 |
| `vectb2` $FAB918 | $060-$07C | spurious, autovectors 1-7 |
| `vectb3` $FAB938 | $100-$13C | MFP #1 channels 0-15 (VR = $48) |

### CPU exceptions

| Vector | Exception | Handler | Action |
|---|---|---|---|
| $08 | bus error | `excep2` $FA0F8A | "EB Bus Error", access address, PC; RTE (see 3) |
| $0C | address error | `excep3` $FA1000 | same with "EA Address Error" |
| $10 | illegal instruction | `excep4` $FA1008 | "E9 Bad instruction fetch", halt |
| $14 $18 $1C $20 $24 | zero divide, CHK, TRAPV, privilege, trace | `excep5` $FA1010 | "E8 Exception error", halt |
| $28 | line A | `excep10` $FA1018 | "E9", halt |
| $2C | line F | `excep11` $FA1020 | "E9", halt |
| $30-$5C | (not installed) | 0 | a jump to address 0 |

"Halt" = red screen, CR/LF, message, then `excdon` ($FA1034), an endless
`BRA` to itself with the interrupt mask unchanged.

### Autovectors

| Vector | Level | TT source | Handler | Action |
|---|---|---|---|---|
| $60 | spurious | no DTACK/VPA in IACK | `spuri` $FA1036 | red, "E7 Spurious Interrupt", RTE |
| $64 | 1 | SCU software interrupt | `autov` $FA1048 | red, "E6 Autovector error", RTE |
| $68 | 2 | HSYNC | `hblanka` $FA1060 | `intflg` ($20C) := 0 |
| $6C | 3 | VME interrupter (SCU) | `autov` | E6 |
| $70 | 4 | VSYNC | `vblank` $FA105A | `lcount` ($29E) := 0 |
| $74 | 5 | SCC / IRQ5 | `autov` | E6 |
| $78 | 6 | MFPs / IRQ6 | `autov` | E6 |
| $7C | 7 | NMI / SYSFAIL | `autov` | E6 |

The MFPs and the SCC supply their own vectors, so levels 5 and 6 only
reach $74/$78 if an interrupt is acknowledged as an autovector.

### MFP #1 channels ($100 + 4 x channel)

| Ch | Source | Handler | Action |
|---|---|---|---|
| 0 | centronics busy | `cbusy` $FA1614 | `intflg` bit 0 := 0, ISRB bit 0 := 0 |
| 1 | RS232 DCD | `dcdint` $FA1606 | `intflg` bit 1, ISRB bit 1 |
| 2 | RS232 CTS | `ctsint` $FA15F8 | `intflg` bit 2, ISRB bit 2 |
| 3 | blitter done | `gpudon` $FA15F0 | ISRB bit 3 |
| 4, 5, 8, 13 | timers D, C, B, A | `timerin` $FA1582 | timing test, see 4 |
| 6 | keyboard/MIDI ACIA | `midikey` $FA121A | receive, see 2 |
| 7 | FDC / ACSI | `dskint` $FA120C | `intflg` bit 0; clears ISRB bit 0 (bug, see 7) |
| 9 | USART TX error | `txerror` $FA1104 | TSR -> `rsostat` ($28F), ISRA bit 1 |
| 10 | USART TX empty | `txrint` $FA10D4 | TSR -> `rsostat`; send `xmtbyt`+1 until $FF; ISRA bit 2 |
| 11 | USART RX error | `rxerror` $FA10F6 | RSR -> `rsistat` ($28E), ISRA bit 3 |
| 12 | USART RX full | `rcvrint` $FA10B6 | RSR & $70 OR'ed into `rsistat`, UDR -> `rcvbyt` ($28C), ISRA bit 4 |
| 14 | RS232 RI | `ringin` $FA10A8 | `intflg` bit 6, ISRA bit 6 |
| 15 | mono detect (GPIP 7) | `monomon` $FA1066 | ISRA bit 7, then RTE to `start` (restart) |

Handlers that other tests install:

| Handler | Installed by | Purpose |
|---|---|---|
| `hiresi` $FA107A | hires $FA4208 (channel 15) | monitor change in the H test: wait for VSYNC (SR $2200, `lcount`), then long write $00000600 to $FFFF8260 (ST shift mode 0, TT shift mode $0600 = TT high 1280x960), colour 0 = $003 |
| `horizbl` $FA1112 | timer $FA396C (timer B) | counts `intflg` down; at 0 clears IERA bit 0 |
| `timerac` $FA1576 | timer $FA3D02 (timer A) | `timout` ($20E) += 1 (word) |
| `be_tst` $FA0444 (init) | timer $FA3B56 | bus-error catcher |
| `vblank` $FA105A | ram, hflop (as $70) | VSYNC flag |

Never referenced in this ROM: `hblank` ($FA1136, colour-bar ISR with
`coltbl` $FA118C) and `timerav` ($FA155E, Falcon timer A time-out ISR).

## 2. Hardware access table

| Address | Width | R/W | Value | Purpose | ROM |
|---|---|---|---|---|---|
| $FFFF8240 | W | W | $500 | red screen on any error | $FA0F90, $FA1026 |
| MFP #1 ISRA/ISRB | B | W | bclr | software end of interrupt | each handler |
| $FFFFFA2B RSR, $FFFFFA2D TSR, $FFFFFA2F UDR | B | R/W | | USART handlers | $FA10B6-$FA110A |
| $FFFFFA07 IERA bit 0 | B | W | 0 | stop timer B interrupt | $FA1128 |
| $FFFFFA01 GPIP bit 4 | B | R | 0 = ACIA IRQ pending | loop in `midikey` | $FA1242 |
| $FFFFFC04/06 MIDI ACIA | B | R | status, data | `astatus`, `arcvrint` | $FA121E |
| $FFFFFC00/02 keyboard ACIA | B | R/W | status, data; 3 then $96 on error | | $FA122A, $FA1276 |
| $FFFF8240-$FFFF825E | W | W | `coltbl` | colour bars (unreferenced `hblank`) | $FA116C |
| $FFFF8260 (long) | L | W | $00000600 | TT high resolution (`hiresi`) | $FA1090 |

### Keyboard/MIDI receive (`midikey`, $FA121A)

Loop: MIDI ACIA status -> if IRQ and RDRF, store the byte in the MIDI
record ($650, midi module); keyboard ACIA likewise into `kbufrec` ($466).
An error bit (status bits 2-6) or IRQ without RDRF: master reset (3) and
control $96. Clear ISRB bit 6, repeat while GPIP bit 4 is low.

IKBD decoding (`arcvrint`, $FA1284): $F0-$F3 are completion codes only
while `kstate` bit 3 is set (keyboard reset test), else break codes;
$FC = time of day, 6 bytes -> `timestat` ($282); $FD = joystick, 2 bytes
-> $23A; $F8-$FB = mouse header (-> $49F) + 2 bytes. Shift make/break
$2A/$36/$AA/$B6 sets `kbshift` bit 7. Make codes go into the keyboard
buffer as scancode<<8 | ASCII (`keytbl_norm` + 128 if shifted); break
codes go to `brkcod` ($290) and the 8-byte queue $48C-$493.

## 3. Bus-error expectations

`excep2` ($FA0F8A) is the default bus-error handler. It prints the data
fault address (frame +$10) and the PC (frame +2) of a 68030 short or long
bus-fault frame, then:
- PC equal to the previous error (`errorpc`, $200): print it and halt.
- `wrflg` ($288) set (E utility): frame PC := `comlin` ($FA1630), SSW
  (frame +$A) &= $CEFF (no rerun of the data/instruction cycle),
  `errorpc` := 0, RTE. The E utility survives bus errors.
- Otherwise RTE with the frame unchanged. The 68030 reruns the faulted
  data cycle; if the fault is permanent it faults again at the same PC,
  is reported a second time, and the diagnostic halts.

Address errors (`excep3`) take the same path. A program counter fault
on an instruction fetch would rerun the fetch.

`excep2` also re-initialises the MFP USART (`rsinit`) and sets d7 =
$FFFF before printing; that flag is not used by init's sizing code (it
installs its own handlers).

## 4. Timer test interrupts (`timerin`, $FA1582)

Shared by timers A, B, C and D. The timing test passes the channel
under test in d0 (13 = A, 8 = B, 5 = C, other = D). If that timer's
in-service bit is set (A: ISRA 5, B: ISRA 0, C: ISRB 5, D: ISRB 4) it
clears it and clears `timflg` ($28A) bit 1. It always clears `timflg`
bit 0 ("interrupt arrived"). The timing test checks both bits, so the MFP
must be in software-EOI mode (VR bit 3, set by init) and set the
in-service bit on acknowledge.

## 5. Timing dependencies

- `hiresi` waits for a VSYNC interrupt with no time-out ($FA1088).
- `hblank` (unused) waits 34 DBRA loops per interrupt before changing
  the palette, so the change happens off screen.
- `midikey` loops while GPIP bit 4 stays low: an ACIA that keeps its
  IRQ asserted without a readable condition locks the CPU in the ISR.

## 6. Error messages

| Code | Text | Trigger |
|---|---|---|
| E6 | `Autovector error` | interrupt at $64/$6C/$74/$78/$7C |
| E7 | `Spurious Interrupt` | vector $60 |
| E8 | `Exception error` | zero divide, CHK, TRAPV, privilege, trace |
| E9 | `Bad instruction fetch` | illegal, line A, line F |
| EA | `Address Error` + ` Access Address: ` + ` Program Counter: ` | vector $0C |
| EB | `Bus Error` + addresses | vector $08 |

All turn the screen red. E6/E7 return; E8/E9 halt; EA/EB return (see 3).

## 7. Differences from the Falcon EXCEP.S; bugs

- Fatal exceptions (E8/E9) do not print the access address and PC.
- USART RX/TX handlers active (the S test uses them).
- No Control-key translation table.
- `dskint` ($FA1212): `BCLR #$80,ISRB` on a memory operand uses the bit
  number mod 8, so it clears ISRB bit 0 (centronics), not bit 7 (FDC).
  With software EOI the FDC in-service bit then stays set and blocks
  channels 0-7. Same bug in the Falcon source.
- `vmiderr` ($498) is never set and `astatus` never uses the vector it
  loads (also in the Falcon).

## 8. Unresolved

- Why `hblank`/`coltbl` and `timerav` are kept when nothing uses them
  (the colour test has its own code).

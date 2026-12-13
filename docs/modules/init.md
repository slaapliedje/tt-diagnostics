# init: power-up initialisation ($FA0000-$FA0828, data $FAB000-$FAB130)

Falcon equivalent: `INIT.S` (+ `INIT2.S`), whose start is marked "SWIPED
FROM INIT.TT". The RAM tests, the RS232 fatal-error printer, `setdsp`,
`setbps`, the MFP helpers and `initkey` match the Falcon routine for
routine, and the Falcon names are used. The memory sizing, VME probe, FPU
handling and vector set-up are TT-specific.

## 1. Purpose, entry and order of steps

### Entry points

| Address | Name | What |
|---|---|---|
| $FA0000 | `cartmagic` | `$FA52235F`: TOS "diagnostic cartridge" magic |
| $FA0004 | `diagentry` | `BRA start`. TT TOS (`STARTUP.S`, `reseth`) checks the magic right after its own `RESET`, loads a6 with a return address and jumps here |
| $FA0008 | `tosentry` | `Super(0L)` (GEMDOS $20), then falls into the first `jmptab` entry, which is the O (ROM) test. What this entry is for is not known |
| $FA0012 | `jmptab` | 14 x `BRA.W`: O C K M S A T D P\* I F J R H. Nothing in the ROM uses it. \*P goes to $FA401C, inside `joy`, not to the menu's P entry $FA3F9A |

TOS jumps to the cartridge **before** it writes CACR, VBR and TC
(`STARTUP.S` lines after `reset1`). So the 68030 is in its hardware-reset
state: caches off, MMU off, TT0/TT1 off. The diagnostic never touches CACR,
TC, TT0 or TT1 during init. Only VBR is written (0, $FA005E). The RAM test
($FA1ADC) and the colour test ($FA22EC) change CACR later. The a6 return
address from TOS is ignored: the diagnostic never returns to TOS.

### Sequence (start, $FA004A)

1. `SR = $2700`; DMA mode register $FFFF8606 := $0190 then $0090 (toggle
   bit 8 to reset the ACSI/FDC DMA, as TOS does with $0100/$0000);
   `RESET` instruction; `VBR = 0`; word $0001 to $FFFF8000 (mconfig).
2. RAM tests that use no RAM, no stack and no vectors ($FA0068-$FA0140).
   Subroutines are "called" with `lea ret,aN / bra x / jmp (aN)`.
3. Clear $8-$FFF, `sp = $1000`. Long write to $8FFFFC with the bus-error
   vector pointing at the next step; word $0002 to $FFFF8000 ($FA0156-$FA0170).
4. Copy the exception vectors (`vecinit`, $FA0176).
5. Find 1 KB of good RAM for the stack (`tststack`, $FA01CA).
6. Init MFP #1, enable its mono-detect interrupt, set up video and the
   console, clear the screen, print "Hello World" ($FA01EA-$FA0220).
7. ST RAM sizing; print "ST RAM size checked" ($FA0224-$FA029C).
8. Write the TT-RAM refresh register ($FA02AA).
9. TT RAM sizing ($FA02B2-$FA02E6). Nothing is printed.
10. "Looking for VME RAM" ($FA02EA-$FA0326).
11. "Looking for FPU" ($FA032A-$FA035E).
12. PSG and LMC1992 init, start a 100 Hz tone ($FA0362-$FA03D0).
13. "Checking Bus error handling" ($FA03D4-$FA0406).
14. `SR = $2400`, SCU masks, 301 x `wait`, timing test (T), `initkey`,
    then the menu at $FA0828 ($FA0408-$FA0440).

Every screen message also goes out of the MFP USART at 9600 bps (console
module), so a terminal on the serial port shows the whole sequence.

## 2. Hardware access table

### RAM tests before RAM is trusted ($FA0068-$FA0154)

All accesses are to ST RAM. No bus error handler is installed (the vector
table is not yet valid), so any bus error here crashes.

| Step | Address | Width | Pattern | Fail |
|---|---|---|---|---|
| all 0 / all 1 | $8 | W | d6 (always 0), then $FFFF; NOP between write and read | I1 |
| walking 1 | $8 | W | $0001..$8000 | I1 |
| walking 0 | $8 | W | $FFFE rotated left 16 times | I1 |
| disturbance | $8-$7FF := 0 (L), $800-$3FFFF := $FFFFFFFF (L) | L/W | $8-$7FF must still read 0 (word reads) | I2 |
| address | $8-$7FF | W | data = low word of address | I3 |
| complement | $8-$7FF | W | data = NOT low word of address | I3 |
| clear | $8-$FFF | L | 0 | - |

### Other registers and probes

| Address | Width | R/W | Value | Purpose / pass-fail | ROM |
|---|---|---|---|---|---|
| $FFFF8606 `dmactl` | W | W | $0190, $0090 | reset ACSI/FDC DMA, leave in read state | $FA0052 |
| $FFFF8000 `mconfig` | W | W | $0001 | unknown (TOS writes $0005/$000A here for 256K/1M parts) | $FA0062 |
| $008FFFFC | L | W | $0000FA5E | unknown; bus error tolerated, never read back | $FA0168 |
| $FFFF8000 `mconfig` | W | W | $0002 | unknown | $FA016A |
| $1FC00-$20000 (down to $1F000) | W | R/W | R-test `tstblk` patterns | stack RAM; none good = `fatal4` | $FA01CA |
| MFP #1 $FFFFFA01.. | B | W | IMR/IER/IPR/ISR/AER/DDR/GPIP := 0, VR := $48 | `initmfp` | $FA06A0 |
| MFP #1 IERA/IMRA bit 7 | B | W | set | channel 15 (GPIP 7 mono detect) enabled | $FA01F2 |
| $FFFF820A sync | B | W | $01 | `setdsp` | $FA0602 |
| $FFFF8201/8203 | B | W | $01, $00 | screen base $010000 | $FA0610 |
| $FFFF8205/8207/8209 | B | R | wait for $01, $00, $00 | video counter at screen start; **no time-out** | $FA061A |
| MFP #1 GPIP bit 7 | B | R | 0 = mono | choose mode | $FA063A |
| $FFFF8260 | B | W | 2 (mono, written twice) or 1 | ST shift mode | $FA0642 |
| $FFFF8262 (high byte) | B | W | 1 (colour only) | TT shift mode = ST medium | $FA0656 |
| $FFFF8240, $FFFF8246 | W | W | $003, $666 | background, text colour | $FA065C |
| MFP #1 TCDCR/TDDR/UCR/RSR/TSR | B | W | $11, rsrate (2), $98, 1, 1; read UDR | USART 9600 bps 8N2 | $FA066A |
| ST RAM $0FFFFC..$9FFFFC step $100000 | L | W then R | d0 (low word $FA5E) | ST RAM sizing, see 2.1 | $FA0242 |
| $FFD000E0 | W | W | d0 (don't care) | TT-RAM refresh rate $E0; bus error expected | $FA02AA |
| $01000000.. step $100000 | W | W then R | $FA5E | TT RAM sizing, see 2.2 | $FA02C6 / $FA82F4 |
| $FE7F0000 (VME A24 $7F0000) | W | W | $FA5E | VME RAM present if no bus error | $FA0308 |
| FPU (CPU space, CpID 1) | - | - | `FNOP` | line-F trap = no FPU | $FA033E |
| PSG $FFFF8800/8802 | B | W | reg 8,9,10 := 0; 7 := $C0; 15 := $C0; 14 := $66 | silence, ports out, floppies deselected | $FA036A |
| $FFFF8924/8922 microwire | W | W/R | mask $7FF, data $4E8 $554 $514 $486 $446 $401 | LMC1992: master/left/right 0 dB, treble/bass flat, mix DMA+PSG; waits for data = 0 and mask = $7FF, **no time-out** | $FA039E (audio $FA3712) |
| PSG regs 0,1,8,7 | B | W | period $04E2, volume 15 | 100 Hz tone on channel A | $FA03D0 (audio $FA33A4) |
| $00000000 | W | W | d0 | must bus-error, see 3 | $FA03EE |
| $FFFF8E01 SCU `sim` | B | W | $14 | enable levels 2 (HSYNC) and 4 (VSYNC); same as TOS | $FA040C |
| $FFFF8E0D SCU `svmeim` | B | W | $40 | enable level 6 (MFP); same as TOS | $FA0414 |
| $FFFFFC04 MIDI ACIA | B | W | 3 | master reset | $FA07CE |
| $FFFFFC00 keyboard ACIA | B | W | 3, then $96 | reset; /64, 8N1, RTS low, RX interrupt on | $FA07D8 |
| MFP #1 channel 6 | B | W | IER/IMR set, vector $118 = `midikey` | keyboard/MIDI interrupts | $FA07EC |

In the `fatal` path the MFP USART is programmed directly: TCDCR $11,
TDDR 2, UCR $98, RSR 1, TSR 1, then 2000 DBRA loops ($FA0490-$FA04B4).
Output waits for TSR bit 7 with **no time-out** ($FA0546).

### 2.1 ST RAM sizing ($FA0224-$FA0292)

- Bus-error vector = `stsize_berr` ($FA0264).
- Probe: `move.l d0,(a0)`, 3 NOPs, `cmp.l (a0),d0` at a0 = $0FFFFC,
  $1FFFFC, ... $9FFFFC (the last long of each megabyte, 1 MB steps).
- Read-back mismatch: **I5 "Ram sizing error"**, fatal ($FA025A).
- No bus error up to and including $9FFFFC: 10 MB.
- Bus error at $2FFFFC: 2 MB. Bus error at $4FFFFC: 4 MB. ($AFFFFC is
  also tested but cannot occur.)
- Bus error at any other probe (1, 3, 5-9 MB): **I8 "Bus error sizing
  memory"**, fatal ($FA027C).
- Result: `topram` ($204) = $200000, $400000 or $A00000.

So the only valid ST RAM sizes are 2, 4 and 10 MB, and the memory
controller **must** raise a bus error for an access above the installed
ST RAM. Memory that wraps around without a bus error reads back the
pattern and sizes as 10 MB. The bus-error stack frame is not removed.

### 2.2 TT RAM sizing ($FA02B2-$FA02E6)

- Bus-error vector = `ttsized` ($FA02DC), which reloads sp from a6.
- Probe: `move.w #$FA5E,(a0)`, NOP (Rev 1.6: 4 NOPs), `cmp.w (a0),d0`
  at a0 = $01000000, $01100000, ... (the first word of each megabyte).
- The first mismatch or bus error ends the loop. a0 at that point is the
  end of TT RAM. It goes to `$208` ($FA02E6): $01000000 = no TT RAM.
- Upper limit: Rev 1.5 $02000000 (16 MB, loop at $FA02C6). Rev 1.6
  replaces the loop with `JSR $FA82F4` (bch2016), same probe, limit
  $41000000 (1024 MB).
- No alias check. TT RAM that is decoded incompletely (repeats) is
  sized too big. An empty TT RAM window must bus-error, or at least must
  not return $FA5E on a read straight after the write (a floating data
  bus that holds the last value would fake RAM).

### 2.3 VME RAM probe ($FA02EA-$FA0326)

One word write of $FA5E to $FE7F0000 (A24:D16 window at $FE000000, VME
address $7F0000). Nothing is read back.
- No bus error: `$238` := $5E (the low byte of d0). The V test uses
  this flag ($FA7DAC).
- Bus error (VME bus time-out): `$238` := 0 and "VME RAM not found". This
  is information only: the screen does not turn red.

### 2.4 FPU detection ($FA032A-$FA035E)

The line-F vector $2C is pointed at `nofpu`, then `FNOP` runs.
- FPU present: `FNOP` completes, nothing is printed.
- No FPU: the 68030 takes the line-F exception. `nofpu` restores sp and
  the vector, turns the screen red, prints "EF FPU not found" and goes
  on. A missing FPU therefore counts as a failure (the Falcon does not
  treat it as one).

For a re-implementation: the 68030 only takes the line-F trap if the
coprocessor interface access (CPU space, FC = 7, CpID 1) ends with a bus
error. If that cycle is acknowledged instead, the CPU will see a garbage
coprocessor response. Vectors $30-$3C (protocol violation, format error,
uninitialised interrupt) are still 0 at this point, so that would jump to
address 0 and crash.

## 3. Bus-error expectations

| Where | Vector | Access | Expected | If not |
|---|---|---|---|---|
| $FA0156 | `vecinit` | L write $8FFFFC | either | - (both paths continue) |
| $FA023A | `stsize_berr` | ST RAM probes | bus error only at $2FFFFC / $4FFFFC, or none | I8 (fatal) |
| $FA02A2 | `ttrefdone` | W write $FFD000E0 | bus error (TOS says it always faults) | - (both continue) |
| $FA02B2 | `ttsized` | TT RAM probes | bus error or mismatch above the end of TT RAM | - |
| $FA02F6 | `novmeram` | W write $FE7F0000 | either | - |
| $FA03E4 | `be_tst` | W write $00000000 | **bus error required** | I7, red screen, continue |
| everything else | `excep2` | - | no bus error | "EB Bus Error" + addresses |

`be_tst` ($FA0444) is the only handler that returns with RTE. It puts
back the default vector, sets d7 = -1, replaces the frame PC (offset 2)
with a6 (`be_ret`) and clears SSW (offset $A) bits DF, RC and RB (mask
$CEFF) so that the 68030 does not rerun the faulted write. The timing
test reuses it ($FA3B56). The other handlers drop the frame by
reloading sp from a6, or (ST RAM sizing) leave it on the stack.

The write to address 0: on the TT, $0-$7 is the ROM image of the reset
vectors and must not be writable.

## 4. Interrupts

- Init runs at IPL 7 until $FA0408, except that `tstblk` sets SR to $2600
  ($FA1B9C) while testing the stack area.
- `initmfp` ($FA06A0): MFP #1 VR = $48 (vectors $100-$13C, software
  end-of-interrupt mode), all interrupts off, AER = 0 (falling edge),
  DDR = 0. `initmfp2` ($FA0694, VR $58, vectors $140-$17C) is only used
  by the RTC test.
- MFP #1 channel 15 (GPIP 7, mono detect) is enabled at $FA01F2 with
  vector `monomon` ($FA1066). A falling edge (mono monitor connected)
  restarts the diagnostic at `start`, at any time after this point.
- $FA0408: SR = $2400 (levels 5-7), SCU system mask $14 (levels 2, 4),
  SCU VME mask $40 (level 6 = MFPs). The SCC (level 5) stays masked in the
  SCU. HSYNC and VSYNC are masked by the CPU (IPL 4).
- `initkey` enables MFP #1 channel 6 (ACIA) with vector `midikey`.

Vectors installed by `vecinit` ($FA0176) from the excep tables: $08-$2C
(10 longs from $FAB8F0), $60-$7C (8 from $FAB918), $100-$13C (16 from
$FAB938). Vectors $30-$5C, the TRAP vectors, MFP #2 ($140-$17C) and SCC
($180-$1BC) stay 0.

## 5. Timing dependencies

- `wait` ($FA0810): 1000 x `SUBQ.L #1,D0 / BNE`. It is not adjusted for
  CPU speed or cache state (the Falcon `WAIT.S` checks the clock). With
  caches off and the code in cartridge ROM, each call takes a few hundred
  microseconds on a real TT (estimate, not measured).
- `fatal`: 2000 `DBRA` loops after programming the USART ($FA04B4).
- 301 x `wait` before the timing test ($FA0426).
- These waits have **no time-out**: video counter = $010000 (`setdsp`,
  $FA061A); microwire shift done (audio $FA371C); USART transmit buffer
  empty in the fatal path ($FA0546). A missing or wrong device hangs here.
  Console output through `dsprs` does have a time-out ($A53C polls).

## 6. Error codes and messages

| Code | Message | Condition | Result |
|---|---|---|---|
| I1 | `RAM/data line error` | word at $8 reads back wrong | fatal |
| I2 | `RAM disturbance` | $8-$7FF not 0 after filling $800-$3FFFF with 1s | fatal |
| I3 | `RAM address check` | address or complement pattern wrong in $8-$7FF | fatal |
| - | (R-test error lines) | no good 1 KB in $1F000-$20000 | `fatal4`: print, restart |
| I5 | `Ram sizing error` | ST RAM probe read back wrong | fatal |
| I8 | `Bus error sizing memory` | ST RAM bus error not at 2 or 4 MB | fatal |
| - | `VME RAM not found` | bus error writing $FE7F0000 | info |
| EF | `FPU not found` | line-F trap on FNOP | red, continue |
| I7 | `Bus error not detected` | write to address 0 did not fault | red, continue |
| - | `Hello World`, `ST RAM size checked`, `Looking for VME RAM`, `Looking for FPU`, `Checking Bus error handling` | progress | - |

"Fatal": the message goes out of the MFP USART at 9600 bps 8N2 together
with the data written and read (16 binary digits each, if they differ)
and the address in hex. Then the screen turns red, $10000-$17FFF is
cleared, and the RAM tests restart from `tstd6` for ever. The screen
text is not drawn, because the console needs RAM. The retest pattern
`d6` is shifted left each time but starts at 0, so it stays 0 (same bug
in the Falcon source).

## 7. Differences from the Falcon INIT.S

- The Falcon sizes RAM by writing patterns at 512K/1M/4M; the TT probes
  each megabyte and relies on bus errors (2/4/10 MB only).
- TT RAM, VME RAM, the TT-RAM refresh write and `mconfig` writes are TT
  only. The Falcon's "breakpoint" palette writes are missing; the
  `mconfig` writes of 1 and 2 are in the same places and may be the TT
  equivalent (unconfirmed).
- No FPU: error (red) on the TT, information on the Falcon; the TT does
  not redirect vectors $34/$3C (the Falcon's Rev 1 COMBEL workaround).
- No "Ok" messages, no IDE reset, no DSP. The TT prints "Hello World".
- Bus error test: the TT uses the Falcon's "OLD STe TEST" version with
  the a6 resume address and the SSW fix-up.
- The console USART is the MFP (the Falcon uses the SCC).

## 8. Unresolved

- Why word $0001 and $0002 are written to $FFFF8000 ($FA0062, $FA016A)
  and what the TT memory controller does with them. TOS writes $0005 or
  $000A there. A re-implementation should at least not let these values
  break ST RAM addressing.
- Why $0000FA5E is written to $8FFFFC ($FA0168).
- `$294` := $8000 and `$298` := 4 ($FA01F6, $FA01FE) are never read by
  any module.
- How `tosentry` ($FA0008) and `jmptab` ($FA0012) are meant to be used.
- The VME probe address $FE7F0000: why A24 $7F0000.
- The exact length of `wait` on a TT (depends on cartridge ROM wait
  states).

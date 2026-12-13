# V: VME bus tests (module `vme`)

ROM text $FA7DAC-$FA82A2, data $FADF7E-$FAE19A. The data starts with the
Xycom interrupt-handler table `xyvectb` ($FADF7E) and the expected-count
table `xyexpcnt` ($FADF9E).
The VME RAM detection runs in `init` ($FA02F4-$FA0326), and the RAM pattern
test is the `ram` module's SFA1BB8/SFA1DE6.

Rev 1.6 does not change anything in this module. Rev 1.4 has the same
instruction stream, with only the operand bytes (addresses) differing.

All register meanings below come from the code. Where I checked them, the
source is named: the corpus (ATARI_ST_TECH_REF V11/V19, see the README)
or the Zilog Z8530 data sheet. The corpus does not cover several of these
points, and some of its statements conflict with the code. Section 8 lists
those cases.

## 1. Purpose, operation and test order

The VME test checks two Atari "VME test PCBs", one per power-up:

* **Board 1: VME RAM** (1 MB or more at A24 $7F0000).
* **Board 2: a Xycom SCC card** (two Z8530 SCCs in A16 space) that generates
  vectored VMEbus interrupts at level 6.

Which test runs depends only on the flag at `$238`, which `init` sets at
power-up ($FA02F4-$FA032A):

```
init  $FA02EA  print "Looking for VME RAM"
      $FA02F4  a6 = sp; busvec = LFA0310
      $FA0302  a0 = $FE7F0000
      $FA0308  move.w #$FA5E,(a0)      ; A24 $7F0000, word write, no read-back
      $FA030A  $238 = $5E              ; no bus error -> "VME RAM present"
      LFA0310  (bus error) sp = a6, busvec = LFA0F8A, $238 = 0,
               print "VME RAM not found"
```

The operator selects `V` from the menu ($FAB130, dispatch $FAB156). V is also
in both automatic sequences, `ROLTFIVMDPSJ` ($FAB142) and `ROLTFIV` ($FAB14E).

`vmetst` ($FA7DAC):

1. **`$238` <> 0: VME RAM test** ($FA7DB4-$FA7E1A).
   * Clears the screen and prints "VME RAM test".
   * Installs the ram module's VBL blinker (LFA1EB2, `$4F6`=30, `$4F8`=0) and
     sets SR=$2200.
   * Runs SFA1BB8 with a0=$FE7F0000, a1=$FE8F0000, an error log from a6=$600
     down to a4=$538, and d7=1 so errors print as "R1 RAM address=".
   * SFA1DE6 prints the logged errors.
   * Prints PASS, or "Fail at cycle:" on a red background.
   * Sets SR=$2400 and returns. The Xycom test is not run.
2. **`$238` = 0: Xycom SCC card test** ($FA7E1C-$FA81C0).
   1. Probes the card. A bus error means "No VME board found in system".
   2. Prints "Generate VMEbus Interrupts using a Xycom SCC Card".
   3. Hardware-resets both Z8530s and prints " initializing 8530s".
   4. Writes the 20-register init table to all four channels.
   5. Saves vectors $C0-$CE and installs `xyvectb`, then prints " interrupt
      vectors established".
   6. Puts chip 1 channel A into local loopback and prints " 8530 in loopback
      mode".
   7. Sets WR2=$C0, WR1=$10 and WR9=$09.
   8. Prints " interrupt vector set to 0x" followed by RR2 (display only).
   9. Prints " enable level 6 VME interrupts", sets SCU `svmeim` bit 6 and
      SR=$2100.
   10. Prints "Pass: 0x00000000". The pass counter `nPassNo` is never
       incremented.
   11. Sends $2000 bytes, polled.
   12. Waits briefly, then compares the eight per-vector interrupt counters
       with `xyexpcnt`.
   13. On a failure, prints the eight counters as 8-digit hex, a red
       background and "Fail at cycle:". Otherwise prints "Pass".
   14. Restores the channel, `svmeim`, SR and the vectors.

The strings at $FAE098 ("To complete this test / 1.) Power down the system /
2.) Install the other VME test PCB / 3.) Power the system up and the test will
continue") and $FAE132 ("This ends the VME tests") are **never referenced**,
in Rev 1.4 as well. The operator swaps boards and powers up again by hand.
Since `$238` is only set at power-up, one boot tests one board.

## 2. VME access table

CPU addresses: A24:D16 is mapped at $FE000000-$FEFEFFFF and A16:D16 at
$FEFF0000-$FEFFFFFF (corpus V11 "VMEbus (Revision C.1)", `src/hardware.s`).
"Offset" is the address placed on the VMEbus.

**Widths.** Every Xycom access is a byte access at an odd address: a single
D08(O) cycle with DS0* only, data on D0-D7, LWORD* high. Every VME RAM access
is a word access at an even address: a single D16 cycle with DS0*+DS1*. The
code makes **no longword and no misaligned VME accesses**, so the 68030 never
splits a VME access into several bus cycles. `btst` and `tst.b` are single
byte reads.

The address-modifier codes are not visible in the code, and the corpus does
not cover them. The CPU is in supervisor mode throughout.

### 2a. VME RAM board (A24)

| ROM | Space | CPU address | VME offset | Width | R/W | Value | Purpose | Pass/fail |
|---|---|---|---|---|---|---|---|---|
| $FA0308 (init) | A24 | $FE7F0000 | $7F0000 | word | W | $FA5E | VME RAM detection | No bus error: `$238`=$5E, so V runs the RAM test. Bus error (handler LFA0310): `$238`=0, "VME RAM not found", so V runs the Xycom test. The data is never read back. |
| $FA1BD2 (ram, via $FA7DF2) | A24 | $FE7F0000 + 4n | $7F0000-$8EFFFC | word | W | pass 1 $AAAA, pass 2 $5555 | pattern fill | none (a bus error goes to `busvec`, see section 3) |
| $FA1BD4 | A24 | $FE7F0002 + 4n | $7F0002-$8EFFFE | word | W | pass 1 $5555, pass 2 $AAAA | pattern fill | none |
| $FA1BDC | A24 | $FE7F0000 + 4n | $7F0000-$8EFFFC | word | R | must equal the word written | verify | Mismatch: logged via SFA1DCC (`$4A6` bit 0, red), up to 20 entries |
| $FA1BF2 | A24 | $FE7F0002 + 4n | $7F0002-$8EFFFE | word | R | must equal the word written | verify | as above |

Each pass writes all 512K words, then reads all of them back. The order is:
pass 1 fill, pass 1 verify, pass 2 fill, pass 2 verify ($FA1BB8-$FA1BCE). The
board must decode at least A24 $7F0000-$8EFFFF. The address test SFA1C16 is
**not** run on VME RAM.

### 2b. Xycom SCC card (A16)

Register map, deduced from the handlers and the reset sequence. The data sheet
of the Xycom card is not available.

| A16 offset | CPU address | Z8530 register |
|---|---|---|
| $0001 | $FEFF0001 | chip 2, control (channel B by the A2 pattern) |
| $0005 | $FEFF0005 | chip 2, control (channel A by the A2 pattern) |
| $0009 | $FEFF0009 | chip 1 **channel B control** (the handlers for vector status 000-011 use it) |
| $000B | $FEFF000B | chip 1 channel B data |
| $000D | $FEFF000D | chip 1 **channel A control** (the handlers for vector status 100-111 use it) |
| $000F | $FEFF000F | chip 1 channel A data |

The pattern fits A1 = D/C (1 = data), A2 = A/B (1 = channel A) and A3 =
chip select (1 = chip 1). The chip 2 data ports ($03, $07) are never accessed.

The Z8530 is accessed indirectly: a WR0 write sets the register pointer, and
the next control access reads or writes that register. In the table, "ptr"
means a pointer write.

| ROM | CPU address | Offset | Width | R/W | Value | Purpose | Pass/fail |
|---|---|---|---|---|---|---|---|
| $FA7E26 | $FEFF000D | $000D | byte | R | any | **Board probe** (chip 1 A RR0) | Bus error: `xycnobd`, "No VME board found in system", red, return |
| $FA7E54 | $FEFF000D | $000D | byte | R | any (ignored) | dummy read to resync the pointer | must not bus-error |
| $FA7E5E | $FEFF000D | $000D | byte | W | $09 | ptr = WR9 | |
| $FA7E6A | $FEFF000D | $000D | byte | W | $C0 | WR9 = force hardware reset (chip 1) | |
| $FA7E72 | $FEFF0005 | $0005 | byte | R | any (ignored) | dummy read (chip 2) | must not bus-error |
| $FA7E7C | $FEFF0005 | $0005 | byte | W | $09 | ptr = WR9 | |
| $FA7E88 | $FEFF0005 | $0005 | byte | W | $C0 | WR9 = force hardware reset (chip 2) | |
| $FA7EAA (×40) | $FEFF000D | $000D | byte | W | `xyinitab`, 40 bytes | chip 1 A init (table below) | |
| $FA7EC0 (×40) | $FEFF0009 | $0009 | byte | W | `xyinitab` | chip 1 B init | |
| $FA7ED6 (×40) | $FEFF0005 | $0005 | byte | W | `xyinitab` | chip 2 init | |
| $FA7EEC (×40) | $FEFF0001 | $0001 | byte | W | `xyinitab` | chip 2 init | |
| $FA7F1C / $FA7F28 | $FEFF000D | $000D | byte | W | $0E, $02 | WR14 = $02: BRG source PCLK, BRG off | |
| $FA7F34 / $FA7F40 | $FEFF000D | $000D | byte | W | $03, $C0 | WR3 = $C0: Rx 8 bit, Rx off | |
| $FA7F4C / $FA7F58 | $FEFF000D | $000D | byte | W | $05, $E2 | WR5 = $E2: DTR, Tx 8 bit, RTS, Tx off | |
| $FA7F64 / $FA7F70 | $FEFF000D | $000D | byte | W | $0E, $12 | WR14 = $12: **local loopback**, PCLK | |
| $FA7F7C / $FA7F88 | $FEFF000D | $000D | byte | W | $0E, $13 | WR14 = $13: loopback, PCLK, BRG on | |
| $FA7F94 / $FA7FA0 | $FEFF000D | $000D | byte | W | $03, $C1 | WR3 = $C1: Rx on | |
| $FA7FAC / $FA7FB8 | $FEFF000D | $000D | byte | W | $05, $EA | WR5 = $EA: Tx on, DTR, RTS | |
| $FA7FCE / $FA7FDA | $FEFF000D | $000D | byte | W | $02, $C0 | WR2 = **$C0 interrupt vector base** | |
| $FA7FE6 / $FA7FF2 | $FEFF000D | $000D | byte | W | $01, $10 | WR1 = $10: Rx interrupt on all characters or special condition; no Tx or ext/status interrupt | |
| $FA7FFE / $FA800A | $FEFF000D | $000D | byte | W | $0F, $B8 | WR15 = $B8: break, CTS, sync, DCD ext/status sources (inert, WR1 bit 0 = 0) | |
| $FA8016 / $FA8022 | $FEFF000D | $000D | byte | W | $09, $09 | WR9 = $09: MIE + VIS (status low, NV=0) | |
| $FA8038 | $FEFF000D | $000D | byte | W | $02 | ptr = RR2 | |
| $FA8040 | $FEFF000D | $000D | byte | R | $C0 expected | RR2 (channel A: unmodified vector), printed as hex | **display only**, never checked |
| $FA8098 | $FEFF000D | $000D | byte | R | bit 2 = 1 | RR0: Tx buffer empty, polled before each byte | **No time-out**: the test hangs if the bit never sets |
| $FA80A2 | $FEFF000F | $000F | byte | W | $FF,$FE..$00 repeated, $2000 bytes | A data: transmit, looped back internally | each byte must produce exactly one vector-$CC interrupt |
| $FA810C / $FA8118 | $FEFF000D | $000D | byte | W | $09, $00 | cleanup WR9 = 0 (MIE off) | |
| $FA8124 / $FA8130 | $FEFF000D | $000D | byte | W | $01, $00 | WR1 = 0 | |
| $FA813C / $FA8148 | $FEFF000D | $000D | byte | W | $0F, $00 | WR15 = 0 | |
| $FA8154 / $FA8160 | $FEFF000D | $000D | byte | W | $0E, $12 | WR14 = $12 | |
| $FA816C / $FA8178 | $FEFF000D | $000D | byte | W | $0E, $02 | WR14 = $02 (loopback off) | |
| $FA8184 / $FA8190 | $FEFF000D | $000D | byte | W | $0E, $03 | WR14 = $03 (BRG on) | |
| **Interrupt handlers** (run on vectored level-6 interrupts) | | | | | | | |
| $FA81C6 (`xytxb`, vec $C0) | $FEFF0009 | $0009 | byte | W | $28 | B WR0: reset Tx interrupt pending | any call is a failure (`icnt0`≠0) |
| $FA81D6 (`xystb`, vec $C2) | $FEFF0009 | $0009 | byte | W | $10 | B WR0: reset ext/status interrupts | failure (`icnt1`) |
| $FA81EE (`xyrxb` $C4 / `xyspb` $C6) | $FEFF0009 | $0009 | byte | W | $01 | B ptr = RR1 | failure (`icnt2`/`icnt3`) |
| $FA81F6 | $FEFF0009 | $0009 | byte | R | bits 6-4 | B RR1: framing, overrun, parity | |
| $FA8202 | $FEFF0009 | $0009 | byte | W | $30 | B WR0: error reset (only if RR1 & $70) | |
| $FA820A | $FEFF000B | $000B | byte | R | any | B data: discard | |
| $FA8218 (`xytxa`, vec $C8) | $FEFF000D | $000D | byte | W | $28 | A WR0: reset Tx interrupt pending | failure (`icnt4`) |
| $FA8226 (`xysta`, vec $CA) | $FEFF000D | $000D | byte | W | $10 | A WR0: reset ext/status interrupts | failure (`icnt5`) |
| $FA823C (`xyrxa` $CC / `xyspa` $CE) | $FEFF000D | $000D | byte | W | $01 | A ptr = RR1 | `xyrxa` is the expected one (`icnt6`); `xyspa` is a failure (`icnt7`) |
| $FA8244 | $FEFF000D | $000D | byte | R | bits 6-4 = 0 expected | A RR1 | |
| $FA8250 | $FEFF000D | $000D | byte | W | $30 | A WR0: error reset (only on error) | |
| $FA8258 | $FEFF000F | $000F | byte | R | the byte sent (not compared) | A data: read the received byte | |
| $FA8260 (all handlers) | $FEFF000D | $000D | byte | W | $38 | WR0: **Reset Highest IUS** | needed for the next interrupt |

**`xyinitab`** ($FAE171) is written to $0D, $09, $05 and $01 in that order,
40 bytes each. The writes are back to back, with no recovery NOPs (the
explicit sequences above put two NOPs after every write).

| # | Reg | Value | Meaning (Zilog Z8530; the corpus V19 bit lists agree where present) |
|---|---|---|---|
| 1 | WR4 | $44 | ×16 clock, 1 stop bit, no parity |
| 2 | WR3 | $C0 | Rx 8 bits, receiver off |
| 3 | WR5 | $E2 | DTR on, Tx 8 bits, RTS on, transmitter off |
| 4 | WR1 | $44 | W/REQ function = DMA request (not enabled), parity is special condition |
| 5 | WR6 | $00 | sync character |
| 6 | WR7 | $00 | sync character |
| 7 | WR9 | $00 | MIE off, no vector modification |
| 8 | WR10 | $00 | NRZ |
| 9 | WR11 | $56 | Rx clock = BRG, Tx clock = BRG, TRxC = output of BRG |
| 10 | WR12 | $04 | BRG time constant, low byte |
| 11 | WR13 | $00 | BRG time constant, high byte |
| 12 | WR14 | $02 | BRG source PCLK, BRG off |
| 13 | WR14 | $03 | BRG on |
| 14 | WR3 | $C1 | receiver on |
| 15 | WR5 | $EA | transmitter on, DTR, RTS |
| 16 | WR15 | $00 | no ext/status sources |
| 17 | WR0 | $10 | reset ext/status interrupts |
| 18 | WR0 | $10 | again |
| 19 | WR9 | $00 | MIE off |
| 20 | WR1 | $00 | all interrupts off |

The 41st byte ($FAE199 = 0) is padding to the even data boundary.

Baud rate: PCLK/(2·16·(4+2)) = PCLK/192. The card's PCLK is unknown, so the
rate is unknown. Because the test uses local loopback, the rate only matters
for timing (section 5).

### 2c. Local (non-VME) registers used by the test

| ROM | Address | Width | R/W | Value | Purpose |
|---|---|---|---|---|---|
| $FA8058 | $FFFF8E0D (`svmeim`, absolute short) | byte | R | saved to `oldVIM` ($852) | SCU VME interrupt mask |
| $FA805E | $FFFF8E0D | byte | R+W (`bset`, not a locked cycle) | bit 6 set | **enable VME IRQ6** (1 = enabled) |
| $FA819C | $FFFF8E0D | byte | W | `oldVIM` | restore |
| $FA7E06, $FA80EC, $FA7E42 | $FFFF8240 (palette 0) | word | W | $500 | red background on failure |

The test addresses `svmeim` through the absolute-short form `$8E0D`, which
sign-extends to $FFFF8E0D. The hardware must decode $FFFF8E0D (the
$FFxxxxxx mirror of the 24-bit I/O space) as the SCU register.

## 3. Bus-error expectations

| Where | Handler | Expected |
|---|---|---|
| $FA0308 (init) | LFA0310 (init): restores sp from a6 and busvec = LFA0F8A, then `$238` = 0 | A bus error is **expected when no VME RAM board is fitted**. Without one, the hardware **must** raise BERR on this A24 word write (bus timeout). If it does not, `$238` = $5E and V runs the RAM test against nothing. |
| $FA7E26 | `xycnobd` ($FA7E2E): sp = a6, busvec = LFA0F8A, "No VME board found in system", red, rts | A bus error is **expected when no card is fitted** in A16. Without a card, the A16 byte read must raise BERR. |
| $FA7E54-$FA8260 (rest of the Xycom test, including the interrupt handlers) | still `xycnobd` | **busvec is not restored on the success path** (bug). Any later bus error, on a VME access or anywhere else, lands in `xycnobd`. Because a6 still holds the sp of `vmetst`'s entry, it unwinds cleanly to the menu with "No VME board found in system", **but leaves `svmeim`, SR and vectors $C0-$CE modified** if the fault comes after $FA805E. busvec also stays pointing at `xycnobd` after the test returns. Whether the menu reinstalls busvec is outside this module. |
| VME RAM test ($FA1BD2-$FA1BF2) | the current busvec (normally LFA0F8A, the generic exception report) | No bus error may occur in A24 $7F0000-$8EFFFF. A board smaller than 1 MB, or one that faults, crashes into the exception report instead of failing cleanly. |

The bus-error time-out length is not set by the code. Corpus V11 gives 16 µs
from /AS without /DTACK, which I have not checked against Atari documents. The
68030 stacks a long bus-fault frame each time. The handlers discard it by
reloading sp, so the frame format does not matter.

## 4. Interrupts

**SCU state.**
* `init` writes `sim` = $14 ($FA040C: system mask levels 2 and 4) and
  `svmeim` = $40 ($FA0414: level 6).
* The Xycom test sets `svmeim` bit 6 again ($FA805E), which is a no-op unless
  something has cleared it, and runs at **SR = $2100** (IPL 1).
* It never touches `sim`, `svmei` ($FF8E07) or `svmes` ($FF8E0F). The level-3
  VME interrupter is not used. The corpus V11 "BUG51T" note about level 3 does
  not apply.

The code treats `svmeim` bit *n* = 1 as "VME IRQ*n* enabled" ($FA805E with the
message "enable level 6 VME interrupts", and `bset #5` "enable scc int" in the
scc test). Corpus V19 §2.2.6 says the opposite (0 = unmasked); the code
contradicts it. Corpus V11 says the level-6 line also carries both MFPs and the
level-5 line carries the SCC.

At IPL 1 the following interrupts also run during the test: HBL (level 2,
`sim` bit 2; vector $68 → LFA1060, `clr.w $20C`), VBL (level 4) and any
enabled MFP sources at level 6.

**Expected IACK.** The card asserts VME IRQ6. The TT must run a VMEbus
interrupt-acknowledge cycle for level 6 (IACK*, A01-A03 = 110) and return the
**8-bit status/ID from D0-D7** to the 68030 as the vector number. It must
**not** autovector.

The Z8530 is in WR9 VIS mode with status low, WR2 = $C0. The vector is
$C0 | (source << 1):

| Vector | Address | Z8530 source (Zilog status-low code) | Handler | Counter | Expected count |
|---|---|---|---|---|---|
| $C0 | $300 | ch B Tx buffer empty (000) | `xytxb` $FA81C2 | `icnt0` $858 | 0 |
| $C2 | $308 | ch B ext/status (001) | `xystb` $FA81D2 | `icnt1` $85C | 0 |
| $C4 | $310 | ch B Rx char available (010) | `xyrxb` $FA81E8 | `icnt2` $860 | 0 |
| $C6 | $318 | ch B special receive (011) | `xyspb` $FA81E2 | `icnt3` $864 | 0 |
| $C8 | $320 | ch A Tx buffer empty (100) | `xytxa` $FA8214 | `icnt4` $868 | 0 |
| $CA | $328 | ch A ext/status (101) | `xysta` $FA8222 | `icnt5` $86C | 0 |
| **$CC** | **$330** | **ch A Rx char available (110)** | `xyrxa` $FA8236 | `icnt6` $870 | **$2000** |
| $CE | $338 | ch A special receive (111) | `xyspa` $FA8230 | `icnt7` $874 | 0 |

`xyexpcnt` ($FADF9E) holds 8 longs: 0,0,0,0,0,0,$00002000,0. **Pass requires
all eight counters to be equal to these values.** The vector table must contain
the eight handlers at $300, $308 … $338, installed from `xyvectb` ($FADF7E) at
$FA7EF2-$FA7F0E and restored from `oldvecs` ($830) at $FA81A6. The odd vectors
($C1, $C3 …) are not touched.

**Other outcomes.**
* An **autovectored** level-6 IACK reaches vector $78 (LFA1048): "E6
  Autovector error", red, and the counters do not move, so FAIL.
* A **bus error during the IACK** (no DTACK from the card) makes the 68030
  take the spurious-interrupt vector $60 (LFA1036): "E7 Spurious Interrupt".
* A **wrong vector** reaches whatever is installed there.

The handlers end with WR0 = $38 (Reset Highest IUS) on chip 1, so the IUS bit
must clear for the next character to interrupt. They never look at RR3 or
chain sources: each interrupt needs its own IACK.

No time-out covers the interrupt phase. The only check is the count compare
after the delay at $FA80AC.

## 5. Timing dependencies

* **Transmit loop ($FA8098-$FA80A8)**: polls RR0 bit 2 with **no limit**.
  Total run time is about 8192 character times at the card's baud rate.
* **Tail delay ($FA80AC → SFA0810)**: 1000 iterations of `subq.l/bne`. When
  the loop ends, about two characters (≈20 bit times) are still in the
  transmitter and receiver, and their interrupts must arrive before
  `icnt6` is compared ($FA80BE…). On a real TT this delay is roughly
  0.25-1 ms, depending on cache state and ROM wait states. I have not measured
  it. **A re-implementation that runs this loop much faster than a real TT,
  or delivers VME interrupts late, can fail with `icnt6` = $1FFE/$1FFF.**
* VME RAM test: no timing dependency. Run time is about 2 M word cycles.
* Z8530 recovery: the explicit register writes are separated by two NOPs, but
  the `xyinitab` loops are not. A real VMEbus cycle is long enough. A fast
  emulation should still respect the Z8530 recovery time, or treat the card
  model as having none.

## 6. Messages and failure conditions

| Message | Address | Condition |
|---|---|---|
| "VME RAM test" | $FAE088 | `$238` ≠ 0 |
| "R1 RAM address=xxxxxxxx W:xxxx R:xxxx" (ram module strings) | $FABD74 | a read-back word in A24 $7F0000-$8EFFFF differs |
| "No VME board found in system" | $FAE152 | bus error on the A16 $000D probe (or any later bus error, see section 3); red |
| "Generate VMEbus Interrupts using a Xycom SCC Card" | $FADFBE | probe answered |
| " initializing 8530s" / " interrupt vectors established" / " 8530 in loopback mode" | $FADFF2/$FAE008/$FAE029 | progress |
| " interrupt vector set to 0x" + RR2 | $FAE042 | expect "C0"; not checked |
| " enable level 6 VME interrupts" | $FAE05E | progress |
| "Pass: 0x" + 8 hex digits | $FAE07F | always 00000000 |
| 8 × "xxxxxxxx " then "Fail at cycle:" | $FAB44B | any `icnt0-7` ≠ `xyexpcnt`; red |
| "Pass" | $FAB446 | counters match |

## 7. Differences from the Falcon

The Falcon has no VME. Its VAR.S still reserves `oldvecs`, `oldpsw`,
`oldVIM`, `nPassNo` and `icnt0-7` in the same order, so those names are used
here.

## 8. Unresolved, and conflicts with the corpus

* **Identity of the Xycom card**: the model, its PCLK (and so its baud rate),
  the A16 base jumpering (the code assumes base $0000), the interrupt-level
  jumper (the code assumes 6) and the D08(O)/D16 capability. The register map
  above is inferred from the code.
* **Chip 2 channel assignment** ($01 vs $05): inferred from the address
  pattern only. Chip 2 is only reset and initialised, so the assignment does
  not affect the result.
* **Interrupt priority between the MFPs and VME IRQ6** when both are pending
  at level 6, and how the TT chooses the IACK target. The corpus does not say.
* **AM codes** used by the TT for A16/A24 supervisor accesses. The corpus does
  not say.
* **Tail-delay margin** on real hardware (section 5): not measured.
* **Corpus V19 §2.2.6** says `svmeim` bits are 0 = unmasked; the code treats
  1 = enabled.
* **Corpus V19 WR0 description** is garbled. The command codes used here
  ($10 reset ext/status, $28 reset Tx IP, $30 error reset, $38 reset highest
  IUS) follow the Zilog data sheet.
* **Corpus V19 WR9 list** omits bits 2-0; VIS = bit 0 is from Zilog. The
  status-low vector table above is also from Zilog, since the corpus only says
  "bits V3-V1 encode source".
* **busvec left at `xycnobd`** after a successful test: whether this has
  visible effects depends on the menu (not my module).

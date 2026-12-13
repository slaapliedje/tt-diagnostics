# J: SCC (Z85C30) serial / LAN test (module `scc`)

ROM text $FA72D6-$FA7DAC, data $FADB40-$FADFBE. The Falcon equivalent is
`SCC.S` ("April 10, 89", taken from the TT), and the names follow it. The TT
version runs everything the Falcon comments out, and adds three parts: the
TT-MFP "D port" test, the SCC DMA tests, and the SCU interrupt enable. The last
two tables of the data section (`xyvectb` $FADF7E, `xyexpcnt` $FADF9E) belong
to the `vme` module; see vme.md.

## 1. Purpose and test order

The operator selects `J` from the menu. J is also in the automatic sequence
`ROLTFIVMDPSJ` ($FAB142). For a pass, loopback plugs must be fitted on SCC
port A (Serial 2), SCC port B (Modem 2), the LAN port and the TT-MFP serial
port ("D port").

| # | ROM | Step | Flag |
|---|---|---|---|
| 1 | $FA72D6 | "Testing SCC"; `nolan` (port A → RS-232); `sccreset` (WR9=$C0); clear `erflg0`..`rxstat` ($4A6-$4B2) | |
| 2 | $FA72FA | TT-MFP USART setup for the D port (19200 baud) | |
| 3 | $FA732A | `sccinit` A and B (9600 baud, Rx/Tx enabled) | |
| 4 | $FA733E | A internal loopback: WR14=$13, `sccasn`, WR14=$03 | `erflg0` |
| 5 | $FA7376 | B internal loopback | `erflg1` |
| 6 | $FA73AE | `dporttst`: TT-MFP USART loopback | `erflg1` (=1, shared) |
| 7 | $FA73B2 | A loopback-plug check: `sccibrk` (send break), `scclpbk` | `erflg2` (1 = no plug) |
| 8 | $FA73D0 | B loopback-plug check | `erflg3` |
| 9 | $FA73EE | `yeslan` (A → LAN); `sccidat`; `sccasn` | `erflg0` |
| 10 | $FA7418 | if LAN loop OK: `sccmcl` (DTR → DCD) | `erflg0` (8 or \|1) |
| 11 | $FA741C | `nolan`; then if plug on A: A async external loopback | `erflg4` |
| 12 | $FA7454 | if plug on B: B async | `erflg5` |
| 13 | $FA7488 | if plug on A: A modem lines (`sccmc`) | `erflg6` |
| 14 | $FA74BE | if plug on B: B modem lines | `erflg7` |
| 15 | $FA74F4 | WR2=$60; vectors $60-$6E; `svmeim` bit 5 = 1; `sccbuf` | |
| 16 | $FA752E | if plug on A: interrupt loop A (`scci`) | `erflg8` |
| 17 | $FA7560 | if plug on B: interrupt loop B | `erflg9` |
| 18 | $FA7592 | `svmeim` bit 5 = 0; DMA pointer register test | **no flag** |
| 19 | $FA75DC | if plug on A: DMA output (`sccdmao`) | `erflg10` |
| 20 | $FA762E | DMA input (`sccdmai`) | `erflg11` |
| 21 | $FA7670 | OR of `erflg0`-`erflg11`: "Pass", or red + "Fail at cycle:" | |

## 2. Hardware access table

SCC registers, with the A/B assignment as the code uses it (section 8):
* `sccbase` $FF8C81 = channel A control, $FF8C83 = A data.
* `sccbctl` $FF8C85 = channel B control, $FF8C87 = B data.

All SCC accesses are byte accesses. A register is selected by writing its
number to the control port (WR0 pointer), followed by the access. Routines get
the channel in a0 and use `(a0)` for control and `2(a0)` for data.

| ROM | Address | Width | R/W | Value | Purpose / failure |
|---|---|---|---|---|---|
| $FA7CC6-$FA7CDE `nolan` | $FFFF8800 / $FFFF8802 | byte | W sel 14, R, W | bit 7 := 1 | PSG port A bit 7 = 1: SCC A to RS-232 |
| $FA7CE0-$FA7CF8 `yeslan` | same | byte | | bit 7 := 0 | SCC A to LAN |
| $FA72FE | $FFFFFA9D TT-MFP TCDCR | byte | W | $11 | timers C, D prescale ÷4 |
| $FA7304 / $FA730A | $FFFFFAA3 TCDR / $FFFFFAA5 TDDR | byte | W | 2 / 2 | 2.4576 MHz/4/2 = 307.2 kHz → /16 = 19200 baud |
| $FA7310 | $FFFFFAA9 UCR | byte | W | $88 | ÷16 clock, 8 data bits, 1 stop bit, no parity |
| $FA7316 / $FA731C | $FFFFFAAB RSR / $FFFFFAAD TSR | byte | W | 1 / 1 | receiver / transmitter enable |
| $FA7322 | $FFFFFAAF UDR | byte | R | | dummy read |
| $FA7CFE-$FA7D16 | RSR, UDR, RSR, UDR | byte | R | | flush (each followed by SFA0810) |
| $FA7D24 | RSR | byte | R | & $CE must be 0 | else "NOT ABLE TO CLEAR D  PORT REGISTERS" |
| $FA7D30 | TSR | byte | R | bit 7 must be 1 | same message |
| $FA7D3E | UDR | byte | W | 0..255 | D port transmit |
| $FA7D44 | TSR | byte | R | bit 7 within 65536 polls | "Transmitter time out on D port" |
| $FA7D62 | RSR | byte | R | bit 7 within $1000000 polls | "Port D has no loopback connecter" |
| $FA7D80 | (RSR value) | | | & $70 = 0 | "RECEIVE STATUS ERROR ON D PORT" |
| $FA7D88 | UDR | byte | R | = byte sent | "DATA COMPARE ERROR ON D PORT" |
| $FA7CB4/$FA7CB8 `sccreset` | ctrl (a0) | byte | W | 9, $C0 | WR9 force hardware reset, then 65536 × dbra |
| $FA7C2A-$FA7C38 `sccinit` | ctrl | byte | W | 9,$40 (B) / 9,$80 (A) | channel reset, then `scctbl` |
| $FA7C46 etc. table loops | ctrl | byte | W | `scctbl`/`1`/`2`/`3` | see the tables below |
| $FA7344-$FA7354, $FA737C-$FA738C | ctrl | byte | W | 14,$13 / 14,$03 | local loopback on / off |
| $FA76C4/$FA76C8 `scclpbk` | ctrl | byte | W 0, R | RR0 bit 7 (break) within 65536 polls | else `erflg` = 1, "Port x has no loopback connector" |
| $FA76E2-$FA7744 `sccasn` | ctrl/data | byte | | WR0=$30; data 0..255; RR0 b2 within 65536 polls; RR0 b0 within $1000000 reads; RR1 & $70; data compare | bits in d6, see section 6 |
| $FA7746 `scrxmt` | ctrl/data | byte | R | RR0 bit 0 → read data | **no time-out** (the old Falcon version) |
| $FA775C-$FA77AC `sccmc` | ctrl | byte | | WR5 $68 → RR0 & $38 = 0; $E8 → RR0 & $38 = $18; $6A → RR0 & $38 = $20 | DTR-DCD / DTR-DSR / RTS-CTS |
| $FA77BE-$FA77F2 `sccmcl` | ctrl A | byte | | WR5 $68 → RR0 b3 = 0; $E8 → RR0 b3 = 1 | LAN DCD messages |
| $FA74FA/$FA74FE | $FF8C81 | byte | W | 2, $60 | WR2 vector base $60 |
| $FA7522 / $FA7592 | $FF8E0D `svmeim` | byte | R+W | bset / bclr bit 5 | enable / disable level-5 (SCC) interrupts at the SCU |
| $FA782C-$FA7850 `scci` | ctrl | byte | W | 15,0; 0,$10; 0,$10; 1,$13; 9,$09 | interrupt set-up |
| $FA7858 | data | byte | W | first `txbuf` byte | starts transmission |
| $FA788A/$FA788E | ctrl | byte | W | 9, $01 | MIE off |
| $FA75A0 | $FF8C15 `sccdmac` | byte | W (clr) | 0 | DMA off |
| $FA75A6 / $FA75AA | $FF8C01/03/05/07 | 4 bytes (movep.l) | W / R | $FFFFFFFF | pointer must read back unchanged |
| $FA75C2 / $FA75C6 | same | 4 bytes | W / R | 0 | same; failure prints "SCC DMA output:" only |
| $FA7A32-$FA7A44 `sccdmaset` | $FF8C07,05,03,01 | byte | W | address (LSB first in code order) | DMA pointer |
| $FA7A48-$FA7A5A | $FF8C0F,0D,0B,09 | byte | W | $200 | DMA byte count |
| $FA78DC/$FA78E0 | ctrl A | byte | W | 1, $C0 | W/REQ = DMA request on **transmit**, enabled |
| $FA78E4 / $FA78EC | `sccdmac` | byte | W | 1, then 3 | direction out (memory → SCC), enable |
| $FA78F8-$FA7912 | ctrl/data A | byte | R | RR0 b0 within 65536 polls; data → `rxbuf` | receive time-out → d6 bit 0 |
| $FA791C / $FA7922 | `sccdmac` | byte | R then W 0 | b7 = 0, b6 = 1 expected | b7 → "DMA Bus Error", b6 = 0 → "Non-zero DMA count" |
| $FA795A-$FA7966 | ctrl A | byte | W | 1,$60 then 1,$E0 | W/REQ = DMA request on **receive**, enabled |
| $FA796E / $FA7976 | `sccdmac` | byte | W | 0, then 2 | direction in, enable |
| $FA7988-$FA7992 | data/ctrl A | byte | W/R | `txbuf`, RR0 b2 within 65536 polls | transmit time-out → d6 = 1 |
| $FA79A6 / $FA79AE | `sccdmac` | byte | W 0 then R | b7 = 0, b6 = 1 expected | **the status must survive the write of 0** |
| $FA7A84 / $FA7A8A | $FF8C12 / $FF8C10 `sccdmar` | word | R | | DMA residue |
| $FA7A92-$FA7AA2 | $FF8C01/03/05/07 | byte | R | final pointer ($C88) | residue placement, see SFA7A7E |
| $FA7946/$FA794A, $FA79D4/$FA79D8 | ctrl A | byte | W | 1, 0 | W/REQ off |
| handlers $FA7B08-$FA7C1C | ctrl/data A/B | byte | | see section 4 | |

The SCU registers are reached with absolute long addresses
($FF8E0D: `bset #5,svmeim.l`).

**`sccdmac` bits** (`src/hardware.s`, consistent with the corpus "common DMA
layout"):
* bit 7: bus error (read)
* bit 6: count zero (read)
* bit 1: enable
* bit 0: direction (1 = memory → device)

The **DMA pointer must be a full 32-bit read/write register**: the test writes
$FFFFFFFF and expects to read it back. DMA tests use `txbuf` $878-$A77 and
`rxbuf` $A88-$C87 in ST RAM, 512 bytes each.

### SCC init tables (pairs register, value; Zilog meanings)

| Table | Address | Contents |
|---|---|---|
| `scctbl` | $FADF14 | 4,$44 (×16, 1 stop, no parity) · 3,$C0 · 5,$60 · 9,0 · 10,0 (NRZ) · 11,$50 (Rx/Tx clock = BRG, TRxC input) · 12,24 · 13,0 · 14,2 (BRG from PCLK) · 14,3 (BRG on) · 3,$C1 (Rx on) · 5,$68 (Tx on, DTR/RTS off) · 15,0 |
| `scctbl1` | $FADF2E | as `scctbl`, but 5,$70 / 5,$78 (send break) |
| `scctbl2` | $FADF48 | as `scctbl`, but 5,$E2 / 5,$EA (DTR and RTS on) |
| `scctbl3` | $FADF62 | 4,$44 · **1,$40** (W/REQ function = request, disabled) · then as `scctbl` (28 bytes) |

Baud rate: PCLK/(2·16·(24+2)). With PCLK = 8 MHz (corpus V11) this gives
9615 baud.

## 3. Bus-error expectations

The module installs no bus-error handler. No SCC, SCC-DMA, PSG or TT-MFP
access may fault. An SCC DMA bus error is reported through `sccdmac` bit 7,
not as a CPU bus error.

## 4. Interrupts

* **Vector base**: WR2 = $60 is written through channel A. WR9 = $09 sets MIE
  and VIS with status low, so vectors are $60 | (source << 1).
* **Vector table**: `sccvtb` ($FADB40) is copied to $180, $188 … $1B8
  (vectors $60, $62 … $6E) at $FA7502-$FA7520, in Zilog status order:
  | Vector | Source | Handler |
  |---|---|---|
  | $60 | B Tx empty | `scctxb` |
  | $62 | B ext/status | `sccstb` |
  | $64 | B Rx | `sccrxb` |
  | $66 | B special | `sccspb` |
  | $68 | A Tx empty | `scctxa` |
  | $6A | A ext/status | `sccsta` |
  | $6C | A Rx | `sccrxa` |
  | $6E | A special | `sccspb` again (as in the Falcon) |

  The vectors are **not restored** afterwards.
* **Level**: 5. The SCU VME mask `svmeim` bit 5 is set for the interrupt test
  only ($FA7522-$FA7592). The SR is not changed, so the menu's IPL (4 or
  lower) must let level 5 through. The SCC's IACK must return the SCC vector.
  An autovectored level 5 reaches $74 → "E6 Autovector error".
* **Tx handler** (`scctxe` $FA7B1E): sets `txiflg`, sends the next byte, or at
  the end sends WR0=$28 (reset Tx IP). Then `sccidn`:
  1. WR0=$38 (reset highest IUS).
  2. Reads **RR3 through channel A** ($FF8C81).
  3. Chains without a new IACK: bit 5 → A Rx, bit 2 → B Rx, bit 4 → A Tx,
     bit 1 → B Tx.
* **Rx handler** (`sccrxf` $FA7B8C): sets `rxiflg`. RR1 & $70 is ORed into
  `rxstat`, followed by WR0=$30. RR8 is stored at `rxptr`. Then `sccidn`.
* **Ext/status** (`sccsti`): sets `exiflg`, WR0=$10, WR0=$38.
* **Special** (`sccspb` $FA7BF2): always works on **channel B**. RR8 →
  `special`, RR1, WR0=$30, WR0=$38.
* **Pass condition** for `scci`:
  * `txptr` ends at $A78 (all 512 bytes sent);
  * `rxptr` ends at $C88 (all 512 received);
  * the data compares;
  * `txiflg` and `rxiflg` are set, otherwise "No Tx interrupt" / "No Rx
    interrupt" is printed (message only).
* **DMA**: the TT SCC DMA uses W/REQ of channel A. DMA completion is polled
  (`sccdmac`); no DMA interrupt is used.

## 5. Timing dependencies

Poll and delay counts as written in the code. "dbra" counts are loop
iterations, and the test needs each to be longer than the stated event.

| Where | Count | Must exceed |
|---|---|---|
| `sccreset` $FA7CBC | 65536 × dbra after WR9=$C0 | Z85C30 reset time |
| `sccasn` Tx wait $FA76EE | 65536 polls (WR0 write + RR0 read each) | 1 character at 9600 baud (1.04 ms) |
| `sccasn` Rx wait $FA7706 | $1000000 RR0 reads | 1 character |
| `scclpbk` $FA76C2 | 65536 polls | time to detect a received break (≥ 1 character) |
| `scci` `sccwait` $FA7862 | 65536 × dbra between checks of `txptr` | **1 character (1.04 ms)**; if the delay is shorter, the loop ends early with "Tx time-out" |
| `sccmc` / `sccmcl` | 65536 × dbra after each WR5 change | modem-line settling through the plug |
| `sccdmao` Rx wait $FA78F4 | 65536 polls per byte | 1 character |
| `sccdmai` Tx wait $FA7986 | 65536 polls per byte | 1 character |
| `sccdmai` end delay $FA79A0 | 65536 × dbra | the last ~2 characters received and DMA'd into memory before the DMA is disabled |
| `dporttst` Tx / Rx | 65536 / $1000000 polls | 1 character at 19200 baud (0.52 ms) |

A real TT has a large margin on all of these. Only an implementation where a
loop iteration takes well under about 20 ns would fail.

`scrxmt` has **no time-out**. An RR0 bit 0 that is stuck at 1 hangs the test.

## 6. Error codes and messages

**`sccasn`/`scci` d6 bits.** These are printed with `sccerr` ($FADB60) and,
for DMA, `sccdmam` ($FADBA0):

| Bit | Message |
|---|---|
| 0 | "Transmitter time-out" (in `sccdmao` this actually means a *receive* time-out) |
| 1 | "Receiver time-out" |
| 2 | "Non-zero DMA count" (DMA tests); "bad index--programming error" otherwise |
| 3 | "DMA Bus Error" (DMA tests); "bad index--programming error" otherwise |
| 4 | "Parity error" |
| 5 | "Overrun" |
| 6 | "Framing error" |
| 7 | "Data compare error" |

**`sccmc`**: "Port A/B modem control error: " followed by "DTR-DCD ",
"DTR-DSR " and "RTS-CTS " for bits 0-2.

Other messages:

| Message | Condition |
|---|---|
| "SCC A/B internal loopback: " | internal loopback errors |
| "Port A/B has no loopback connector" | no break seen |
| "LAN has no loopback connector" | LAN async error |
| "LAN ERROR: DCD IS ACTIVE WITHOUT RTS ON" | DCD = 1 with DTR off |
| "LAN ERROR: RTS IS ACTIVE BUT DCD IS NOT RESPONDING" | DCD = 0 with DTR on |
| "Port A/B async mode: " | external loopback errors |
| "SCC interrupt error:" | `scci` error |
| "No Tx interrupt" / "No Rx interrupt" | `scci` handler never ran |
| "SCC DMA output:" | DMA output error, **or** DMA pointer register failure (no flag) |
| "SCC DMA input:" | DMA input error |
| D port messages | see the table in section 2 |

"SCC test done" ($FADDD7) and `crlfm` ($FADC16) are unreferenced.

## 7. Differences from Falcon SCC.S

* **TT only**:
  * D port test (`dporttst`) and its TT-MFP setup.
  * DMA pointer test, DMA output and DMA input (the Falcon has the messages
    and the `sccdmam` table, but no code).
  * `scctbl3`, `sccresid`, `sccdmaset`.
* **Run on the TT, commented out on the Falcon**: `nolan`/`yeslan`, the port A
  plug test, A async, A modem lines, A interrupts, `bset #5,vmeim`.
* `scrxmt` is the old Falcon version with no time-out. The Falcon version
  reports "UNABLE TO EMPTY RECIEVER FIFO".
* `sccbuf` fills $E5 × 256 first, then $FF..$00. The Falcon does it the other
  way round.
* `scci` ORs $80 on a compare error; the Falcon uses `move.b`.
* The result goes to `dsppf` without the Falcon's `t_LAN` code.
* A D port error sets `erflg1`, the SCC B internal loopback flag. That flag
  has no message of its own, so a D port failure shows only its D port
  message.

## 8. Unresolved, and corpus conflicts

* **SCC A/B addresses.** Corpus V11 ("SCC Z85C30 SERIAL CONTROLLER") gives
  B = $FF8C81 and A = $FF8C85. Corpus V11 "SCC DMA REGISTERS" and the code
  give A = $FF8C81 and B = $FF8C85. The code is consistent with A at $FF8C81:
  `sccinit` sends the channel-A reset there, RR3 (channel A only) is read
  there, and the LAN, DMA and WR2 accesses all use it.
* **Corpus V19 RR3 bit list** is in reverse order (bit 5 = "Channel B
  External/Status"). The code follows Zilog: bit 5 = A Rx, bit 4 = A Tx,
  bit 2 = B Rx, bit 1 = B Tx.
* **Corpus V19 WR1 bit 5** says 0 = receive. The code (and Zilog) use 1 =
  receive ($E0 for DMA input, $C0 for output).
* Which RR0 input carries DSR on the TT: the code expects RR0 bit 4
  (SYNC/HUNT) to follow DTR through the plug. The corpus does not say.
* The required SCC IACK behaviour at level 5 (vector from the SCC rather than
  autovector) is inferred from the vector set-up. The corpus does not say how
  the TT acknowledges the SCC.

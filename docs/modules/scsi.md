# scsi: I - SCSI test, NCR 5380 + TT SCSI DMA ($FA4E9C-$FA592A, data $FAD14A-$FAD4E6)

Falcon equivalent: `SCSI.S`. It shares the test plan, the buffer sentinel
`scsispry` ($18010000), the message texts and many names (`scsitst`,
`rdshort`, `send6`, `selSCSI`, `resetSCSI`, `scsistat`, `scsi_ck1`,
`scsilock`, `scsistop`, `scsicdma`). The Falcon reaches its 5380 through
the ACSI DMA chip (`wdc`/`wdl`). The TT code drives the 5380 directly and
uses the TT SCSI DMA controller instead.

## 1. Purpose, operation, step order

Menu key **I**. It is the 14th entry of the test table at $FAB156 and also
the TOS-entry jump at $FA0036. It is a non-destructive read/write test: the
code reads block 0 (or blocks 0-63), writes the same data back, and reads
it again.

**Two SCSI targets are required:** ID 0 and ID 1. If ID 0 cannot be
selected, the test fails and stops. If ID 1 cannot be selected, the test
fails at the end.

`scsitst` ($FA4E9C) runs these passes:

1. Target 0, on-board ST RAM.
   - Buffers: `scsibuf` = $8000, `scsibuf1` = $20000 ($FA4E9C/$FA4EA4).
   - Prints "TESTING SCSI DRIVE ZERO / READING/WRITING TO ON BOARD ST RAM".
   - Writes the sentinels (§1a).
   - `resetSCSI` resets the bus.
   - `rdshort` sends READ(6) for block 0, 1 block. If selection fails, the
     whole test ends ($FA4EE2).
   - `rdprg_nc` does a PIO read into `scsibuf` and ignores the status
     ($FA4EEA). This absorbs the UNIT ATTENTION / CHECK CONDITION that a
     target returns after a bus reset.
   - Runs `scsiseq` ($FA4EEE).
2. Expansion ST RAM, only if `topram` ($204) is not $200000 ($FA4EF8):
   buffers $208000/$220000, message "READING/WRITING TO EXPANSION ST RAM",
   sentinels, `scsiseq`. There is no reset or preliminary read.
3. TT RAM, only if the TT-RAM end ($208) is not $01000000 ($FA4F4E):
   buffers $01208000/$01220000, "READING/WRITING TO EXPANSION TT RAM",
   sentinels, `scsiseq`.
4. Target 1, on-board ST RAM ($FA4F9E). Same as pass 1 with `d6` = 2, then
   it falls into `scsiseq` ($FA4FF0), whose `rts` ends the test.

`scsiseq`'s result is not checked. A failure in passes 1-3 prints its
message and "Fail at cycle", and the next pass still runs. Each pass that
succeeds prints "Pass" at row 0, column 66.

**1a. Sentinels.** Before each pass `$18010000` is written at three places:

| place | meaning |
|-------|---------|
| `buf-4` | underrun |
| `buf1+$8000` | 32 KB overrun |
| `buf1+$200` | 512-byte overrun |

The compare routines check them: `scsi_ck` ($FA5168) checks `buf-4` and
`buf1+$200`, and `scsi_ck1` ($FA519C) checks `buf-4` and `buf1+$8000`.

**`scsiseq` ($FA4FF0)**, one pass. The first error ends the pass.

| # | command | transfer | check |
|---|---------|----------|-------|
| 1 | `rdshort`: READ(6) $08, LBA 0, 1 block | `rdprg` -> buf (512 B) | status = 0 |
| 2 | `wrtshort`: WRITE(6) $0A | `wrtprg` <- buf | status = 0 |
| 3 | `rdshort` | `rdprg` -> buf1 | status = 0, then `scsi_ck` (512 B) -> "PRG MODE ... DO NOT COMPARE" |
| 4 | `rdlong`: READ(10) $28, LBA 0, 64 blocks | `rdprg` -> buf (32 KB) | status = 0 |
| 5 | `wrtlong`: WRITE(10) $2A | `wrtprg` <- buf | status = 0 |
| 6 | `rdlong` | `rdprg` -> buf1 | status = 0, then `scsi_ck1` (32 KB) -> "PRG MODE ... DO NOT COMPARE" |
| 7 | `dmaset_r0` (buf, $8000), `rdlong` | `rddma` | §4 |
| 8 | `dmaset_w0` (buf, $8000), `wrtlong` | `wrtdma` | §4 |
| 9 | `dmaset_r1` (buf1, $8000), `rdlong` | `rddma` | §4, then `scsi_ck1` -> "Pass" or "DMA MODE ... DO NOT COMPARE" |

### RAM targets

| pass | buf ($828) | buf1 ($82C) | condition | sentinel addresses |
|------|-----------|-------------|-----------|--------------------|
| 1 and 4 (ST) | $00008000 | $00020000 | always | $7FFC, $20200, $28000 |
| 2 (expansion ST) | $00208000 | $00220000 | `topram` <> $200000 | $207FFC, $220200, $228000 |
| 3 (TT RAM) | $01208000 | $01220000 | TT-RAM end <> $01000000 | $01207FFC, $01220200, $01228000 |

The same 32-bit buffer addresses are loaded into the SCSI DMA pointer, so
**pass 3 expects the SCSI DMA to read and write TT RAM** at $0120xxxx.
Each pass needs RAM up to at least `buf1+$8003`.

## 2. Hardware access table

### NCR 5380

The 5380 is reached with **byte accesses at even addresses
$00FF8780-$00FF878E** through `.l` absolute (24-bit alias) addresses. See §8.

| address (equate) | 5380 reg | W/R | values / bits used | where |
|------------------|----------|-----|--------------------|-------|
| $FF8780 `scsidat` | 0 Output Data (W) / Current SCSI Data (R) | W | CDB bytes, PIO write data | send6/send10, wrtprg $FA54D6 |
| | | R | PIO read data, status byte, message byte | $FA5510, $FA5770, $FA579C |
| | | RMW | `bset #6` (own ID 6) at $FA56A8; `or.b d6` (target ID bit) at $FA56D8 | selSCSI |
| $FF8782 `scsiicr` | 1 Initiator Command | W | $80 RST (reset); $00; $01 data bus; $0D BSY+SEL+data bus | $FA5666/$FA5672, $FA51DE, $FA56DE |
| | | RMW | `ori #$11` ACK+data bus, `andi #$EF` drop ACK, `bset/bclr #4` ACK, `andi #$F7` drop BSY | handshakes, $FA56EE |
| | | R | bit 6 AIP must become 1; bit 5 LA (retry if 1) | $FA56B8, $FA56C6 |
| $FF8784 `scsimod` | 2 Mode | W | $02 DMA mode; $00 off | $FA5578, $FA55A8, $FA5606 |
| | | RMW | `bset #0` arbitrate, `andi #$FE` | $FA56B0, $FA56E6 |
| $FF8786 `scsitcr` | 3 Target Command | W | 0 DATA OUT, 1 DATA IN, 2 COMMAND, 3 STATUS | everywhere |
| $FF8788 `scsiids` | 4 Select Enable (W) / Bus Status (R) | W | $00 (no selection IRQ) | $FA56A0 |
| | | R | bit 5 REQ (every handshake), bit 6 BSY (bus free / target answered) | |
| $FF878A `scsidma` | 5 Start DMA Send (W) / Bus & Status (R) | W | $00: start DMA send | $FA55B0 |
| | | R | bit 3 Phase Match (PIO loops end on 0) | $FA54CC, $FA5506, $FA5540 |
| $FF878C `scsitrx` | 6 | - | not used | |
| $FF878E `scsiirx` | 7 Start DMA Initiator Receive (W) / Reset Parity/Interrupt (R) | R | any: clear IRQ/parity | $FA54C0, $FA5572, $FA55A2, $FA55FA, $FA575E |
| | | W | $00: start DMA initiator receive | $FA5580 |

### TT SCSI DMA (`.w` absolute, $FFFF87xx)

| address | width | R/W | value | purpose | where |
|---------|-------|-----|-------|---------|-------|
| $FFFF8707,05,03,01 `sdmap3..0` | B | W | buffer address, LSB first | DMA pointer | setadma $FA5728-$FA573A |
| $FFFF870F,0D,0B,09 `sdmab3..0` | B | W | $00008000, LSB first | DMA byte count | $FA573E-$FA5750 |
| $FFFF8714 `sdmactl` | W | W | $0000 | stop (reset, and before each start) | $FA5660, $FA5588, $FA55B8, $FA5600 |
| | | W | $0002 then (preceded by $0000) | read: enable, direction in | $FA558E |
| | | W | $0001 then $0003 | write: direction out, then enable | $FA55B8/$FA55BE |
| | | R | bit 7 bus error -> fail; bit 6 count zero must be 1 | $FA55D2 |
| | | R | second read: bit 6 must now be 0 | $FA55F0 |

The residue registers ($FFFF8710/12) are never read, and the pointer and
count are never read back.

### Other hardware

| address | width | R/W | value | purpose |
|---------|-------|-----|-------|---------|
| $FFFFFA81 `mfp2` (MFP2 GPIP) | B | R | bit 7 and bit 5 sampled once ($FA55CE) | 5380 IRQ line / SCSI-DMA IRQ line (§4) |
| $FFFF8240 `palette` | W | W | $0500 (red) | failure background ($FA5852, $FA5864) |
| RAM buffers (table in §1) | L/B | R/W | sentinels and data | DMA/PIO targets and compares |

## 3. Bus-error expectations

The module installs no bus-error handler, and no access is expected to
fault. That covers the 5380 at $00FF8780-$00FF878E, the DMA registers,
MFP2, and the buffers in ST, expansion ST and TT RAM. A DMA-side bus error
is reported only through `sdmactl` bit 7, as "ERROR DMA MODE -BUS ERROR-"
($FA55D6 -> $FA58CC).

## 4. DMA set-up order, completion detection, interrupts

### Read (target to memory): `dmaset_r*`, `rdlong`, `rddma`

1. Pointer, 4 bytes, LSB first; then count $8000, 4 bytes, LSB first
   (before selection).
2. Arbitrate and select (§5), then send READ(10) by PIO. ICR is left at $01.
3. ICR = $00, TCR = $01 (DATA IN), read reg 7, MODE = $02 (DMA mode).
4. Write $00 to reg 7 (start DMA initiator receive).
5. `sdmactl` = $0000, then `sdmactl` = $0002.
6. `scsiwait`.

### Write (memory to target): `dmaset_w0`, `wrtlong`, `wrtdma`

1. Pointer and count, as above.
2. Select, then send WRITE(10). ICR stays $01 (assert data bus).
3. TCR = $00 (DATA OUT), read reg 7, MODE = $02.
4. Write $00 to reg 5 (start DMA send).
5. `sdmactl` = $0001, then `sdmactl` = $0003.
6. `scsiwait`.

In both cases the 5380 is started before the DMA controller is enabled.

### Completion: `scsiwait` ($FA55CA)

The code does not poll. It calls `wait100` (fixed delay, §5), then samples
MFP2 GPIP (d1) once and `sdmactl` (d0) once. **MFP2 interrupts are neither
enabled nor serviced**: no vectors or IER/IMR writes, and SR is not changed.
Only the raw GPIP levels count.

| sdmactl b7 | GPIP b7 | GPIP b5 | sdmactl b6 (1st read) | result | message |
|-----------|---------|---------|----------------------|--------|---------|
| 1 | x | x | x | fail | ERROR DMA MODE -BUS ERROR- |
| 0 | 1 | 0 | 1 | OK if the 2nd read of b6 = 0, else fail | -DMAC HAS NOT CLEARED COUNT ZERO- |
| 0 | 1 | 0 | 0 | fail | -DMAC HAS NOT COUNTED TO ZERO-MFP2 SEES BOTH SCSI AND DMAC INTERRUPTS- |
| 0 | 1 | 1 | 1 | fail | -DMAC HAS ZERO COUNT-MFP2 SEES SCSI IRQ- |
| 0 | 1 | 1 | 0 | fail | -DMAC HAS NOT COUNTED TO ZERO-MFP2 SEES SCSI INTERRUPT- |
| 0 | 0 | 0 | 1 | fail | -DMAC HAS ZERO COUNT-MFP2 SEES NO INTERRUPTS- |
| 0 | 0 | 0 | 0 | fail | -5380 OR SCSI DISK IS NOT RESPONDING- |
| 0 | 0 | 1 | 1 | fail | -DMAC HAS ZERO COUNT-MFP2 SEES DMAC IRQ- |
| 0 | 0 | 1 | 0 | fail | -DMAC HAS NOT COUNTED TO ZERO-MFP2 SEES DMAC INTERRUPT- |

What a re-implementation must present at the sample point after a good
32 KB transfer:

- **GPIP bit 7 = 1**: the 5380 IRQ, raised by phase mismatch when the
  target enters STATUS phase in DMA mode.
- **GPIP bit 5 = 0**: the SCSI-DMA interrupt.
- **sdmactl bit 7 = 0, bit 6 = 1**.
- **An immediate second read of sdmactl with bit 6 = 0.** Only `btst`
  instructions lie between the two reads, so the count-zero flag must
  behave as clear-on-read.

The success row (GPIP7 = 1, GPIP5 = 0) and the "BOTH" and "SCSI" rows read
consistently if GPIP7 is active-high and GPIP5 is active-low. Under that
reading, the four rows with GPIP7 = 0 have their DMAC/NO-INTERRUPTS texts
swapped. The messages are therefore not a reliable decode, but the table
above (the code's conditions) is exact.

After success ($FA55FA-$FA5616): read reg 7 (clears the 5380 IRQ),
`sdmactl` = 0, MODE = 0, ICR = 0, then `scsistat`.

## 5. Bus protocol and timing

### `wait` (SFA0810, init module)

A 1000-pass `subq.l #1/bne` loop. Atari's Falcon WAIT.S sizes its `wait`
as 2.5 ms. The TT uses a fixed count, so the real time depends on CPU
clock and cache. As an estimate, not measured: about 0.25 ms on a 32 MHz
68030 with the I-cache on.

### Delay loops built on it

| routine | definition | nominal (Atari) | where it is used |
|---------|-----------|-----------------|------------------|
| `wait100` ($FA5680) | 100 x `wait` (`moveq #99` + `dbra`), clobbers d0 | 250 ms | RST pulse width ($FA566E); the only wait for a DMA transfer ($FA55CA) |
| `wait400` ($FA568C) | 4 x `wait100`, clobbers d1 | 1 s | bus-reset recovery ($FA567A) |

**A 32 KB DMA transfer, including the target's seek, must finish within one
`wait100`.** A faster CPU shortens that window.

### Selection (`selSCSI`, $FA5696)

1. Wait for BSY = 0. **No time-out.**
2. Select-enable reg = 0, then `bset #6` on the data register, so the
   initiator arbitrates as **ID 6**, not 7.
3. MODE bit 0 = 1 (arbitrate). Wait for AIP. **No time-out.** Then 2 nops
   (the arbitration delay). If LA is set, start again.
4. TCR = 0; `or.b` the target bit (d6: 1 = ID 0, 2 = ID 1) into the data
   register.
5. ICR = $0D (BSY + SEL + data bus). MODE &= $FE. ICR &= $F7 (release
   BSY). 2 nops.
6. **Time-out: up to 100 x (BSY test twice + `wait`)**, nominally 250 ms.
   The target must assert BSY in that window; on time-out the error is
   "CANNOT SELECT SCSI DISK".
7. On success ICR = 0 and d0 = 0.

ATN is never raised, so there is no IDENTIFY message: the target must go
straight to COMMAND phase.

### Commands (`send6` $FA539E, `send10` $FA51D6)

- Set-up: TCR = 2, ICR = 1.
- Each byte: wait REQ = 1, write data, ICR |= $11, wait REQ = 0,
  ICR &= $EF.
- **No time-outs and no phase checks.** A target that stops asserting REQ
  hangs the test.
- CDBs:
  - READ(6)/WRITE(6): `08|0A 00 00 00 01 00`
  - READ(10)/WRITE(10): `28|2A 00 00 00 00 00 00 00 40 00`

### PIO data (`rdprg` $FA54EE, `wrtprg` $FA54B4, `rdprg_nc` $FA5528)

- TCR = 1 or 0, then read reg 7.
- Loop: wait REQ (no time-out). If Phase Match (reg 5, bit 3) = 0, go to
  STATUS. Otherwise move a byte and do ACK set, wait REQ = 0, ACK clear.
- There is no byte count: the transfer ends when the target changes phase.
  The sentinels catch overruns.

### Status (`scsistat` $FA5756)

- TCR = 3, read reg 7.
- Handshake the status byte, then the message byte. **TCR stays 3 during
  MESSAGE IN.**
- Status 0: Z is set and the test carries on.

## 6. Error messages and their conditions

Every error turns colour 0 red ($500 to $FFFF8240) and prints
"Fail at cycle:xxxxxxxx" (`scsifail` $FA5864 and `scsi_err` $FA5830).

| message (address) | condition |
|-------------------|-----------|
| ERROR - CANNOT SELECT SCSI DISK - ($FAD168) | no BSY from the target within 100 x `wait` ($FA5718) |
| ERROR - SCSI STATUS CODE - ssmm ($FAD14A) | status byte <> 0 after any checked transfer; ss = status, mm = message ($FA57BE). See the bug in §8 |
| ERROR PRG MODE -READ AND WRITE BUFFERS DO NOT COMPARE- ($FAD3E0) | `scsi_ck` / `scsi_ck1` mismatch or damaged sentinel after the PIO steps ($FA5030, $FA5074) |
| ERROR DMA MODE -READ AND WRITE BUFFERS DO NOT COMPARE- ($FAD3A8) | `scsi_ck1` mismatch or damaged sentinel after the DMA steps ($FA50C0) |
| ERROR DMA MODE -BUS ERROR- ($FAD38C) | `sdmactl` bit 7 |
| the 8 DMAC/MFP2 messages ($FAD18D-$FAD324, $FAD356) | the table in §4 |

There is no message for a hang. The REQ, BSY-free and AIP waits are
unbounded.

## 7. Differences from the Falcon SCSI.S

- **Controller access.** The Falcon reaches the 5380 through the ACSI
  `wdl`/`wdc` window and uses the ACSI DMA. Its completion is "MFP GPIP
  bit 5 low", polled for up to $1000 x `wait`.
- **Completion check.** The TT checks the 5380 directly, uses the TT SCSI
  DMA, and samples once after a fixed delay. It also checks MFP2 GPIP 7/5
  and the DMA control bits.
- **Extra coverage.** The TT adds the PIO-mode 512 B and 32 KB passes, the
  expansion ST RAM and TT RAM passes, and target ID 1.
- **Selection.** The Falcon times out the bus-busy wait ("TIME OUT - SCSI
  BUS ALWAYS BUSY"). The TT waits forever.
- **Status error.** The Falcon's `scsi_err` pops the status word; the TT's
  does not (the bug in §8).
- **Interrupt mask.** The Falcon runs with SR = $2700 during the test; the
  TT leaves SR alone.

## 8. Findings and unresolved points

- **Bug: non-zero SCSI status crashes.**
  - `scsistat` pushes the status word and then branches to `scsi_err`
    ($FA57BE). `scsi_err` ends in `rts` without popping it ($FA5862).
  - The return address therefore becomes `$00SS00FA`, where SS is the
    status. For CHECK CONDITION ($02) that is $000200FA, which is inside
    `scsibuf1` in the ST RAM pass.
  - A healthy target never triggers this: the post-reset UNIT ATTENTION is
    absorbed by `rdprg_nc`.
- **Error can go unnoticed.** The error stubs return `-d0`. If `sdmactl`
  reads $0000 in the "NOT RESPONDING" case, d0.l is 0 and the caller does
  not see an error, so the pass continues after the message.
- **Unresolved: 5380 byte lane.** The 5380 is addressed at even byte
  addresses ($FF8780 + 2n). The atari-st-tech corpus lists the TT 5380 at
  odd addresses $FF8781-$FF878F. `src/hardware.s` calls them "word
  registers". A TT that passes this cartridge must answer byte accesses at
  the even addresses. Whether a real TT also answers at the odd ones is not
  settled here.
- **Unresolved: DMA into TT RAM.** The corpus contradicts itself on whether
  the TT SCSI DMA can reach TT RAM: "DMA controllers CANNOT access TT-RAM"
  versus "SCSI DMA is 32-bit and can address TT-RAM". This cartridge clearly
  expects it to.
- **Unresolved: count-zero clear-on-read.** That `sdmactl` bit 6 clears on
  read is inferred from the two back-to-back reads ($FA55D2, $FA55F0). It
  is not confirmed by a datasheet.
- **Unresolved: GPIP5/GPIP7 polarity.** The polarity in §4 is inferred from
  which combination is accepted as success.
- **24-bit alias.** The 5380 accesses use 24-bit absolute addresses
  ($00FF87xx) while the DMA registers use $FFFF87xx. A re-implementation
  must alias $00FF8000-$00FFFFFF to the I/O page.
- **Unresolved: timing.** The actual length of `wait100` on a TT, and so
  the time a target has to finish a 32 KB transfer, has not been measured.

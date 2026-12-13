# D: ACSI/floppy DMA port test

Source: `src/dma.s` ($FA3D5C-$FA3F9A, data $FACEA2-$FACF54). Notes in
`tools/notes/dma.py`. Falcon equivalent: `DMA.S` dmatst. It is the same code,
but compiled out (`.if 0`) on the Falcon.

## 1. Purpose, how to run it, step order

Entry points: the menu key `D` and the cartridge jump table entry at $FA002E.
An ACSI loop-back test jig ("Drake's test jig") must be connected. The jig
stores the sectors written to it and returns them on the following read. No
ACSI device ID is sent: the first command byte is
`((sectors-1) << 6) | $10` for a write or `| $08` for a read.

1. Set DMA mode $80 and read $FF8604 to clear any FDC interrupt. Set PSG
   port A to $27 (drives deselected, strobe high) ($FA3D66-$FA3D78).
2. Fill $1000-$11FF with words equal to each address's low word. Write 1
   sector from $1000, read 1 sector to $1800, compare ($FA3D7E-$FA3DD4).
3. For each dmatbl entry ($1000, $1800, $2000, $4000, $8000, $18000,
   $20000, $40000, $50000-$F0000 in $10000 steps; 19 entries) below `topram`
   ($204, signed `cmpa.l`), do the same with 4 sectors (2 KB). The read goes
   to the entry + $800 ($FA3DDC-$FA3E4E).
4. The first error stops the test with Fail (red palette). Otherwise it
   prints Pass.

## 2. Hardware accesses

| Address | Width | R/W | Value | Purpose / failure | ROM |
|---|---|---|---|---|---|
| dmactl $FF8606 | w | W | $80 | select 1772 status register | $FA3D66 |
| dskctl $FF8604 | w | R | | clear FDC/HDC interrupt | $FA3D6E, $FA3EB2, $FA3ED4, $FA3F4E |
| PSG reg 14 | b | W | $27 | strobe high, floppies deselected | $FA3D72 |
| dmalow $FF860D, dmamid $FF860B, dmahigh $FF8609 | b | W | buffer address (low first) | DMA pointer | $FA3E6E-$FA3E7A |
| dmactl | w | W | read: $190, $090; write: $090, $190 | toggle the direction bit to clear the FIFO; select the sector count register | $FA3E9C, $FA3EA0, $FA3EBE, $FA3EC2 |
| dskctl | w | W | 1 or 4 | sector count | $FA3EA6, $FA3EC8 |
| dmactl | w | W | $088 / $188 | ACSI, A1 low (command byte) | $FA3EAC, $FA3ECE |
| dskctl | w | W | ((n-1) << 6) \| $10/$08 | command byte to the jig | $FA3EB4, $FA3ED6 |
| dmactl | w | W | $008 / $108 | start DMA read / write | $FA3EB8, $FA3EDA |
| MFP GPIP $FFFA01 bit 5 | b | R | must become 0 | ACSI/FDC interrupt = transfer done | $FA3EE8 |
| dmalow/mid/high | b | R | start + n x 512 | address counter after the transfer (D1) | $FA3F02-$FA3F14 |
| dmactl (status) | w | R | bits 2-0 = %001 | no DMA error, sector count 0, DRQ inactive (D3) | $FA3F2C |
| dmactl / dskctl | w | W, R | $88, then read | reset the HDC interrupt | $FA3F48, $FA3F4E |
| RAM $1000-$F0FFF | w/b | W, R | test buffers | DMA source and destination in ST RAM | |
| palette | w | W | $500 | Fail | $FA3E5C |

## 3. Bus errors

None expected, and no handler is installed.

## 4. Interrupts

None are used. Completion is detected by polling GPIP5. The MFP channel 7
interrupt is not enabled here.

## 5. Timing

- **D0 time-out ($FA3EDE):** 500 iterations of `subq.w / beq / btst.b
  #5,$FFFA01 / bne` while waiting for GPIP5 to go low. Each iteration
  includes one MFP read over the ST bus. The window is therefore about
  500 MFP-access times (very roughly 0.5 to 1 ms on a TT with caches off),
  not a fixed time.
- In that window the jig must take or deliver 512 or 2048 bytes. At ACSI
  speeds (about 1 to 2 MB/s) 2 KB needs 1 to 2 ms. A reimplementation with
  slow DMA or a slow interrupt line will report "D0 DMA time-out".
- There is no other timing check.

## 6. Error messages

| Message | Condition | erflg0 bit |
|---|---|---|
| D0 DMA time-out | GPIP5 still high after 500 polls | 0 |
| D1 DMA count error | address counter not equal to start + n x 512 | 1 |
| D3 DMA not responding | status & 7 is not 1 | 2 |
| D2 DMA data mismatch | read-back data differs | 7 |

D0, D1 and D3 can all be printed for the same transfer, because the count
and status checks still run after a time-out.

## 7. Differences from Falcon DMA.S

None in the code. The Falcon only prints "DMA Port Test NOT INSTALLED".

## 8. Unresolved

- The jig's exact behaviour (when it asserts IRQ, how the command byte is
  decoded) is not documented here.
- The time-out length depends on the MFP access time and has not been
  measured.

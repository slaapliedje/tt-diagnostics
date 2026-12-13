# Known issues in the TT diagnostic (Rev 1.5 / 1.6)

Bugs, weak spots and unfinished parts found while recovering the source: a
starting list for an improved version. Each item gives the ROM address and
the module doc with the details. They are kept in the source unchanged,
because the source must rebuild the original ROM byte-for-byte; fix them
once you start changing the code (see "Making a better version" in the
README).

## Crashes and hangs

| Where | Problem | Doc |
|---|---|---|
| scsi `scsistat` $FA5756 → $FA57BE | A non-zero SCSI status branches to `scsi_err` with the status word still on the stack. The final `rts` ($FA5862) returns to `$00SS00FA` (SS = status), i.e. into the weeds. The Falcon version pops the word. | scsi.md §8 |
| vme $FA7E26… | After the Xycom probe succeeds, `busvec` is not restored. Any later bus error lands in `xycnobd`, which unwinds to the menu but leaves `svmeim`, SR and vectors $C0-$CE modified. | vme.md |
| timer T1-T3 $FA3900-$FA39F4 | The time-out flag `timout` is only cleared by a timer A handler ($FA155E) that is never installed, and timer A's interrupt is disabled. A missing VBL, HBL or DE interrupt hangs the test with no message, even though the test was meant to report one. | timer.md |
| init $FA0362, audio $FA3712 | The microwire handshake waits forever, with no time-out; it hangs at power-up on hardware without a working microwire. | init.md, audio.md |
| ram `newdsp` $FA1D60 | Waits for VBL with no time-out. | ram.md |
| scsi | The bus-free, arbitration and REQ waits have no time-out. | scsi.md |
| scc `scrxmt` $FA7746 | No time-out; a receive-available bit stuck at 1 hangs the test (the old Falcon version). | scc.md |
| vme $FA8098 | The Xycom transmit loop has no time-out. | vme.md |
| init `setdsp` $FA061A | Waits for the video address counter with no time-out. | init.md |
| menu `~` key $FA0D76 | Jumps to whatever d4 holds (`movem.l d4,-(sp)` / `rts`). A debug hook, or a crash. | menu.md §8 |
| jump table $FA0032 | The cartridge-entry table points the P test at $FA401C, the middle of `joytst`, with a0/a1 not set up. | joy.md §8 |

## Wrong results

| Where | Problem | Doc |
|---|---|---|
| rtc `rtcint` $FA4638 | The handler reads RTC register B instead of C, so the interrupt flags are never cleared. It works on a real TT only because IRQ follows B. | rtc.md |
| rom $FA1F1C | The ROM-size compare uses a stale d0 (the country-table offset) as its loop count, so it compares (country×4)+1 longs. For USA only one long is compared. | rom.md §8 |
| color $FA2508 / $FA2372 | Screen 1 draws the colour bars at $30000 but points the shifter at $020000, so it shows whatever is at $20000. | color.md §7 |
| keybd $FA29A0 | `usrom` ($29A) is never set, so the U.S. keyboard legend shows only by accident. | keybd.md §7 |
| keybd / audio $FA363A | The break tone returns with d2 = 0, so released keys are never redrawn and stay highlighted. | keybd.md §7 |
| ram $FA1A06 | 64K-boundary errors are reported as R3, not R4; R4 is unreachable. | ram.md |
| ram / menu (Rev 1.5) | The MB printer `dspdec` handles 0-19 only, so 20 MB or more of TT RAM is shown wrongly. Fixed in Rev 1.6. | bch2016.md |
| ram | Only TT RAM gets the R1/R2 patterns, and aliasing above A16 is not detected. | ram.md |
| init TT-RAM sizing | There is no alias check: TT RAM that wraps instead of faulting is mis-sized. | init.md |
| vme | "Pass: 0x" always prints 0 (`nPassNo` is never incremented). The RR2 read is displayed but never checked. | vme.md |
| vme | The two-board procedure strings ("Install the other VME test PCB…", "This ends the VME tests", $FAE098/$FAE132) are never printed. The operator gets no instructions. | vme.md |
| scc $FA75A6 | An SCC DMA pointer read-back failure prints a message but sets no flag, so the test can still pass. | scc.md |
| scsi | The DMAC/MFP2 error messages mislabel the condition: DMAC and NO-INTERRUPTS are swapped. | scsi.md §8 |
| scsi | On the "NOT RESPONDING" path, if `sdmactl` reads 0 the error routine returns 0 and the pass continues. | scsi.md |
| hflop | The side-select test only re-reads side 0 without comparing data. In HD mode the 18-sector write from $2000 overlaps the read buffer at $4000. | hflop.md §8 |
| hflop $FA5CA8, $FA5D82, $FA69E8 | `dec0` sets d0, not `ftrk`; a word write that should clear `tempb` also clears `rndbyt`; `wrt_trk` returns d0 uncleared. | hflop.md §8 |
| hflop $FA630E | The index-wait time-out is 34464 polls, not 100000 (decremented as a word). | hflop.md |
| excep `dskint` $FA120C | `bclr #$80,ISRB` clears bit 0, not bit 7 (as in the Falcon). | excep.md §7 |
| joy $FA40C0 | `clr.w` through a stale a0 writes to $FF8808/$FF880A (PSG mirrors). | joy.md §7 |
| audio $FA3804 | `move.b $1e.w,d6` reads absolute $1E instead of the timer A data register (as in the Falcon; harmless). | audio.md §7 |
| menu | The RS232 loopback probe sends d1, not the CR it loads into d0. | menu.md §8 |

## Design limits worth revisiting

- **Timing is in uncalibrated loops.** `wait` ($FA0810) is 1000 × subq/bne,
  and most time-outs are loop counts run uncached from the cartridge ROM.
  Results change with CPU speed, cache state and ROM wait states. The table
  is in HARDWARE-REQUIREMENTS.md §6. Using MFP timers (as the floppy speed
  and RTC tests already do) would make the cart portable to accelerated TTs
  and clones.
- **One VME test per power-up**, chosen by a single A24 write at boot; the
  VME RAM range is fixed at $7F0000-$8EFFFF, and the Xycom card is the only
  supported interrupt source.
- **Hires test**: "HIGH RESOLUTION TEST NOT IMPLAMENTED AT THIS TIME" (sic),
  $FAD033.
- **Unused code and data** that could go: `coltb1` and the linear colour
  tables, `bpstbl`, several console routines (`bckspcs`, `dspln0`, `dspreg`,
  `dspwrds`, `p_sc_dwn`, `escv`, `escw`), `flopver`, `reseek`, `sccbaud`,
  `sccspa`, `hblank`, `timerav`, the NOPs at $FA0172.
- **Room to grow**: the diagnostic uses 64 KB, with data fixed at $FAB000.
  The ST cartridge window is $FA0000-$FBFFFF (128 KB), and the Falcon
  diagnostic 1.27b image is 128 KB; confirm that a TT cart of that size
  works before relying on it. The layout is set in `src/ttdiag.ld` and the
  Makefile's `ROMSIZE`.

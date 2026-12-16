# Known issues in the TT diagnostic (Rev 1.5 / 1.6)

The bug list that used to be here has been replaced by a full review of
the code: **[BUG-HUNT.md](BUG-HUNT.md)**. It has 122 findings, each traced
in the instructions with ROM addresses and code. Every entry of the earlier
list was checked there: none were wrong, but eight were described wrongly
and have been corrected. The details are per module group:

- [bughunt/core.md](bughunt/core.md): init, menu, exceptions, the E
  utility, console, and the Rev 1.6 patch
- [bughunt/floppy.md](bughunt/floppy.md): floppy, DMA port, joystick, hires
- [bughunt/io.md](bughunt/io.md): SCC, VME, SCSI, serial, MIDI
- [bughunt/system.md](bughunt/system.md): RAM, ROM, colour, keyboard,
  audio, timers, RTC

The bugs are kept in `src/` unchanged, because the source must rebuild the
original ROMs byte-for-byte (tag `v1.5-exact`). Fix them once you start
changing the code: see "Making a better version" in the README.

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

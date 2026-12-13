# hflop: F, floppy disk tests

Text `$FA592A-$FA72D6`, data `$FAD4E6-$FADB40`. Annotations are in
`tools/notes/hflop.py`.

Falcon equivalent: `reference/.../HFLOP.S`. The TT code is the original that
HFLOP.S was cut down from. Almost every routine matches HFLOP.S line for line,
so the labels are Atari's (`floptst`, `chkflp`, `floplock`, `flopcmds`,
`select`, `setporta`, and so on). Section 7 lists the differences.

## 1. Purpose and operation

The submenu is `floptst` at `$FA592A`, with the dispatch table `flptbl` at
`$FA59B4`. Keys `1`..`7` select a test. Any other key goes to `menuret`
(`$FA59D0`), which restores the normal VBL vector (`LFA105A`), deselects both
drives and returns to the main menu.

On entry, `floptst` does the following:
- It starts MFP timer A free-running (`TADR=$3F`, `TACR=1` for /4) as a random
  number source. The tests read `TADR` (`$FA592E`, `$FA5934`) to get it.
- It sets `fdat=$E5E5 fint=1 fsid=0 ftrk=0 fsct=1 fcnt=9 fdev=0`.
- It clears `erflg0` and `erflg1`.

| Key | Routine | Test |
|-----|---------|------|
| 1 | `flptst1` `$FA59FE` | Quick Test (also the only test run in auto mode, `flpauto` `$FA59E4`) |
| 2 | `flptst2` `$FA5B64` | Read analog alignment disk |
| 3 | `flptst3` `$FA5CB0` | Disk Interchange Test (needs drives A and B) |
| 4 | `flptst4` `$FA5EB6` | Disk Exerciser (runs until Esc) |
| 5 | `flptst5` `$FA60A4` | Check copy-protect tracks 80-82 |
| 6 | `flptst6` `$FA6148` | Speed test |
| 7 | `flptst7` `$FA6330` | Install disk drives (A and B type by hand) |

### Drive probe: `chkflp` (`$FA6378`)

`chkflp` runs on the first auto cycle (`$FA59EE`), or from the Quick Test if
`driva|drivb == 0` (`$FA5A14`). It works out the drive types as follows:

1. It restores drive A (`flopini`). If the restore wins, it sets `driva` bit 7.
   It does the same for drive B and `drivb` bit 7 (`$FA638E`-`$FA63AA`). If
   neither drive answers, it prints "No floppies" and returns.
2. For drive A it tests for high density:
   - It writes `$FFFF860E` = 3 (`$FA63DA`), sets `driva` bit 6, then calls
     `ftsthi`. `ftsthi` formats track 79 side 0 with 18 sectors and reads it
     back (`$FA6554`).
   - If that fails, it writes `$FFFF860E` = 0 and clears bit 6.
3. `fsidsel` (`$FA657C`):
   - Formats track 79 side 0 (9 or 18 spt) and writes sector 1.
   - Formats track 79 side 1, then reads sector 1 of side 0.
   - Returns 0 (cannot write), 1 (single sided) or 2 (double sided).
   - The caller then ORs 1 or 3 into `driva`. If the result is 0 it prints
     "Cannot write drive A", sets `erflg0=1`, turns the screen red and sets
     `driva` |= `$80`.
4. Drive B gets the same treatment without the HD test. Note that `drivb` is
   written with `move.b`, which clears bit 7 (`$FA644E`).

Status byte layout (`driva` `$27E`, `drivb` `$27F`): bit 7 = present (or
present but not writable), bit 6 = high density (drive A only), bit 1 = side 1
usable, bit 0 = side 0 usable. `flptst7` stores 1, 3 or `$43` directly.

### Quick Test: `flptst1`

For each installed drive:

- `tstdrv` (`$FA65FA`):
  - Runs `flopini`. If it fails, prints "Disk x: F0 Not selected" and sets
    `erflg` = 1.
  - Runs `tstsid` on side 0 (`$FA6670`): format, write, read and compare
    tracks 0, 1 and 79 (`trktbl` `$FAD536`).
  - If the drive is double sided, runs `fsidsl0`. If that returns 1, prints
    "FC Side select error" (`$FA6636`).
- `tstrnd` (`$FA6710`):
  - Picks a random track with `TADR & $3F`, so only tracks 0-63 can come up.
  - Tries up to 3 tracks to find one that formats.
  - Writes, reads and compares that track. On failure it sets bit 2 of `erflg`.

Pass or Fail is shown at column 50 of line 0 (drive A) or line 1 (drive B).
The test fails if `erflg0` or `erflg1` is non-zero. If either is set, it
prints the cycle "Fail" message through `dsppf` (`$FA5B30`).

### Alignment: `flptst2`

1. It prompts "Disk A or B?" and then for a track number (0-79, default 40).
   An entry above 79 prompts again.
2. It runs `flopini`. On failure it shows "FD Drive not ready".
3. It then loops on `rdtrack` (`$FA6B54`), a Read Sector Multiple (`$90`)
   from sector 1. The data and status are ignored.

Keys:
- up arrow and down arrow: side 1 and side 0;
- right arrow and left arrow: track +1 and -1;
- space: pause;
- Esc: quit.

### Interchange: `flptst3` (TT only)

1. It restores A and B.
2. On tracks 0, 39 and 79 (`trktb3` `$FAD539`), side 0, it formats each disk.
   It writes 9 sectors of `$AAAA` to drive A (`filla`) and 9 sectors of `$BBBB`
   to drive B (`fillb`).
3. The operator swaps the disks.
4. Drive A must now read all `$BBBB` (`$FA5DBC`). If the first mismatching
   word is `$AAAA`, it prints "Disks were not swapped!" (`$FA5DC8`). Drive B
   must read all `$AAAA` (`$FA5DFA`).
5. The test passes if the screen is not red afterwards (`chkred`).

### Exerciser: `flptst4`

It asks "Disk A or B?" and gets the number of sides from `driva`/`drivb`, or
from `chkside` if that byte is zero.

1. It formats all 80 tracks on each side. After 5 format errors per side it
   pauses (`$FA5F86`).
2. Each pass (`exloop` `$FA5FCC`):
   - takes a new random byte from `TADR`;
   - writes all tracks;
   - reads all tracks in the shuffled order `trkseq` (`$FAD4E6`) and compares
     them.
   - After 20 hard write or read errors it pauses (`$FA5FFA`, `$FA605E`).

The track count per side is always 9 sectors: `fcnt=9`, and `setden` is not
called.

### Copy protect: `flptst5`

1. It asks "Disk A or B?" and runs `flopini`. The result is ignored.
2. It formats and writes tracks 80, 81 and 82 on side 0, then reads them back.
   There is no data compare.
3. The first error fails the test: `dspfail`, "Copy protect tracks FAIL", red
   screen. Otherwise it shows PASS on a green screen.

The drive has to step to track 82, and seek-verify has to find ID fields on
tracks 80-82.

### Speed: `flptst6`

See section 5.

### Install: `flptst7`

The operator types `1`, `2` or `3` for each drive, which stores 1, 3 or `$43`
(`instlf` `$FA6484`). Any other key stores 0.

## 2. Hardware access table

`a6` = `$FFFF8606` (`dmactl`) throughout. `floplock` loads it at `$FA7028`.
Every access to `$FFFF8604` (`dskctl`) goes through `rwdelay` (`$FA72C4`),
which runs before and after the access.

| Address | Width | R/W | Value | Purpose / expected result | Where |
|---------|-------|-----|-------|---------------------------|-------|
| `$FFFF8606` dmactl | W | W | `$80` | select 1772 status/command register, read direction | `$FA6B84`, `$FA6C34`, `$FA6FBA`, `$FA71E8`, `$FA721C`, `$FA62FE`, `$FA711E` |
| `$FFFF8606` | W | W | `$82` | select 1772 track register | `$FA724E`, `$FA7174` |
| `$FFFF8606` | W | W | `$84` | select 1772 sector register | `$FA725E`, `$FA6F88` |
| `$FFFF8606` | W | W | `$86` | select 1772 data register (seek target) | `$FA7156`, `$FA71A0`, `$FA70E8`, `$FA717E` |
| `$FFFF8606` | W | W | `$90`,`$190`,`$90` | "toggle DMA data direction, leave in READ". Clears DMA status and FIFO, and selects the sector-count register | `$FA6B70`, `$FA6BDA`, `$FA6FA6` |
| `$FFFF8606` | W | W | `$190`,`$90`,`$190` | the same toggle, left in WRITE (sector count) | `$FA6CC4`, `$FA6DD8`, `$FA6EEE` |
| `$FFFF8606` | W | W | `$180` | select 1772 command/status register, write direction | `$FA6CD8`, `$FA6D04`, `$FA6DEC`, `$FA6E24`, `$FA6F02`, `$FA6F3A` |
| `$FFFF8606` | W | R | after `$90`/`$190` | DMA status. Bit 0 = 1 means no DMA error. If 0: floprd gives `e_dmasta` (F7), verify1 marks the sector bad, and format returns NE | `$FA6C1E`, `$FA6E18`, `$FA6F2E`, `$FA6FDE`; read and ignored at `$FA6BB4` |
| `$FFFF8604` dskctl | W | W | sector count | DMA sector count: `ccount` (read), 1 (write/verify), `$1F` (write track, "absurd") | `$FA6B7E`, `$FA6BE8`, `$FA6CD0`, `$FA6DE4`, `$FA6EFA`, `$FA6FB2` |
| `$FFFF8604` | W | W | 1772 command | see the command table below | `$FA72A2` (`wdiskct6`), `$FA72AC` (`wdiskctl`) |
| `$FFFF8604` | W | W | track/sector/data | 1772 track register = `dcurtrack`; sector register = `csect`; data register = destination track | `select` `$FA7236`, `hseek2` `$FA7156`, `go2track` `$FA719A` |
| `$FFFF8604` | W | R | 1772 status | Type I status: bit 7 motor on, bit 6 WP, bit 4 RNF (seek error), bit 3 CRC, bit 2 TRK00, bit 1 index. Type II/III status: bit 6 WP, bit 4 RNF, bit 3 CRC, bit 2 lost data | `$FA72B6`, `$FA72C0` |
| `$FFFF8609/860B/860D` dmahigh/mid/low | B | W | `cdma` bytes | DMA address. Written **low, mid, high**, in that order | `$FA726A`-`$FA7276`, `$FA6DC6`, `$FA6EDC`, `$FA6F94` |
| `$FFFF8609/860B/860D` | B | R | | DMA address after a read. Must equal `cdma_start + 512*count`, else `e_dmacnt` (F8) | `$FA6C64`-`$FA6C76` |
| `$FFFF860E` fdcdens | W | W | 3 / 0 | 3 = 16 MHz FDC clock + HD mode (HFLOP.S: "bit 0 = 16 MHz, bit 1 used to force high density"). 0 = 8 MHz, DD. Written as a word, so the data lands in `$FFFF860F`. Never read | `$FA63DA`, `$FA63EC`, `$FA7072`, `$FA7080` |
| `$FFFF8800` psgsel | B | W/R | `$0E` then read | select PSG register 14 (port A) and read its current value | `$FA7284`, `$FA728A` |
| `$FFFF8802` psgwr | B | W | old & `$F8` \| sel | port A bits 2..0, all active low. Bit 0 = side select (0 = side 1), bit 1 = drive A, bit 2 = drive B. Values used: A side 0 = `%101`, A side 1 = `%100`, B side 0 = `%011`, B side 1 = `%010`, deselect = `%110`. Written at IPL 7 | `$FA7296` |
| `$FFFFFA01` mfpgpip | B | R | bit 5 | 1772 INTRQ via the FDC/ACSI interrupt line, active low. Completion is polled until bit 5 = 0 | `$FA6B9A`, `$FA6C04`, `$FA6CEA`, `$FA6DFE`, `$FA6F14`, `$FA6FCC`, `$FA7204` |
| `$FFFFFA19` mfptacr | B | W | 1 / 0 / 7 / 0 | timer A: /4 free-running (random source); stop; /200 (speed test); stop | `$FA5934`, `$FA619A`, `$FA61E8`, `$FA621E` |
| `$FFFFFA1F` mfptadr | B | W/R | `$3F` / 8 | write: reload value. Read: current count, used as a random byte | write `$FA592E`, `$FA61A0`; read `$FA5FCC`, `$FA6716` |
| `$FFFFFA0F` mfpisra | B | W | bclr bit 5 | end of interrupt for timer A (software EOI) | `$FA62F0` |
| `$70` vblvec | L | W | `vbflop` / `LFA105A` | floppy deselect VBL routine; restored afterwards | `$FA7102`, `$FA7136`, `$FA59D0`, `$FA5B52`, `$FA63C6` |
| `$134` (MFP vector 13) | L | W | `ticka` | timer A interrupt, installed with `initint` (`SFA0760`, d0=13) and removed with `disint` (`SFA06E8`) | `$FA61AE`, `$FA6292` |
| RAM `$2000-$50BC` | | R/W | | `wbuf` write data and format prototype. An 18-spt format image is 12477 bytes and runs past `$4000` | |
| RAM `$4000-$63FF` | | R/W | | `rbuf` DMA read target | |

### 1772 commands issued

| Command | Byte | Routine | Notes |
|---------|------|---------|-------|
| Restore | `$00` \| rate | `restore` `$FA71C0` | No verify, spin-up enabled. Passes only if status bit 2 (TRK00) is set |
| Seek | `$10` \| rate | `hseek`/`hseek2` `$FA715E`, `unlok1` `$FA70F4`, `reseek` | No verify. Target track in the data register |
| Seek + verify | `$14` \| rate | `go2track` `$FA71AC` | Fails (`e_seek`) if status & `$18` (RNF or CRC) after the verify. Used before every read and write |
| Read Sector | `$80` | `floprd` `$FA6BF2`, `verify1` `$FA6FBE` | One sector per command |
| Read Sector multiple | `$90` | `rdtrack` `$FA6B88` | Alignment test only |
| Write Sector | `$A0` | `flopwr` `$FA6CDC` | One sector per command |
| Write Track | `$F0` | `erase` `$FA6DF0`, `fmtrack` `$FA6F06` | DMA sector count `$1F` |
| Force Interrupt | `$D0` | `reset1770` `$FA7220` | After any timeout |

Read Address (`$C0`), Read Track (`$E0`) and the Step commands are never used.

Seek-rate bits come from the DSB (`dseekrt`). The rate is 3 for DD (both
drives) and 0 for drive A in HD (`floplock` `$FA7078`/`$FA7086`). HD runs the
1772 at 16 MHz, so rate code 0 (6 ms at 8 MHz) gives 3 ms. That matches the
HFLOP.S note "high density floppy is 3 msec". The corpus gives
0=6/1=12/2=2/3=3 ms (`seekrate` system variable). HFLOP.S calls rate 3
"1.5 msec".

### Sequences

**Read Sector** (`floprd`):
1. Run `floplock`, `select` (port A, track register, sector register, DMA
   address) and `go2track` (seek+verify).
2. For each sector:
   - write `$90,$190,$90` to `$8606`;
   - write the sector count to `$8604`;
   - write `$80` to `$8606`, then `$80` to `$8604`;
   - poll GPIP5 (count `$40000`);
   - write `$90` to `$8606`, read `$8606`, check bit 0;
   - write `$80` to `$8606`, read `$8604`, check `& $1C`;
   - add `$200` to `cdma`, then run `select1` (sector register + DMA address).
3. At the end, read back the DMA address and compare it with `edma`.

**Write Sector** (`flopwr`): the same seek, then for each sector:
1. Write `$190,$90,$190` to `$8606`, then 1 to `$8604` as the sector count.
2. Write `$180` to `$8606`, then `$A0` to `$8604`.
3. Poll GPIP5, then write `$180` to `$8606` and read `$8604`.
4. Fail if the status `& $5C` (WP, RNF, CRC, LD) is non-zero. The DMA status
   is not checked on writes.

**Format** (`flopfmt`):
1. Hard seek (`$10`, no verify) to `ctrack`.
2. `erase`: a write track of 6915 zero bytes. Its result is ignored.
3. `fmtrack`: build an IBM track image and write it.
   - Track lead-in: 60×`$4E`.
   - Per sector: 12×`$00`, 3×`$F5`, `$FE` T S R `$02` `$F7`, 22×`$4E`,
     12×`$00`, 3×`$F5`, `$FB`, 512×data (`$E5E5`), `$F7`, 40×`$4E`.
   - Trailer: 1401×`$4E`.
   - Sectors are numbered 1..n in order. The interleave is unused.
4. After the write track, check the DMA status bit 0 and 1772 status `& $44`
   (WP, LD).
5. `verify1` reads every sector. Failures go into a zero-terminated list at
   `$2000`. A non-empty list gives `e_badsects` (-16).

**End of every operation** (`flopok`/`flopfail` into `unlok1` `$FA70E6`):
1. Write `dcurtrack` to the data register and issue Seek `$10`.
2. Set `desel` bit 7, install `vbflop` as the VBL routine, set SR=`$2200`.
3. `vbflop` (`$FA7112`) reads the 1772 status every VBL. When bit 7 (motor
   on) drops, it deselects the drives with port A = `%110` and restores the
   normal VBL vector.

**Drive init** (`flopini` `$FA6B14`):
1. Set `dseekrt=3`, `dcurtrack=0`, then run `floplock` and `select`.
2. Set `dcurtrack=$FF00` (recalibrate), then try Restore.
3. If Restore fails, seek to track 10 and Restore again.
4. Return NE with `e_seek` if TRK00 is never seen. The drive is then reported
   as "F0 Not selected".

## 3. Bus-error expectations

None. The module installs no bus-error handler. Every access is to standard
ST-compatible I/O (DMA/FDC, PSG, MFP) and to low ST RAM. None of these
accesses may fault.

## 4. Interrupts

- **FDC:** the code installs no interrupt handler. Completion is polled on
  MFP GPIP bit 5 = 0. `floplock` sets SR=`$2400`, which masks the VBL but not
  the MFP. `unlok1` sets SR=`$2200` and installs `vbflop` on the level 4
  autovector VBL (`$70`) to deselect the drive when the motor stops.
- **Timer A** (speed test only): MFP channel 13, vector `$134`, installed by
  `initint` (`$FA61AE`). The ISR `ticka` (`$FA62EA`) increments `a_timer` and
  clears ISRA bit 5 by hand, so the MFP is assumed to be in software-EOI mode.
  `disint` removes it at `$FA6292`.
- Outside the speed test, timer A runs at /4 with no interrupt use. The code
  only reads it as a random number source.

## 5. Timing dependencies

- **FDC command timeout** (`flopcmds` `$FA71D8`): a loop counter, not a time.
  - It is `$40000` (262144) iterations of `subq.l / btst GPIP / bne` if the
    1772 status shows the motor on.
  - It is `$60000` (393216) iterations if the motor is off (spin-up).
  - Read, write, write-track and verify always use `$40000`
    (`$FA6B90`, `$FA6BFA`, `$FA6CE4`, `$FA6DF8`, `$FA6F0E`, `$FA6FC6`).
  - On timeout: Force Interrupt `$D0`, then `e_nready` (-2), "FD Drive not
    ready". On a faster CPU or bus, these timeouts are shorter in real time.
  - A 1772 Type II command can legitimately take several revolutions: 6
    index pulses of spin-up, then up to 5 revolutions before RNF. The
    real-time length of the loop is therefore what matters.
- **`rwdelay`** (`$FA72C4`): `dbra` with 20 (21 turns) plus a save/restore of
  SR/d7, before and after every `$FFFF8604` access.
- **`reset1770`**: `dbra` 20 after `$D0`.
- **Speed test** (`flptst6`):
  1. Setup: timer A `TACR=0`, `TADR=8`, vector 13 = `ticka`. That gives
     2.4576 MHz / 200 / 8 = 1536 Hz, so 1 tick = 651.04 µs.
  2. Each loop:
     - `hseek2` to track 0 (`$FA61D2`). This Type I command keeps the motor
       spinning and makes status bit 1 the index signal.
     - `TACR=7` (/200).
     - `wtindh`: wait for index high, then `a_timer=0`.
     - `wtindl`, then `wtindh`: one full revolution, index edge to index edge.
     - Read `a_timer`, then `wtindl`, then `TACR=0`.
  3. Conversion (`cnvrt` `$FA62B0`): ms = ticks×651/1000, rounded to nearest
     (remainder ≥ 500 rounds up), then converted to BCD.
  4. Limits: the screen turns red if ms ≥ `$205` BCD (`$FA6228`) or ms ≤
     `$195` BCD (`$FA6230`). The pass window is therefore 196..204 ms, which
     is 301..314 timer ticks. The resolution is ±1 tick (0.65 ms), because
     the counter is cleared at an arbitrary phase of the timer.
  5. Index timeouts (`wtindh`/`wtindl`): `d5` is loaded with 100000 but
     decremented with `subq.w`, so the real limit is `$86A0` = 34464 status
     polls (`$FA630E`). On timeout: "Time-out waiting for index", red.
  6. The red screen is never cleared and no error flag is set. The result is
     for the operator to read off Max, Min and Current.
- **Random numbers:** `TADR` is read at `$FA5FCC` (exerciser data byte) and at
  `$FA6716` (random track). Timer A must be counting for these values to vary.

## 6. Error codes and messages

`curr_err` (`$7FA`) holds BIOS-style negative codes. `dspfail` (`$FA6798`)
compares the low byte and prints the message.

| Code | Condition | Message |
|------|-----------|---------|
| -6 e_seek | Restore found no TRK00, or seek-verify got RNF/CRC (`go2track`) | F4 Seek error |
| -17 e_dmasta | DMA status bit 0 = 0 after a read (`$FA6C2A`) | F7 DMA error |
| -8 e_rnf | 1772 status bit 4 | FA Record not found |
| -4 e_crc | 1772 status bit 3 | F9 CRC error |
| -18 e_dmacnt | DMA address after the read ≠ expected end (`$FA6C7E`) | F8 DMA count error |
| -2 e_nready | GPIP5 timeout | FD Drive not ready |
| -13 e_wp | 1772 status bit 6 | F5 Write Protected |
| -15 e_ld | 1772 status bit 2 | FB Lost data |
| -11 e_read | other read failure | Error reading |
| -16 e_badsects | format verify found bad sectors | Bad Sector: (list) |
| -10 e_write (default) | anything else | Error writing |
| (`flopini` failed) | restore failed twice | Disk x: F0 Not selected |
| (`cmpdata`) | read data ≠ written data | F6 Read compare error (written, read, track, sector) |
| (`fsidsl0` = 1 on a DS drive) | side 1 format or side 0 re-read failed | FC Side select error--single sided drive |

In the format path, a single bad sector still passes (`$FA699A`-`$FA69AE`).
The track is then marked in `badtrack` and skipped by later writes and reads.
A write or read gets one retry after a restore. If the retry succeeds it is a
"Soft Error". If it fails again it is a "Hard error", sets `erflg`, and turns
the screen red.

`err_bits` (`$FA6C88`) gives priority in this order: WP, RNF, CRC, LD, then
`def_error`.

## 7. Differences from HFLOP.S (Falcon)

- Drive B is fully supported: `drvbm`, `wrtdskb`, `offlinb`, and a "Disk A
  or B?" prompt in tests 2, 4, 5 and 6. HFLOP.S comments all of this out.
- Test 3 is the two-drive Disk Interchange Test. HFLOP.S has a disk-change
  test that reads bit 7 of `$FFFF860E`. The TT ROM never reads `$FFFF860E`.
- Timeouts are `$40000` (short) and `$60000` (long). In HFLOP.S these values
  are commented out and replaced by `$60000` and `$F0000`.
- `flopcmd` does not print "Time-out waiting for interrupt" (`to_msg`).
- `flopend` prints the cycle Fail message through `dsppf`. HFLOP.S also writes
  an RTC/NVRAM pass record (`RTCSETPASS`).
- `rdtrack` (the alignment read) has a GPIP timeout, the same as HFLOP.S.
- `flopver` (`$FA6F56`) and `reseek` (`$FA7164`) are present in the TT ROM but
  never called.
- `dspfail` uses `cmpi.b #$FA,d0` with the 16-bit immediate field `$FFFA`.
  This is the assembler quirk the generator keeps as `dc.w` (`$FA67A2` etc.).

## 8. Unresolved and observations

- **Side-select test strength.** `fsidsl0` formats side 1 of track 79 and
  then only re-reads side 0 sector 1. It does not compare data. A
  single-sided drive that ignores the side line would rewrite side 0 with ID
  side byte 1. The read would still succeed unless the controller compares the
  side byte. I have not checked in the corpus whether the WD1772 compares the
  side byte; if it does not, the TT reports such a drive as double sided.
- **DMA mode register bit meanings.** The values used (`$80/$82/$84/$86`,
  `$90`, `$180`, `$190`) and Atari's comments imply:
  - bit 8 = write direction;
  - bit 7 = FDC register access;
  - bit 4 = sector-count register;
  - bits 2..1 = 1772 A1..A0.

  The corpus V11 bit map (`ATARI_ST_TECH_REF — V11.md` line ~2925) does not
  agree with this.
- **DMA address write order.** Atari writes the DMA address low, mid, high.
  The corpus says "write low LAST to latch". The hardware must accept
  low-first.
- **`$FFFF860E` layout.** The only corpus description (V19, "$FF860F")
  appears to be for a later machine (FCCLK 00/01/10, media detect). The TT
  code writes only the word values 3 and 0.
- **HD with the 9-sector buffers.** In HD mode `wrt_trk` writes 18 sectors
  from `$2000`, which runs to `$43FF` and overlaps `rbuf`, but `fillbuf` builds
  only 9. `cmpdata` compares only the first 9 sectors (`$2000-$31FF`).
  `erase` writes a fixed 6915-byte zero image, shorter than an HD track. The
  DMA then streams whatever memory follows (count `$1F`).
- **Minor Atari bugs:**
  - `dec0` (`$FA5CA8`) sets `d0`, not `ftrk`.
  - `$FA5D82` clears `tempb` with a word write, which also clears `rndbyt`.
  - `wrt_trk` returns `d0` uncleared for a bad track (`$FA69E8`).
  - `rd_trk` returns after a hard error with flags from `dspmsg`.
  - `tstrnd` can only pick tracks 0-63.
  - `chkflp` sets `sidtst` only on the drive A path.

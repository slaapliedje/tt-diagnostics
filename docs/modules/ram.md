# R: ST RAM and TT RAM test (`ram`, $FA18BA-$FA1EF0, data $FABD56-$FABDCC)

## 1. Purpose and sequence

Menu key **R**. Entry `ramtst` ($FA18BA). This is the Falcon `RAM.S` `ramtst`, nearly line for line. The TT adds a TT-RAM pass and drops the Falcon's DSP-RAM test and size-message table. The return address is popped into d5 ($FA18BA) because the test moves sp twice. The test never touches the OS: it relies only on `topram` ($204) and `tttop` ($208), which init sets (see section 9).

ST RAM order:

| step | addresses | IPL / IRQs | routine |
|---|---|---|---|
| 1 error stack | first good 256-byte block of $500-$FFF | SR=$2700, MFP IMRB bit 6 (ACIA) masked ($FA18D2) | `chkes` $FA18E2 |
| 2 save low RAM | $10-$3FF copied to $1000 (else $1400, $1800, $1C00) and verified | same | `copylow` $FA1930 |
| 3 low test | $10 .. a6-$400 (= $10-$1FF with the stack at $500) | same | `testlow` $FA1946 |
| 4 restore | $1000.. -> $10-$3FF, verified; ACIA unmasked, SR=$2400 | | $FA1956-$FA1976 |
| 5 mid test | a6 (top of error stack, normally $600) .. $1FFFF; sp=$500 | $2400 (or $2700 if step 3 skipped) | `testmid` $FA197A |
| 6 high test | $20000 .. topram-1 | VBL on ($2200) with the `*` blinker | `ramhi` $FA19E0 |
| 7 64K boundaries | $xFF00-$xFFFF of every 64K block <= topram | | `bound` $FA1A06 |
| 8 report | errors, size at (35,0), Pass/Fail | | `ramdone` $FA1A60 |

TT RAM: `tttop` ($208) = $1000000 means none, so the test is skipped ($FA1AA6). Otherwise:
1. Quick check: copy $800 words of ROM (from $FA1B8A) to $1020000 and verify ($FA1AAA). On failure an R1 is printed and the TT RAM test ends without a Pass/Fail line.
2. VBL blinker on. CACR is saved to $4DC, then **CACR |= $1111** (instruction cache + burst, data cache + burst, $FA1AE4).
3. `tstblk` $1000000..tttop-1 runs `hilo` + `addrtst` only (no video test, $FA1BA8, and no 64K test).
4. CACR is restored, then the size is shown at (35,1) and Pass/Fail is printed.

Each `tstblk` ($FA1B8A) runs `hilo`, then `addrtst`, then (except for TT RAM, or when the error stack is full) `vidtst`.

## 2. Hardware / memory access table

| address | width | R/W | value | purpose / failure |
|---|---|---|---|---|
| $500-$FFF (+$100 steps) | W | R, W, R | complement of the contents, left complemented | error-stack probe. Every block bad gives R0 ($FA1900) |
| $10-$3FF | W | R/W | copied to $1000.., then copied back and verified | copy mismatch gives R1 (address = copy destination) |
| $10..end, a6..$1FFFF, $20000..topram, $1000000..tttop | W | W then R | `hilo`: $AAAA,$5555 alternately, then $5555,$AAAA | mismatch gives R1 |
| same | W | W then R | `addrtst`: the low address word (A15-A1), then the same word byte-swapped | mismatch gives R2 |
| each 32K block from a0 >= $400 that fits (ST RAM only) | W | W then R | ascending 0,1,2.. from the bottom, $FFFF,$FFFE.. from the top, while the shifter displays the block | mismatch gives R3; the video test then stops |
| $xFF00-$xFFFF for x = 0,1,2.. while $xFF00 <= topram | W | W then R | block number x | mismatch gives **R3** (Falcon: R4), $FA1A06 |
| $10000-$17FFF <-> $20000-$27FFF | W | R/W | screen save and restore (copy, not verified) | |
| $1020000-$1021FFF | W | W, R | 4K of ROM code | mismatch gives R1 and abandons the TT RAM test |
| $FFFF8201 `v_bas_h` | B | W | 2 during the mid test, 1 after; each 32K block's bits 23-16 in `newdsp` | assumes the screen is at $01xx00 |
| $FFFF8203 `v_bas_m` | B | R/W | block bits 15-8 (`newdsp` $FA1D76), saved/restored in `vidtst` | |
| $FFFF8240 `palette` | W | W | $500 (red) on any error | |
| $FFFFFA15 `mfpimrb` | B | bclr/bset bit 6 | ACIA interrupt masked during steps 1-3 | |
| CACR | L | movec | saved to $4DC, OR $1111, restored | |

The low address $FFFF820D (video base low) is never written. The 32K blocks are 256-byte aligned anyway. All data accesses are 16-bit. Under the data cache (TT RAM) the reads are burst line fills (see section 5).

## 3. Bus errors

The test installs no bus-error handler; it keeps whatever is at $8 (the low test starts at $10, so vectors $8 and $C survive). **No access may bus-error.** Every address in $0-$1FFFF, $20000..topram-1 and $1000000..tttop-1 must be plain RAM. The size probes that decide topram and tttop are in init ($FA022C-$FA02E6).

## 4. Interrupts

| when | vector | level | purpose |
|---|---|---|---|
| steps 1-3 | none (vectors $10-$1FF overwritten) | SR=$2700, ACIA masked | **No interrupt or exception except bus/address error may occur.** The NMI vector $7C is destroyed, so a level-7 interrupt crashes the test. |
| `vidtst` | $70 = excep `vblank` $FA105A (clears `lcount` $29E) | 4 (VBL), SR=$2200 | `newdsp` ($FA1D60) sets lcount=1 and spins until a VBL clears it. **Without VBL interrupts the test hangs.** |
| high test / TT RAM | $70 = `vblkram` $FA1EB2 | 4 | every 30 VBLs, toggle `*` at (13,0) |

From step 4 on, the MFP is allowed at IPL 4 (level 6 > 4). During the mid test $600-$1FFFF is overwritten, including the MIDI buffer record at $650. A MIDI byte arriving then would be stored through a garbage pointer.

## 5. Timing

- No time-based limits. The only wait is the VBL wait in `newdsp`, once per 32K block.
- TT RAM runs with both 68030 caches **and burst mode** enabled ($FA1AE4). The patterns cover the whole TT RAM (far more than the 256-byte data cache), so the read-back loops mostly miss and cause **burst line fills (4 longs) from TT RAM**. TT RAM must handle 68030 burst cycles correctly, or the test sees wrong data.
- Everywhere else the diagnostic runs with CACR = 0 (no code enables caches outside this test and the colour test).

## 6. Error codes

Each error prints `Rn RAM address=aaaaaaaa W:wwww R:rrrr  bad bits: b b ..` (`dsprame` $FA1E00), where the bad bits are written XOR read, in decimal. Errors are stacked (at most 20) and printed at `chkstk`. A copy-verify error (`copyer` $FA1D9E) is printed immediately.

| code | type d7 | trigger |
|---|---|---|
| R0 | 0 | no good 256-byte block in $500-$FFF (`estkfail` $FA1B40, address $1000) |
| R1 | 1 | `hilo` checkerboard mismatch; or a copy-verify failure (low RAM save/restore, TT RAM quick check) |
| R2 | 2 | `addrtst` address or byte-swapped address mismatch |
| R3 | 3 | `vidtst` 32K block mismatch; **and the 64K boundary test** (TT bug, $FA1A06) |
| R4 | 4 | unreachable in this ROM |

Results: `erflg0` ($4A6) bit 0 is set by `stacker`, but not by `copyer`. The ST RAM line shows `Pass` or `Fail` (red, $500) from erflg0. The TT RAM line uses the same erflg0, so an ST RAM error also fails the TT RAM line. `erflg1` ($4A7) gets a copy of erflg0 ($FA1A7E).

Size display (`dspramsz` $FA1B5E, 1.5): the size is shifted right by 20 and printed with `dspdec`, which handles only 0-19. TT RAM of 20 MB or more is shown wrong. Black Cat 1.6 replaces this with full decimal conversion (bch2016 $FA82A2 for TT RAM, $FA8312 for ST RAM). The 1.6 ST RAM routine positions at (35,0) and does not restore the cursor.

## 7. Differences from Falcon RAM.S

- TT RAM pass, with caches and bursts enabled (new).
- The 64K boundary test reports R3, not R4 (`move.w #3,d7` at $FA1A06).
- After the mid test sp is set to the constant $20000 ($FA19A8); Falcon restored the saved sp.
- `tstblk` skips `vidtst` when a0 = $1000000.
- No DSP RAM test and no size-message table: the size is printed numerically at column 35.
- No `move #$2400,sr` after the high-RAM `tstblk`; `vidtst` leaves SR=$2400 anyway.

## 8. Things a re-implementation must provide

- $0-$1FFFF RAM with no holes, and a 32000-byte ST-mode screen at $010000 (only $10000-$17FFF is saved).
- VBL interrupts (autovector level 4) and video-base writes through $FFFF8201/$FFFF8203 that take effect.
- ST RAM aliasing on A16+ is detected only by the 64K test. TT RAM aliasing above A15 is **not detected at all** by this test (`addrtst` encodes only A1-A15).

## 9. Unresolved

- With topram in ST RAM, the 64K test writes $1FF00-$1FFFF while sp = $20000. A stacked error (bsr) or an MFP interrupt frame during the loop would overwrite $1FFxx and produce false R3 errors. Not verified on hardware.
- RAM sizing is in init: the ST probe is at $0FFFFC + n MB up to $9FFFFC, with bus errors accepted at 2/4/10 MB; the TT probe is $1000000 + n MB up to $2000000 in 1.5, up to $41000000 in 1.6. See init's notes for the details.

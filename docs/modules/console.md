# console: screen and RS232 console output ($FA46AA-$FA4E9C)

Falcon equivalent: `SCRN16.S`, which matches routine for routine and uses
the same names. The glyph blit, blanking and scroll code is the TOS VT52
driver code by Jim Eisenstein and Dave Staugas. This module has no data
section of its own. It uses the fonts in the `fonts` module: 8x8 at
`$FAE19A` and 8x16 at `$FAE59A`.

## 1. Purpose and use

No test of its own. Every module calls it to print text and numbers. The
`init` module calls `esc_init` ($FA48C8) once to set up the screen
variables and clear the screen. After that the cursor is hidden for good
(`disab_cnt` = 1, $FA48FA), so no routine here ever draws it.

### Screen layout per resolution

`gl_v_init` ($FA4912) and `gl_f_init` ($FA4966) take bits 1-0 of the ST
shift-mode register `v_shf_mod` ($FFFF8260) and look up these tables
($FA4954-$FA49D2):

| shift mode | pixels  | planes | bytes/line | font | glyph rows | text cols x rows | v_cel_wr |
|-----------|---------|--------|-----------|------|-----------|------------------|----------|
| 0 ST low  | 320x200 | 4 | 160 | 8x8 ($FAE19A)  | 8  | 40 x 25 | 1280 |
| 1 ST med  | 640x200 | 2 | 160 | 8x8 ($FAE19A)  | 8  | 80 x 25 | 1280 |
| 2 ST high | 640x400 | 1 | 80  | 8x16 ($FAE59A) | 16 | 80 x 25 | 1280 |
| 3         | none: both routines return without setting anything ($FA492E, $FA4970) | | | | | | |

- Screen base: `v_bas_ad` = `v_bas_h`<<16 | `v_bas_m`<<8 ($FA4914-$FA4920).
  The low base byte ($FFFF820D) is not read, so the code assumes the screen
  starts on a 256-byte boundary.
- A text row is always 1280 bytes (`v_cel_wr` = $500). The last column
  `v_cel_mx` is 39/79/79 and the last row `v_cel_my` is 24.
- Cell address (`cell_addr`, $FA4BF2):
  `v_bas_ad + y*1280 + even(x)*planes + (x & 1)`. Planes are interleaved
  as words (`plane_offset` = 2), so a glyph byte goes into each plane word
  at +0, +2, +4 and +6.
- Font format: 128 glyphs (codes 0-127). Scan line n of glyph c is at
  `font + n*128 + c` (`v_fnt_wr` = 128, `v_fnt_dc` = 1, $FA498C-$FA499E).
- Colours: foreground `v_col_fg` = $FFFF (a 1 in every plane) and
  background 0 ($FA48D0). Inverse video swaps them.
- `esc_init` clears 32 KB ($2000 longs) from `v_bas_ad` whatever the mode
  ($FA4900).
- The scroll region runs from row `scrtop` ($2A4) to row 24. `clearsc` sets
  `scrtop` to 0, and other modules can raise it to keep a header in place.

### Character output contract: `ascii_out` ($FA49D2)

- In: `d1.w` holds the character; only the low byte is used ($FA49D6).
- Out: all registers are preserved (movem d0-d7/a0-a6).
- RS232 copy: sent when `consol` ($299) bit 1 (`rsinp`) is clear.
  - TAB ($09) becomes 5 spaces, each sent to both RS232 and the screen
    ($FA49E2).
  - Any other code, including CR, LF, BS and $80-$FF, goes to `dsprs` as is.
- Screen:
  - LF ($0A): cursor down one row. On row 24 the region from `scrtop` to
    row 24 scrolls up instead (`ascii_lf`, $FA4E6C).
  - CR ($0D): column 0 (`ascii_cr`, $FA4E64).
  - BS ($08): back up, print a space, back up again (destructive, $FA4A14).
    RS232 gets `$08 $20` only.
  - TAB ($09): 5 spaces.
  - Codes below `v_fnt_st` (0) or above `v_fnt_nd` (127) are ignored
    ($FA4A42/$FA4A4A). $80-$FF therefore draw nothing on screen.
  - All other codes, including $00-$1F apart from the four above, are drawn
    from the font.
  - The cursor advances after each character. At the last column with wrap
    on (`v_stat_0` bit 3, set by `esc_init`) it does CR/LF. On the bottom
    row it scrolls from `scrtop` ($FA4AA0-$FA4AB8).
- No ESC sequences: unlike the Falcon's CONSOLE.S `conout`, the TT has no
  escape parser.

### Other entry points (all preserve registers unless noted)

| addr | name | in | function |
|------|------|----|----------|
| $FA474E | dspmsg | a5 = NUL-terminated string | print string |
| $FA476A | dspinv | a5 | as dspmsg; byte 5 (`iv`) prints the next character in inverse |
| $FA46F8 | dsptst | a5 | print at row 0, column 0 |
| $FA470A | dsppos | a5, d0 = col, d1 = row | save cursor, erase to end of line, print, restore cursor |
| $FA46D0 | dsppf | a5 | `pasmsg` ($FAB446 'Pass') goes to column 66, row 0. Otherwise prints a5 + `cycle` ($21A) as 8 hex digits + CR/LF |
| $FA4888 | crlf | - | CR, LF |
| $FA487A / $FA4870 | dspspc / dspspcs | d1.w = count | 1 / d1 spaces (d1 ends as 0) |
| $FA46AA / $FA46C2 | dsptab / bckspc | - | TAB / BS |
| $FA4834 | dspasc | d1 (low nibble) | 1 hex digit |
| $FA4824 | dspbyt | d1.b | 2 hex digits (**d1 bits 8-15 come back shifted right by 4**) |
| $FA480C | dspwrd | d1.w | 4 hex digits (d1 bits 8-15 changed) |
| $FA47E0 | dspadd | a0 | 8 hex digits (TT: full 32 bits; the Falcon prints 6) |
| $FA4858 | dspdec | d1.b 0-15 | decimal, 1 or 2 digits |
| $FA489A | clearsc | - | scrtop = 0, CR/LF to RS232, home, erase screen |
| $FA4E18 | move_cursor | d0 = col, d1 = row | position (clipped); a0, a1, d3, d5 changed |
| $FA4CFE / $FA4D06 / $FA4D2A | escfn8 / escfn9 / escK | - | home / erase to end of screen / erase to end of line |
| $FA4D86 / $FA4D8E | escp / escq | - | inverse on / off (`v_stat_0` bit 4) |
| $FA4DDE / $FA4DF2 | escjs / escks | - | save / restore cursor position (`sav_cxy`) |
| $FA4DC2 / $FA4D96 | escfs / esces | - | hide / show cursor (depth count `disab_cnt`) |

Code that nothing references: `bckspcs` $FA46B8, `dspln0` $FA46F0,
`dspreg` $FA47CE, `dspwrds` $FA47F2, `p_sc_dwn` $FA4CCC, `escv` $FA4E08 and
`escw` $FA4E10.

## 2. Hardware access table

| address (equate) | width | R/W | value | purpose | failure |
|------------------|-------|-----|-------|---------|---------|
| $FFFF8201 `v_bas_h` | B | R | - | screen base bits 23-16 ($FA4914) | none |
| $FFFF8203 `v_bas_m` | B | R | - | screen base bits 15-8 ($FA491A) | none |
| $FFFF8260 `v_shf_mod` | B | R | bits 1-0 used | resolution ($FA4924, $FA4966). Value 3 leaves the screen variables unset | none |
| $FFFFFA2D `mfptsr` | B | R | bit 0 = TE, bit 7 = BE | transmitter enabled / buffer empty ($FA479A, $FA47B8) | time-out drops the character |
| $FFFFFA2D `mfptsr` | B | W | $01 | enable transmitter if it was off ($FA47A2) | - |
| $FFFFFA2F `mfpudr` | B | W | character | RS232 transmit ($FA47C6) | - |
| screen RAM v_bas_ad... | B/W/L | R/W | glyphs, fill, scroll | text drawing; cell XOR for the cursor | none checked |

The module reads nothing back from screen RAM except during scroll copies
and cursor inversion.

## 3. Bus-error expectations

The module installs no handler. None of the accesses above is expected to
fault.

## 4. Interrupts

None installed or used. `v_cur_tim` ($2D3) is set to 30 but never read
here. The cursor-flash code is present, but with `disab_cnt` = 1 the
cursor is never shown.

## 5. Timing dependencies

- `dsprs` ($FA4798):
  - If TSR bit 0 is clear, it writes TSR = $01 and calls `wait` (SFA0810, a
    1000-pass `subq.l/bne` loop in `init`).
  - It then polls TSR bit 7 for up to 42300 passes. `move.l #$a53c,d0` is
    counted with `subi.w`. Atari's comment calls this "time-out at 300 bps".
  - On time-out the character is silently dropped.
  - Before each UDR write it spins `dbra` 1000 times (Atari: "delay to
    prevent overrun of slow device ... at 9600").
  - All of these are counted loops, so the timing scales with CPU speed.
  - A reimplementation whose USART never sets TSR bit 7 still works, only
    slowly: about 42300 polls for each character.
- Nothing else here depends on timing.

## 6. Error codes and messages

None of its own. `dsppf` produces the generic "Pass" (top right) and
"Fail at cycle:xxxxxxxx" output that every test uses.

## 7. Differences from the Falcon (SCRN16.S)

- `dsprs` drives the ST MFP USART. The Falcon drives the SCC; the old MFP
  version is kept there as a comment and matches the TT code exactly.
- `dsppf` has no `RTCSETPASS`/`RTCSETFAIL` production-test hooks.
- `dspadd` prints 8 digits (high word through `dspwrd`). The Falcon prints
  6 (`dspbyt`).
- `dspwrds` is still assembled, but nothing references it.
- `dspinv` handles only `iv` (5). The Falcon adds the `invtog` ($10)
  toggle and turns inverse off on CR.
- `vfa_tab` uses the 8x16 font in ST high. The Falcon uses 8x8 everywhere
  (changed 09APR92).
- No `F_NEWVID`/`v_stat_R` colour trick in `put_char`.
- No CONSOLE.S escape parser (`conout`).

## 8. Variables

Variables used only by this module (in VARS): `line0x` $210, and
`v_bas_ad` $2A6 through `sav_cxy` $2D6, laid out exactly as in the Falcon
VAR.S display block: `v_planes` $2AA, `v_vt_rez` $2AC, `v_hz_rez` $2AE,
`v_lin_wr` $2B0, `v_cel_ht` $2B2, `v_cel_wr` $2B4, `v_cel_mx` $2B6,
`v_cel_my` $2B8, `v_fnt_ad` $2BA, `v_fnt_wr` $2BE, `v_fnt_dc` $2C0,
`v_fnt_st` $2C2, `v_fnt_nd` $2C4, `v_col_fg` $2C6, `v_col_bg` $2C8,
`v_cur_ad` $2CE, `v_cur_tim` $2D3 and `disab_cnt` $2D4.

Shared variables (proposed names in SHARED_VARS): `savx` $212, `savy`
$214, `cycle` $21A, `consol` $299, `scrtop` $2A4, `v_cur_cx` $2CA,
`v_cur_cy` $2CC and `v_stat_0` $2D2. The bits of `v_stat_0` are:

| bit | name | meaning |
|-----|------|---------|
| 0 | F_CFLASH | cursor flash enabled |
| 1 | F_CSTATE | cursor currently drawn |
| 2 | F_CVIS | cursor visible |
| 3 | F_CEOL | wrap at end of line |
| 4 | F_REVID | inverse video |
| 5 | F_SVPOS | position saved |

## 9. Unresolved

- What `v_shf_mod` reads when the TT is in a TT-only video mode. The code
  only recognises ST modes 0-2. With 3 it leaves the variables as they
  were, so a TT mode must read back as 0-2 or text output will go wrong.
- Whether the MFP transmitter (TSR bit 7) is expected to drain at a
  particular baud rate. Only the 42300-pass time-out bounds it.

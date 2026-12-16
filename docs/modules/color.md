# C: colour display test (`color`, $FA22EC-$FA294E, data $FAC189-$FAC1A6)

## 1. Purpose and sequence

Menu key **C**. Entry `colortst` ($FA22EC). This is a visual test: it prints no Pass/Fail. Screen 1 is the Falcon `COLOR.S` `colortst` (timer-B colour bands). Screens 2 and 3 are TT-only. On exit it sets `consol` bit 7 (autoky, $FA23F4).

1. CACR saved to $4DC, then **CACR = 0** (caches off, $FA22F6).
2. `colbars` ($FA24F0) draws 16 vertical bars at **$30000**. `savdsp` saves the video base, palette and shift mode.
3. The timer-B handler `chblank` (105 bytes) is copied to **$1000**, and the vectors are set: $120 = $1000, $70 = `colvbl`.
4. MFP: IERA=0, IERB=$40, TBDR=2, TBCR=8, channel 8 enabled. SR=$2200. Video base = $020000.
5. Screen 1 is shown until **SPACE** (conin). Then timer B is disabled and IERA/IERB and the vectors are restored.
6. Screen 2: TT shift mode **$8100**, video base $030000, `smearscr` ($FA23FC). Wait for any key.
7. Screen 3: `ttlowscr` ($FA253E) draws, TT shift mode **$0700**, `ttpalset` ($FA25A6). Wait for any key.
8. `resdsp` restores the display, CACR is restored, consol bit 7 is set.

## 2. Hardware access table

| address | width | R/W | value | when / purpose |
|---|---|---|---|---|
| CACR | L | movec | saved, 0, restored | caches off for the whole test |
| $FFFFFA07 IERA | B | R/W | saved to $4E1, 0, restored | $FA2336/$FA2342/$FA23A6 |
| $FFFFFA09 IERB | B | R/W | saved to $4E0, $40 (ACIA only), restored | $FA233C/$FA2346/$FA23AC |
| $FFFFFA21 TBDR | B | W | 2 | interrupt every 2nd event |
| $FFFFFA1B TBCR | B | W | 8 | event-count mode. Input = display enable (one event per displayed line) |
| IERA/IMRA bit 0 | B | bset/bclr | via enabint/disint (init $FA0734/$FA06E8), channel 8 | timer B on/off |
| $FFFFFA0F ISRA | B | bclr bit 0 | in the handler ($FA2716) | software end of interrupt (MFP VR has S=1) |
| $120, $70 | L | W | $1000, `colvbl` $FA269A; restored from $534/$530 | |
| $1000-$1068 | B | W | copy of $FA26BE-$FA2726 | the timer-B handler runs from RAM |
| $FFFF8201 | B | R/W | 2 (screen 1), 3 (screens 2-3), saved/restored | video base high |
| $FFFF8203 | B | R/W | 0, saved/restored | video base mid |
| **$FFFF820C** | **B** | **R/W** | cleared ($FA237C), read by `savdsp` ($FA2484), written by `resdsp` ($FA24D2) | meant to be video base low ($FFFF820D) but uses the even byte. Byte accesses here must not bus-error |
| $FFFF8240-$FFFF825E | W | R/W | saved to $4BA; in chblank all 16 entries = coltb0[n] | `move.l` x8 downward from $FFFF8260 ($FA26FC-$FA270A) |
| $FFFF8260 | B, W | R/W | saved to $4EC (byte); **word** write 0 in `colvbl` ($FA26B6); restored (byte) | ST shift mode |
| $FFFF8262 | W | W | `colbank` 0..15 each VBL ($FA26B0); $8100 ($FA23BE); $0700 ($FA23DA) | TT shift mode. Not saved; `resdsp` restores only the ST shift-mode byte |
| $00FF8400-$00FF85FE | W | W | screen 2: entries 0,1,2,16..128; screen 3: all 256 | TT palette, through the **24-bit absolute address $00FF8400** (`lea tt_pal.l`) |
| $30000-$50003 | L | W | cleared, then bars (`colbars`) | |
| $30000-$4FFFF | L/W | W | screen 2 | |
| $30000-$55803 | L/W | W | screen 3 (153600 bytes + 4) | |

TT shift mode values (bits checked against the atari-st-tech corpus: bit 15 = sample/hold ("smear"), bits 10-8 = mode, bits 3-0 = ST palette bank):

- `n` (0-15): ST low, palette bank n, written every VBL on screen 1.
- $8100: smear + mode 1 (ST medium 640x200x2).
- $0700: mode 7 (TT low 320x480x8).

## 3. Bus errors

No handler is installed and none is expected. Every access listed above must complete, including the byte accesses to $FFFF820C, the word write to $FFFF8260 and the TT palette at $00FF8400 (the 24-bit I/O image).

## 4. Interrupts

| vector | level | handler | does |
|---|---|---|---|
| $70 VBL | 4 (SR $2200) | `colvbl` $FA269A | lcount=0; colbank = (colbank+1) mod 16 written to $FFFF8262; word 0 to $FFFF8260 |
| $120 MFP timer B | 6 | RAM copy of `chblank` at $1000 | while lcount <= 68: wait 76 `dbra` loops, write `coltb0[collin]` to all 16 ST palette registers, collin += 2; then clear ISRA bit 0, lcount += 1 |

Screen 1 therefore shows 69 colour bands, each 2 lines high (138 lines): red, green, blue and white ramps in STe nibble order (bit 3 = LSB). The VBL also steps the TT palette bank, so successive frames write and show different banks.

## 5. Timing

- `chblank` delay: `move.w #$4B,d0 / dbra` = 76 iterations, executed from RAM at $1000 with caches off. The purpose is to land the palette writes in the horizontal blank (Falcon used 30). It is purely cosmetic: nothing checks it.
- The handler is copied to RAM because ROM fetches are slow with caches off.
- The wait for SPACE has no timeout. The `cdelay` path ($FA238C, 5000 x `wait`) is unreachable.

## 6. Errors

None. `nocolor` ('No color--Monochrome monitor') is never printed, and there is no monochrome check.

## 7. Differences from Falcon COLOR.S

- The Falcon drew and displayed the bars at $20000. The TT **draws them at $30000 but points the shifter at $020000** (`colbars` $FA2508 vs $FA2372). The mismatch has no visible effect: the timer B handler writes the same colour into all 16 palette registers on each band, so the bitmap never shows (see docs/bughunt/system.md).
- TT shows only coltb0 (R, G, B, white); coltb1 (C, M, Y, white) is unused. The linear-order copies `coltb0l`/`coltb1l` ($FA2726) are unused too.
- TT-only additions: CACR handling, the RAM copy of the handler, cycling the TT palette bank per VBL, and screens 2 (smear) and 3 (256 colours).
- No `scroll` test afterwards.

## 8. Unresolved

- What screen 1 really shows (contents of $20000 at that time, see section 7).
- Smear-mode semantics on screen 2. The corpus says pixels with colour != 0 smear to the right, but the visual result was not checked.
- What TT hardware does with byte accesses to $FFFF820C.

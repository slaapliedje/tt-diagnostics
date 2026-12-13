# tools/notes/console.py - screen and RS232 console output (group D)
# Falcon equivalent: SCRN16.S (display handler, nearly line-for-line) with
# the low-level glyph/scroll code of the TOS VT52 driver (Eisenstein /
# Staugas).  Names below are Atari's from SCRN16.S and VAR.S.

MODULE_DOC = {"console": """
Console output used by every test: string/number printing, cursor
positioning, screen clear and set-up, inverse video, RS232 mirror.
Falcon equivalent: SCRN16.S (same routines, same order, same names).

Screen geometry (gl_v_init/gl_f_init, from ST shift mode $FFFF8260 b1-0):
  mode 0 ST low : 320x200, 4 planes, 160 B/line, 8x8 font,  40x25 text
  mode 1 ST med : 640x200, 2 planes, 160 B/line, 8x8 font,  80x25 text
  mode 2 ST high: 640x400, 1 plane,   80 B/line, 8x16 font, 80x25 text
  mode 3        : tables left unchanged (no TT-resolution support)
  One text row is always 1280 bytes (v_cel_wr = $500).
  Cell (x,y) address = v_bas_ad + y*1280 + even(x)*planes + (x & 1).
  Screen base = v_bas_h:v_bas_m:00 (low byte register not read).

ascii_out ($FA49D2) contract: d1.b = character; all registers preserved.
  RS232 (MFP USART) copy unless consol bit 1 set; TAB sent as 5 spaces.
  Screen: LF=down/scroll, CR=col 0, BS=destructive backspace, TAB=5
  spaces, $00-$7F (other) drawn from font, $80-$FF ignored. No ESC.
  Wraps at the last column, scrolls rows scrtop..24 at the bottom.
dspmsg ($FA474E): a5 -> NUL-terminated string, all registers preserved.
""" }

NAMES = {
    # ---- text output helpers
    0xFA46AA: "dsptab",
    0xFA46B8: "bckspcs",
    0xFA46C2: "bckspc",
    0xFA46D0: "dsppf",
    0xFA46DE: "dsppf1",
    0xFA46F0: "dspln0",
    0xFA46F8: "dsptst",
    0xFA470A: "dsppos",
    0xFA474E: "dspmsg",
    0xFA4752: "bytlp",
    0xFA4764: "dspmx",
    0xFA476A: "dspinv",
    0xFA476E: "invlp",
    0xFA4784: "invlp1",
    0xFA4792: "invmx",
    0xFA4798: "dsprs",
    0xFA47AC: "dsprs3",
    0xFA47B2: "dsprs1",
    0xFA47C2: "dsprsd",
    0xFA47CA: "dsprs2",
    # ---- number output
    0xFA47CE: "dspreg",
    0xFA47E0: "dspadd",
    0xFA47F2: "dspwrds",
    0xFA480C: "dspwrd",
    0xFA4814: "dspwrd1",
    0xFA481C: "dspbyts",
    0xFA4824: "dspbyt",
    0xFA482E: "dspbyt1",
    0xFA4834: "dspasc",
    0xFA484A: "pthex",
    0xFA4852: "deciml",
    0xFA4858: "dspdec",
    0xFA486C: "dspdec1",
    0xFA4870: "dspspcs",
    0xFA487A: "dspspc",
    0xFA4888: "crlf",
    # ---- screen set-up
    0xFA489A: "clearsc",
    0xFA48BA: "clrsc1",
    0xFA48C8: "esc_init",
    0xFA490A: "clr_lp",
    0xFA4912: "gl_v_init",
    0xFA4952: "gvi_out",
    0xFA4954: "vpl_tab",
    0xFA4957: "vlw_tab",
    0xFA495A: "vvr_tab",
    0xFA4960: "vhr_tab",
    0xFA4966: "gl_f_init",
    0xFA49AC: "gfi_out",
    0xFA49AE: "vcy_tab",
    0xFA49B4: "vch_tab",
    0xFA49BA: "vcw_tab",
    0xFA49C0: "vcx_tab",
    0xFA49C6: "vfa_tab",
    # ---- character output
    0xFA49D2: "ascii_out",
    0xFA49F4: "dsrs1",
    0xFA49F8: "dspsc",
    0xFA4A06: "dspsc1",
    0xFA4A14: "dspsc2",
    0xFA4A2C: "dspsc3",
    0xFA4A3C: "alpha_cell",
    0xFA4A74: "put_char",
    0xFA4AB0: "scroll_up",
    0xFA4AC0: "disp_cur",
    0xFA4ADA: "dc_out",
    0xFA4AE0: "bckup",
    0xFA4AF0: "bckup1",
    0xFA4AF6: "bckup2",
    # ---- glyph blit, blanking, addressing
    0xFA4AFC: "cell_xfer",
    0xFA4B0E: "p_lp0",
    0xFA4B24: "back_0",
    0xFA4B2C: "blk_reg",
    0xFA4B30: "end_reg",
    0xFA4B36: "blk_xfer",
    0xFA4B3C: "end_xfer",
    0xFA4B42: "blk_invrt",
    0xFA4B4C: "end_invrt",
    0xFA4B50: "next_plane",
    0xFA4B54: "cell_blt",
    0xFA4B5A: "blnk_blt",
    0xFA4B9C: "plane4",
    0xFA4BB2: "plane4y",
    0xFA4BB4: "plane4x",
    0xFA4BC4: "plane2",
    0xFA4BCE: "plane2y",
    0xFA4BD0: "plane2x",
    0xFA4BDE: "blnk_mono",
    0xFA4BE2: "plane1y",
    0xFA4BE4: "plane1x",
    0xFA4BF2: "cell_addr",
    0xFA4BFE: "x_clipped",
    0xFA4C0A: "y_clipped",
    0xFA4C1E: "y_disp",
    0xFA4C2E: "neg_cell",
    0xFA4C3E: "plane_lp",
    0xFA4C46: "neg_loop",
    0xFA4C4A: "neg_start",
    0xFA4C52: "plane_start",
    0xFA4C58: "next_cell",
    0xFA4C6A: "new_line",
    0xFA4C70: "inc_cell_ptr",
    0xFA4C80: "next_word",
    0xFA4C8E: "p_sc_up",
    0xFA4CB2: "scrup0",
    0xFA4CB4: "scrup1",
    0xFA4CBC: "scr_out",
    0xFA4CCC: "p_sc_dwn",
    0xFA4CF4: "scrdwn0",
    0xFA4CF6: "scrdwn1",
    # ---- VT52-style cursor functions
    0xFA4CFC: "esc_out",
    0xFA4CFE: "escfn8",
    0xFA4D06: "escfn9",
    0xFA4D2A: "escK",
    0xFA4D56: "ef10_blnk",
    0xFA4D6A: "ef10_out",
    0xFA4D74: "ef10_done",
    0xFA4D7C: "ef10_space",
    0xFA4D86: "escp",
    0xFA4D8E: "escq",
    0xFA4D96: "esces",
    0xFA4DA6: "comp_cur",
    0xFA4DAA: "comp_cr1",
    0xFA4DBA: "enc_flsh",
    0xFA4DC0: "escc_out",
    0xFA4DC2: "escfs",
    0xFA4DDE: "escjs",
    0xFA4DF2: "escks",
    0xFA4E08: "escv",
    0xFA4E10: "escw",
    0xFA4E18: "move_cursor",
    0xFA4E3A: "mc_doit",
    0xFA4E56: "mc_semout",
    0xFA4E5A: "mc_invis",
    0xFA4E64: "ascii_cr",
    0xFA4E6C: "ascii_lf",
    0xFA4E86: "escB",
}

BLOCKS = {
    0xFA46AA: """dsptab: print a TAB (ascii_out turns it into 5 spaces)
in : -        out: all registers preserved""",
    0xFA46B8: """bckspcs: print d1.w backspaces (dead code: no reference)
in : d1.w = count (0 means 65536)""",
    0xFA46C2: """bckspc: print one BS ($08): screen backs up and blanks one cell
in : -        out: all registers preserved""",
    0xFA46D0: """dsppf: display pass or fail message
in : a5 = message.  If a5 = pasmsg ('Pass', $FAB446) it is shown at
     column 66, row 0 (top right) via dsppos.  Otherwise a5 is printed
     at the cursor, followed by the cycle count (cycle, $21A) as 8 hex
     digits and CR/LF ('Fail at cycle:xxxxxxxx').
out: d0/d1 changed on the pass path only.  Falcon: dsppf (minus the
     RTC production-test bookkeeping).""",
    0xFA46F0: """dspln0: display a5 on line 0 at column line0x (dead code: no
reference; Atari commented it out in the Falcon source)""",
    0xFA46F8: """dsptst: display a5 at line 0, column 0 (test title line)
in : a5 = message        out: all registers preserved""",
    0xFA470A: """dsppos: save cursor, move to (d0,d1), erase to end of line, print a5,
store the end column in line0x, restore the cursor.
in : a5 = message, d0.w = column, d1.w = row
out: all registers preserved""",
    0xFA474E: """dspmsg: print a NUL-terminated string to screen (+RS232)
in : a5 = string     out: all registers preserved (a5 restored too)""",
    0xFA476A: """dspinv: as dspmsg, but a byte 5 (iv) prints the next character in
inverse video (escp before it, escq after every character).
TT version has no invtog ($10) / CR handling (added in the Falcon).
in : a5 = string     out: all registers preserved""",
    0xFA4798: """dsprs: send d1.b to the RS232 port (ST MFP USART)
If the transmitter is disabled (TSR bit 0 = 0) it writes TSR=$01 and
calls wait.  Then polls TSR bit 7 (buffer empty) for up to 42300 loop
passes (rstime, "time-out at 300 bps"); on time-out the character is
silently dropped.  Before writing UDR it spins 1000 dbra passes
("delay to prevent overrun of slow device").
in : d1.b = character   out: d0 preserved, flags changed
Falcon: dsprs (the old MFP version kept there as a comment).""",
    0xFA47CE: """dspreg: print d1.l as 8 hex digits (dead code: no reference)""",
    0xFA47E0: """dspadd: print a0 as 8 hex digits (full 32-bit address)
TT differs from the Falcon: high word goes through dspwrd, not dspbyt.
in : a0       out: d1 changed (low word = low word of a0, b8-15 mixed)""",
    0xFA47F2: """dspwrds: print d1.w in hex with leading-zero suppression to 1, 2 or
4 digits (dead code: no reference; disabled in the Falcon source)""",
    0xFA480C: """dspwrd: print d1.w as 4 hex digits
in : d1.w     out: d1 bits 8-15 changed (dspbyt shifts them)""",
    0xFA481C: """dspbyts: print d1.b as 1 or 2 hex digits (leading 0 suppressed)""",
    0xFA4824: """dspbyt: print d1.b as 2 hex digits
in : d1.b     out: d1.b preserved, d1 bits 8-15 shifted right by 4""",
    0xFA4834: """dspasc: print the low nibble of d1 as one hex digit 0-9/A-F
in : d1       out: d1 preserved""",
    0xFA4858: """dspdec: print d1.b (0-15) in decimal: 0-9 one digit, 10-15 as '1'
followed by a digit.  in : d1.b       out: d1 changed if >= 10""",
    0xFA4870: """dspspcs: print d1.w spaces (d1 counts down to 0; 0 means 65536)
in : d1.w     out: d1 = 0""",
    0xFA487A: """dspspc: print one space       out: all registers preserved""",
    0xFA4888: """crlf: print CR, LF            out: all registers preserved""",
    0xFA489A: """clearsc: clear screen and home cursor; scrtop = 0.
If RS232 is enabled (consol bit 1 clear) CR/LF is sent to RS232 first.
out: all registers preserved""",
    0xFA48C8: """esc_init: initialise console variables and clear the screen
gl_v_init + gl_f_init, fg colour $FFFF, bg 0, cursor (0,0) at v_bas_ad,
v_stat_0 = 9 (flash enabled, wrap at EOL, cursor invisible),
v_cur_tim = 30, disab_cnt = 1 (cursor hidden), scrtop = 0.
Clears 32 KB ($2000 longs) from v_bas_ad, whatever the mode.""",
    0xFA4912: """gl_v_init: read the video hardware into the screen variables
v_bas_ad = v_bas_h<<16 | v_bas_m<<8 (low byte register not used).
Shift mode = v_shf_mod & 3; mode 3 returns without setting anything.
Sets v_planes, v_lin_wr, v_vt_rez, v_hz_rez from the tables below.""",
    0xFA4954: """vpl_tab..vhr_tab: per ST shift mode 0/1/2
  planes 4,2,1 / bytes per line 160,160,80 ($50 shown as 'P') /
  vertical 200,200,400 / horizontal 320,640,640""",
    0xFA4966: """gl_f_init: set the font variables for the current shift mode
v_cel_ht (8,8,16), v_cel_wr (1280 bytes per text row), v_cel_mx
(39,79,79), v_cel_my (24), v_fnt_ad (8x8,8x8,8x16), v_fnt_wr = 128,
v_fnt_dc = 1, v_fnt_st = 0, v_fnt_nd = 127.  Mode 3: nothing set.""",
    0xFA49AE: """vcy_tab, vch_tab, vcw_tab, vcx_tab, vfa_tab: per shift mode 0/1/2.
Fonts are 128 glyphs; scan line n of glyph c is at font + n*128 + c.
TT uses the 8x16 font ($FAE59A) in ST high; the Falcon changed it to
8x8 in all modes (09APR92).""",
    0xFA49D2: """ascii_out: print one character to screen and (if enabled) RS232
in : d1.w = character (only the low byte is used)
out: all registers preserved
RS232: when consol ($299) bit 1 is clear, TAB becomes 5 spaces (each
sent to both outputs) and everything else is sent raw via dsprs.
Screen: LF -> ascii_lf, CR -> ascii_cr, BS -> bckup/space/bckup,
TAB -> 5 spaces, codes outside v_fnt_st..v_fnt_nd (0..127) ignored,
the rest drawn by cell_xfer at the cursor, which then advances; at the
last column (wrap set) CR/LF, at the bottom row scroll from scrtop.""",
    0xFA4AE0: """bckup: move the cursor one cell left (to the end of the previous
line when at column 0)""",
    0xFA4AFC: """cell_xfer: draw a 1-byte-wide glyph into all planes at a1
in : a0 = glyph (top byte), a1 = destination, d7 = bg:fg colours
Per plane picks fg/bg bit: 0/0 zeros, 1/1 ones, fg=1 copy, bg=1 invert.
Planes are interleaved words (plane_offset 2).  Jim Eisenstein code.""",
    0xFA4B5A: """blnk_blt: fill a cell rectangle with the background colour
in : d1 = top y : left x (x even), d2 = bottom y : right x (x odd)
Writes longs (4/2 planes) or words (mono) row by row.  Dave Staugas.""",
    0xFA4BF2: """cell_addr: clip (d0,d1) to (v_cel_mx,v_cel_my), return a1 =
v_bas_ad + y*v_cel_wr + even(x)*v_planes + (x & 1)""",
    0xFA4C2E: """neg_cell: invert one character cell at a1 in all planes (cursor)""",
    0xFA4C58: """next_cell: advance cell address a1 / column d0
out: d3 = 0 normal; d3 = 1 when at the last column with wrap on (CR/LF
needed, position not updated)""",
    0xFA4C8E: """p_sc_up: scroll rows d1+1..24 up one row and blank row 24
in : d1.w = top row of the scroll region (scrtop)""",
    0xFA4CCC: """p_sc_dwn: scroll rows d1..23 down one row and blank row d1 (dead
code: no reference)""",
    0xFA4CFE: """escfn8: home cursor (0,0)""",
    0xFA4D06: """escfn9: erase from cursor to end of screen""",
    0xFA4D2A: """escK: erase from cursor to end of line, cursor unchanged""",
    0xFA4D86: """escp: inverse video on (v_stat_0 bit 4)""",
    0xFA4D8E: """escq: inverse video off""",
    0xFA4D96: """esces: show cursor (decrement disab_cnt; draw when it reaches 0)""",
    0xFA4DC2: """escfs: hide cursor (increment disab_cnt, remove it if visible)""",
    0xFA4DDE: """escjs: save cursor position in sav_cxy (v_stat_0 bit 5)""",
    0xFA4DF2: """escks: restore cursor position from sav_cxy (home if none saved)""",
    0xFA4E08: """escv: wrap at end of line on (dead code: no reference)""",
    0xFA4E10: """escw: discard at end of line (dead code: no reference)""",
    0xFA4E18: """move_cursor: set the cursor to column d0.w, row d1.w
in : d0, d1 (clipped to the screen)    out: a0, a1, d3, d5 changed
Moves the cursor block if it is visible.  Falcon: move_cursor/escy.""",
    0xFA4E64: """ascii_cr: cursor to column 0 of the current row""",
    0xFA4E6C: """ascii_lf: cursor down one row; on row 24 scroll the region from
scrtop up one row instead (cursor hidden during the scroll)""",
}

COMMENTS = {
    0xFA46D0: "a5 = pasmsg ('Pass')?",
    0xFA46D8: "pass: show at column 66",
    0xFA46DA: "row 0",
    0xFA46E2: "cycle count",
    0xFA46F2: "line0x",
    0xFA4714: "savx = v_cur_cx",
    0xFA471A: "savy = v_cur_cy",
    0xFA4724: "erase previous message",
    0xFA4736: "line0x = column after the message",
    0xFA4776: "iv: next character inverse",
    0xFA478C: "inverse off after each character",
    0xFA479A: "MFP TSR bit 0: transmitter enabled?",
    0xFA47A2: "TSR = $01: enable transmitter",
    0xFA47AC: "rstime: 42300 passes (word count)",
    0xFA47B8: "TSR bit 7: transmit buffer empty?",
    0xFA47BE: "1000-pass delay before each byte",
    0xFA47C6: "MFP UDR: send character",
    0xFA47E6: "high word (TT: 4 digits, Falcon: 2)",
    0xFA4840: "A-F: $A..$F -> 2..7",
    0xFA4846: "-> 'A'..'F'",
    0xFA4852: "-> '0'..'9'",
    0xFA489E: "scrtop = 0",
    0xFA48A2: "consol bit 1 (rsinp): RS232 off?",
    0xFA48D0: "v_col_fg = $FFFF (all planes)",
    0xFA48E8: "v_cur_ad = v_bas_ad",
    0xFA48EE: "v_stat_0: flash enabled + wrap",
    0xFA48F4: "v_cur_tim: 30 VBLs",
    0xFA48FA: "disab_cnt = 1: cursor hidden",
    0xFA4900: "$2000 longs = 32 KB",
    0xFA4914: "video base high byte",
    0xFA491A: "video base mid byte (low byte = 0)",
    0xFA4924: "ST shift mode",
    0xFA492E: "mode 3: leave variables alone",
    0xFA4966: "ST shift mode",
    0xFA4970: "mode 3: leave variables alone",
    0xFA498C: "v_fnt_wr: font form 128 bytes wide",
    0xFA4992: "v_fnt_dc: 1 byte per glyph",
    0xFA4998: "v_fnt_st: first glyph 0",
    0xFA499E: "v_fnt_nd: last glyph 127",
    0xFA49D6: "only the low byte",
    0xFA49DA: "consol bit 1 (rsinp): RS232 off?",
    0xFA49E2: "TAB: 5 spaces to both outputs",
    0xFA49F4: "copy to RS232",
    0xFA4A42: "below first glyph: ignore",
    0xFA4A4A: "above last glyph (127): ignore",
    0xFA4A6A: "F_REVID: swap fg/bg",
    0xFA4A74: "F_CVIS: hide cursor while drawing",
    0xFA4AA0: "bottom row?",
    0xFA4AB4: "scroll from scrtop",
    0xFA4AD4: "F_CSTATE: cursor drawn",
    0xFA4B14: "next fg bit to C",
    0xFA4B16: "bg bit (bit 15 after shift)",
    0xFA4B6A: "4 planes -> shift 3",
    0xFA4C5E: "F_CEOL: wrap at end of line?",
    0xFA4D2A: "test and clear F_CEOL",
    0xFA4D6E: "restore wrap",
    0xFA4D86: "F_REVID on",
    0xFA4D8E: "F_REVID off",
    0xFA4DA0: "F_CFLASH?",
    0xFA4DA6: "F_CVIS",
    0xFA4DBC: "F_CSTATE",
    0xFA4DDE: "F_SVPOS",
    0xFA4DF2: "F_SVPOS was set?",
    0xFA4E08: "F_CEOL on",
    0xFA4E10: "F_CEOL off",
    0xFA4E24: "F_CVIS: cursor visible?",
    0xFA4E2A: "F_CFLASH: flashing?",
    0xFA4E34: "F_CSTATE: drawn now?",
    0xFA4E70: "bottom row?",
    0xFA4E7A: "scroll from scrtop",
}

VARS = {
    0x0210: ("line0x", "w", "column after the last dsppos message"),
    0x02A6: ("v_bas_ad", "l", "screen base address"),
    0x02AA: ("v_planes", "w", "number of bit planes"),
    0x02AC: ("v_vt_rez", "w", "vertical resolution"),
    0x02AE: ("v_hz_rez", "w", "horizontal resolution"),
    0x02B0: ("v_lin_wr", "w", "bytes per scan line"),
    0x02B2: ("v_cel_ht", "w", "font height (8 or 16)"),
    0x02B4: ("v_cel_wr", "w", "bytes per text row (1280)"),
    0x02B6: ("v_cel_mx", "w", "last text column (39 or 79)"),
    0x02B8: ("v_cel_my", "w", "last text row (24)"),
    0x02BA: ("v_fnt_ad", "l", "font data address"),
    0x02BE: ("v_fnt_wr", "w", "font form width in bytes (128)"),
    0x02C0: ("v_fnt_dc", "w", "bytes between glyphs (1)"),
    0x02C2: ("v_fnt_st", "w", "first glyph code (0)"),
    0x02C4: ("v_fnt_nd", "w", "last glyph code (127)"),
    0x02C6: ("v_col_fg", "w", "foreground colour bits"),
    0x02C8: ("v_col_bg", "w", "background colour bits"),
    0x02CE: ("v_cur_ad", "l", "screen address of the cursor cell"),
    0x02D3: ("v_cur_tim", "b", "cursor blink timer (set only)"),
    0x02D4: ("disab_cnt", "w", "cursor hide depth"),
    0x02D6: ("sav_cxy", "l", "saved cursor x,y (escjs/escks)"),
}

SHARED_VARS = {
    0x0212: ("savx", "w", "dsppos: saved cursor column"),
    0x0214: ("savy", "w", "dsppos: saved cursor row"),
    0x021A: ("cycle", "l", "test cycles performed (Fail at cycle)"),
    0x0299: ("consol", "b", "console/test flags; b1 rsinp = RS232 off"),
    0x02A4: ("scrtop", "w", "first row of the scroll region"),
    0x02CA: ("v_cur_cx", "w", "cursor column"),
    0x02CC: ("v_cur_cy", "w", "cursor row"),
    0x02D2: ("v_stat_0", "b", "cursor flags: b0 flash b1 on b2 visible "
             "b3 wrap b4 inverse b5 saved"),
}

;----------------------------------------------------------------------------
; console.s : screen and RS232 console output, number printing
;
; Atari TT030 Field Service Diagnostic cartridge, Rev 1.5 (OCT 18 1991),
; with the Black Cat Hardware 2016 patches (Rev 1.6) under .if BCH2016.
; Recovered from the ROM; regenerate with tools/ttgen.py.
;----------------------------------------------------------------------------

; Console output used by every test: string/number printing, cursor
; positioning, screen clear and set-up, inverse video, RS232 mirror.
; Falcon equivalent: SCRN16.S (same routines, same order, same names).
;
; Screen geometry (gl_v_init/gl_f_init, from ST shift mode $FFFF8260 b1-0):
;   mode 0 ST low : 320x200, 4 planes, 160 B/line, 8x8 font,  40x25 text
;   mode 1 ST med : 640x200, 2 planes, 160 B/line, 8x8 font,  80x25 text
;   mode 2 ST high: 640x400, 1 plane,   80 B/line, 8x16 font, 80x25 text
;   mode 3        : tables left unchanged (no TT-resolution support)
;   One text row is always 1280 bytes (v_cel_wr = $500).
;   Cell (x,y) address = v_bas_ad + y*1280 + even(x)*planes + (x & 1).
;   Screen base = v_bas_h:v_bas_m:00 (low byte register not read).
;
; ascii_out ($FA49D2) contract: d1.b = character; all registers preserved.
;   RS232 (MFP USART) copy unless consol bit 1 set; TAB sent as 5 spaces.
;   Screen: LF=down/scroll, CR=col 0, BS=destructive backspace, TAB=5
;   spaces, $00-$7F (other) drawn from font, $80-$FF ignored. No ESC.
;   Wraps at the last column, scrolls rows scrtop..24 at the bottom.
; dspmsg ($FA474E): a5 -> NUL-terminated string, all registers preserved.

	.include	"hdr.s"

	.globl	ascii_out,bckspc,clearsc,crlf,dspadd,dspasc
	.globl	dspbyt,dspdec,dspinv,dspmsg,dsppf,dsppos
	.globl	dsprs,dspspc,dspspcs,dsptab,dsptst,dspwrd
	.globl	escK,esc_init,escfn8,escjs,escks,escp
	.globl	escq,move_cursor
	.extern	font8x16,font8x8,pasmsg,wait

	.text			; $FA46AA-$FA4E9C

; dsptab: print a TAB (ascii_out turns it into 5 spaces)
; in : -        out: all registers preserved
dsptab:
	move.w	d1,-(sp)			; FA46AA
	move.w	#9,d1				; FA46AC
	bsr.w	ascii_out			; FA46B0
	move.w	(sp)+,d1			; FA46B4
	rts					; FA46B6

; bckspcs: print d1.w backspaces (dead code: no reference)
; in : d1.w = count (0 means 65536)
bckspcs:
	bsr.w	bckspc				; FA46B8
	subq.w	#1,d1				; FA46BC
	bne.s	bckspcs				; FA46BE
	rts					; FA46C0

; bckspc: print one BS ($08): screen backs up and blanks one cell
; in : -        out: all registers preserved
bckspc:
	move.l	d1,-(sp)			; FA46C2
	move.w	#8,d1				; FA46C4
	bsr.w	ascii_out			; FA46C8
	move.l	(sp)+,d1			; FA46CC
	rts					; FA46CE

; dsppf: display pass or fail message
; in : a5 = message.  If a5 = pasmsg ('Pass', $FAB446) it is shown at
;      column 66, row 0 (top right) via dsppos.  Otherwise a5 is printed
;      at the cursor, followed by the cycle count (cycle, $21A) as 8 hex
;      digits and CR/LF ('Fail at cycle:xxxxxxxx').
; out: d0/d1 changed on the pass path only.  Falcon: dsppf (minus the
;      RTC production-test bookkeeping).
dsppf:
	cmpa.l	#pasmsg,a5			; FA46D0  a5 = pasmsg ('Pass')?
	bne.s	dsppf1				; FA46D6
	moveq	#66,d0				; FA46D8  pass: show at column 66
	moveq	#0,d1				; FA46DA  row 0
	bra.s	dsppos				; FA46DC
dsppf1:
	bsr.w	dspmsg				; FA46DE
	movea.l	cycle.w,a0			; FA46E2  cycle count
	bsr.w	dspadd				; FA46E6
	bsr.w	crlf				; FA46EA
	rts					; FA46EE

; dspln0: display a5 on line 0 at column line0x (dead code: no
; reference; Atari commented it out in the Falcon source)
dspln0:
	moveq	#0,d1				; FA46F0
	move.w	line0x.w,d0			; FA46F2  line0x
	bra.s	dsppos				; FA46F6

; dsptst: display a5 at line 0, column 0 (test title line)
; in : a5 = message        out: all registers preserved
dsptst:
	movem.l	d0-d1,-(sp)			; FA46F8
	moveq	#0,d0				; FA46FC
	moveq	#0,d1				; FA46FE
	bsr.w	dsppos				; FA4700
	movem.l	(sp)+,d0-d1			; FA4704
	rts					; FA4708

; dsppos: save cursor, move to (d0,d1), erase to end of line, print a5,
; store the end column in line0x, restore the cursor.
; in : a5 = message, d0.w = column, d1.w = row
; out: all registers preserved
dsppos:
	movem.l	d0-d7/a0-a6,-(sp)		; FA470A
	move.l	a5,-(sp)			; FA470E
	movem.l	d0-d1,-(sp)			; FA4710
	move.w	v_cur_cx.w,savx.w		; FA4714  savx = v_cur_cx
	move.w	v_cur_cy.w,savy.w		; FA471A  savy = v_cur_cy
	bsr.w	move_cursor			; FA4720
	bsr.w	escK				; FA4724  erase previous message
	movem.l	(sp)+,d0-d1			; FA4728
	bsr.w	move_cursor			; FA472C
	movea.l	(sp)+,a5			; FA4730
	bsr.w	dspmsg				; FA4732
	move.w	v_cur_cx.w,line0x.w		; FA4736  line0x = column after the message
	move.w	savx.w,d0			; FA473C
	move.w	savy.w,d1			; FA4740
	bsr.w	move_cursor			; FA4744
	movem.l	(sp)+,d0-d7/a0-a6		; FA4748
	rts					; FA474C

; dspmsg: print a NUL-terminated string to screen (+RS232)
; in : a5 = string     out: all registers preserved (a5 restored too)
dspmsg:
	movem.l	d0-d7/a0-a6,-(sp)		; FA474E
bytlp:
	move.b	(a5)+,d1			; FA4752
	cmp.b	#0,d1				; FA4754
	beq.s	dspmx				; FA4758
	move.l	a5,-(sp)			; FA475A
	bsr.w	ascii_out			; FA475C
	movea.l	(sp)+,a5			; FA4760
	bra.s	bytlp				; FA4762
dspmx:
	movem.l	(sp)+,d0-d7/a0-a6		; FA4764
	rts					; FA4768

; dspinv: as dspmsg, but a byte 5 (iv) prints the next character in
; inverse video (escp before it, escq after every character).
; TT version has no invtog ($10) / CR handling (added in the Falcon).
; in : a5 = string     out: all registers preserved
dspinv:
	movem.l	d0-d7/a0-a6,-(sp)		; FA476A
invlp:
	move.b	(a5)+,d1			; FA476E
	cmp.b	#0,d1				; FA4770
	beq.s	invmx				; FA4774
	cmp.b	#5,d1				; FA4776  iv: next character inverse
	bne.w	invlp1				; FA477A
	bsr.w	escp				; FA477E
	bra.s	invlp				; FA4782
invlp1:
	move.l	a5,-(sp)			; FA4784
	bsr.w	ascii_out			; FA4786
	movea.l	(sp)+,a5			; FA478A
	bsr.w	escq				; FA478C  inverse off after each character
	bra.s	invlp				; FA4790
invmx:
	movem.l	(sp)+,d0-d7/a0-a6		; FA4792
	rts					; FA4796

; dsprs: send d1.b to the RS232 port (ST MFP USART)
; If the transmitter is disabled (TSR bit 0 = 0) it writes TSR=$01 and
; calls wait.  Then polls TSR bit 7 (buffer empty) for up to 42300 loop
; passes (rstime, "time-out at 300 bps"); on time-out the character is
; silently dropped.  Before writing UDR it spins 1000 dbra passes
; ("delay to prevent overrun of slow device").
; in : d1.b = character   out: d0 preserved, flags changed
; Falcon: dsprs (the old MFP version kept there as a comment).
dsprs:
	move.w	d0,-(sp)			; FA4798
	btst	#0,mfptsr.w			; FA479A  MFP TSR bit 0: transmitter enabled?
	bne.s	dsprs3				; FA47A0
	move.b	#1,mfptsr.w			; FA47A2  TSR = $01: enable transmitter
	bsr.w	wait				; FA47A8
dsprs3:
	move.l	#$a53c,d0			; FA47AC  rstime: 42300 passes (word count)
dsprs1:
	subi.w	#1,d0				; FA47B2
	beq.s	dsprs2				; FA47B6
	tst.b	mfptsr.w			; FA47B8  TSR bit 7: transmit buffer empty?
	bpl.s	dsprs1				; FA47BC
	move.w	#$3e8,d0			; FA47BE  1000-pass delay before each byte
dsprsd:
	dbra	d0,dsprsd			; FA47C2
	move.b	d1,mfpudr.w			; FA47C6  MFP UDR: send character
dsprs2:
	move.w	(sp)+,d0			; FA47CA
	rts					; FA47CC

; dspreg: print d1.l as 8 hex digits (dead code: no reference)
dspreg:
	move.l	d1,-(sp)			; FA47CE
	swap	d1				; FA47D0
	bsr.w	dspwrd				; FA47D2
	swap	d1				; FA47D6
	bsr.w	dspwrd				; FA47D8
	move.l	(sp)+,d1			; FA47DC
	rts					; FA47DE

; dspadd: print a0 as 8 hex digits (full 32-bit address)
; TT differs from the Falcon: high word goes through dspwrd, not dspbyt.
; in : a0       out: d1 changed (low word = low word of a0, b8-15 mixed)
dspadd:
	move.l	a0,d1				; FA47E0
	swap	d1				; FA47E2
	move.l	a0,-(sp)			; FA47E4
	bsr.w	dspwrd				; FA47E6  high word (TT: 4 digits, Falcon: 2)
	move.l	(sp)+,d1			; FA47EA
	bsr.w	dspwrd				; FA47EC
	rts					; FA47F0

; dspwrds: print d1.w in hex with leading-zero suppression to 1, 2 or
; 4 digits (dead code: no reference; disabled in the Falcon source)
dspwrds:
	cmpi.w	#$fff,d1			; FA47F2
	bhi.w	dspwrd				; FA47F6
	cmpi.w	#$ff,d1				; FA47FA
	bls.w	dspbyts				; FA47FE
	move.w	d1,-(sp)			; FA4802
	lsr.w	#8,d1				; FA4804
	bsr.w	dspasc				; FA4806
	bra.s	dspwrd1				; FA480A

; dspwrd: print d1.w as 4 hex digits
; in : d1.w     out: d1 bits 8-15 changed (dspbyt shifts them)
dspwrd:
	move.w	d1,-(sp)			; FA480C
	lsr.w	#8,d1				; FA480E
	bsr.w	dspbyt				; FA4810
dspwrd1:
	move.w	(sp)+,d1			; FA4814
	bsr.w	dspbyt				; FA4816
	rts					; FA481A

; dspbyts: print d1.b as 1 or 2 hex digits (leading 0 suppressed)
dspbyts:
	cmpi.b	#$f,d1				; FA481C
	bls.w	dspbyt1				; FA4820

; dspbyt: print d1.b as 2 hex digits
; in : d1.b     out: d1.b preserved, d1 bits 8-15 shifted right by 4
dspbyt:
	move.b	d1,-(sp)			; FA4824
	lsr.w	#4,d1				; FA4826
	bsr.w	dspasc				; FA4828
	move.b	(sp)+,d1			; FA482C
dspbyt1:
	bsr.w	dspasc				; FA482E
	rts					; FA4832

; dspasc: print the low nibble of d1 as one hex digit 0-9/A-F
; in : d1       out: d1 preserved
dspasc:
	move.l	d1,-(sp)			; FA4834
	andi.b	#$f,d1				; FA4836
	cmp.b	#9,d1				; FA483A
	bls.s	deciml				; FA483E
	and.w	#7,d1				; FA4840  A-F: $A..$F -> 2..7
	subq.w	#1,d1				; FA4844
	ori.b	#$40,d1				; FA4846  -> 'A'..'F'
pthex:
	bsr.w	ascii_out			; FA484A
	move.l	(sp)+,d1			; FA484E
	rts					; FA4850
deciml:
	ori.b	#$30,d1				; FA4852  -> '0'..'9'
	bra.s	pthex				; FA4856

; dspdec: print d1.b (0-15) in decimal: 0-9 one digit, 10-15 as '1'
; followed by a digit.  in : d1.b       out: d1 changed if >= 10
dspdec:
	cmpi.b	#$a,d1				; FA4858
	blt.w	dspdec1				; FA485C
	move.l	d1,-(sp)			; FA4860
	moveq	#1,d1				; FA4862
	bsr.s	dspasc				; FA4864
	move.l	(sp)+,d1			; FA4866
	subi.b	#$a,d1				; FA4868
dspdec1:
	bsr.s	dspasc				; FA486C
	rts					; FA486E

; dspspcs: print d1.w spaces (d1 counts down to 0; 0 means 65536)
; in : d1.w     out: d1 = 0
dspspcs:
	bsr.w	dspspc				; FA4870
	subq.w	#1,d1				; FA4874
	bne.s	dspspcs				; FA4876
	rts					; FA4878

; dspspc: print one space       out: all registers preserved
dspspc:
	move.l	d1,-(sp)			; FA487A
	move.b	#$20,d1				; FA487C
	bsr.w	ascii_out			; FA4880
	move.l	(sp)+,d1			; FA4884
	rts					; FA4886

; crlf: print CR, LF            out: all registers preserved
crlf:
	move.l	d1,-(sp)			; FA4888
	moveq	#13,d1				; FA488A
	bsr.w	ascii_out			; FA488C
	moveq	#10,d1				; FA4890
	bsr.w	ascii_out			; FA4892
	move.l	(sp)+,d1			; FA4896
	rts					; FA4898

; clearsc: clear screen and home cursor; scrtop = 0.
; If RS232 is enabled (consol bit 1 clear) CR/LF is sent to RS232 first.
; out: all registers preserved
clearsc:
	movem.l	d0-d7/a0-a6,-(sp)		; FA489A
	clr.w	scrtop.w			; FA489E  scrtop = 0
	btst	#1,consol.w			; FA48A2  consol bit 1 (rsinp): RS232 off?
	bne.s	clrsc1				; FA48A8
	move.b	#$d,d1				; FA48AA
	bsr.w	dsprs				; FA48AE
	move.b	#$a,d1				; FA48B2
	bsr.w	dsprs				; FA48B6
clrsc1:
	bsr.w	escfn8				; FA48BA
	bsr.w	escfn9				; FA48BE
	movem.l	(sp)+,d0-d7/a0-a6		; FA48C2
	rts					; FA48C6

; esc_init: initialise console variables and clear the screen
; gl_v_init + gl_f_init, fg colour $FFFF, bg 0, cursor (0,0) at v_bas_ad,
; v_stat_0 = 9 (flash enabled, wrap at EOL, cursor invisible),
; v_cur_tim = 30, disab_cnt = 1 (cursor hidden), scrtop = 0.
; Clears 32 KB ($2000 longs) from v_bas_ad, whatever the mode.
esc_init:
	bsr.w	gl_v_init			; FA48C8
	bsr.w	gl_f_init			; FA48CC
	move.w	#$ffff,v_col_fg.w		; FA48D0  v_col_fg = $FFFF (all planes)
	moveq	#0,d0				; FA48D6
	move.w	d0,scrtop.w			; FA48D8
	move.w	d0,v_col_bg.w			; FA48DC
	move.w	d0,v_cur_cx.w			; FA48E0
	move.w	d0,v_cur_cy.w			; FA48E4
	move.l	v_bas_ad.w,v_cur_ad.w		; FA48E8  v_cur_ad = v_bas_ad
	move.b	#9,v_stat_0.w			; FA48EE  v_stat_0: flash enabled + wrap
	move.b	#$1e,v_cur_tim.w		; FA48F4  v_cur_tim: 30 VBLs
	move.w	#1,disab_cnt.w			; FA48FA  disab_cnt = 1: cursor hidden
	move.w	#$1fff,d0			; FA4900  $2000 longs = 32 KB
	movea.l	v_bas_ad.w,a0			; FA4904
	moveq	#0,d1				; FA4908
clr_lp:
	move.l	d1,(a0)+			; FA490A
	dbra	d0,clr_lp			; FA490C
	rts					; FA4910

; gl_v_init: read the video hardware into the screen variables
; v_bas_ad = v_bas_h<<16 | v_bas_m<<8 (low byte register not used).
; Shift mode = v_shf_mod & 3; mode 3 returns without setting anything.
; Sets v_planes, v_lin_wr, v_vt_rez, v_hz_rez from the tables below.
gl_v_init:
	moveq	#0,d0				; FA4912
	move.b	v_bas_h.w,d0			; FA4914  video base high byte
	asl.l	#8,d0				; FA4918
	move.b	v_bas_m.w,d0			; FA491A  video base mid byte (low byte = 0)
	asl.l	#8,d0				; FA491E
	move.l	d0,v_bas_ad.w			; FA4920
	move.b	v_shf_mod.w,d0			; FA4924  ST shift mode
	moveq	#3,d1				; FA4928
	and.w	d1,d0				; FA492A
	cmp.w	d1,d0				; FA492C
	beq.s	gvi_out				; FA492E  mode 3: leave variables alone
	move.b	vpl_tab(pc,d0.w),d1		; FA4930
	move.w	d1,v_planes.w			; FA4934
	move.b	vlw_tab(pc,d0.w),d1		; FA4938
	move.w	d1,v_lin_wr.w			; FA493C
	asl.w	#1,d0				; FA4940
	move.w	vvr_tab(pc,d0.w),d1		; FA4942
	move.w	d1,v_vt_rez.w			; FA4946
	move.w	vhr_tab(pc,d0.w),d1		; FA494A
	move.w	d1,v_hz_rez.w			; FA494E
gvi_out:
	rts					; FA4952

; vpl_tab..vhr_tab: per ST shift mode 0/1/2
;   planes 4,2,1 / bytes per line 160,160,80 ($50 shown as 'P') /
;   vertical 200,200,400 / horizontal 320,640,640
vpl_tab:
	dc.b	4,2,1				; FA4954
vlw_tab:
	dc.b	$a0,$a0,'P'			; FA4957
vvr_tab:
	dc.w	$00c8,$00c8,$0190		; FA495A
vhr_tab:
	dc.w	$0140,$0280,$0280		; FA4960

; gl_f_init: set the font variables for the current shift mode
; v_cel_ht (8,8,16), v_cel_wr (1280 bytes per text row), v_cel_mx
; (39,79,79), v_cel_my (24), v_fnt_ad (8x8,8x8,8x16), v_fnt_wr = 128,
; v_fnt_dc = 1, v_fnt_st = 0, v_fnt_nd = 127.  Mode 3: nothing set.
gl_f_init:
	move.b	v_shf_mod.w,d0			; FA4966  ST shift mode
	moveq	#3,d1				; FA496A
	and.w	d1,d0				; FA496C
	cmp.w	d1,d0				; FA496E
	beq.s	gfi_out				; FA4970  mode 3: leave variables alone
	asl.w	#1,d0				; FA4972
	move.w	vch_tab(pc,d0.w),v_cel_ht.w	; FA4974
	move.w	vcw_tab(pc,d0.w),v_cel_wr.w	; FA497A
	move.w	vcx_tab(pc,d0.w),v_cel_mx.w	; FA4980
	move.w	vcy_tab(pc,d0.w),v_cel_my.w	; FA4986
	move.w	#$80,v_fnt_wr.w			; FA498C  v_fnt_wr: font form 128 bytes wide
	move.w	#1,v_fnt_dc.w			; FA4992  v_fnt_dc: 1 byte per glyph
	move.w	#0,v_fnt_st.w			; FA4998  v_fnt_st: first glyph 0
	move.w	#$7f,v_fnt_nd.w			; FA499E  v_fnt_nd: last glyph 127
	asl.w	#1,d0				; FA49A4
	move.l	vfa_tab(pc,d0.w),v_fnt_ad.w	; FA49A6
gfi_out:
	rts					; FA49AC

; vcy_tab, vch_tab, vcw_tab, vcx_tab, vfa_tab: per shift mode 0/1/2.
; Fonts are 128 glyphs; scan line n of glyph c is at font + n*128 + c.
; TT uses the 8x16 font ($FAE59A) in ST high; the Falcon changed it to
; 8x8 in all modes (09APR92).
vcy_tab:
	dc.w	$0018,$0018,$0018		; FA49AE
vch_tab:
	dc.w	$0008,$0008,$0010		; FA49B4
vcw_tab:
	dc.w	$0500,$0500,$0500		; FA49BA
vcx_tab:
	dc.w	$0027,$004f,$004f		; FA49C0
vfa_tab:
	dc.l	font8x8				; FA49C6
	dc.l	font8x8
	dc.l	font8x16

; ascii_out: print one character to screen and (if enabled) RS232
; in : d1.w = character (only the low byte is used)
; out: all registers preserved
; RS232: when consol ($299) bit 1 is clear, TAB becomes 5 spaces (each
; sent to both outputs) and everything else is sent raw via dsprs.
; Screen: LF -> ascii_lf, CR -> ascii_cr, BS -> bckup/space/bckup,
; TAB -> 5 spaces, codes outside v_fnt_st..v_fnt_nd (0..127) ignored,
; the rest drawn by cell_xfer at the cursor, which then advances; at the
; last column (wrap set) CR/LF, at the bottom row scroll from scrtop.
ascii_out:
	movem.l	d0-d7/a0-a6,-(sp)		; FA49D2
	andi.w	#$ff,d1				; FA49D6  only the low byte
	btst	#1,consol.w			; FA49DA  consol bit 1 (rsinp): RS232 off?
	bne.s	dspsc				; FA49E0
	cmp.b	#9,d1				; FA49E2  TAB: 5 spaces to both outputs
	bne.w	dsrs1				; FA49E6
	moveq	#5,d1				; FA49EA
	bsr.w	dspspcs				; FA49EC
	bra.w	dc_out				; FA49F0
dsrs1:
	bsr.w	dsprs				; FA49F4  copy to RS232
dspsc:
	cmp.b	#$a,d1				; FA49F8
	bne.s	dspsc1				; FA49FC
	bsr.w	ascii_lf			; FA49FE
	bra.w	dc_out				; FA4A02
dspsc1:
	cmp.b	#$d,d1				; FA4A06
	bne.s	dspsc2				; FA4A0A
	bsr.w	ascii_cr			; FA4A0C
	bra.w	dc_out				; FA4A10
dspsc2:
	cmp.b	#8,d1				; FA4A14
	bne.s	dspsc3				; FA4A18
	bsr.w	bckup				; FA4A1A
	move.w	#$20,d1				; FA4A1E
	bsr.s	ascii_out			; FA4A22
	bsr.w	bckup				; FA4A24
	bra.w	dc_out				; FA4A28
dspsc3:
	cmp.b	#9,d1				; FA4A2C
	bne.s	alpha_cell			; FA4A30
	moveq	#5,d1				; FA4A32
	bsr.w	dspspcs				; FA4A34
	bra.w	dc_out				; FA4A38
alpha_cell:
	move.w	v_fnt_st.w,d3			; FA4A3C
	cmp.w	d3,d1				; FA4A40
	bcs.w	dc_out				; FA4A42  below first glyph: ignore
	cmp.w	v_fnt_nd.w,d1			; FA4A46
	bhi.w	dc_out				; FA4A4A  above last glyph (127): ignore
	sub.w	d3,d1				; FA4A4E
	move.w	v_fnt_dc.w,d3			; FA4A50
	mulu.w	d1,d3				; FA4A54
	movea.l	v_fnt_ad.w,a0			; FA4A56
	adda.l	d3,a0				; FA4A5A
	movea.l	v_cur_ad.w,a1			; FA4A5C
	move.w	v_col_bg.w,d7			; FA4A60
	swap	d7				; FA4A64
	move.w	v_col_fg.w,d7			; FA4A66
	btst	#4,v_stat_0.w			; FA4A6A  F_REVID: swap fg/bg
	beq.s	put_char			; FA4A70
	swap	d7				; FA4A72
put_char:
	bclr	#2,v_stat_0.w			; FA4A74  F_CVIS: hide cursor while drawing
	move.w	sr,-(sp)			; FA4A7A
	bsr.w	cell_xfer			; FA4A7C
	movea.l	v_cur_ad.w,a1			; FA4A80
	move.w	v_cur_cx.w,d0			; FA4A84
	move.w	v_cur_cy.w,d1			; FA4A88
	bsr.w	next_cell			; FA4A8C
	beq.s	disp_cur			; FA4A90
	move.w	v_cel_wr.w,d0			; FA4A92
	mulu.w	d1,d0				; FA4A96
	movea.l	v_bas_ad.w,a1			; FA4A98
	adda.l	d0,a1				; FA4A9C
	clr.w	d0				; FA4A9E
	cmp.w	v_cel_my.w,d1			; FA4AA0  bottom row?
	bcc.w	scroll_up			; FA4AA4
	adda.w	v_cel_wr.w,a1			; FA4AA8
	addq.w	#1,d1				; FA4AAC
	bra.s	disp_cur			; FA4AAE
scroll_up:
	movem.l	d0-d1/a1,-(sp)			; FA4AB0
	move.w	scrtop.w,d1			; FA4AB4  scroll from scrtop
	bsr.w	p_sc_up				; FA4AB8
	movem.l	(sp)+,d0-d1/a1			; FA4ABC
disp_cur:
	move.l	a1,v_cur_ad.w			; FA4AC0
	move.w	d0,v_cur_cx.w			; FA4AC4
	move.w	d1,v_cur_cy.w			; FA4AC8
	move.w	(sp)+,ccr			; FA4ACC
	beq.s	dc_out				; FA4ACE
	bsr.w	neg_cell			; FA4AD0
	bset	#1,v_stat_0.w			; FA4AD4  F_CSTATE: cursor drawn
dc_out:
	movem.l	(sp)+,d0-d7/a0-a6		; FA4ADA
	rts					; FA4ADE

; bckup: move the cursor one cell left (to the end of the previous
; line when at column 0)
bckup:
	move.w	v_cur_cx.w,d0			; FA4AE0
	move.w	v_cur_cy.w,d1			; FA4AE4
	tst.w	d0				; FA4AE8
	beq.s	bckup1				; FA4AEA
	subq.w	#1,d0				; FA4AEC
	bra.s	bckup2				; FA4AEE
bckup1:
	subq.w	#1,d1				; FA4AF0
	move.b	v_cel_mx.w,d0			; FA4AF2
bckup2:
	bsr.w	move_cursor			; FA4AF6
	rts					; FA4AFA

; cell_xfer: draw a 1-byte-wide glyph into all planes at a1
; in : a0 = glyph (top byte), a1 = destination, d7 = bg:fg colours
; Per plane picks fg/bg bit: 0/0 zeros, 1/1 ones, fg=1 copy, bg=1 invert.
; Planes are interleaved words (plane_offset 2).  Jim Eisenstein code.
cell_xfer:
	movea.w	v_fnt_wr.w,a2			; FA4AFC
	movea.w	v_lin_wr.w,a3			; FA4B00
	move.w	v_cel_ht.w,d4			; FA4B04
	move.w	v_planes.w,d6			; FA4B08
	bra.s	cell_blt			; FA4B0C
p_lp0:
	move.w	d4,d5				; FA4B0E
	movea.l	a0,a4				; FA4B10
	movea.l	a1,a5				; FA4B12
	asr.l	#1,d7				; FA4B14  next fg bit to C
	btst	#$f,d7				; FA4B16  bg bit (bit 15 after shift)
	beq.s	back_0				; FA4B1A
	bcc.w	end_invrt			; FA4B1C
	moveq	#-1,d3				; FA4B20
	bra.s	end_reg				; FA4B22
back_0:
	bcs.w	end_xfer			; FA4B24
	moveq	#0,d3				; FA4B28
	bra.s	end_reg				; FA4B2A
blk_reg:
	move.b	d3,(a5)				; FA4B2C
	adda.w	a3,a5				; FA4B2E
end_reg:
	dbra	d5,blk_reg			; FA4B30
	bra.s	next_plane			; FA4B34
blk_xfer:
	move.b	(a4),(a5)			; FA4B36
	adda.w	a3,a5				; FA4B38
	adda.w	a2,a4				; FA4B3A
end_xfer:
	dbra	d5,blk_xfer			; FA4B3C
	bra.s	next_plane			; FA4B40
blk_invrt:
	move.b	(a4),d3				; FA4B42
	not.b	d3				; FA4B44
	move.b	d3,(a5)				; FA4B46
	adda.w	a3,a5				; FA4B48
	adda.w	a2,a4				; FA4B4A
end_invrt:
	dbra	d5,blk_invrt			; FA4B4C
next_plane:
	lea.l	2(a1),a1			; FA4B50
cell_blt:
	dbra	d6,p_lp0			; FA4B54
	rts					; FA4B58

; blnk_blt: fill a cell rectangle with the background colour
; in : d1 = top y : left x (x even), d2 = bottom y : right x (x odd)
; Writes longs (4/2 planes) or words (mono) row by row.  Dave Staugas.
blnk_blt:
	sub.l	d1,d2				; FA4B5A
	move.w	d1,d0				; FA4B5C
	swap	d1				; FA4B5E
	bsr.w	cell_addr			; FA4B60
	asr.w	#1,d2				; FA4B64
	move.w	v_planes.w,d3			; FA4B66
	cmpi.w	#4,d3				; FA4B6A  4 planes -> shift 3
	bne.s	LFA4B72				; FA4B6E
	subq.w	#1,d3				; FA4B70
LFA4B72:
	move.w	d2,d1				; FA4B72
	addq.w	#1,d1				; FA4B74
	asl.w	d3,d1				; FA4B76
	movea.w	v_lin_wr.w,a2			; FA4B78
	suba.w	d1,a2				; FA4B7C
	move.w	d2,d1				; FA4B7E
	swap	d2				; FA4B80
	addq.w	#1,d2				; FA4B82
	mulu.w	$2b2.w,d2			; FA4B84
	subq.w	#1,d2				; FA4B88
	clr.l	d0				; FA4B8A
	move.w	v_col_bg.w,d5			; FA4B8C
	cmpi.w	#2,v_planes.w			; FA4B90
	bmi.w	blnk_mono			; FA4B96
	beq.s	plane2				; FA4B9A
plane4:
	asr.w	#1,d5				; FA4B9C
	negx.w	d0				; FA4B9E
	swap	d0				; FA4BA0
	asr.w	#1,d5				; FA4BA2
	negx.w	d0				; FA4BA4
	clr.l	d3				; FA4BA6
	asr.w	#1,d5				; FA4BA8
	negx.w	d3				; FA4BAA
	swap	d3				; FA4BAC
	asr.w	#1,d5				; FA4BAE
	negx.w	d3				; FA4BB0
plane4y:
	move.w	d1,d5				; FA4BB2
plane4x:
	move.l	d0,(a1)+			; FA4BB4
	move.l	d3,(a1)+			; FA4BB6
	dbra	d5,plane4x			; FA4BB8
	adda.l	a2,a1				; FA4BBC
	dbra	d2,plane4y			; FA4BBE
	rts					; FA4BC2
plane2:
	asr.w	#1,d5				; FA4BC4
	negx.w	d0				; FA4BC6
	swap	d0				; FA4BC8
	asr.w	#1,d5				; FA4BCA
	negx.w	d0				; FA4BCC
plane2y:
	move.w	d1,d5				; FA4BCE
plane2x:
	move.l	d0,(a1)+			; FA4BD0
	dbra	d5,plane2x			; FA4BD2
	adda.l	a2,a1				; FA4BD6
	dbra	d2,plane2y			; FA4BD8
	rts					; FA4BDC
blnk_mono:
	asr.w	#1,d5				; FA4BDE
	negx.w	d0				; FA4BE0
plane1y:
	move.w	d1,d5				; FA4BE2
plane1x:
	move.w	d0,(a1)+			; FA4BE4
	dbra	d5,plane1x			; FA4BE6
	adda.l	a2,a1				; FA4BEA
	dbra	d2,plane1y			; FA4BEC
	rts					; FA4BF0

; cell_addr: clip (d0,d1) to (v_cel_mx,v_cel_my), return a1 =
; v_bas_ad + y*v_cel_wr + even(x)*v_planes + (x & 1)
cell_addr:
	move.w	v_cel_mx.w,d3			; FA4BF2
	cmp.w	d0,d3				; FA4BF6
	bpl.w	x_clipped			; FA4BF8
	move.w	d3,d0				; FA4BFC
x_clipped:
	move.w	v_cel_my.w,d3			; FA4BFE
	cmp.w	d1,d3				; FA4C02
	bpl.w	y_clipped			; FA4C04
	move.w	d3,d1				; FA4C08
y_clipped:
	move.w	v_planes.w,d3			; FA4C0A
	move.w	d0,d5				; FA4C0E
	bclr	#0,d5				; FA4C10
	mulu.w	d5,d3				; FA4C14
	btst	#0,d0				; FA4C16
	beq.s	y_disp				; FA4C1A
	addq.l	#1,d3				; FA4C1C
y_disp:
	move.w	v_cel_wr.w,d5			; FA4C1E
	mulu.w	d1,d5				; FA4C22
	movea.l	v_bas_ad.w,a1			; FA4C24
	adda.l	d5,a1				; FA4C28
	adda.l	d3,a1				; FA4C2A
	rts					; FA4C2C

; neg_cell: invert one character cell at a1 in all planes (cursor)
neg_cell:
	movea.w	v_lin_wr.w,a2			; FA4C2E
	move.w	v_cel_ht.w,d4			; FA4C32
	move.w	v_planes.w,d6			; FA4C36
	bra.w	plane_start			; FA4C3A
plane_lp:
	move.w	d4,d5				; FA4C3E
	movea.l	a1,a4				; FA4C40
	bra.w	neg_start			; FA4C42
neg_loop:
	not.b	(a4)				; FA4C46
	adda.w	a2,a4				; FA4C48
neg_start:
	dbra	d5,neg_loop			; FA4C4A
	lea.l	2(a1),a1			; FA4C4E
plane_start:
	dbra	d6,plane_lp			; FA4C52
	rts					; FA4C56

; next_cell: advance cell address a1 / column d0
; out: d3 = 0 normal; d3 = 1 when at the last column with wrap on (CR/LF
; needed, position not updated)
next_cell:
	cmp.w	v_cel_mx.w,d0			; FA4C58
	bne.s	inc_cell_ptr			; FA4C5C
	btst	#3,v_stat_0.w			; FA4C5E  F_CEOL: wrap at end of line?
	bne.s	new_line			; FA4C64
	clr.w	d3				; FA4C66
	rts					; FA4C68
new_line:
	move.b	#1,d3				; FA4C6A
	rts					; FA4C6E
inc_cell_ptr:
	addq.w	#1,d0				; FA4C70
	btst	#0,d0				; FA4C72
	beq.s	next_word			; FA4C76
	lea.l	1(a1),a1			; FA4C78
	clr.w	d3				; FA4C7C
	rts					; FA4C7E
next_word:
	move.w	v_planes.w,d3			; FA4C80
	asl.w	#1,d3				; FA4C84
	subq.w	#1,d3				; FA4C86
	adda.w	d3,a1				; FA4C88
	clr.w	d3				; FA4C8A
	rts					; FA4C8C

; p_sc_up: scroll rows d1+1..24 up one row and blank row 24
; in : d1.w = top row of the scroll region (scrtop)
p_sc_up:
	movea.l	v_bas_ad.w,a3			; FA4C8E
	move.w	v_cel_wr.w,d3			; FA4C92
	mulu.w	d1,d3				; FA4C96
	lea.l	(a3,d3.w),a3			; FA4C98
	neg.w	d1				; FA4C9C
	add.w	v_cel_my.w,d1			; FA4C9E
	move.w	v_cel_wr.w,d3			; FA4CA2
	lea.l	(a3,d3.w),a2			; FA4CA6
	mulu.w	d1,d3				; FA4CAA
	asr.w	#2,d3				; FA4CAC
	bra.w	scrup1				; FA4CAE
scrup0:
	move.l	(a2)+,(a3)+			; FA4CB2
scrup1:
	dbra	d3,scrup0			; FA4CB4
	move.w	v_cel_my.w,d1			; FA4CB8
scr_out:
	move.w	d1,d2				; FA4CBC
	swap	d1				; FA4CBE
	swap	d2				; FA4CC0
	clr.w	d1				; FA4CC2
	move.w	v_cel_mx.w,d2			; FA4CC4
	bra.w	blnk_blt			; FA4CC8

; p_sc_dwn: scroll rows d1..23 down one row and blank row d1 (dead
; code: no reference)
p_sc_dwn:
	movea.l	v_bas_ad.w,a3			; FA4CCC
	move.w	v_cel_my.w,d3			; FA4CD0
	mulu.w	$2b4.w,d3			; FA4CD4
	lea.l	(a3,d3.w),a3			; FA4CD8
	move.w	v_cel_wr.w,d3			; FA4CDC
	lea.l	(a3,d3.w),a2			; FA4CE0
	move.w	d1,d0				; FA4CE4
	neg.w	d0				; FA4CE6
	add.w	v_cel_my.w,d0			; FA4CE8
	mulu.w	d0,d3				; FA4CEC
	asr.w	#2,d3				; FA4CEE
	bra.w	scrdwn1				; FA4CF0
scrdwn0:
	move.l	-(a3),-(a2)			; FA4CF4
scrdwn1:
	dbra	d3,scrdwn0			; FA4CF6
	bra.s	scr_out				; FA4CFA
esc_out:
	rts					; FA4CFC

; escfn8: home cursor (0,0)
escfn8:
	moveq	#0,d0				; FA4CFE
	move.w	d0,d1				; FA4D00
	bra.w	move_cursor			; FA4D02

; escfn9: erase from cursor to end of screen
escfn9:
	bsr.w	escK				; FA4D06
	move.w	v_cur_cy.w,d1			; FA4D0A
	cmp.w	v_cel_my.w,d1			; FA4D0E
	beq.s	esc_out				; FA4D12
	addq.w	#1,d1				; FA4D14
	swap	d1				; FA4D16
	move.w	#0,d1				; FA4D18
	move.w	v_cel_my.w,d2			; FA4D1C
	swap	d2				; FA4D20
	move.w	v_cel_mx.w,d2			; FA4D22
	bra.w	blnk_blt			; FA4D26

; escK: erase from cursor to end of line, cursor unchanged
escK:
	bclr	#3,v_stat_0.w			; FA4D2A  test and clear F_CEOL
	move.w	sr,-(sp)			; FA4D30
	bsr.w	escfs				; FA4D32
	bsr.w	escjs				; FA4D36
	move.w	v_cur_cx.w,d1			; FA4D3A
	btst	#0,d1				; FA4D3E
	beq.s	ef10_blnk			; FA4D42
	cmp.w	v_cel_mx.w,d1			; FA4D44
	beq.s	ef10_space			; FA4D48
	move.w	#$20,d1				; FA4D4A
	bsr.w	ascii_out			; FA4D4E
	move.w	v_cur_cx.w,d1			; FA4D52
ef10_blnk:
	swap	d1				; FA4D56
	move.w	v_cur_cy.w,d1			; FA4D58
	move.w	d1,d2				; FA4D5C
	swap	d1				; FA4D5E
	swap	d2				; FA4D60
	move.w	v_cel_mx.w,d2			; FA4D62
	bsr.w	blnk_blt			; FA4D66
ef10_out:
	move.w	(sp)+,ccr			; FA4D6A
	beq.s	ef10_done			; FA4D6C
	bset	#3,v_stat_0.w			; FA4D6E  restore wrap
ef10_done:
	bsr.w	escks				; FA4D74
	bra.w	esces				; FA4D78
ef10_space:
	move.w	#$20,d1				; FA4D7C
	bsr.w	ascii_out			; FA4D80
	bra.s	ef10_out			; FA4D84

; escp: inverse video on (v_stat_0 bit 4)
escp:
	bset	#4,v_stat_0.w			; FA4D86  F_REVID on
	rts					; FA4D8C

; escq: inverse video off
escq:
	bclr	#4,v_stat_0.w			; FA4D8E  F_REVID off
	rts					; FA4D94

; esces: show cursor (decrement disab_cnt; draw when it reaches 0)
esces:
	subq.w	#1,disab_cnt.w			; FA4D96
	bne.s	escc_out			; FA4D9A
	lea.l	v_stat_0.w,a0			; FA4D9C
	btst	#0,(a0)				; FA4DA0  F_CFLASH?
	bne.s	enc_flsh			; FA4DA4
comp_cur:
	bset	#2,(a0)				; FA4DA6  F_CVIS
comp_cr1:
	move.w	v_cur_cx.w,d0			; FA4DAA
	move.w	v_cur_cy.w,d1			; FA4DAE
	bsr.w	cell_addr			; FA4DB2
	bra.w	neg_cell			; FA4DB6
enc_flsh:
	bsr.s	comp_cr1			; FA4DBA
	bset	#1,(a0)				; FA4DBC  F_CSTATE
escc_out:
	rts					; FA4DC0

; escfs: hide cursor (increment disab_cnt, remove it if visible)
escfs:
	addq.w	#1,disab_cnt.w			; FA4DC2
	lea.l	v_stat_0.w,a0			; FA4DC6
	bclr	#2,(a0)				; FA4DCA
	beq.s	escc_out			; FA4DCE
	btst	#0,(a0)				; FA4DD0
	beq.s	comp_cr1			; FA4DD4
	bclr	#1,(a0)				; FA4DD6
	bne.s	comp_cr1			; FA4DDA
	rts					; FA4DDC

; escjs: save cursor position in sav_cxy (v_stat_0 bit 5)
escjs:
	bset	#5,v_stat_0.w			; FA4DDE  F_SVPOS
	lea.l	sav_cxy.w,a0			; FA4DE4
	move.w	v_cur_cx.w,(a0)+		; FA4DE8
	move.w	v_cur_cy.w,(a0)			; FA4DEC
	rts					; FA4DF0

; escks: restore cursor position from sav_cxy (home if none saved)
escks:
	bclr	#5,v_stat_0.w			; FA4DF2  F_SVPOS was set?
	beq.w	escfn8				; FA4DF8
	lea.l	sav_cxy.w,a0			; FA4DFC
	move.w	(a0)+,d0			; FA4E00
	move.w	(a0),d1				; FA4E02
	bra.w	move_cursor			; FA4E04

; escv: wrap at end of line on (dead code: no reference)
escv:
	bset	#3,v_stat_0.w			; FA4E08  F_CEOL on
	rts					; FA4E0E

; escw: discard at end of line (dead code: no reference)
escw:
	bclr	#3,v_stat_0.w			; FA4E10  F_CEOL off
	rts					; FA4E16

; move_cursor: set the cursor to column d0.w, row d1.w
; in : d0, d1 (clipped to the screen)    out: a0, a1, d3, d5 changed
; Moves the cursor block if it is visible.  Falcon: move_cursor/escy.
move_cursor:
	move.w	d0,v_cur_cx.w			; FA4E18
	move.w	d1,v_cur_cy.w			; FA4E1C
	lea.l	v_stat_0.w,a0			; FA4E20
	btst	#2,(a0)				; FA4E24  F_CVIS: cursor visible?
	beq.s	mc_invis			; FA4E28
	btst	#0,(a0)				; FA4E2A  F_CFLASH: flashing?
	beq.s	mc_doit				; FA4E2E
	bclr	#2,(a0)				; FA4E30
	btst	#1,(a0)				; FA4E34  F_CSTATE: drawn now?
	beq.s	mc_semout			; FA4E38
mc_doit:
	movea.l	v_cur_ad.w,a1			; FA4E3A
	bsr.w	neg_cell			; FA4E3E
	bsr.w	cell_addr			; FA4E42
	move.l	a1,v_cur_ad.w			; FA4E46
	bsr.w	neg_cell			; FA4E4A
	bset	#2,v_stat_0.w			; FA4E4E
	rts					; FA4E54
mc_semout:
	bset	#2,(a0)				; FA4E56
mc_invis:
	bsr.w	cell_addr			; FA4E5A
	move.l	a1,v_cur_ad.w			; FA4E5E
	rts					; FA4E62

; ascii_cr: cursor to column 0 of the current row
ascii_cr:
	move.w	v_cur_cy.w,d1			; FA4E64
	clr.w	d0				; FA4E68
	bra.s	move_cursor			; FA4E6A

; ascii_lf: cursor down one row; on row 24 scroll the region from
; scrtop up one row instead (cursor hidden during the scroll)
ascii_lf:
	move.w	v_cur_cy.w,d0			; FA4E6C
	cmp.w	v_cel_my.w,d0			; FA4E70  bottom row?
	bne.s	escB				; FA4E74
	bsr.w	escfs				; FA4E76
	move.w	scrtop.w,d1			; FA4E7A  scroll from scrtop
	bsr.w	p_sc_up				; FA4E7E
	bra.w	esces				; FA4E82
escB:
	move.w	v_cur_cy.w,d1			; FA4E86
	cmp.w	v_cel_my.w,d1			; FA4E8A
	beq.w	esc_out				; FA4E8E
	addq.w	#1,d1				; FA4E92
	move.w	v_cur_cx.w,d0			; FA4E94
	bra.w	move_cursor			; FA4E98
